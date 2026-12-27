extends RefCounted
## The player's armies and the fronts they stand on: the one place where an army's order is kept and read. Every window and the map
## ask duty() what an army is doing, and nothing else keeps an order. All of it lives in the army itself, so it is saved with the world:
##   army["no"]      the army's number, for its name
##   army["goal"]    {"to": region, "by": "march" | "sail"}: on the road, for as many weeks as it takes
##   army["front"]   key of the front it belongs to: without an order of its own the staff moves it to where the front is weakest
## An attack is always an operation (gc_offensive): one prepared for weeks, or "hasty", straight off the march.
## An army has one job at a time: an order of march takes it out of its operation and its front, an operation ends its march.
## Only the player's armies are led from here; the AI gives its orders in gc_ai.gd.

const Words := preload("gc_staff_words.gd")
const Machines := preload("gc_machines.gd")
const PART_MEN := 80             # fewer men than this are not an army of their own
const HOLD := 0.8                # a district keeps its army while the others there hold this part of the threat

var w = null
var sim = null
var _routes := {}                # "army|from|to" -> route, for one state of the map
var _routes_key := ""

func _init(world, simulation) -> void:
	w = world
	sim = simulation

# ------------------------------------------------------------------ names

func number(a: Dictionary) -> int:
	## The player's armies are counted from one; a foreign army keeps the number it was made with.
	if w.factions.get(a["faction"], {}).get("ai", true):
		return int(str(a["id"]).trim_prefix("A"))
	if not a.has("no"):
		var fd: Dictionary = w.factions[a["faction"]]
		for x in w.armies_of(a["faction"]):
			if not x.has("no"):
				fd["army_no"] = int(fd.get("army_no", 0)) + 1
				x["no"] = fd["army_no"]
	return int(a["no"])

func title(a: Dictionary) -> String:
	var n := number(a)
	if Words.Tx.lang == "ru":
		return "%d-я армия" % n
	return "%d%s Army" % [n, "th" if n % 100 in [11, 12, 13] else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]

func title_of(id: String) -> String:
	return title(w.armies[id]) if w.armies.has(id) else ""

func _place(id: String) -> String:
	return str(w.regions[id]["name"])

# ------------------------------------------------------------------ what an army is doing

func duty(a: Dictionary) -> Dictionary:
	## {kind: attack | operation | siege | march | front | idle, to, op, weeks, text}
	var op: Dictionary = sim.offensives.op_of_army(a["id"])
	var here: String = a["region"]
	var out := {"kind": "idle", "to": "", "op": "", "weeks": 0, "text": Words.pick("Ждёт приказа", "Awaiting orders")}
	if not op.is_empty():
		out["op"] = op["id"]
		out["to"] = op["target"]
		out["kind"] = "attack" if op["stage"] == "assault" else "operation"
		if here == op["target"]:
			out["text"] = Words.pick("Ведёт бои за район: %s", "Fighting for %s") % _place(here)
		elif op["stage"] == "assault":
			out["text"] = Words.pick("Наступает: %s", "Attacking %s") % _place(op["target"])
		else:
			out["text"] = Words.pick("Готовит наступление: %s", "Preparing to attack %s") % _place(op["target"])
		return out
	var goal: Dictionary = a.get("goal", {})
	if not goal.is_empty():
		out["kind"] = "march"
		out["to"] = goal["to"]
		out["weeks"] = 1 if goal["by"] == "sail" else int(route(a, goal["to"])["weeks"])
		out["text"] = (Words.pick("Плывёт: %s, %s", "Sailing to %s, %s") if goal["by"] == "sail" else Words.pick("Идёт: %s, %s", "Marching to %s, %s")) % [_place(goal["to"]), Words.weeks(maxi(1, int(out["weeks"])))]
		return out
	if w.at_war(a["faction"], w.regions[here]["owner"]):
		out["kind"] = "siege"
		out["to"] = here
		out["text"] = Words.pick("Ведёт бои за район: %s", "Fighting for %s") % _place(here)
	elif str(a.get("front", "")) != "":
		out["kind"] = "front"
		out["text"] = Words.pick("Держит фронт: %s", "Holding the %s front") % front_name(str(a["front"]), a["faction"])
	return out

