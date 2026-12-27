extends RefCounted
## The player's armies and the fronts they stand on: the one place where an army's order is kept and read. Every window and the map
## ask duty() what an army is doing, and nothing else keeps an order. All of it lives in the army itself, so it is saved with the world:
##   army["no"]      the army's number, for its name
##   army["goal"]    {"to": region, "by": "march" | "sail"}: on the road, for as many weeks as it takes
##   army["front"]   key of the front it belongs to: without an order of its own the staff moves it to where the front is weakest
##   army["voyage"]  {"to", "left", "danger"} (gc_sim): at sea. It takes no order until it lands; "weeks" and "zones" are what the map needs to show its way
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
	## Every country counts its armies from one. An army that goes over to another country gets a number there (gc_total._hand_army).
	var f: String = a["faction"]
	if not w.factions.has(f):
		return int(str(a["id"]).trim_prefix("A"))
	if not a.has("no"):
		_number_all(f, [a] if not w.armies.has(a["id"]) else [])
	return int(a["no"])

func count(f: String) -> void:
	## New armies of the player get their numbers when the week is over, whether somebody looks at them or not.
	if not w.factions.has(f) or w.factions[f].get("ai", true):
		return
	_number_all(f)

func _number_all(f: String, more := []) -> void:
	var fd: Dictionary = w.factions[f]
	for x in w.armies_of(f) + more:
		if not x.has("no"):
			fd["army_no"] = int(fd.get("army_no", 0)) + 1
			x["no"] = fd["army_no"]

func title(a: Dictionary) -> String:
	var n := number(a)
	if Words.Tx.lang == "ru":
		return "%d-я армия" % n
	return "%d%s Army" % [n, "th" if n % 100 in [11, 12, 13] else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]

func title_of(id: String) -> String:
	return title(w.armies[id]) if w.armies.has(id) else ""

func _place(id: String) -> String:
	return str(w.regions[id]["name"])

func at_sea(a: Dictionary) -> bool:
	return a.has("voyage")

func afloat(a: Dictionary) -> String:
	return "The %s is at sea and takes no orders. It lands in %s in %s." % [title(a), _place(a["voyage"]["to"]), Words.weeks(maxi(1, int(a["voyage"]["left"])))]

func _no_orders(a: Dictionary) -> Dictionary:
	return {"ok": false, "text": afloat(a)}

func turned_back(a: Dictionary, lost: String) -> void:
	## gc_sim: the port it was bound for is no longer ours. The player reads what becomes of the ships.
	if a.has("voyage"):
		_say(a, "The %s sails on to %s, %s away: the ports of %s and %s are no longer open to us" % [title(a), _place(a["voyage"]["to"]), Words.weeks(int(a["voyage"]["left"])), _place(lost), _place(a["region"])])
	else:
		_say(a, "The %s turns back to %s: the port of %s is no longer open to us" % [title(a), _place(a["region"]), _place(lost)])

# ------------------------------------------------------------------ what an army is doing

func duty(a: Dictionary) -> Dictionary:
	## {kind: sea | attack | operation | siege | march | front | idle, to, op, weeks, text}
	var op: Dictionary = sim.offensives.op_of_army(a["id"])
	var here: String = a["region"]
	var out := {"kind": "idle", "to": "", "op": "", "weeks": 0, "text": Words.pick("Ждёт приказа", "Awaiting orders")}
	if at_sea(a):
		out["kind"] = "sea"
		out["to"] = a["voyage"]["to"]
		out["weeks"] = maxi(1, int(a["voyage"]["left"]))
		out["text"] = "At sea to %s, lands in %s" % [_place(out["to"]), Words.weeks(out["weeks"])]
		return out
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
		out["weeks"] = int(sim.sea.way(a["faction"], here, goal["to"])["weeks"]) if goal["by"] == "sail" else int(route(a, goal["to"])["weeks"])
		out["text"] = (Words.pick("Плывёт: %s, %s", "Embarks this week for %s, %s at sea") if goal["by"] == "sail" else Words.pick("Идёт: %s, %s", "Marching to %s, %s")) % [_place(goal["to"]), Words.weeks(maxi(1, int(out["weeks"])))]
		return out
	if w.at_war(a["faction"], w.regions[here]["owner"]):
		out["kind"] = "siege"
		out["to"] = here
		out["text"] = Words.pick("Ведёт бои за район: %s", "Fighting for %s") % _place(here)
	elif str(a.get("front", "")) != "":
		out["kind"] = "front"
		out["text"] = Words.pick("Держит фронт: %s", "Holding %s") % (front_name(str(a["front"]), a["faction"]) if Words.Tx.lang == "ru" else front_words(str(a["front"]), a["faction"]))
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

