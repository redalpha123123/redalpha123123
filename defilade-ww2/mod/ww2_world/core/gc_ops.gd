extends RefCounted
## Special operations and hybrid war: a country spends supply (and men) on a covert action against
## another. Each can be exposed; exposure angers the target, hurts the attacker's stability and gives
## the target a reason for war ("provocation", read by gc_diplomacy) for half a year.
## Also unrest from low stability: regions of a shaken country riot, and a collapsing one sees risings.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Lang := preload("gc_lang.gd")
const OPS := {
	"sabotage": {"name": "Sabotage", "supply": 100, "men": 0, "expose": 0.3,
		"text": "a target region loses a level of infrastructure"},
	"cyber": {"name": "Cut their telephone lines", "supply": 80, "men": 0, "expose": 0.25,
		"text": "the target loses 150 supplies and one of its regions is in unrest for 2 weeks"},
	"disinfo": {"name": "Spread rumours", "supply": 100, "men": 0, "expose": 0.2,
		"text": "the target loses 5 stability and 5 war support"},
	"unmarked": {"name": "Stir up a border region", "supply": 300, "men": 400, "expose": 0.6,
		"text": "a border region of the target rises as a separatist republic backed by us"},
	"arm_rebels": {"name": "Arm the insurgents", "supply": 150, "men": 0, "expose": 0.35,
		"text": "a movement at war with the target gets a new army"},
	"suppress": {"name": "Restore order", "supply": 100, "men": 0, "expose": 0.0, "own": true,
		"text": "ends unrest in one of our regions; -2 stability"},
}
const COOLDOWN := 4               # turns between two operations of one country
const EXPOSED_STABILITY := 3.0
const EXPOSED_WAR_SUPPORT := 8.0
# Unrest from stability
const RIOT_BELOW := 35.0          # stability under which regions riot
const RIOT_CHANCE := 0.03         # per region per turn at stability 0, scaled up from RIOT_BELOW
const RISE_BELOW := 15.0          # stability under which rioting regions can rise
const RISE_CHANCE := 0.04
# AI
const AI_CHANCE := 0.15           # an AI hybrid power tries an operation on this share of its turns

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func ready_in(f: String) -> int:
	return maxi(0, int(w.factions[f].get("op_turn", -999)) + COOLDOWN - w.turn)

func can_run(f: String, op: String, target: String) -> Dictionary:
	if not OPS.has(op) or not w.factions.has(f) or not w.factions.has(target):
		return {"ok": false, "text": Tx.t("Unknown")}
	var o: Dictionary = OPS[op]
	if o.get("own", false) != (target == f):
		return {"ok": false, "text": Tx.t("Only on our own land") if o.get("own", false) else Tx.t("Not against ourselves")}
	if not w.factions[target]["alive"]:
		return {"ok": false, "text": Tx.t("Target is gone")}
	if ready_in(f) > 0:
		return {"ok": false, "text": Tx.one(Tx.t("Agents busy for %d more turns") % ready_in(f))}
	var st: Dictionary = w.factions[f]["stock"]
	if float(st["supply"]) < float(o["supply"]) or float(st["manpower"]) < float(o["men"]):
		return {"ok": false, "text": Tx.t("Needs %d supplies%s") % [o["supply"], (Tx.t(" and %s men") % Words.men(o["men"])) if int(o["men"]) > 0 else ""]}
	if _target_region(f, op, target) == "" and op != "disinfo" and op != "cyber":
		return {"ok": false, "text": Tx.t("No suitable region")}
	return {"ok": true, "text": Words.pick("%s. Со складов уйдёт %d. %s", "%s. Supplies: %d. %s") % [Tx.t(o["name"]), o["supply"], Words.pick("Скорее всего, следов не найдут." if float(o["expose"]) < 0.28 else ("Могут и поймать за руку." if float(o["expose"]) < 0.5 else "Все поймут, чья это работа."), "Most likely nobody will find a trace." if float(o["expose"]) < 0.28 else ("We may be caught red-handed." if float(o["expose"]) < 0.5 else "Everybody will know whose work it is."))]}