func idle(a: Dictionary) -> bool:
	return duty(a)["kind"] == "idle"

# ------------------------------------------------------------------ the road

func route(a: Dictionary, to: String) -> Dictionary:
	## The way through our own and allied land: {weeks, path: [regions], stops: [where each week ends]}; weeks 0: there is no road.
	var state := "%d|%d|%d" % [w.turn, w.log.size(), w.regions.size()]
	if state != _routes_key:
		_routes_key = state
		_routes = {}
	var key := "%s|%s|%s" % [a["faction"], a["region"], to]
	if not _routes.has(key):
		_routes[key] = _route(a["region"], to, a["faction"])
	return _routes[key]

func _route(from: String, to: String, f: String) -> Dictionary:
	var out := {"weeks": 0, "path": [from], "stops": []}
	var at := from
	while at != to:
		var ways: Dictionary = w.roads(at, f)
		if not ways.has(to):
			return {"weeks": 0, "path": [from], "stops": []}
		var stop: String = w.week_march(at, to, f, ways)
		var leg := [stop]
		while str(ways[leg[0]][1]) != at:
			leg.push_front(str(ways[leg[0]][1]))
		out["path"].append_array(leg)
		out["stops"].append(stop)
		out["weeks"] += 1
		at = stop
	return out

func way_to(a: Dictionary, to: String) -> Dictionary:
	## What an order to go there would mean: {kind, weeks, text}. kind: march, sail, attack (next door), land (from the sea),
	## plan (enemy land that this army does not border: only a prepared operation), "" (no).
	var f: String = a["faction"]
	if not w.regions.has(to) or to == a["region"]:
		return {"kind": "", "weeks": 0, "text": Words.pick("Армия уже здесь", "The army is already here")}
	var o: String = w.regions[to]["owner"]
	if w.allied(f, o):
		var r := route(a, to)
		if int(r["weeks"]) > 0:
			return {"kind": "march", "weeks": r["weeks"], "text": Words.weeks(int(r["weeks"]))}
		var sea: Dictionary = sim.can_sail(a["id"], to)
		if sea["ok"]:
			return {"kind": "sail", "weeks": 1, "text": Words.pick("морем, %s", "by sea, %s") % Words.weeks(1)}
		return {"kind": "", "weeks": 0, "text": Words.pick("Туда нет дороги", "There is no road there")}
	if o == "":
		return {"kind": "march", "weeks": 1, "text": Words.weeks(1)} if to in w.regions[a["region"]]["neighbors"] else {"kind": "", "weeks": 0, "text": Words.pick("Туда нет дороги", "There is no road there")}
	if not w.at_war(f, o):
		return {"kind": "", "weeks": 0, "text": Words.pick("Мы не воюем с этой страной, а её границы для нас закрыты", "We are not at war with this country, and its borders are closed to us")}
	if to in w.regions[a["region"]]["neighbors"]:
		return {"kind": "attack", "weeks": 1, "text": Words.pick("наступление", "an attack")}
	if sim.can_land(a["id"], to)["ok"]:
		return {"kind": "land", "weeks": 1, "text": Words.pick("высадка с моря", "a landing from the sea")}
	if not sim.offensives.stagings(f, to).is_empty():
		return {"kind": "plan", "weeks": 0, "text": Words.pick("отсюда только операция с подготовкой", "from here only a prepared operation")}
	return {"kind": "", "weeks": 0, "text": Words.pick("Этот район далеко за линией фронта", "This district is far behind the front line")}

# ------------------------------------------------------------------ orders

func release(id: String) -> void:
	## The army is free of whatever it was doing.
	if not w.armies.has(id):
		return
	var a: Dictionary = w.armies[id]
	a.erase("goal")
	a["move_to"] = ""
	var op: Dictionary = sim.offensives.op_of_army(id)
	if op.is_empty():
		return
	op["armies"].erase(id)
	if op["armies"].is_empty():
		if op["plan"] == "hasty":
			w.offensives.erase(op)
		else:
			sim.offensives.cancel(op["id"])
	else:
		op["power0"] = maxf(0.1, float(op["power0"]) - w.army_power(a))