const SEA_FASTER := 2            # a road is given up for ships when they save this many weeks on safe water

func way_to(a: Dictionary, to: String) -> Dictionary:
	## What an order to go there would mean: {kind, weeks, text}. kind: march, sail, attack (next door), land (from the sea),
	## plan (enemy land that this army does not border: only a prepared operation), "" (no).
	## By sea also: danger 0..1, cost in supplies, risk: men who may be lost on the way.
	var f: String = a["faction"]
	if at_sea(a):
		return _no(_no_orders(a)["text"])
	if not w.regions.has(to) or to == a["region"]:
		return _no(Words.pick("Армия уже здесь", "The army is already here"))
	var o: String = w.regions[to]["owner"]
	if w.allied(f, o):
		var r := route(a, to)
		var weeks := int(r["weeks"])
		if weeks == 1:
			return {"kind": "march", "weeks": 1, "text": Words.weeks(1)}
		var sea := _by_sea(a, to, false)
		if weeks > 0 and not (sea["kind"] == "sail" and float(sea["danger"]) < sim.sea.SAFE and int(sea["weeks"]) + SEA_FASTER <= weeks):
			return {"kind": "march", "weeks": weeks, "text": Words.weeks(weeks)}
		return sea
	if o == "":
		return {"kind": "march", "weeks": 1, "text": Words.weeks(1)} if to in w.regions[a["region"]]["neighbors"] else _no(Words.pick("Туда нет дороги", "There is no road there"))
	if not w.at_war(f, o):
		return _no(Words.pick("Мы не воюем с этой страной, а её границы для нас закрыты", "We are not at war with this country, and its borders are closed to us"))
	if to in w.regions[a["region"]]["neighbors"]:
		return {"kind": "attack", "weeks": 1, "text": Words.pick("наступление", "an attack")}
	var land := _by_sea(a, to, true)
	if land["kind"] == "land":
		return land
	if not sim.offensives.stagings(f, to).is_empty():
		return {"kind": "plan", "weeks": 0, "text": Words.pick("отсюда только операция с подготовкой", "from here only a prepared operation")}
	return land if not sim.sea.coasts(to).is_empty() else _no(Words.pick("Этот район далеко за линией фронта", "This district is far behind the front line"))

func _no(text: String) -> Dictionary:
	return {"kind": "", "weeks": 0, "text": text, "danger": 0.0, "cost": 0.0, "risk": 0, "zones": []}

func _by_sea(a: Dictionary, to: String, landing: bool) -> Dictionary:
	## The crossing in one line: how long, how dangerous, what it costs and what may be lost; or the reason why there is none.
	var f: String = a["faction"]
	if sim.sea.coasts(to).is_empty():
		return _no("%s cannot be reached: no road leads there, and it does not lie on the coast" % _place(to))
	if sim.sea.coasts(a["region"]).is_empty():
		var port := port_near(a)
		return _no("The army stands inland. First send it to a coast" + (", the nearest is %s, %s" % [_place(port["to"]), Words.weeks(port["weeks"])] if not port.is_empty() else ""))
	var c: Dictionary = sim.can_land(a["id"], to) if landing else sim.can_sail(a["id"], to)
	if not c["ok"]:
		var need: float = sim.SAIL_COST * (2.0 if landing else 1.0) * w.army_size(a)
		if str(c["text"]) == sim.Tx.t("Needs %.0f supply") % need:
			return _no("The crossing costs %d supplies, and the depots hold only %d" % [int(need), int(w.factions[f]["stock"]["supply"])])
		return _no(str(c["text"]))
	var free: float = float(w.factions[f]["stock"]["supply"]) - promised(f, [a["id"]])
	if free < float(c["cost"]):
		return _no("The crossing costs %d supplies, and the other crossings of this week leave us only %d" % [int(c["cost"]), maxi(0, int(free))])
	var out := {"kind": "land" if landing else "sail", "weeks": 1 if landing else int(c["weeks"]), "danger": float(c["danger"]), "cost": float(c["cost"]),
		"risk": roundi(Machines.men_of(a) * sim.sea.losses(float(c["danger"]), landing) / 10.0) * 10, "zones": sim.sea.way(f, a["region"], to)["zones"]}
	out["text"] = ("a landing from the sea at the end of the week" if landing else "by sea, %s" % Words.weeks(int(out["weeks"]))) + sea_terms(out)
	return out