func _target_region(f: String, op: String, target: String) -> String:
	var best := ""
	var score := -1e9
	for id in w.regions_of(target):
		var r: Dictionary = w.regions[id]
		var s := 0.0
		match op:
			"sabotage":
				if int(r.get("infra", 3)) <= 1:
					continue
				s = float(r.get("industry", 0)) + int(r.get("infra", 3))
			"cyber":
				s = float(r.get("industry", 0))
			"unmarked":
				# A border region next to us, not the capital; unrest and a weak garrison help.
				if id == w.factions[target]["capital"]:
					continue
				var next_to := false
				for n in r["neighbors"]:
					if w.regions[n]["owner"] == f:
						next_to = true
				if not next_to:
					continue
				s = 10.0 * int(r.get("unrest", 0)) - w.power_in(id, target)
			"arm_rebels":
				continue
			"suppress":
				if int(r.get("unrest", 0)) <= 0 or (r.get("core", "") != f and w.factions[f].get("ai", true)):  # the AI calms only its own people
					continue
				s = float(r.get("industry", 0))
		if s > score:
			score = s
			best = id
	if op == "arm_rebels":
		for m in w.enemies_of(target):
			if str(w.factions[m].get("movement", "")) != "" and not w.regions_of(m).is_empty():
				return w.regions_of(m)[0]
	return best

func run(f: String, op: String, target: String) -> Dictionary:
	## Returns {"ok", "text", "exposed"}.
	var chk := can_run(f, op, target)
	if not chk["ok"]:
		return {"ok": false, "text": chk["text"], "exposed": false}
	var o: Dictionary = OPS[op]
	var fd: Dictionary = w.factions[f]
	fd["stock"]["supply"] = float(fd["stock"]["supply"]) - float(o["supply"])
	fd["stock"]["manpower"] = float(fd["stock"]["manpower"]) - float(o["men"])
	fd["op_turn"] = w.turn
	var td: Dictionary = w.factions[target]
	var reg := _target_region(f, op, target)
	var text := ""
	match op:
		"sabotage":
			w.regions[reg]["infra"] = maxi(1, int(w.regions[reg]["infra"]) - 1)
			sim.logistics.break_way(reg, 0.65)
			text = Tx.t("an explosion in %s cuts the roads and railways") % w.regions[reg]["name"]
		"cyber":
			td["stock"]["supply"] = maxf(0.0, float(td["stock"]["supply"]) - 150.0)
			if reg != "":
				w.regions[reg]["unrest"] = maxi(int(w.regions[reg].get("unrest", 0)), 2)
			text = Tx.t("the telephone and telegraph lines of %s go dead") % w._fname(target)
		"disinfo":
			if td.has("stability"):
				td["stability"] = maxf(0.0, float(td["stability"]) - 5.0)
				td["war_support"] = maxf(0.0, float(td["war_support"]) - 5.0)
			text = Tx.t("false rumours run through %s") % w._fname(target)
		"unmarked":
			var mid := "sep_%s_%s" % [f.to_lower(), target.to_lower()]
			sim.events.movements[mid] = {"name": "%s separatists" % _people(target), "name_ru": "Сепаратисты (%s)" % _name(target, "name_ru"), "color": _sep_colour(f),
				"kind": "separatism", "sponsor": f, "stock": {"supply": 300, "manpower": 400}, "aid": {"supply": 60, "manpower": 40}}
			sim.events.rise(mid, reg, {"rifles": 4, "ifv": 1, "artillery": 1})
			text = Tx.t("men in plain clothes seize %s") % w.regions[reg]["name"]
		"arm_rebels":
			var m: String = w.regions[reg]["owner"]
			w.add_army(m, reg, {"rifles": 3, "artillery": 1})
			text = Tx.t("weapons reach the %s") % w._fname(m)
		"suppress":
			w.regions[reg]["unrest"] = 0
			td["stability"] = maxf(0.0, float(td.get("stability", 50)) - 2.0)
			text = Tx.t("order has been restored in %s") % w.regions[reg]["name"]
	sim.roads_changed()
	var exposed: bool = w.rng.randf() < float(o["expose"])
	if exposed:
		fd["stability"] = maxf(0.0, float(fd.get("stability", 50)) - EXPOSED_STABILITY)
		if td.has("war_support"):
			td["war_support"] = minf(100.0, float(td["war_support"]) + EXPOSED_WAR_SUPPORT)
		if not td.has("provoked"):
			td["provoked"] = {}
		td["provoked"][f] = w.turn
	var who: String = w._fname(f) if exposed or op == "suppress" else Tx.t("Unknown attackers")
	w.note("operation", "%s: %s%s" % [who, text, Tx.t(". Its agents were caught") if exposed else ""],
		{"faction": f, "target": target, "op": op, "exposed": exposed, "region": reg})
	return {"ok": true, "text": text, "exposed": exposed}

