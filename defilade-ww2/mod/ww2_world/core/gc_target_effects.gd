extends RefCounted
## What a side target of a battle (gc_targets.gd) or of a sortie (gc_sortie.gd) changes in the war on the map.
##   strongpoints   the works around them are open: digging of weeks is undone, their troops waver
##   battery        their guns are out of order for a while: the army fights worse, their operation loses shells
##   depot          the armies around it go short, a part of the load is ours
##   hq             the troops lose their orders; the maps found there show what they prepare next door
##   airfield       no aircraft from there for weeks (gc_airfields.gd): fewer air strikes
##   armour, post   heart for ours, none for theirs
## The men and machines lost on the field are counted by gc_bridge.gd like all others; nothing here counts them twice.

const Words := preload("gc_staff_words.gd")
const Airfields := preload("gc_airfields.gd")

const DUG := {"outpost": 3, "mg": 2, "at": 2, "tank": 2}      # weeks of digging undone; DUG_EVERY (5) of them are one trench line
const SHAKEN := {"outpost": 0.04, "mg": 0.03, "at": 0.03, "tank": 0.04, "battery": 0.05, "hq": 0.12, "armour": 0.06, "park": 0.06}
const SHELLS := 0.15            # of the stores of their operation burn with a battery
const HUNGER := 0.25            # stores of the armies in the region; those next door lose half of it
const LOAD := 30.0              # supplies we carry off from a dump
const MAPS := 45.0              # what we learn of their operations around a captured command post, in points of reconnaissance
const HEART := 0.04             # order of our own troops
const XP := 0.01                # experience for every target taken

static func apply(w, sim, b: Dictionary, f: String, results: Array, k := 1.0) -> Array:
	## f: the player; results: gc_target_watch.close(); k scales everything. Returns the lines for the card after the battle.
	var att: bool = b["attacker"] == f
	var ours: Array = b["attackers"] if att else b["defenders"]
	var theirs: Array = b["defenders"] if att else b["attackers"]
	var foes := _foes(w, b, f, theirs)
	var out := []
	var n := 0
	for x in results:
		var kind := str(x["kind"])
		if x["state"] == "kept":
			_org(w, ours, HEART * k)
			out.append(Words.pick("Передовой пост удержан, солдаты в себе уверены", "Our forward post held, and the troops know it"))
		if x["state"] != "done":
			continue
		n += 1
		_org(w, theirs, -float(SHAKEN.get(kind, 0.0)) * k)
		var line := _one(w, sim, b, f, foes, kind, att, k)
		if line != "" and not line in out:
			out.append(line)
	for id in ours:
		if n > 0 and w.armies.has(id):
			w.armies[id]["xp"] = minf(1.0, float(w.armies[id].get("xp", 0.0)) + XP * n * k)
	return out

static func _foes(w, b: Dictionary, f: String, theirs: Array) -> Array:
	## Everybody we hit there: the armies on the spot may belong to several allies, and the land to one more.
	var out := []
	for x in theirs.map(func(id): return str(w.armies[id]["faction"]) if w.armies.has(id) else "") + [str(b["defender"]), str(b["attacker"]), str(w.regions[b["region"]]["owner"])]:
		if w.factions.has(x) and not x in out and w.at_war(f, x):
			out.append(x)
	return out

