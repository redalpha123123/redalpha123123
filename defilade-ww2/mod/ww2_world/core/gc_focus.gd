extends RefCounted
## State programmes, the long work of a government: a country works on one at a time; when it is done, its effect
## applies once. Each can be taken once per campaign. The AI picks by need; the emergency call-up is left to the player.
## State in factions: "focus" {"id", "left"}, "focus_done" [ids], "bonus_supply", "bonus_manpower".

const Tx := preload("gc_text.gd")
const FOCUSES := {
	"industry": {"name": "New factories", "turns": 12, "text": "+8% supply for good"},
	"conscription": {"name": "Conscription reform", "turns": 8, "text": "+15% manpower for good"},
	"fortify": {"name": "Border fortifications", "turns": 8, "text": "+1 fort on every border region (up to 3)"},
	"propaganda": {"name": "Patriotic campaign", "turns": 6, "text": "+10 war support"},
	"unity": {"name": "National unity", "turns": 8, "text": "+8 stability"},
	"debt": {"name": "Savings campaign", "turns": 10, "text": "-15% of GDP debt"},
	"army_reform": {"name": "Training programme", "turns": 12, "text": "every army gains experience (+0.15)"},
	"roads": {"name": "Roads and railways", "turns": 10, "text": "+1 infrastructure in 3 least built home regions"},
	"mobilisation": {"name": "Emergency call-up", "turns": 4, "text": "the recruits of three weeks at once, -6 stability (only at war)"},
}
const CALL_UP := 3.0          # weeks of recruits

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
		if id in done or (id == "mobilisation" and w.enemies_of(f).is_empty()):
			continue
		out.append(id)
	return out

func start(f: String, id: String) -> bool:
	if not current(f).is_empty() or not (id in available(f)):
		return false
	w.factions[f]["focus"] = {"id": id, "left": int(FOCUSES[id]["turns"])}
	w.note("focus", Tx.t("%s starts a state programme: %s") % [_n(f), Tx.t(FOCUSES[id]["name"])], {"faction": f, "focus": id})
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
			w.note("focus", Tx.t("%s completes a state programme: %s") % [_n(f), Tx.t(FOCUSES[cur["id"]]["name"])], {"faction": f, "focus": cur["id"]})

func ai_pick(f: String) -> String:
	var fd: Dictionary = w.factions[f]
	var av := available(f)
	var order := []
	if not w.enemies_of(f).is_empty():
		order = ["conscription", "army_reform", "propaganda", "fortify", "unity"]
	else:
		if float(fd.get("stability", 60)) < 45.0:
			order.append("unity")
		if float(fd.get("debt", 0)) > 90.0:
			order.append("debt")
		order += ["industry", "roads", "fortify", "army_reform", "conscription", "unity", "debt"]
	for id in order:
		if id in av:
			return id
	return ""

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
		"mobilisation":
			fd["stock"]["manpower"] = float(fd["stock"]["manpower"]) + CALL_UP * float(fd["base_manpower"])
			fd["stability"] = maxf(0.0, float(fd["stability"]) - 6.0)