func sea_terms(x: Dictionary) -> String:
	return ", %s, %d supplies" % [sim.sea.danger_word(float(x["danger"])), int(x["cost"])] + (", about %s men may be lost on the way" % Words.men(x["risk"]) if int(x["risk"]) > 0 else "")

func port_near(a: Dictionary) -> Dictionary:
	## The nearest coast an army can march to: {to, weeks}, {} when there is none.
	var state := "%d|%d|%d|%s|%s" % [w.turn, w.changes, w.log.size(), a["faction"], a["region"]]
	if state != _port_key:
		_port_key = state
		_port = {}
		var ways: Dictionary = w.roads(a["region"], a["faction"])
		var best := ""
		for id in ways:
			if id != a["region"] and not sim.sea.coasts(id).is_empty() and (best == "" or float(ways[id][0]) < float(ways[best][0])):
				best = id
		if best != "":
			_port = {"to": best, "weeks": maxi(1, ceili(float(ways[best][0]) / w.MARCH - 0.001))}
	return _port

var _port_key := ""
var _port := {}

func promised(f: String, but := []) -> float:
	## Supplies that the crossings and landings ordered this week will take, without those of the armies in `but`.
	var n := 0.0
	for a in w.armies_of(f):
		if a["id"] in but or at_sea(a):
			continue
		if str(a.get("goal", {}).get("by", "")) == "sail":
			n += sim.SAIL_COST * w.army_size(a)
	for op in w.offensives:
		if op["faction"] == f and bool(op.get("sea", false)):
			for id in op["armies"]:
				if not id in but and w.armies.has(id) and w.armies[id]["region"] != op["target"]:
					n += 2.0 * sim.SAIL_COST * w.army_size(w.armies[id])
	return n

func way_for(ids: Array, to: String) -> Dictionary:
	## The same for all the armies in hand together, in one line: {kind, weeks, text, zones, from: the army whose way is drawn}.
	var by := {}                    # kind -> [[army id, way]]
	for id in ids:
		if w.armies.has(id) and w.armies[id]["region"] != to:
			var x := way_to(w.armies[id], to)
			by.get_or_add(x["kind"], []).append([id, x])
	if by.is_empty():
		return _no("")
	var said := []
	var out := {}
	for kind in ["march", "sail", "attack", "land", "plan", ""]:
		if not by.has(kind):
			continue
		var row: Array = by[kind]
		var first: Dictionary = row[0][1]
		if out.is_empty() or out["kind"] == "":
			out = {"kind": kind, "weeks": first["weeks"], "zones": first.get("zones", []), "from": row[0][0], "tag": first["text"]}
		if row.size() == 1:
			said.append(str(first["text"]) if title_of(row[0][0]) in str(first["text"]) else "%s: %s" % [title_of(row[0][0]), first["text"]])
			continue
		var sum := {"danger": 0.0, "cost": 0.0, "risk": 0, "weeks": 0}
		for x in row:
			sum["danger"] = maxf(sum["danger"], float(x[1].get("danger", 0.0)))
			sum["cost"] += float(x[1].get("cost", 0.0))
			sum["risk"] += int(x[1].get("risk", 0))
			sum["weeks"] = maxi(sum["weeks"], int(x[1]["weeks"]))
		var words: String = first["text"]
		if kind == "march":
			words = Words.weeks(sum["weeks"])
		elif kind in ["sail", "land"]:
			var free: float = float(w.factions[w.armies[ids[0]]["faction"]]["stock"]["supply"]) - promised(w.armies[ids[0]]["faction"], ids)
			words = ("by sea, %s" % Words.weeks(sum["weeks"]) if kind == "sail" else "a landing from the sea at the end of the week") + sea_terms(sum)
			if free < sum["cost"]:
				words += ". The depots hold only %d, so not all of them can go" % maxi(0, int(free))
			out["tag"] = words
		said.append("%d armies: %s" % [row.size(), words])
	out["text"] = "; ".join(said)
	return out