func _people(f: String) -> String:
	## "German": how a rising is called after the country it comes from.
	return str(w.factions[f].get("adjective", _name(f, "name_en")))

func _name(f: String, key: String) -> String:
	return str(w.factions[f].get(key, w._fname(f)))

func _sep_colour(f: String) -> String:
	var c := Color(str(w.factions[f].get("color", "#888888")))
	return "#" + c.lerp(Color(0.5, 0.5, 0.5), 0.45).to_html(false)

# ------------------------------------------------------------------ turn

func end_turn() -> void:
	_unrest()
	_ai()

func _unrest() -> void:
	var ids: Array = w.regions.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = w.regions[id]
		var f: String = r["owner"]
		if not w.factions.has(f) or not w.factions[f].has("stability"):
			continue
		var stab := float(w.factions[f]["stability"])
		if stab >= RIOT_BELOW:
			continue
		var k := (RIOT_BELOW - stab) / RIOT_BELOW
		if int(r.get("unrest", 0)) <= 0:
			if w.rng.randf() < RIOT_CHANCE * k:
				r["unrest"] = 4
				w.note("riot", Tx.t("Riots in %s (%s)") % [r["name"], w._fname(f)], {"region": id, "faction": f})
		elif stab < RISE_BELOW and id != w.factions[f]["capital"] and w.rng.randf() < RISE_CHANCE * k:
			var mid := "rebels_" + f.to_lower()
			if not sim.events.movements.has(mid):
				sim.events.movements[mid] = {"name": "%s rebels" % _people(f), "name_ru": "Повстанцы (%s)" % _name(f, "name_ru"), "color": "#5a5a5a", "kind": "unrest",
					"stock": {"supply": 150, "manpower": 250}}
			sim.events.rise(mid, id, {"rifles": 3})

# ------------------------------------------------------------------ scenario operations (operations.json)

const DATA_AI_CHANCE := 0.06     # per country and turn

func data_ops() -> Array:
	return sim.events.operations

func data_op(id: String) -> Dictionary:
	for op in data_ops():
		if str(op["id"]) == id:
			return op
	return {}

func data_cooldown(op: Dictionary, f: String) -> int:
	return maxi(0, int(w.op_last.get(str(op["id"]) + "|" + f, -9999)) + int(op.get("cooldown", 4)) - w.turn)

func data_can_afford(op: Dictionary, f: String) -> bool:
	for k in op.get("cost", {}):
		if sim.events.stat(f, k) < float(op["cost"][k]):
			return false
	return true

func _movement_type(f: String) -> String:
	var m: Dictionary = sim.events.movements.get(f, {})
	return str(m.get("type", w.factions.get(f, {}).get("movement", "")))

func data_targets(op: Dictionary, f: String) -> Array:
	## Regions where f may run the operation now (country operations: a capital).
	var by = op.get("by", "any")
	if (by is Array and not (f in by)) or data_cooldown(op, f) > 0 or not data_can_afford(op, f):
		return []
	var near := {}
	for r in w.regions_of(f):
		for n in w.regions[r]["neighbors"]:
			near[n] = true
	var has_port := false
	for r in w.regions_of(f):
		if str(w.regions[r].get("port", "")) == "sea":
			has_port = true
	var out := []
	var ids: Array = w.regions.keys()
	ids.sort()
	for r in ids:
		var g: Dictionary = w.regions[r]
		var o: String = g["owner"]
		if not w.factions.has(o):
			continue
		var mine := o == f
		var mov: bool = str(w.factions[o].get("movement", "")) != ""
		var ok := false
		match str(op.get("target", "")):
			"enemy_port": ok = w.at_war(f, o) and str(g.get("port", "")) == "sea" and has_port
			"enemy_region": ok = w.at_war(f, o) and near.has(r)
			"weak_neighbour": ok = not mine and not mov and near.has(r) and w.alliance_of(o) != w.alliance_of(f) and w.regions_of(o).size() > 1
			"country": ok = not mine and not mov and w.factions[o]["capital"] == r and (near.has(r) or w.at_war(f, o)) and not w.allied(f, o)
			"neighbour": ok = not mine and not mov and w.factions[o]["capital"] == r and near.has(r)
			"movement_region": ok = mov and _movement_type(o) != "extremist" and str(g.get("core", "")) != f and not w.at_war(f, o) and near.has(r)
			"movement_region_own_core": ok = mov and str(g.get("core", "")) == f and _movement_type(o) != "extremist" and w.at_war(f, o)
			"own_unrest": ok = mine and int(g.get("unrest", 0)) > 0
			"own_region": ok = mine
			"own_port": ok = mine and str(g.get("port", "")) != ""
			"own_frontier": ok = mine and w.is_frontier(r, f)
			"country_self": ok = mine and w.factions[f]["capital"] == r
		if ok and sim.events.conditions(op.get("when", []), f, r):
			out.append(r)
	return out