func march(id: String, to: String) -> Dictionary:
	## Goes there, however many weeks it takes.
	if not w.armies.has(id):
		return {"ok": false, "text": ""}
	var a: Dictionary = w.armies[id]
	if to == a["region"]:
		return halt(id)
	var way := way_to(a, to)
	if not way["kind"] in ["march", "sail"]:
		return {"ok": false, "text": way["text"]}
	release(id)
	a.erase("front")
	a["goal"] = {"to": to, "by": way["kind"]}
	return {"ok": true, "text": "%s. %s" % [title(a), duty(a)["text"]]}

func halt(id: String) -> Dictionary:
	if not w.armies.has(id):
		return {"ok": false, "text": ""}
	release(id)
	w.armies[id].erase("front")
	return {"ok": true, "text": Words.pick("%s остаётся на месте", "The %s stays where it is") % title(w.armies[id])}

func clear(f: String) -> void:
	## This week's marches and blows off the march are taken back; fronts, operations and battles under way go on.
	for a in w.armies_of(f):
		var op: Dictionary = sim.offensives.op_of_army(a["id"])
		if a.has("goal") or (not op.is_empty() and op["plan"] == "hasty" and a["region"] != op["target"]):
			release(a["id"])

func ordered(f: String) -> int:
	## Armies under an order of the player that is not an operation of the headquarters.
	return w.armies_of(f).filter(func(a): return duty(a)["kind"] in ["march", "attack"]).size()

func can_attack(id: String, target: String) -> Dictionary:
	## Off the march: only from next door or from the sea, and only troops in order.
	if not w.armies.has(id) or not w.regions.has(target):
		return {"ok": false, "text": ""}
	var a: Dictionary = w.armies[id]
	var way := way_to(a, target)
	if not way["kind"] in ["attack", "land"]:
		return {"ok": false, "text": Words.pick("%s: слишком далеко для удара с ходу", "%s: too far for an attack off the march") % title(a)}
	if float(a["org"]) < sim.MIN_ATTACK_ORG:
		return {"ok": false, "text": Words.pick("%s: войска слишком измотаны, им нужен отдых", "%s: the troops are too exhausted and need rest") % title(a)}
	return {"ok": true, "text": "", "sea": way["kind"] == "land"}

func attack(ids: Array, target: String) -> Dictionary:
	## Off the march, at the end of this week. When an operation against the district is under way the armies join it.
	var able: Array = ids.filter(func(id): return can_attack(id, target)["ok"])
	if able.is_empty():
		return {"ok": false, "text": can_attack(ids[0], target)["text"] if not ids.is_empty() else ""}
	var f: String = w.armies[able[0]]["faction"]
	var op: Dictionary = sim.offensives.op_on(f, target)
	for id in able:
		if op.is_empty() or not id in op["armies"]:
			release(id)
	op = sim.offensives.op_on(f, target)       # release() may have ended it
	if not op.is_empty():
		for id in able:
			if not id in op["armies"]:
				sim.field.reinforce(op["id"], id)
		return {"ok": true, "text": Words.pick("Войска присоединятся к наступлению: %s", "The troops will join the attack on %s") % _place(target)}
	var sea: bool = able.all(func(id): return can_attack(id, target)["sea"])
	if not sea:
		able = able.filter(func(id): return not can_attack(id, target)["sea"])
	var r: Dictionary = sim.offensives.plan({"faction": f, "target": target, "armies": able, "plan": "hasty", "turns": 1, "sea": sea})
	return {"ok": r["ok"], "text": Words.pick("Войска атакуют в конце недели: %s", "The troops will attack at the end of the week: %s") % _place(target) if r["ok"] else r["text"]}

func advise(orders: Array) -> Array:
	## The staff's orders (gc_ai.orders_for) for the armies that have none. What is not an army's order is given back.
	var rest := []
	var blows := {}
	for o in orders:
		match str(o.get("kind", "")):
			"move":
				if not w.armies.has(o["army"]) or not idle(w.armies[o["army"]]):
					continue
				var owner: String = w.regions[o["to"]]["owner"]
				if owner != "" and w.at_war(w.armies[o["army"]]["faction"], owner):
					blows.get_or_add(o["to"], []).append(o["army"])
				else:
					march(o["army"], o["to"])
			"offensive":
				o["armies"] = o["armies"].filter(func(id): return w.armies.has(id) and idle(w.armies[id]))
				if not o["armies"].is_empty():
					sim.offensives.plan(o)
			_:
				rest.append(o)
	for t in blows:
		attack(blows[t], t)
	return rest