static func _one(w, sim, b: Dictionary, f: String, foes: Array, kind: String, att: bool, k: float) -> String:
	var id: String = b["region"]
	var r: Dictionary = w.regions[id]
	match kind:
		"outpost", "mg", "at", "tank":
			var what: String = {"outpost": Words.pick("Передовой пост взят", "Their outpost is gone"), "mg": Words.pick("Пулемётное гнездо подавлено", "The machine-gun nest is silent"),
				"at": Words.pick("Противотанковая позиция уничтожена", "The anti-tank position is gone"), "tank": Words.pick("Окопанный танк сожжён", "The dug-in tank is burnt out")}[kind]
			if att and w.at_war(f, str(r["owner"])) and int(r.get("dug_t", 0)) > 0:       # on our own land the trenches are ours
				r["dug_t"] = maxi(0, int(r["dug_t"]) - maxi(1, int(round(DUG[kind] * k))))
				return what + Words.pick(", их оборона здесь слабее", ", and their defences here are weaker")
			return what
		"battery":
			var op := _op(w, b, foes, att)
			if not op.is_empty():
				op["stores"] = float(op["stores"]) * (1.0 - SHELLS * k)
				return Words.pick("Батарея замолчала, их наступлению не хватает снарядов", "Their battery is silent, and their offensive is short of shells")
			return Words.pick("Батарея замолчала", "Their battery is silent")
		"depot":
			var short := 0
			for a in w.armies.values():
				if a["faction"] in foes and (a["region"] == id or a["region"] in r["neighbors"]):
					a["sup"] = maxf(0.0, float(a.get("sup", 1.0)) - HUNGER * k * (1.0 if a["region"] == id else 0.5))
					short += 1
			var d = r.get("depot")
			if d is Dictionary and str(d.get("owner", "")) in foes:
				d["store"] = float(d.get("store", 0.0)) * (1.0 - 0.5 * k)
			var s: Dictionary = w.factions[f]["stock"]
			s["supply"] = float(s["supply"]) + LOAD * k
			return Words.pick("Склад уничтожен", "Their supply dump is gone") + (Words.pick(", армий врага без запасов: %d", ", enemy armies left short: %d") % short if short > 0 else "") \
				+ Words.pick(". Трофеи: +%d припасов", ". Taken for ourselves: +%d supply") % int(round(LOAD * k))
		"hq":
			var seen := _maps(w, sim, id, f, MAPS * k)
			return Words.pick("Командный пункт захвачен, их войска потеряли управление", "Their command post is taken, and their troops lose their orders") \
				+ (Words.pick(". На картах видно, что они готовят: операций %d", ". The maps show what they are preparing, operations: %d") % seen if seen > 0 else "")
		"airfield":
			var name := Airfields.title(w, id)
			var works: bool = Airfields.knock_out(w, sim, id, k)
			if str(r.get("stormed", "")) == f:           # the region falls to us with it when the week ends
				return Words.pick("%s теперь наш, но его надо восстановить, недель: %d", "%s is ours, but it has to be repaired first, weeks: %d") % [name.left(1).to_upper() + name.substr(1), Airfields.weeks_left(w, id)] if works \
					else Words.pick("Их самолёты сожжены на земле, аэродром наш", "Their aircraft burnt on the ground, and the airfield is ours")
			if works:
				return Words.pick("Не работает %s, недель: %d. Авиаударов у них будет меньше", "%s is out of action, weeks: %d. They will have fewer air strikes") % [name.left(1).to_upper() + name.substr(1), Airfields.weeks_left(w, id)]
			return Words.pick("Самолёты сожжены на земле", "Their aircraft burnt on the ground")
		"park":
			return Words.pick("Танки сгорели на стоянке", "The tanks burnt where they stood")
		"armour":
			sim.nation._support(f, 0.5 * k)
			return Words.pick("Их танки сгорели перед нашими окопами", "Their tanks burnt in front of our trenches")
	return ""

static func _op(w, b: Dictionary, foes: Array, att: bool) -> Dictionary:
	## The operation of theirs the guns were there for.
	for op in w.offensives:
		if op["faction"] in foes and op.has("stores") and str(op.get("staging" if att else "target", "")) == b["region"]:
			return op
	return {}

static func _maps(w, sim, id: String, f: String, points: float) -> int:
	## How many operations of the enemy around the place we know better now.
	var n := 0
	for op in w.offensives:
		if not w.at_war(f, op["faction"]) or not op.has("intel"):
			continue
		if str(op.get("staging", "")) == id or str(op.get("staging", "")) in w.regions[id]["neighbors"] or str(op["target"]) in w.regions[id]["neighbors"]:
			op["intel"][f] = minf(100.0, float(op["intel"].get(f, 0.0)) + points)
			n += 1
	return n

static func _org(w, ids: Array, d: float) -> void:
	for id in ids:
		if w.armies.has(id):
			w.armies[id]["org"] = clampf(float(w.armies[id]["org"]) + d, 0.05, 1.0)