# ------------------------------------------------------------------ orders

func release(id: String) -> void:
	## The army is free of whatever it was doing.
	if not w.armies.has(id):
		return
	var a: Dictionary = w.armies[id]
	a.erase("goal")
	a["move_to"] = ""
	_leave(id)

func _leave(id: String) -> void:
	## Out of its operation, which goes on with the others or ends.
	var a: Dictionary = w.armies[id]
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
	## Goes there, however many weeks it takes. Over the sea it embarks at the end of the week.
	if not w.armies.has(id):
		return {"ok": false, "text": ""}
	var a: Dictionary = w.armies[id]
	if at_sea(a):
		return _no_orders(a)
	if to == a["region"]:
		return halt(id)
	var way := way_to(a, to)
	if not way["kind"] in ["march", "sail"]:
		return {"ok": false, "text": way["text"]}
	release(id)
	a.erase("front")
	a["goal"] = {"to": to, "by": way["kind"]}
	return {"ok": true, "text": "%s. %s" % [title(a), duty(a)["text"]] + (sea_terms(way) if way["kind"] == "sail" else "")}

func halt(id: String) -> Dictionary:
	if not w.armies.has(id):
		return {"ok": false, "text": ""}
	if at_sea(w.armies[id]):
		return _no_orders(w.armies[id])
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
	if at_sea(a):
		return _no_orders(a)
	if way["kind"] == "" and not sim.sea.coasts(target).is_empty() and w.at_war(a["faction"], w.regions[target]["owner"]):
		return {"ok": false, "text": "%s: %s" % [title(a), way["text"]]}        # why there is no landing
	if not way["kind"] in ["attack", "land"]:
		return {"ok": false, "text": Words.pick("%s: слишком далеко для удара с ходу", "%s: too far for an attack off the march") % title(a)}
	if float(a["org"]) < sim.MIN_ATTACK_ORG:
		return {"ok": false, "text": Words.pick("%s: войска слишком измотаны, им нужен отдых", "%s: the troops are too exhausted and need rest") % title(a)}
	return {"ok": true, "text": "", "sea": way["kind"] == "land", "way": way}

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
	else:                                      # as many as the depots can bring over
		var free: float = float(w.factions[f]["stock"]["supply"]) - promised(f, able)
		var go := []
		for id in able:
			free -= 2.0 * sim.SAIL_COST * w.army_size(w.armies[id])
			if free >= 0.0:
				go.append(id)
		able = go if not go.is_empty() else able.slice(0, 1)
	var r: Dictionary = sim.offensives.plan({"faction": f, "target": target, "armies": able, "plan": "hasty", "turns": 1, "sea": sea})
	if r["ok"] and sea:
		return {"ok": true, "text": "%s will land in %s at the end of the week" % [title_of(able[0]) if able.size() == 1 else "%d armies" % able.size(), _place(target)]}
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
			"sail":
				if w.armies.has(o["army"]) and idle(w.armies[o["army"]]):
					march(o["army"], o["to"])
			"land":
				if w.armies.has(o["army"]) and idle(w.armies[o["army"]]):
					blows.get_or_add(o["to"], []).append(o["army"])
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
		out["text"] = Words.pick("В каждой части должно остаться не меньше %s человек", "Each part needs at least %s men") % Words.men(PART_MEN)
	return out

func can_split(a: Dictionary) -> Dictionary:
	if at_sea(a):
		return _no_orders(a)
	var men: int = Machines.men_of(a)
	if men < 2 * PART_MEN or not split_plan(a, {"people": men / 2})["ok"]:
		return {"ok": false, "text": Words.pick("В армии слишком мало людей, чтобы её разделить", "The army has too few men to be divided")}
	return {"ok": true, "text": ""}