# ------------------------------------------------------------------ one army into two, two into one

func split_plan(a: Dictionary, share: Dictionary) -> Dictionary:
	## What really leaves when `share` {people, tank, ifv, artillery} is asked for: squads are not cut in half.
	## {ok, text, units, people, machines}
	var men: int = Machines.men_of(a)
	var want := clampi(int(share.get("people", 0)), 0, men)
	var full: int = Machines.establishment(a)
	var squads := {}
	var got := 0
	var goal := roundi(float(full) * want / maxf(1.0, men))
	var kinds: Array = a["units"].keys().filter(func(k): return not Machines.PER.has(k))
	kinds.sort()
	for k in kinds:
		squads[k] = int(floorf(float(a["units"][k]) * goal / maxf(1.0, full)))
		got += squads[k] * Machines.men_in(k)
	while true:
		var best := ""
		for k in kinds:       # the squad that brings the number nearest to what was asked
			if squads[k] < int(a["units"][k]) and absi(got + Machines.men_in(k) - goal) < absi(got + (Machines.men_in(best) if best != "" else 0) - goal):
				best = k
		if best == "":
			break
		squads[best] += 1
		got += Machines.men_in(best)
	var units := {}
	for k in kinds:
		if squads[k] > 0:
			units[k] = squads[k]
	var people := roundi(float(men) * got / maxf(1.0, full))
	var machines := {}
	for k in Machines.KINDS:
		machines[k] = clampi(int(share.get(k, 0)), 0, int(Machines.of(a).get(k, 0)))
	var out := {"ok": true, "text": "", "units": units, "people": people, "machines": machines}
	if people < PART_MEN or men - people < PART_MEN:
		out["ok"] = false
		out["text"] = Words.pick("В каждой части должно остаться не меньше %d человек", "Each part needs at least %d men") % PART_MEN
	return out

func can_split(a: Dictionary) -> Dictionary:
	var men: int = Machines.men_of(a)
	if men < 2 * PART_MEN or not split_plan(a, {"people": men / 2})["ok"]:
		return {"ok": false, "text": Words.pick("В армии слишком мало людей, чтобы её разделить", "The army has too few men to be divided")}
	return {"ok": true, "text": ""}

func split(id: String, share: Dictionary) -> Dictionary:
	## A part of the army becomes an army of its own in the same place. {ok, text, id}
	if not w.armies.has(id):
		return {"ok": false, "text": "", "id": ""}
	var a: Dictionary = w.armies[id]
	var p := split_plan(a, share)
	if not p["ok"]:
		return {"ok": false, "text": p["text"], "id": ""}
	var men: int = Machines.men_of(a)
	var before: float = w.army_power(a)
	number(a)
	var b: Dictionary = w.armies[w.add_army(a["faction"], a["region"], p["units"])]
	for k in p["units"]:
		a["units"][k] = int(a["units"][k]) - int(p["units"][k])
		if a["units"][k] <= 0:
			a["units"].erase(k)
	Machines.set_men(b, p["people"])
	Machines.set_men(a, men - int(p["people"]))
	for k in Machines.KINDS:
		Machines.add(b, k, int(p["machines"][k]))
		Machines.add(a, k, -int(p["machines"][k]))
	for k in ["org", "xp", "sup", "front"]:
		if a.has(k):
			b[k] = a[k]
	var op: Dictionary = sim.offensives.op_of_army(id)
	if not op.is_empty():
		op["power0"] = maxf(0.1, float(op["power0"]) - before + w.army_power(a))
	if sim.nation.active(a["faction"]):
		sim.nation.assign_generals(a["faction"])
	return {"ok": true, "text": Words.pick("Создана новая армия: %s", "A new army has been formed: the %s") % title(b), "id": b["id"]}

