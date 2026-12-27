extends RefCounted
## National focuses (Millennium Dawn style, kept small): a country works on one focus at a time; when
## it is done, its effect applies once. Each focus can be taken once per campaign. The AI picks by need.
## State in factions: "focus" {"id", "left"}, "focus_done" [ids], "bonus_supply", "bonus_manpower".

const Tx := preload("gc_text.gd")
const FOCUSES := {
	"industry": {"name": "Industrial investment", "turns": 12, "text": "+8% supply for good"},
	"conscription": {"name": "Conscription reform", "turns": 8, "text": "+15% manpower for good"},
	"fortify": {"name": "Border fortifications", "turns": 8, "text": "+1 fort on every border region (up to 3)"},
	"propaganda": {"name": "Patriotic campaign", "turns": 6, "text": "+10 war support"},
	"unity": {"name": "National unity", "turns": 8, "text": "+8 stability"},
	"debt": {"name": "Debt restructuring", "turns": 10, "text": "-15% of GDP debt"},
	"army_reform": {"name": "Army reform", "turns": 12, "text": "every army gains experience (+0.15)"},
	"roads": {"name": "Infrastructure drive", "turns": 10, "text": "+1 infrastructure in 3 least built home regions"},
	"western_weapons": {"name": "Western weapons", "turns": 8, "text": "a new armoured army at the capital", "only": ["UKR"]},
	"mobilisation": {"name": "Partial mobilisation", "turns": 6, "text": "+3000 manpower now, -6 stability", "only": ["RUS"]},
	"nato_path": {"name": "Road to NATO", "turns": 16, "text": "join NATO when done (democracies without disputes)"},
}

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func _n(f: String) -> String:
	return str(w.factions.get(f, {}).get("name", f))

func current(f: String) -> Dictionary:
	return w.factions[f].get("focus", {})

func available(f: String) -> Array:
	## Focus ids this country can start now.
	var out := []
	var fd: Dictionary = w.factions[f]
	if not fd.has("base_supply"):
		return out
	var done: Array = fd.get("focus_done", [])
	for id in FOCUSES:
		var fo: Dictionary = FOCUSES[id]
		if id in done or (fo.has("only") and not (f in fo["only"])):
			continue
		if id == "nato_path":
			var d = sim.diplomacy
			if w.alliance_of(f) != "" or not (d.regime_of(f) in d.PACT_REGIMES["NATO"]) or d.disputed(f):
				continue
		if id == "western_weapons" and w.enemies_of(f).is_empty():
			continue
		out.append(id)
	return out

func start(f: String, id: String) -> bool:
	if not current(f).is_empty() or not (id in available(f)):
		return false
	w.factions[f]["focus"] = {"id": id, "left": int(FOCUSES[id]["turns"])}
	w.note("focus", Tx.t("%s starts a national focus: %s") % [_n(f), Tx.t(FOCUSES[id]["name"])], {"faction": f, "focus": id})
	return true

func cancel(f: String) -> void:
	w.factions[f]["focus"] = {}

func end_turn() -> void:
	var ids: Array = w.factions.keys()
	ids.sort()
	for f in ids:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or not fd.has("base_supply"):
			continue
		var cur: Dictionary = fd.get("focus", {})
		if cur.is_empty():
			if fd.get("ai", true):
				var pick := ai_pick(f)
				if pick != "":
					start(f, pick)
			continue
		cur["left"] = int(cur["left"]) - 1
		if int(cur["left"]) <= 0:
			fd["focus"] = {}
			if not fd.has("focus_done"):
				fd["focus_done"] = []
			fd["focus_done"].append(cur["id"])
			_apply(f, cur["id"])
			w.note("focus", Tx.t("%s completes %s") % [_n(f), Tx.t(FOCUSES[cur["id"]]["name"])], {"faction": f, "focus": cur["id"]})

func ai_pick(f: String) -> String:
	var fd: Dictionary = w.factions[f]
	var av := available(f)
	var order := []
	if not w.enemies_of(f).is_empty():
		order = ["western_weapons", "mobilisation", "conscription", "army_reform", "propaganda", "fortify", "unity"]
	else:
		if float(fd.get("stability", 60)) < 45.0:
			order.append("unity")
		if float(fd.get("debt", 0)) > 90.0:
			order.append("debt")
		order += ["industry", "roads", "fortify", "army_reform", "conscription", "nato_path", "unity", "debt"]
	for id in order:
		if id == "nato_path" and not _threatened(f):
			continue   # the AI seeks NATO only with an aggressor next door
		if id in av:
			return id
	return ""

func _threatened(f: String) -> bool:
	return sim.diplomacy.neighbours(f).any(func(n): return sim.diplomacy.was_aggressive(n, 2 * sim.diplomacy.THREAT_MEMORY))

func _apply(f: String, id: String) -> void:
	var fd: Dictionary = w.factions[f]
	match id:
		"industry":
			fd["bonus_supply"] = float(fd.get("bonus_supply", 1.0)) * 1.08
		"conscription":
			fd["bonus_manpower"] = float(fd.get("bonus_manpower", 1.0)) * 1.15
		"fortify":
			for rid in w.regions_of(f):
				for n in w.regions[rid]["neighbors"]:
					if not w.allied(f, w.regions[n]["owner"]):
						w.regions[rid]["fort"] = mini(3, int(w.regions[rid].get("fort", 0)) + 1)
						break
		"propaganda":
			fd["war_support"] = minf(100.0, float(fd["war_support"]) + 10.0)
		"unity":
			fd["stability"] = minf(100.0, float(fd["stability"]) + 8.0)
		"debt":
			fd["debt"] = maxf(0.0, float(fd.get("debt", 0)) - 15.0)
		"army_reform":
			for a in w.armies_of(f):
				a["xp"] = minf(1.0, float(a["xp"]) + 0.15)
		"roads":
			var home := []
			for rid in w.regions_of(f):
				if w.regions[rid].get("core", "") == f and int(w.regions[rid].get("infra", 3)) < 5:
					home.append(rid)
			home.sort_custom(func(a, b): return int(w.regions[a]["infra"]) < int(w.regions[b]["infra"]))
			for rid in home.slice(0, 3):
				w.regions[rid]["infra"] = int(w.regions[rid]["infra"]) + 1
		"western_weapons":
			var cap: String = fd["capital"]
			if w.regions.has(cap) and w.regions[cap]["owner"] == f:
				sim.machines.gift(w.add_army(f, cap, {"tank": 3, "ifv": 3, "artillery": 2, "rifles": 4}))
		"mobilisation":
			fd["stock"]["manpower"] = float(fd["stock"]["manpower"]) + 3000.0
			fd["stability"] = maxf(0.0, float(fd["stability"]) - 6.0)
		"nato_path":
			if sim.diplomacy.can_join(f, "NATO")["ok"]:
				sim.diplomacy.join(f, "NATO")