func split(id: String, share: Dictionary) -> Dictionary:
	## A part of the army becomes an army of its own in the same place. {ok, text, id}
	if not w.armies.has(id):
		return {"ok": false, "text": "", "id": ""}
	var a: Dictionary = w.armies[id]
	if at_sea(a):
		return {"ok": false, "text": _no_orders(a)["text"], "id": ""}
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
	for id in ids:
		if at_sea(w.armies[id]):
			return _no_orders(w.armies[id])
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
	## Key of the front a district of our side lies on, "" away from the enemy: the old region it was cut from, or the enemy across the border,
	## and on the land of an ally that country too ("vs:DEU@FRA").
	var o: String = w.regions[region]["owner"]
	if not w.allied(f, o):
		return ""
	var foes: Array = w.regions[region]["neighbors"].map(func(n): return str(w.regions[n]["owner"])).filter(func(e): return e != "" and w.at_war(f, e))
	if foes.is_empty():
		return ""
	foes.sort()
	return str(w.regions[region]["area"]) if w.regions[region].has("area") else "vs:" + str(foes[0]) + ("" if o == f else "@" + o)

const GUEST_ROAD := 4             # as many districts from the troops an ally's front may lie to be one of ours

func _guest_land(f: String) -> Array:
	## Districts of our allies that lie near troops of ours: British armies on French soil stand on a front there too.
	var seen := {}
	var row := []
	for a in w.armies_of(f):
		if not at_sea(a) and not seen.has(a["region"]):
			seen[a["region"]] = true
			row.append(a["region"])
	for i in GUEST_ROAD:
		var next := []
		for id in row:
			for n in w.regions[id]["neighbors"]:
				if not seen.has(n) and w.allied(f, w.regions[n]["owner"]):
					seen[n] = true
					next.append(n)
		row = next
	var out: Array = seen.keys().filter(func(id): return w.regions[id]["owner"] != f)
	out.sort()
	return out

func fronts(f: String) -> Array:
	## [{key, name, districts, armies (ids), threat, power, bare: districts nobody holds}], the hardest pressed first. Also on the land of allies, where
	## troops of ours are near.
	var by := {}
	for id in w.regions_of(f) + _guest_land(f):
		var k := front_at(id, f)
		if k != "":
			by.get_or_add(k, []).append(id)
	var out := []
	for k in by:
		var foes := {}
		var power := 0.0
		var bare := []
		for id in by[k]:
			power += power_of_side(id, f)
			if power_of_side(id, f) <= 0.0:
				bare.append(id)
			for n in [id] + Array(w.regions[id]["neighbors"]):
				for a in w.armies_in(n):
					if a["faction"] != "" and w.at_war(a["faction"], f):
						foes[a["id"]] = w.army_power(a)
		out.append({"key": k, "name": _name_front(k, by[k]), "districts": by[k], "power": power, "threat": foes.values().reduce(func(s, x): return s + x, 0.0), "bare": bare,
			"armies": w.armies_of(f).filter(func(a): return str(a.get("front", "")) == k).map(func(a): return a["id"])})
	out.sort_custom(func(a, b): return a["threat"] - a["power"] > b["threat"] - b["power"] if a["threat"] - a["power"] != b["threat"] - b["power"] else a["key"] < b["key"])
	return out

func power_of_side(id: String, f: String) -> float:
	## What holds a district: our armies there and those of our allies.
	return w.armies_in(id).reduce(func(s, a): return s + w.army_power(a) if w.allied(f, a["faction"]) else s, 0.0)

func _name_front(key: String, districts: Array) -> String:
	## A front is called after the enemy across the border, or after the biggest town that stands on it.
	if key.begins_with("vs:"):
		var x: PackedStringArray = key.trim_prefix("vs:").split("@")
		return w._fname(x[0]) + (", in %s" % sim.diplomacy.the(x[1]) if x.size() > 1 else "")
	var best: String = districts[0]
	for id in districts:
		if [int(w.hub(id)), float(w.regions[id]["population"])] > [int(w.hub(best)), float(w.regions[best]["population"])]:
			best = id
	return _place(best)