func can_join(ids: Array) -> Dictionary:
	if ids.size() < 2 or not ids.all(func(id): return w.armies.has(id)):
		return {"ok": false, "text": Words.pick("Выберите две армии или больше", "Choose two armies or more")}
	var first: Dictionary = w.armies[ids[0]]
	if not ids.all(func(id): return w.armies[id]["region"] == first["region"] and w.armies[id]["faction"] == first["faction"]):
		return {"ok": false, "text": Words.pick("Объединить можно только армии, которые стоят в одном районе", "Only armies in the same district can be joined")}
	return {"ok": true, "text": ""}

func join(ids: Array) -> Dictionary:
	## Into the first of them, which keeps its name, its orders and the better of the generals. {ok, text, id}
	var chk := can_join(ids)
	if not chk["ok"]:
		return {"ok": false, "text": chk["text"], "id": ""}
	for id in ids.slice(1):
		release(id)
		sim.merge(id, ids[0])
	return {"ok": true, "text": Words.pick("Войска вошли в состав: %s", "The troops have joined the %s") % title_of(ids[0]), "id": ids[0]}

# ------------------------------------------------------------------ fronts

func front_at(region: String, f: String) -> String:
	## Key of the front a district of ours lies on, "" away from the enemy: the old region it was cut from, or the enemy across the border.
	if w.regions[region]["owner"] != f:
		return ""
	var foes: Array = w.regions[region]["neighbors"].map(func(n): return str(w.regions[n]["owner"])).filter(func(o): return o != "" and w.at_war(f, o))
	if foes.is_empty():
		return ""
	foes.sort()
	return str(w.regions[region]["area"]) if w.regions[region].has("area") else "vs:" + str(foes[0])

func fronts(f: String) -> Array:
	## [{key, name, districts, armies (ids), threat, power, bare: districts nobody holds}], the hardest pressed first.
	var by := {}
	for id in w.regions_of(f):
		var k := front_at(id, f)
		if k != "":
			by.get_or_add(k, []).append(id)
	var out := []
	for k in by:
		var foes := {}
		var power := 0.0
		var bare := []
		for id in by[k]:
			power += w.power_in(id, f)
			if w.armies_in(id, f).is_empty():
				bare.append(id)
			for n in [id] + Array(w.regions[id]["neighbors"]):
				for a in w.armies_in(n):
					if a["faction"] != "" and w.at_war(a["faction"], f):
						foes[a["id"]] = w.army_power(a)
		out.append({"key": k, "name": _name_front(k, by[k]), "districts": by[k], "power": power, "threat": foes.values().reduce(func(s, x): return s + x, 0.0), "bare": bare,
			"armies": w.armies_of(f).filter(func(a): return str(a.get("front", "")) == k).map(func(a): return a["id"])})
	out.sort_custom(func(a, b): return a["threat"] - a["power"] > b["threat"] - b["power"] if a["threat"] - a["power"] != b["threat"] - b["power"] else a["key"] < b["key"])
	return out

func _name_front(key: String, districts: Array) -> String:
	## A front is called after the biggest town that stands on it.
	if key.begins_with("vs:"):
		return w._fname(key.trim_prefix("vs:"))
	var best: String = districts[0]
	for id in districts:
		if [int(w.hub(id)), float(w.regions[id]["population"])] > [int(w.hub(best)), float(w.regions[best]["population"])]:
			best = id
	return _place(best)

func front_name(key: String, f: String) -> String:
	var own: Array = w.regions_of(f).filter(func(id): return front_at(id, f) == key)
	return _name_front(key, own) if not own.is_empty() else (_name_front(key, w.area("area:" + key)) if not key.begins_with("vs:") else _name_front(key, []))

func assign(ids: Array, key: String) -> Dictionary:
	## The armies go to this front and stay on it; "" takes them off it.
	var n := 0
	for id in ids:
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		if key == "":
			a.erase("front")
			continue
		if duty(a)["kind"] == "march":
			release(id)
		a["front"] = key
		n += 1
	if key == "" or n == 0:
		return {"ok": true, "text": Words.pick("Теперь этими войсками командуете вы сами", "You now command these troops yourself")}
	return {"ok": true, "text": Words.pick("Войска переданы фронту: %s. Штаб сам распределит их по районам.", "The troops now belong to the %s front. The staff will spread them along the line.") % front_name(key, w.armies[ids[0]]["faction"])}