func run_data(id: String, f: String, region: String) -> Dictionary:
	var op := data_op(id)
	if op.is_empty() or not (region in data_targets(op, f)):
		return {"ok": false, "text": Tx.t("Not possible now")}
	for k in op.get("cost", {}):
		sim.events._stat(f, k, -float(op["cost"][k]))
	w.op_last[id + "|" + f] = w.turn
	var host: String = w.regions[region]["owner"] if w.regions[region]["owner"] != f else ""
	var text: String = sim.events.resolve(op, f, region, host)
	sim.roads_changed()
	w.note("operation", "%s: %s, %s%s" % [w._fname(f), Lang.of(op.get("name", id)), w.regions[region]["name"], (" — " + text) if text != "" else ""],
		{"faction": f, "op": id, "region": region})
	return {"ok": true, "text": text if text != "" else Lang.of(op.get("name", id))}

func _ai_data(f: String) -> void:
	var list := []
	var total := 0.0
	for op in data_ops():
		var t := data_targets(op, f)
		if not t.is_empty():
			list.append([op, t])
			total += float(op.get("ai", 1))
	if list.is_empty() or total <= 0.0:
		return
	var r: float = w.rng.randf() * total
	for p in list:
		r -= float(p[0].get("ai", 1))
		if r <= 0.0:
			run_data(str(p[0]["id"]), f, p[1][w.rng.randi() % p[1].size()])
			return

func _ai() -> void:
	if not data_ops().is_empty():
		var fs: Array = w.factions.keys()
		fs.sort()
		for f in fs:
			var fd: Dictionary = w.factions[f]
			if fd["alive"] and fd.get("ai", true) and fd.has("base_supply") and w.rng.randf() < DATA_AI_CHANCE:
				_ai_data(f)
		return
	if w.turn % 2 != 0:
		return
	var ids: Array = w.factions.keys()
	ids.sort()
	for f in ids:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or not fd.get("ai", true) or not fd.has("base_supply"):
			continue
		# Own unrest first, when there is spare supply.
		if float(fd["stock"]["supply"]) > 600.0 and can_run(f, "suppress", f)["ok"] and w.rng.randf() < 0.5:
			run(f, "suppress", f)
			continue
		if not _hybrid(f) or w.rng.randf() >= AI_CHANCE:
			continue
		var target := _rival(f)
		if target == "":
			continue
		var choice := ["disinfo", "cyber", "sabotage", "disinfo"]
		if w.at_war(f, target):
			choice = ["sabotage", "arm_rebels", "cyber"]
		elif w.alliance_of(target) == "" and float(fd["stock"]["supply"]) > 1200.0:
			choice.append("unmarked")
		var op: String = choice[w.rng.randi() % choice.size()]
		if can_run(f, op, target)["ok"] and float(fd["stock"]["supply"]) > float(OPS[op]["supply"]) * 3.0:
			run(f, op, target)

func _hybrid(f: String) -> bool:
	## Authoritarian powers in a pact wage hybrid war; flags from the scenario can switch it for anyone.
	if w.flags.has("hybrid_" + f.to_lower()):
		return true
	return sim.diplomacy.authoritarian(f) and w.alliance_of(f) != ""

func _rival(f: String) -> String:
	## A country of the other camp: an enemy at war, else a neighbour in a rival pact, else any of them.
	var en: Array = w.enemies_of(f)
	en = en.filter(func(e): return w.factions[e].has("base_supply"))
	if not en.is_empty():
		return en[w.rng.randi() % en.size()]
	var mine: String = w.alliance_of(f)
	var near := []
	var far := []
	for g in w.factions:
		var gd: Dictionary = w.factions[g]
		if g == f or not gd["alive"] or not gd.has("base_supply"):
			continue
		var al: String = w.alliance_of(g)
		if al == "" or al == mine:
			continue
		if g in sim.diplomacy.neighbours(f):
			near.append(g)
		else:
			far.append(g)
	near.sort()
	far.sort()
	if not near.is_empty() and w.rng.randf() < 0.7:
		return near[w.rng.randi() % near.size()]
	if not far.is_empty():
		return far[w.rng.randi() % far.size()]
	return ""