func front_name(key: String, f: String) -> String:
	if key.begins_with("vs:"):
		return _name_front(key, [])
	var own: Array = w.regions_of(f).filter(func(id): return front_at(id, f) == key)
	return _name_front(key, own if not own.is_empty() else w.area("area:" + key))

func front_words(key: String, f: String) -> String:
	## The front inside a sentence: "the front against Germany in France".
	if not key.begins_with("vs:"):
		return "the %s front" % front_name(key, f)
	var x: PackedStringArray = key.trim_prefix("vs:").split("@")
	return "the front against %s" % sim.diplomacy.the(x[0]) + (" in %s" % sim.diplomacy.the(x[1]) if x.size() > 1 else "")

func assign(ids: Array, key: String) -> Dictionary:
	## The armies go to this front and stay on it; "" takes them off it. The staff moves them by road only: over the sea the player has to ship them.
	var n := 0
	var cut := []                   # armies from which no road leads there
	var line := []
	for id in ids:
		if key != "" and w.armies.has(id):
			line = fronts(w.armies[id]["faction"]).filter(func(x): return x["key"] == key)
			break
	for id in ids:
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		if key == "":
			a.erase("front")
			continue
		if at_sea(a):
			if ids.size() == 1:
				return _no_orders(a)
			continue
		var ways: Dictionary = w.roads(a["region"], a["faction"])
		if not line.is_empty() and not line[0]["districts"].any(func(x): return ways.has(x)):
			cut.append(id)
			continue
		if duty(a)["kind"] == "march":
			release(id)
		a["front"] = key
		n += 1
	if n == 0 and not cut.is_empty():
		return {"ok": false, "text": "No road leads from %s to %s. First ship the troops there." % [_place(w.armies[cut[0]]["region"]), front_words(key, w.armies[cut[0]]["faction"])]}
	if key == "" or n == 0:
		return {"ok": true, "text": Words.pick("Теперь этими войсками командуете вы сами", "You now command these troops yourself")}
	return {"ok": true, "text": Words.pick("Войска переданы фронту: %s. Штаб сам распределит их по районам.", "The troops now belong to %s. The staff will spread them along the line.") % (front_name(key, w.armies[ids[0]]["faction"]) if Words.Tx.lang == "ru" else front_words(key, w.armies[ids[0]]["faction"])) + (" No road leads there for %d of the armies: first ship them there." % cut.size() if not cut.is_empty() else "")}

func _spread(f: String) -> void:
	## The staff's work of the week: armies of a front go to the district where the line is thinnest, and stay when it is thin here.
	var line: Array = fronts(f)
	var keys: Array = line.map(func(x): return x["key"])
	var held := {}
	for x in line:
		for id in x["districts"]:
			held[id] = power_of_side(id, f)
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
			if at_sea(a):                 # no plan of the headquarters can count on it
				a.erase("goal")
				_leave(a["id"])
			elif a.has("goal"):
				_go(a)
		_landings(f)
		_spread(f)

func _landings(f: String) -> void:
	## A landing that has become impossible since the order (gc_offensive sets out right after this) does not pass in silence.
	for op in w.offensives:
		if op["faction"] != f or not bool(op.get("sea", false)) or int(op.get("assault_turns", 0)) > 0:
			continue
		for id in op["armies"]:
			if w.armies.has(id) and w.armies[id]["region"] != op["target"]:
				var c: Dictionary = sim.can_land(id, op["target"])
				if not c["ok"]:
					_say(w.armies[id], "The %s has not sailed for the landing in %s. %s." % [title(w.armies[id]), _place(op["target"]), str(c["text"])])

func _go(a: Dictionary) -> void:
	var goal: Dictionary = a["goal"]
	var to: String = goal["to"]
	var here: String = a["region"]
	if here == to:
		a.erase("goal")
		return
	if goal["by"] == "sail":
		a.erase("goal")
		var x: Dictionary = sim.sea.way(a["faction"], here, to)
		if sim.order_sail(a["id"], to):
			a["voyage"]["weeks"] = int(x["weeks"])
			a["voyage"]["zones"] = x["zones"].duplicate()
		else:
			_say(a, "The %s has stayed in port in %s: %s" % [title(a), _place(here), str(sim.can_sail(a["id"], to)["text"])])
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