func _spread(f: String) -> void:
	## The staff's work of the week: armies of a front go to the district where the line is thinnest, and stay when it is thin here.
	var line: Array = fronts(f)
	var keys: Array = line.map(func(x): return x["key"])
	var held := {}
	for x in line:
		for id in x["districts"]:
			held[id] = w.power_in(id, f)
	var mine: Array = w.armies_of(f).filter(func(a): return str(a.get("front", "")) != "" and duty(a)["kind"] == "front" and str(a.get("move_to", "")) == "")
	mine.sort_custom(func(a, b): return w.army_power(a) > w.army_power(b) if w.army_power(a) != w.army_power(b) else str(a["id"]) < str(b["id"]))
	for a in mine:
		var here: String = a["region"]
		var ways: Dictionary = w.roads(here, f)
		if not a["front"] in keys:                 # the war has moved on: the nearest front takes the army over
			var near := ""
			for id in held:
				if ways.has(id) and (near == "" or float(ways[id][0]) < float(ways[near][0])):
					near = id
			if near == "":
				continue
			a["front"] = front_at(near, f)
			_say(a, Words.pick("%s переведена на другой фронт: %s", "The %s has been moved to another front: %s") % [title(a), front_name(a["front"], f)])
		var districts: Array = line[keys.find(a["front"])]["districts"]
		var p: float = w.army_power(a)
		var on_line: bool = here in districts
		var gap := func(id: String) -> float:      # how much the district lacks without this army
			var rest: float = held[id] - (p if id == here else 0.0)
			return w.threat_at(id, f) * HOLD - rest + (p if rest <= 0.0 else 0.0)
		var best := ""
		var most := -INF
		for id in districts:
			if not ways.has(id):
				continue
			var g: float = gap.call(id) - 0.25 * p * float(ways[id][0])
			if g > most:
				most = g
				best = id
		if best == "" or best == here or (on_line and most < gap.call(here) + 0.5 * p):
			continue
		var step: String = w.week_march(here, best, f, ways)
		if step != here and (w.hostile_power_in(step, f) == 0.0 or step == best) and sim.order_move(a["id"], step):
			if on_line:
				held[here] -= p
			held[best] += p

# ------------------------------------------------------------------ the week

func before_moves() -> void:
	## The orders of march take hold (gc_sim.run_turn). An order that has become impossible is dropped, and the player is told.
	for f in w.factions:
		if w.factions[f].get("ai", true) or not w.factions[f]["alive"]:
			continue
		var mine: Array = w.armies_of(f)
		mine.sort_custom(func(a, b): return str(a["id"]) < str(b["id"]))
		for a in mine:
			if a.has("goal"):
				_go(a)
		_spread(f)

func _go(a: Dictionary) -> void:
	var goal: Dictionary = a["goal"]
	var to: String = goal["to"]
	var here: String = a["region"]
	if here == to:
		a.erase("goal")
		return
	if goal["by"] == "sail":
		a.erase("goal")
		if not sim.order_sail(a["id"], to):
			_say(a, Words.pick("%s осталась в порту: переправа невозможна", "The %s has stayed in port: the crossing is impossible") % title(a))
		return
	var step: String = to
	if w.allied(a["faction"], w.regions[to]["owner"]):
		step = w.week_march(here, to, a["faction"])
	if step == here or (step != to and w.hostile_power_in(step, a["faction"]) > 0.0) or not sim.order_move(a["id"], step):
		a.erase("goal")
		_say(a, Words.pick("%s остановилась: дорога перерезана (%s)", "The %s has halted: the road to %s is cut") % [title(a), _place(to)])

func end_turn() -> void:
	## After the battles: who has arrived has no order any more.
	for a in w.armies.values():
		if a.has("goal") and a["goal"]["to"] == a["region"]:
			a.erase("goal")

func _say(a: Dictionary, text: String) -> void:
	w.note("army", text, {"faction": a["faction"], "army": a["id"], "region": a["region"]})
