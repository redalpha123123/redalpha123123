extends RefCounted
## Military operations: an attack on a country's defended land is prepared for weeks before it starts.
## (What agents do in secret is another thing: gc_ops.gd.)
##
##   prep    troops gather in the staging region, supplies pile up in the depot behind it, readiness grows
##   ready   the player's operation waits for the word (AI operations and automatic ones start by themselves)
##   assault the armies attack the target until it falls, the operation is called off or it runs out of steam
##
## The enemy's reconnaissance uncovers the preparation step by step (SEEN, AIM, PLAN). Strikes on the
## staging region and the depot (gc_strikes) kill gathered troops, burn the stores and throw readiness back.
## Then the command decides, by country and commander: call it off, postpone, attack anyway, or send
## infantry waves without armour. The consequences are the same for everyone; only the way in differs:
##   the player plans by hand (plan(), act()) and answers when an operation is in trouble ("ask");
##   AI countries run on numbers: data/world1939/doctrine.json, one row of parameters per country.
## Politics plugs in through adjust(country, key, delta) (event effect "doctrine").
## Own random generator: rolls depend on the seed, the turn and the operation, not on the order of calls.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Politics := preload("gc_politics.gd")
const SEEN := 30.0                # enemy intel on the operation: troops gather somewhere here
const AIM := 60.0                 # ... the target and the depot are known (a decoy still fools it)
const PLAN := 90.0                # ... the date, the forces and the real target
const PLANS := {
	"breakthrough": {"name": "Armoured breakthrough", "text": "Tanks and motorised infantry break through the defences. The plan suits dry weather and frost, needs a lot of fuel, and is hard to conceal.",
		"attack": 0.0, "armour": 0.30, "loss": 1.0, "stores": 1.3, "detect": 1.25},
	"fires": {"name": "Fire wave", "text": "Artillery shells the fortifications, and then the infantry advances. Losses are lower, but a great many shells are needed.",
		"attack": 0.07, "armour": 0.0, "loss": 0.85, "stores": 1.6, "detect": 1.1},
	"infiltration": {"name": "Infiltration", "text": "Small groups slip between the enemy's positions. Few supplies are needed and fog helps, but the force is weak.",
		"attack": -0.04, "armour": 0.0, "loss": 0.75, "stores": 0.7, "detect": 0.6},
	"waves": {"name": "Frontal infantry assault", "text": "Infantry attacks the positions head-on without armoured support. Preparation takes little time, but losses are very heavy and cause outrage at home.",
		"attack": 0.0, "armour": 0.0, "loss": 1.5, "stores": 0.4, "detect": 0.9},
	# Not a plan of the headquarters: what an army does that is sent straight into an enemy district (gc_command.attack). One blow, no stores.
	"hasty": {"name": "Attack off the march", "text": "The troops attack at the end of this week, without preparation, shells or reconnaissance.",
		"attack": 0.0, "armour": 0.0, "loss": 1.0, "stores": 0.0, "detect": 1.0},
}
const HASTY := "hasty"
const NAMES := ["Thunder", "Granite", "Falcon", "Amber", "High Tide", "Harvest", "Lantern", "Bastion", "Mistral",
	"Comet", "Anvil", "Horizon", "Iron Rain", "White Owl", "Long Road", "Ember"]
## The player's measures: own operations / a discovered enemy one. Each once a turn per operation.
const ACTIONS := {
	"recon": {"name": "Reconnaissance", "supply": 40.0, "text": "Aircraft photograph the target's trenches and patrols bring in prisoners: the assault gets stronger."},
	"camouflage": {"name": "Camouflage", "supply": 50.0, "text": "Nets, night marches, radio silence: the enemy sees less."},
	"stockpile": {"name": "Extra convoys", "supply": 80.0, "text": "The troops will be ready sooner, but the traffic is noticed."},
	"cover": {"name": "Anti-aircraft cover", "supply": 90.0, "text": "Raids on the staging area and the depot are driven off more often."},
}
const COUNTER := {
	"scout": {"name": "Uncover the plan", "supply": 50.0, "text": "More reconnaissance flights, radio intercepts and agents: we learn the target and the date."},
	"brace": {"name": "Brace the defence", "supply": 100.0, "text": "Mines will be laid and new fortifications built in the region where the attack is expected."},
}
const BASE_PREP := 25.0
const PREP_STEP := 30.0
const MAX_READY := 120.0
const MAX_TURNS := 6
const DETECT := 16.0
const DECOY_SUPPLY := 60.0         # dummy tanks and false radio traffic toward another region
const UNPLANNED := 0.85           # an attack on dug-in lines without an operation
const WALKOVER := 3.0             # this much superiority needs no operation
const WAVE_LOSS_CAP := 0.28
const WAVE_FEED := 0.12           # strength pressed into the waves every week, paid in men only
const WAVE_MIN_ORG := 0.25
const PATIENCE := 2               # turns the player's staff waits for an answer
const ASSAULT_TURNS := 10
const KEEP_DONE := 20
const DEFAULT := {"ratio": 1.3, "aggression": 0.6, "turns": 3, "max_ops": 1, "pause": 3, "need": 65.0, "persist": 0.35, "meat": 0.0,
	"waves": 0.0, "tries": 2, "intel": 1.0, "secrecy": 1.0, "focus": 0.75, "plans": {"breakthrough": 3, "fires": 2, "infiltration": 2}}

var w = null
var sim = null
var rng := RandomNumberGenerator.new()
var _book := {}                   # doctrine.json
var _doctrines := {}              # country -> merged parameters, without adjustments

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	var path: String = str(w.data_dir).path_join("doctrine.json")
	if w.data_dir != "" and FileAccess.file_exists(path):
		var d = w.read_json(path)
		if d is Dictionary:
			_book = d

func _seed(op_id: String, tag: String) -> void:
	rng.seed = hash("%d|%d|%s|%s" % [w.seed, w.turn, op_id, tag])

# ------------------------------------------------------------------ parameters of a country

func doctrine(f: String) -> Dictionary:
	if not _doctrines.has(f):
		var d: Dictionary = DEFAULT.duplicate(true)
		d.merge(_book.get("default", {}), true)
		var regime := str(w.factions.get(f, {}).get("info", {}).get("government", {}).get("regime", ""))
		d.merge(_book.get("regimes", {}).get(regime, {}), true)
		d.merge(_book.get("countries", {}).get(f, {}), true)
		_doctrines[f] = d
	var adj: Dictionary = w.factions.get(f, {}).get("doctrine_adj", {})
	var politics: bool = not Politics.quiet(w.factions.get(f, {}))
	if adj.is_empty() and not politics:
		return _doctrines[f]
	var out: Dictionary = _doctrines[f].duplicate()
	for k in adj:
		if out.has(k) and not (out[k] is Dictionary):
			out[k] = float(out[k]) + float(adj[k])
	if politics:
		for k in ["persist", "need", "meat", "tries", "intel", "secrecy"]:      # the course of the government
			out[k] = maxf(0.0, float(out[k]) + Politics.sum(w.factions[f], k))
	return out

func adjust(f: String, key: String, delta: float) -> void:
	## Politics' way in: a decision shifts one parameter of the country for good (saved with the country).
	if not w.factions.has(f) or not DEFAULT.has(key) or DEFAULT[key] is Dictionary:
		return
	if not w.factions[f].has("doctrine_adj"):
		w.factions[f]["doctrine_adj"] = {}
	w.factions[f]["doctrine_adj"][key] = float(w.factions[f]["doctrine_adj"].get(key, 0.0)) + delta

func persistence(op: Dictionary) -> float:
	## How likely this command is to go on with a broken operation: country, commander, mood at home. 1 = always.
	var f: String = op["faction"]
	var p := float(doctrine(f)["persist"])
	if p >= 1.0:
		return 1.0
	var g = general(f, str(op.get("commander", "")))
	if g != null:
		p += {"assault": 0.15, "armor": 0.05, "staff": -0.1, "line": 0.0}.get(str(g["trait"]), 0.0)
	p += (float(w.factions[f].get("war_support", 50.0)) - 50.0) / 250.0
	return clampf(p, 0.0, 0.95)

func intel_rating(f: String) -> float:
	## Reconnaissance: the country's services, its best staff officer in the field, recon units.
	var best := 0.0
	for g in w.factions[f].get("generals", []):
		if str(g["army"]) != "":
			best = maxf(best, 0.03 * int(g["level"]) + (0.12 if str(g["trait"]) == "staff" else 0.0))
	var recon := 0
	for a in w.armies_of(f):
		recon += int(a["units"].get("recon", 0))
	return float(doctrine(f)["intel"]) * (1.0 + best + minf(0.2, 0.02 * recon))

func general(f: String, gid: String) -> Variant:
	for g in w.factions.get(f, {}).get("generals", []):
		if str(g["id"]) == gid:
			return g
	return null

# ------------------------------------------------------------------ queries

func find(id: String) -> Dictionary:
	for op in w.offensives:
		if str(op["id"]) == id:
			return op
	return {}

func ops_of(f: String) -> Array:
	return w.offensives.filter(func(o): return o["faction"] == f)

func prepared_of(f: String) -> Array:
	## The operations of the headquarters, without the blows struck off the march.
	return ops_of(f).filter(func(o): return o["plan"] != HASTY)

func op_of_army(army_id: String) -> Dictionary:
	for op in w.offensives:
		if army_id in op["armies"]:
			return op
	return {}

func op_on(f: String, region: String) -> Dictionary:
	for op in w.offensives:
		if op["faction"] == f and op["target"] == region:
			return op
	return {}

func _troops(op: Dictionary) -> Array:
	return op["armies"].filter(func(id): return w.armies.has(id)).map(func(id): return w.armies[id])

func power_of(op: Dictionary) -> float:
	var p := 0.0
	for a in _troops(op):
		p += w.army_power(a)
	return p

func targets(f: String) -> Array:
	## Regions of our enemies next to our land, the most valuable first.
	var out := []
	for id in w.regions:
		var o: String = w.regions[id]["owner"]
		if o != "" and w.at_war(f, o) and op_on(f, id).is_empty() and not stagings(f, id).is_empty():
			out.append(id)
	out.sort_custom(func(a, b): return float(w.regions[a].get("vp", 1)) * 3 + float(w.regions[a]["industry"]) > float(w.regions[b].get("vp", 1)) * 3 + float(w.regions[b]["industry"]))
	return out

func free_armies(f: String, target: String, reach := 3) -> Array:
	## [[army id, weeks on the road]] that can take part: next to the target already, or a few marches away.
	var out := []
	var near := stagings(f, target)
	for a in w.armies_of(f):
		if a.has("voyage") or not op_of_army(a["id"]).is_empty():
			continue
		var best := 99
		var ways: Dictionary = w.roads(a["region"], f)
		for s in near:
			if ways.has(s):
				best = mini(best, ceili(float(ways[s][0]) / w.MARCH - 0.001))
		if best <= reach:
			out.append([a["id"], best])
	out.sort_custom(func(x, y): return x[1] < y[1] if x[1] != y[1] else w.army_power(w.armies[x[0]]) > w.army_power(w.armies[y[0]]))
	return out

func arrived(op: Dictionary) -> float:
	## Share of the force already next to the target (or in it).
	var here := 0.0
	var all := 0.0
	for a in _troops(op):
		var p: float = w.army_power(a)
		all += p
		if a["region"] == op["target"] or _borders(a["region"], op["target"]):
			here += p
	return here / all if all > 0.0 else 0.0

func readiness(op: Dictionary) -> float:
	## 0..120: work done, times the troops in place and the stores piled up against the plan by now.
	var need := float(op["stores_need"])
	var full := clampf(float(op["stores"]) / maxf(1.0, need), 0.0, 1.0)
	return minf(float(op["prep"]), MAX_READY) * (0.5 + 0.5 * arrived(op)) * (0.6 + 0.4 * full)

func seen_by(op: Dictionary, f: String) -> float:
	return float(op["intel"].get(f, 0.0))

func exposure(op: Dictionary) -> float:
	## The most any enemy knows about the operation.
	var m := 0.0
	for e in op["intel"]:
		m = maxf(m, float(op["intel"][e]))
	return m

func shown_target(op: Dictionary, f: String) -> String:
	## The target f believes in: "" while unknown, the decoy until the whole plan is out.
	var x := seen_by(op, f)
	if op["stage"] == "assault":
		return op["target"]
	if x < AIM:
		return ""
	return str(op["decoy"]) if str(op.get("decoy", "")) != "" and x < PLAN else str(op["target"])

func known(f: String) -> Array:
	## What f knows about enemy operations: views, not the operations themselves.
	var out := []
	for op in w.offensives:
		if not w.at_war(f, op["faction"]) or (seen_by(op, f) < SEEN and op["stage"] != "assault"):
			continue
		var x := 100.0 if op["stage"] == "assault" else seen_by(op, f)
		out.append({"id": op["id"], "faction": op["faction"], "staging": op["staging"], "intel": x, "assault": op["stage"] == "assault",
			"target": shown_target(op, f), "depot": str(op["depot"]) if x >= AIM else "", "power": power_of(op) if x >= AIM else -1.0,
			"plan": str(op["plan"]) if x >= PLAN else "", "ready": readiness(op) if x >= PLAN else -1.0,
			"due": maxi(0, int(op["due"]) - w.turn) if x >= PLAN else -1})
	return out

func alarm(f: String, region: String) -> float:
	## Enemy force known to be preparing against the region: the AI rallies its reserves there.
	var p := 0.0
	for op in w.offensives:
		if w.at_war(f, op["faction"]) and op["stage"] != "assault" and shown_target(op, f) == region:
			p += power_of(op)
	return p

# ------------------------------------------------------------------ planning

func _borders(a: String, b: String) -> bool:
	return b in w.regions[a]["neighbors"]

func needs_plan(f: String, target: String, have := 0.0, defence := 0.0) -> bool:
	## Only an attack of a state on another state's defended land is an operation; risings, counterattacks on
	## our own ground and walkovers are not.
	var o: String = w.regions[target]["owner"]
	if o == f or not sim.nation.active(f) or not sim.nation.active(o):
		return false
	return not (defence > 0.0 and have >= defence * WALKOVER)

func can_start(f: String) -> bool:
	## The AI's gate: room for one more operation, a rested staff and the will to attack this week.
	var d := doctrine(f)
	if prepared_of(f).size() >= int(d["max_ops"]) or w.turn < int(w.factions[f].get("offensive_next", 0)):
		return false
	_seed(f, "start")
	return rng.randf() < float(d["aggression"])

func stagings(f: String, target: String) -> Array:
	return Array(w.regions[target]["neighbors"]).filter(func(n): return w.regions.has(n) and w.regions[n]["owner"] == f)

func _staging(f: String, target: String, armies: Array) -> String:
	## Where the force gathers: the own region next to the target that already holds most of it.
	var best := ""
	var score := -1.0
	for n in stagings(f, target):
		var s := 0.1 * int(w.regions[n].get("infra", 3))
		for id in armies:
			if w.armies.has(id) and w.armies[id]["region"] == n:
				s += w.army_power(w.armies[id])
		if s > score:
			score = s
			best = n
	return best

func _depot(f: String, staging: String) -> String:
	## Stores pile up one or two regions behind the staging area, on the best roads away from the front.
	var best := staging
	var score := -INF
	var ring := {staging: 0}
	var queue := [staging]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if int(ring[cur]) >= 2:
			continue
		for n in w.regions[cur]["neighbors"]:
			if w.regions.has(n) and not ring.has(n) and w.regions[n]["owner"] == f:
				ring[n] = int(ring[cur]) + 1
				queue.append(n)
	for n in ring:
		if n == staging:
			continue
		var s := float(w.regions[n].get("infra", 3)) - (4.0 if w.is_frontier(n, f) else 0.0) - 0.5 * absf(int(ring[n]) - 1)
		if s > score or (s == score and n < best):
			score = s
			best = n
	return best

func stores_for(armies: Array, plan: String) -> float:
	var n := 0
	for id in armies:
		if w.armies.has(id):
			n += w.army_size(w.armies[id])
	return (40.0 + 4.0 * n) * float(PLANS[plan]["stores"])

func armour_share(armies: Array) -> float:
	var v := 0.0
	var t := 0.0
	for id in armies:
		if not w.armies.has(id):
			continue
		for u in w.armies[id]["units"]:
			var p: float = float(w.units[u]["power"]) * int(w.armies[id]["units"][u])
			t += p
			if u in ["tank", "ifv"]:
				v += p
	return v / maxf(t, 0.001)

func check(o: Dictionary) -> Dictionary:
	## o: faction, target, armies, plan, turns, and optionally commander, name, camouflage, decoy, auto.
	var f := str(o.get("faction", ""))
	var target := str(o.get("target", ""))
	if not w.factions.has(f) or not w.regions.has(target) or not PLANS.has(o.get("plan", "")):
		return {"ok": false, "text": Tx.t("Unknown")}
	if w.regions[target]["owner"] == "" or not w.at_war(f, w.regions[target]["owner"]):
		return {"ok": false, "text": Tx.t("The target must belong to a country at war with us")}
	if stagings(f, target).is_empty() and not o.get("sea", false):
		return {"ok": false, "text": Tx.t("We hold no region next to the target")}
	if not op_on(f, target).is_empty():
		return {"ok": false, "text": Tx.t("An operation against this region is already under way")}
	var armies: Array = o.get("armies", [])
	if armies.is_empty():
		return {"ok": false, "text": Tx.t("Pick at least one army")}
	for id in armies:
		if not w.armies.has(id) or w.armies[id]["faction"] != f:
			return {"ok": false, "text": Tx.t("No such army or region")}
		if w.armies[id].has("voyage"):
			return {"ok": false, "text": sim.command.afloat(w.armies[id])}
		if not op_of_army(id).is_empty():
			return {"ok": false, "text": Tx.t("The %s is busy with another operation") % sim.command.title(w.armies[id])}
	return {"ok": true, "text": ""}

func plan(o: Dictionary) -> Dictionary:
	var chk := check(o)
	if not chk["ok"]:
		return {"ok": false, "text": chk["text"], "id": ""}
	var f := str(o["faction"])
	var target := str(o["target"])
	var armies: Array = o["armies"].duplicate()
	var staging: String = _staging(f, target, armies) if not o.get("sea", false) else str(w.armies[armies[0]]["region"])
	var turns := clampi(int(o.get("turns", 3)), 1, MAX_TURNS)
	w.next_offensive += 1
	var id := "OP%d" % w.next_offensive
	var name := str(o.get("name", ""))
	if name == "":
		name = NAMES[abs(hash("%d|%s" % [w.seed, id])) % NAMES.size()]
	var op := {"id": id, "faction": f, "enemy": w.regions[target]["owner"], "target": target, "staging": staging, "depot": _depot(f, staging),
		"armies": armies, "plan": str(o["plan"]), "name": name, "stage": "prep", "start": w.turn, "due": w.turn + turns, "turns": turns,
		"prep": BASE_PREP, "stores": 0.0, "stores_need": stores_for(armies, str(o["plan"])), "commander": str(o.get("commander", "")),
		"recon": 0.0, "hidden": 0.0, "cover": 0.0, "decoy": "", "auto": bool(o.get("auto", true)), "intel": {}, "damage": 0.0, "asked": 0.0,
		"ask": "", "ask_turn": 0, "jam": 0, "postponed": 0, "failed": 0, "assaults": 0, "assault_turns": 0, "own_loss": 0.0, "enemy_loss": 0.0, "acted": {}}
	op["power0"] = power_of(op)
	if general(f, op["commander"]) == null:
		op["commander"] = _commander(f, armies)
	for x in armies:                # an army has one order at a time
		w.armies[x].erase("goal")
		w.armies[x]["move_to"] = ""
	w.offensives.append(op)
	if op["plan"] == HASTY:
		op.merge({"stage": "assault", "name": PLANS[HASTY]["name"], "sea": bool(o.get("sea", false)), "prep": 0.0, "delegate": true, "ready0": 0.0}, true)
		return {"ok": true, "text": "", "id": id}
	sim.field.on_plan(op)
	if o.get("camouflage", false):
		act(id, "camouflage")
	if str(o.get("decoy", "")) != "" and float(w.factions[f]["stock"]["supply"]) >= DECOY_SUPPLY:
		w.factions[f]["stock"]["supply"] = float(w.factions[f]["stock"]["supply"]) - DECOY_SUPPLY
		op["decoy"] = str(o["decoy"])
	_note(op, Tx.t("%s prepares operation “%s” against %s") % [w._fname(f), Tx.t(name), w.regions[target]["name"]])
	return {"ok": true, "text": Tx.t("Operation “%s” is in preparation") % Tx.t(name), "id": id}

func _commander(f: String, armies: Array) -> String:
	## The most experienced general among the committed armies.
	var best := ""
	var lv := -1
	for id in armies:
		if not w.armies.has(id):
			continue
		var g = sim.nation.general_of(w.armies[id])
		if g != null and int(g["level"]) > lv:
			lv = int(g["level"])
			best = str(g["id"])
	return best

func ai_plan(f: String, target: String, armies: Array) -> Dictionary:
	## The AI's order: the plan by the country's weights, its armour and its guns.
	var d := doctrine(f)
	_seed(f, "plan|" + target)
	var kind := "waves" if rng.randf() < float(d["waves"]) and not _is_player(f) else ""       # the adviser of a player never plans them: only his own word
	if kind == "":
		var guns := false
		for id in armies:
			guns = guns or int(w.armies[id]["units"].get("artillery", 0)) > 0
		var weights: Dictionary = d["plans"]
		var total := 0.0
		var fit := {}
		for k in weights:
			var x := float(weights[k])
			if k == "breakthrough":
				x *= 2.0 * armour_share(armies)
			elif k == "fires" and not guns:
				x = 0.0
			fit[k] = x
			total += x
		var r := rng.randf() * total
		kind = "infiltration"
		for k in fit:
			r -= float(fit[k])
			if r <= 0.0 and float(fit[k]) > 0.0:
				kind = k
				break
	return {"kind": "offensive", "faction": f, "target": target, "armies": armies, "plan": kind, "turns": 1 if kind == "waves" else int(d["turns"])}

func prep_speed(op: Dictionary) -> float:
	## Weekly progress: commander, staff, roads, weather, trouble on the way.
	var g = general(op["faction"], str(op["commander"]))
	var k := 0.88
	if g != null:
		k += 0.04 * int(g["level"]) + (0.08 if str(g["trait"]) == "staff" else 0.0)
	var roads := 0.5 * (int(w.regions[op["staging"]].get("infra", 3)) + int(w.regions[op["depot"]].get("infra", 3)))
	k *= 0.85 + 0.05 * roads
	return k * sim.weather.effect(op["staging"], "prep") * (0.4 if int(op["jam"]) > 0 else 1.0) * sim.logistics.work_pace(op) \
		* Politics.mult(w.factions[op["faction"]], "prep")

func preview(o: Dictionary) -> Dictionary:
	## The staff's estimate for the planning window: readiness on the day, odds, losses, risk of discovery.
	var f: String = o["faction"]
	var target: String = o["target"]
	var armies: Array = o["armies"]
	var staging := _staging(f, target, armies)
	var op := {"faction": f, "target": target, "armies": armies, "plan": o["plan"], "staging": staging, "depot": _depot(f, staging),
		"commander": o.get("commander", ""), "jam": 0, "hidden": 0.35 if o.get("camouflage", false) else 0.0, "decoy": o.get("decoy", "")}
	var turns := clampi(int(o.get("turns", 3)), 1, MAX_TURNS)
	var need := stores_for(armies, o["plan"])
	var stock: float = float(w.factions[f]["stock"]["supply"]) + sim.week_supply(f) * (turns - 1)
	var ready := minf(MAX_READY, BASE_PREP + PREP_STEP * prep_speed(op) * turns) * (0.6 + 0.4 * clampf(stock / maxf(need, 1.0), 0.0, 1.0))
	var enemy: String = w.regions[target]["owner"]
	var seen := minf(100.0, _detect_gain(op, enemy) * turns)
	op.merge({"recon": 0.0, "stores": need, "stores_need": need, "assaults": 0, "intel": {enemy: seen}, "prep": ready})
	var kind: Dictionary = sim.weather.forecast(target, turns)[-1]
	var att := 0.0
	for id in armies:
		if w.armies.has(id):
			att += w.army_power(w.armies[id]) * sim.nation.general_factor(w.armies[id], true)
	op["day"] = w.turn + turns
	att *= _factor(op, ready, str(kind["kind"])) * _season(op)
	var def := _defence(target, f)
	var ratio: float = att / maxf(def, 0.1)
	return {"ready": ready, "stores": need, "seen": seen, "ratio": ratio, "odds": _odds(att, target, f, seen if turns >= 2 else 0.0),
		"loss": clampf(sim.LOSS_RATE * float(PLANS[o["plan"]]["loss"]) / maxf(ratio, 0.3), 0.02, 0.45), "attack": att, "defence": def,
		"weather": kind, "staging": staging, "depot": op["depot"], "reasons": reasons(op, ready, str(kind["kind"]))}

func preview_hasty(f: String, target: String, armies: Array, sea := false) -> Dictionary:
	## The same estimate for a blow off the march: the troops as they will be after the week's road (or the crossing).
	var op := {"faction": f, "target": target, "armies": armies, "plan": HASTY, "sea": sea, "recon": 0.0, "intel": {}}
	var kind: String = sim.weather.at(target)
	var att := 0.0
	for id in armies:
		if w.armies.has(id):
			var a: Dictionary = w.armies[id].duplicate()
			if sea:
				a["org"] = maxf(sim.MIN_ATTACK_ORG, float(a["org"]) - sim.LAND_ORG)
			a["org"] = maxf(0.1, float(a["org"]) - sim.MARCH_ORG)
			att += w.army_power(a) * sim.nation.general_factor(a, true)
	att *= _factor(op, 0.0, kind) * _season(op)
	var def := _defence(target, f)
	var ratio: float = att / maxf(def, 0.1)
	return {"ratio": ratio, "odds": _odds(att, target, f, 0.0), "loss": clampf(sim.LOSS_RATE / maxf(ratio, 0.3), 0.02, 0.45), "reasons": reasons(op, 0.0, kind)}

func _defence(target: String, f: String) -> float:
	## What holds the target today: its troops behind their cover, or the home guard when it is stronger.
	return maxf(w.hostile_power_in(target, f) * sim.cover_at(target), sim.guard_at(target))

func balance(f: String, target: String, armies: Array) -> Dictionary:
	## Both sides for the words above a plan: {theirs, ours: men; edge: the defence against our power, as the odds count it;
	## why: what makes the defence stronger than its men (guard, near, ground, armour, tired, hungry, strong), "ours" the other way round, "" when the men say it all}.
	var foes: Array = w.armies_in(target).filter(func(a): return w.at_war(a["faction"], f))
	var mine: Array = armies.filter(func(id): return w.armies.has(id)).map(func(id): return w.armies[id])
	var men := func(list: Array) -> int: return list.reduce(func(s, a): return s + sim.Machines.men_of(a), 0)
	var hulls := func(list: Array) -> int: return list.reduce(func(s, a): return s + int(sim.Machines.of(a).get("tank", 0)) + int(sim.Machines.of(a).get("ifv", 0)) + int(sim.Machines.of(a).get("artillery", 0)), 0)
	var out := {"theirs": men.call(foes), "ours": men.call(mine), "edge": 0.0, "why": ""}
	if mine.is_empty():
		return out
	var power: float = mine.reduce(func(s, a): return s + w.army_power(a), 0.0)
	out["edge"] = _defence(target, f) / maxf(0.1, power)
	var heads: float = float(out["theirs"]) / maxf(1.0, out["ours"])
	if out["edge"] < 0.6 * heads and heads > 0.85:
		out["why"] = "ours"
	elif out["edge"] >= 0.5 and out["edge"] > 1.3 * heads:
		if sim.guard_at(target) >= w.hostile_power_in(target, f) * sim.cover_at(target):
			out["why"] = "near" if sim._flanks(target) > 0.5 * sim.militia_power(target) else "guard"
		elif sim.cover_at(target) >= 1.3:
			out["why"] = "ground"
		elif hulls.call(foes) > hulls.call(mine):
			out["why"] = "armour"
		elif mine.all(func(a): return float(a["org"]) < 0.65):
			out["why"] = "tired"
		elif mine.all(func(a): return float(a.get("sup", 1.0)) < 0.6):
			out["why"] = "hungry"
		else:
			out["why"] = "strong"
	return out

func _season(op: Dictionary) -> float:
	## The season of the day of the attack: "day" for an operation still on paper, this week for one under way.
	return sim.season_factor(w.season_at(op["target"], int(op.get("day", w.turn))))

# ------------------------------------------------------------------ the player's measures

func can_act(id: String, action: String, f := "") -> Dictionary:
	## Own operation: ACTIONS. Enemy operation f knows about: COUNTER (f = who acts).
	var op := find(id)
	if op.is_empty():
		return {"ok": false, "text": Tx.t("The operation is over")}
	var a: Dictionary = ACTIONS.get(action, COUNTER.get(action, {}))
	if a.is_empty():
		return {"ok": false, "text": Tx.t("Unknown")}
	var who: String = f if COUNTER.has(action) else str(op["faction"])
	if int(op["acted"].get(who + action, -1)) == w.turn:
		return {"ok": false, "text": Tx.t("Done this turn")}
	if op["stage"] == "assault" and action != "cover":
		return {"ok": false, "text": Tx.t("The assault has begun")}
	if (action == "recon" and float(op["recon"]) >= 1.0) or (action == "camouflage" and float(op["hidden"]) >= 1.0) \
			or (action == "cover" and float(op["cover"]) >= 0.4) or (action == "scout" and seen_by(op, who) >= PLAN):
		return {"ok": false, "text": Tx.t("Nothing more to gain")}
	if action == "brace":
		var t := shown_target(op, who)
		if t == "" or not w.allied(who, w.regions[t]["owner"]):
			return {"ok": false, "text": Tx.t("We do not know their target yet")}
		if sim.dug(t) >= sim.DUG_MAX:
			return {"ok": false, "text": Tx.t("The trenches are at their best")}
	if float(w.factions[who]["stock"]["supply"]) < float(a["supply"]):
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % float(a["supply"])}
	return {"ok": true, "text": Tx.t("%.0f supply") % float(a["supply"])}

func act(id: String, action: String, f := "") -> Dictionary:
	var chk := can_act(id, action, f)
	if not chk["ok"]:
		return chk
	var op := find(id)
	var who: String = f if COUNTER.has(action) else str(op["faction"])
	var a: Dictionary = ACTIONS.get(action, COUNTER.get(action, {}))
	w.factions[who]["stock"]["supply"] = float(w.factions[who]["stock"]["supply"]) - float(a["supply"])
	op["acted"][who + action] = w.turn
	match action:
		"recon":
			op["recon"] = minf(1.0, float(op["recon"]) + 0.35 * intel_rating(who))
			return {"ok": true, "text": Words.pick("Цель видна как на ладони" if float(op["recon"]) >= 0.8 else "На карте цели стало меньше белых пятен", "The target lies open before us" if float(op["recon"]) >= 0.8 else "There are fewer blank spots on the map of the target")}
		"camouflage":
			op["hidden"] = minf(1.0, float(op["hidden"]) + 0.35)
			return {"ok": true, "text": Tx.t("The troops go quiet")}
		"stockpile":
			op["prep"] = minf(MAX_READY, float(op["prep"]) + 10.0)
			for e in op["intel"]:
				op["intel"][e] = minf(100.0, float(op["intel"][e]) + 6.0)
			return {"ok": true, "text": Words.pick("Эшелоны разгрузили за ночь. Войска почти собрались." if readiness(op) >= 65.0 else "Эшелоны разгрузили за ночь. Подготовка пошла быстрее.", "The trains were unloaded overnight. The troops are nearly ready." if readiness(op) >= 65.0 else "The trains were unloaded overnight. The preparation goes faster.")}
		"cover":
			op["cover"] = minf(0.4, float(op["cover"]) + 0.2)
			return {"ok": true, "text": Tx.t("Anti-aircraft guns cover the staging area")}
		"scout":
			op["intel"][who] = minf(100.0, seen_by(op, who) + 22.0 * intel_rating(who))
			return {"ok": true, "text": Words.pick("Их план у нас почти весь" if seen_by(op, who) >= 90.0 else ("Разведка поняла общий замысел" if seen_by(op, who) >= 60.0 else "Разведка принесла первые обрывки"), "We have nearly all of their plan" if seen_by(op, who) >= 90.0 else ("Reconnaissance sees the outline" if seen_by(op, who) >= 60.0 else "Reconnaissance has brought the first scraps"))}
		"brace":
			var r: Dictionary = w.regions[shown_target(op, who)]
			r["dug_t"] = mini(sim.DUG_EVERY * sim.DUG_MAX, int(r.get("dug_t", 0)) + sim.DUG_EVERY)
			return {"ok": true, "text": Tx.t("%s digs in") % r["name"]}
	return {"ok": false, "text": Tx.t("Unknown")}

func launch(id: String, waves := false) -> bool:
	var op := find(id)
	if op.is_empty() or op["stage"] == "assault" and not waves:
		return false
	if waves:
		op["plan"] = "waves"
	op["ask"] = ""
	if op["stage"] != "assault":
		op["stage"] = "assault"
		op["ready0"] = readiness(op)
		op["seen0"] = exposure(op)
		_note(op, (Tx.t("Operation “%s”: %s launches a frontal infantry assault on %s") if op["plan"] == "waves" else Tx.t("Operation “%s” begins: %s attacks %s")) \
			% [Tx.t(op["name"]), w._fname(op["faction"]), w.regions[op["target"]]["name"]], true)
	elif waves:
		_note(op, Tx.t("Operation “%s”: %s launches a frontal infantry assault on %s") % [Tx.t(op["name"]), w._fname(op["faction"]), w.regions[op["target"]]["name"]], true)
	return true

func postpone(id: String, turns := 2) -> bool:
	var op := find(id)
	if op.is_empty() or op["stage"] == "assault":
		return false
	op["stage"] = "prep"
	op["ask"] = ""
	op["due"] = maxi(int(op["due"]), w.turn) + turns
	op["postponed"] = int(op["postponed"]) + 1
	_note(op, Tx.t("%s postpones operation “%s”") % [w._fname(op["faction"]), Tx.t(op["name"])])
	return true

func cancel(id: String, reason := "") -> bool:
	## Called off: the armies are free again and most of the stores go back.
	var op := find(id)
	if op.is_empty():
		return false
	w.factions[op["faction"]]["stock"]["supply"] = float(w.factions[op["faction"]]["stock"]["supply"]) + 0.7 * float(op["stores"])
	_close(op, "cancelled", Tx.t("%s calls off operation “%s”%s") % [w._fname(op["faction"]), Tx.t(op["name"]), (": " + reason) if reason != "" else ""])
	return true

func resume(id: String) -> void:
	## The player's answer "carry on as planned".
	var op := find(id)
	if not op.is_empty():
		op["ask"] = ""

func _close(op: Dictionary, result: String, text: String) -> void:
	_note(op, text, op["stage"] == "assault")
	w.offensives.erase(op)
	if op["plan"] == HASTY:
		return
	w.factions[op["faction"]]["offensive_next"] = w.turn + int(doctrine(op["faction"])["pause"])
	w.offensives_done.append({"id": op["id"], "name": op["name"], "faction": op["faction"], "enemy": op["enemy"], "target": op["target"], "plan": op["plan"],
		"result": result, "start": op["start"], "turn": w.turn, "log": op.get("log", []), "armies": op["armies"].duplicate(), "commander": op["commander"],
		"staging": op["staging"], "depot": op["depot"], "ready0": op.get("ready0", 0.0), "seen0": op.get("seen0", 0.0), "damage": op["damage"],
		"debrief": "open" if _is_player(op["faction"]) else "", "own_loss": op["own_loss"], "enemy_loss": op["enemy_loss"],
		"known": op["intel"].keys().filter(func(e): return seen_by(op, e) >= SEEN or op["stage"] == "assault")})
	if w.offensives_done.size() > KEEP_DONE:
		w.offensives_done.pop_front()

func _note(op: Dictionary, text: String, open := false) -> void:
	## open: everyone sees it; otherwise only the country itself and the enemies who have noticed (field "known").
	var who := [op["faction"]]
	for e in op["intel"]:
		if seen_by(op, e) >= SEEN:
			who.append(e)
	sim.field.record(op, "info", text)
	w.note("offensive", text, {"faction": op["faction"], "op": op["id"], "region": op["target"], "target": op["enemy"], "open": open, "known": who})

func _found(op: Dictionary, finder: String, text: String) -> void:
	## What one country's reconnaissance has learned is told to that country alone.
	w.note("offensive", text, {"faction": op["faction"], "op": op["id"], "region": op["target"], "target": op["enemy"], "open": false, "known": [finder]})

static func visible_to(e: Dictionary, f: String) -> bool:
	return bool(e.get("open", true)) or f == "" or f in e.get("known", [])

# ------------------------------------------------------------------ turn: orders, battles

func before_moves() -> void:
	## After everyone's orders: the committed armies gather, or attack.
	for op in w.offensives.duplicate():
		var f: String = op["faction"]
		if op["plan"] == HASTY:
			_strike_out(op)
			continue
		sim.field.before_moves(op)
		var waves: bool = op["plan"] == "waves"
		for id in op["armies"].duplicate():
			if not w.armies.has(id):
				op["armies"].erase(id)
				continue
			var a: Dictionary = w.armies[id]
			var to: String = a.get("move_to", "")
			if to != "" and to != a["region"] and to != op["target"] and not _borders(to, op["target"]):
				op["armies"].erase(id)     # the player sent it elsewhere: it leaves the operation
				continue
			if op["stage"] != "assault":
				if to == op["target"]:
					a["move_to"] = ""
				if to == "" and not (_borders(a["region"], op["target"]) and w.regions[a["region"]]["owner"] == f):
					sim.order_move(id, w.week_march(a["region"], op["staging"], f))
				continue
			if sim.field.holds_fire(op):
				if a["region"] != op["target"] and to == op["target"]:
					a["move_to"] = ""
				continue
			if waves and float(a["org"]) >= WAVE_MIN_ORG:
				_feed(a)
				a["org"] = maxf(float(a["org"]), sim.MIN_ATTACK_ORG)
			if a["region"] == op["target"]:
				a["move_to"] = ""
			elif _borders(a["region"], op["target"]):
				if float(a["org"]) >= sim.MIN_ATTACK_ORG:
					sim.order_move(id, op["target"])
			elif to == "":
				sim.order_move(id, w.week_march(a["region"], op["staging"], f))

func _strike_out(op: Dictionary) -> void:
	## A blow off the march: everybody who can goes in; who is in already fights on.
	var going := false
	for a in _troops(op):
		if a["region"] == op["target"]:
			a["move_to"] = ""
			continue
		if float(a["org"]) < sim.MIN_ATTACK_ORG or int(op["assault_turns"]) > 0:
			continue
		if _borders(a["region"], op["target"]):
			going = sim.order_move(a["id"], op["target"]) or going
		else:
			going = sim.order_land(a["id"], op["target"]) or going
	if going:
		_note(op, Tx.t("%s attacks %s off the march") % [w._fname(op["faction"]), w.regions[op["target"]]["name"]], true)

func _feed(a: Dictionary) -> void:
	## Fresh men, no vehicles, straight into the next wave.
	sim.machines.fill(a, ceili(WAVE_FEED * sim.Machines.establishment(a)), false)

func tag_battle(b: Dictionary) -> void:
	## make_battle(): which operation the attack belongs to, and the attacker's power factor.
	b["weather"] = sim.weather.at(b["region"])
	var f: String = b["attacker"]
	var op := op_on(f, b["region"]) if f != "" else {}
	if op.is_empty() or op["stage"] != "assault" or not b["attackers"].any(func(id): return id in op["armies"]):
		var k := _weather_factor(b["attackers"], b["weather"])
		if f != "" and w.regions[b["region"]]["owner"] != f and int(b["dug"]) > 0 and needs_plan(f, b["region"]):
			k *= UNPLANNED
		b["factor"] = k
		return
	if op["plan"] == HASTY:         # an ordinary attack in everything but its book-keeping: no stores, no orders of the week, no storm of dug-in lines
		b["hasty"] = op["id"]
		b["factor"] = _factor(op, 0.0, b["weather"])
		return
	b["op"] = op["id"]
	b["waves"] = op["plan"] == "waves"
	b["loss_mult"] = float(PLANS[op["plan"]]["loss"])
	b["factor"] = _factor(op, float(op.get("ready0", readiness(op))), b["weather"])

func _weather_factor(armies: Array, kind: String) -> float:
	var v := armour_share(armies)
	var k: Dictionary = sim.weather.KINDS[kind]
	return float(k["attack"]) * (1.0 - v) + float(k["armour"]) * v

func _factor(op: Dictionary, ready: float, kind: String) -> float:
	## Attack power of an operation: about 0.8 thrown together, 1.0 solid, up to 1.5 well prepared and unseen.
	if op["plan"] == HASTY:
		return _weather_factor(op["armies"], kind) * (UNPLANNED if sim.dug(op["target"]) > 0 and needs_plan(op["faction"], op["target"]) else 1.0)
	if op["plan"] == "waves":
		return 1.05 * (0.5 + 0.5 * float(sim.weather.KINDS[kind]["attack"])) * (1.0 - 0.6 * armour_share(op["armies"]))
	var k := 1.0
	for t in terms(op, ready):
		k += float(t[1])
	if op["plan"] == "infiltration" and kind == "fog":
		k += 0.12
	if float(op.get("stores", 0.0)) < 0.1 * float(op.get("stores_need", 1.0)):
		k *= 0.8                                                         # shells have run out
	return clampf(k * _weather_factor(op["armies"], kind), 0.55, 1.5)

func terms(op: Dictionary, ready: float) -> Array:
	## What the attack power is made of: [[label, share added], ...].
	var p: Dictionary = PLANS[op["plan"]]
	var out := [["Preparation", 0.40 * ready / 100.0 - 0.22],
		["Plan", float(p["attack"]) + minf(0.15, float(p["armour"]) * armour_share(op["armies"]))],
		["Mapped target", 0.08 * float(op.get("recon", 0.0))]]
	if int(op.get("assaults", 0)) == 0:
		var enemy: String = w.regions[op["target"]]["owner"]
		out.append(["Surprise", 0.12 * (1.0 - float(op["intel"].get(enemy, 0.0)) / 100.0)])      # on the first day only
	return out

func reasons(op: Dictionary, ready: float, kind: String) -> Array:
	## For the staff's estimate: every factor for and against the attack, [[label, share], ...], zeros left out.
	var out := []
	if op["plan"] == HASTY:
		if sim.dug(op["target"]) > 0 and needs_plan(op["faction"], op["target"]):
			out.append(["No preparation", UNPLANNED - 1.0])
		out.append(["Weather: %s" % sim.weather.KINDS[kind]["name"], _weather_factor(op["armies"], kind) - 1.0])
	elif op["plan"] == "waves":
		out.append(["Armour stays behind", -0.6 * armour_share(op["armies"])])
	else:
		out = terms(op, ready)
		if op["plan"] == "infiltration" and kind == "fog":
			out.append(["Fog", 0.12])
		if float(op.get("stores", 0.0)) < 0.1 * float(op.get("stores_need", 1.0)):
			out.append(["Shells have run out", -0.2])
		out.append(["Weather: %s" % sim.weather.KINDS[kind]["name"], _weather_factor(op["armies"], kind) - 1.0])
	if op.has("stage"):
		out.append(["Orders and incidents", float(sim.field.order_of(op)["factor"]) + float(op.get("boost", 0.0))])
	var g := 0.0
	var p := 0.0
	for a in _troops(op):
		g += w.army_power(a) * sim.nation.general_factor(a, true)
		p += w.army_power(a)
	out.append(["Generals", g / p - 1.0 if p > 0.0 else 0.0])
	out.append(["Winter", _season(op) - 1.0])
	var ground: float = sim.cover(w.regions[op["target"]]["terrain"])
	out.append(["Ground", 1.0 / ground - 1.0])
	out.append(["Trenches and city", ground / sim.cover_at(op["target"]) - 1.0])
	return out.filter(func(x): return absf(float(x[1])) >= 0.01)

func estimate(op: Dictionary) -> Dictionary:
	## The odds of an operation under way, if it struck this week.
	var kind: String = sim.weather.at(op["target"])
	var ready: float = float(op.get("ready0", 0.0)) if op["stage"] == "assault" else readiness(op)
	var att := 0.0
	for a in _troops(op):
		att += w.army_power(a) * sim.nation.general_factor(a, true)
	att *= _factor(op, ready, kind) + float(sim.field.order_of(op)["factor"]) + float(op.get("boost", 0.0))
	att *= _season(op)
	var ratio := att / maxf(_defence(op["target"], op["faction"]), 0.1)
	return {"ratio": ratio, "odds": _odds(att, op["target"], op["faction"], 0.0), "reasons": reasons(op, ready, kind)}

func _odds(att: float, target: String, f: String, seen: float) -> float:
	## The same count as on the card before the battle (gc_showdown.powers), and the reserve they can bring up while we prepare: the
	## strongest army next to the target, the surer the more they have noticed. Measured: a target with 11 of strength met us with 36.
	var here: Array = w.armies_in(target).filter(func(a): return w.at_war(a["faction"], f)).map(func(a): return a["id"])
	var def: float = sim.side_power(here)
	var near := 0.0
	for n in w.around(target, w.regions[target]["owner"]):
		for a in w.armies_in(n):
			if w.at_war(a["faction"], f):
				near = maxf(near, sim.side_power([a["id"]]))
	if seen > 0.0:
		def += near * clampf(0.4 + seen / 100.0, 0.0, 1.0)
	def *= sim.cover_at(target)
	return sim.showdown.chance(att / maxf(maxf(def, sim.guard_at(target)), 0.1))

func on_battle(b: Dictionary) -> void:
	## Before losses are applied: the operation's book-keeping.
	var op := find(str(b.get("op", b.get("hasty", ""))))
	if op.is_empty():
		return
	op["assaults"] = int(op["assaults"]) + 1
	op["stores"] = maxf(0.0, float(op["stores"]) - 0.25 * float(op["stores_need"]))
	var was := [float(op["own_loss"]), float(op["enemy_loss"])]
	for pair in [["attackers", "attacker_loss", "own_loss"], ["defenders", "defender_loss", "enemy_loss"]]:
		for id in b[pair[0]]:
			if w.armies.has(id):
				op[pair[2]] = float(op[pair[2]]) + w.army_power(w.armies[id]) * float(b[pair[1]])
	sim.field.on_battle(b, op, float(op["own_loss"]) - was[0], float(op["enemy_loss"]) - was[1])
	if b["winner"] != op["faction"]:
		op["failed"] = int(op["failed"]) + 1
	if b.get("waves", false):
		sim.nation._news(op["faction"], -1.0)
		# The waves drown the trenches they cannot take: the line wears down.
		var r: Dictionary = w.regions[op["target"]]
		r["dug_t"] = maxi(0, int(r.get("dug_t", 0)) - 1)
		for id in b["defenders"]:
			if w.armies.has(id):
				w.armies[id]["org"] = maxf(0.0, float(w.armies[id]["org"]) - 0.05)

func siege_cut(f: String, region: String) -> int:
	## A well-prepared operation breaks into the defences faster.
	var op := op_on(f, region)
	return 1 if not op.is_empty() and op["stage"] == "assault" and not op["plan"] in ["waves", HASTY] and float(op.get("ready0", 0.0)) >= 85.0 else 0

# ------------------------------------------------------------------ strikes on preparations

func cover_at(region: String) -> float:
	var c := 0.0
	for op in w.offensives:
		if region in [op["staging"], op["depot"]]:
			c = maxf(c, float(op["cover"]))
	return c

func _gathered(op: Dictionary, region: String) -> bool:
	return op["stage"] != "assault" and _troops(op).any(func(a): return a["region"] == region)

func strike_worth(f: String, region: String) -> float:
	## Multiplier on a target's worth for f, from what f knows about preparations there.
	var k := 1.0
	for op in w.offensives:
		if op["stage"] == "assault" or not w.at_war(f, op["faction"]):
			continue
		var x := seen_by(op, f)
		if x >= SEEN and region == op["staging"]:
			k = maxf(k, 2.0)
		if x >= AIM and region == op["depot"]:
			k = maxf(k, 3.0)
	return k

func strike_focus(f: String) -> float:
	## Chance the AI strikes this week when it sees a preparation; 0 when it sees none.
	for op in w.offensives:
		if op["stage"] != "assault" and w.at_war(f, op["faction"]) and seen_by(op, f) >= SEEN:
			return float(doctrine(f)["focus"])
	return 0.0

func on_strike(f: String, region: String, weapon: Dictionary, power: float) -> Dictionary:
	## A strike that got through. Returns {"set_back": %, "burnt": supply, "text"}: text only when f may know.
	var out := {"set_back": 0.0, "burnt": 0.0, "text": ""}
	for op in w.offensives:
		if not w.at_war(f, op["faction"]) or op["stage"] == "assault":
			continue
		var hit := 0.0
		if region == op["depot"] and region != op["staging"]:
			var burnt := minf(float(op["stores"]), 1.5 * float(weapon["stores"]) * power)
			op["stores"] = float(op["stores"]) - burnt
			op["jam"] = 1
			out["burnt"] += burnt
			hit = 0.12 * float(weapon["stores"]) * power
		elif _gathered(op, region):
			var burnt2 := minf(float(op["stores"]), 0.4 * float(weapon["stores"]) * power)
			op["stores"] = float(op["stores"]) - burnt2
			out["burnt"] += burnt2
			hit = 130.0 * float(weapon["loss"]) * power
			# Troops packed for an attack suffer more than the same troops in their trenches.
			for a in _troops(op):
				if a["region"] == region:
					sim._apply_loss([a["id"]], 0.4 * float(weapon["loss"]) * power)
		if hit <= 0.0:
			continue
		hit = minf(hit, float(op["prep"]))
		op["prep"] = float(op["prep"]) - hit
		op["damage"] = float(op["damage"]) + hit
		out["set_back"] += hit
		sim.field.record(op, "bad", Words.pick("Противник ударил по району сосредоточения (%s), подготовка наступления задержана", "The enemy struck the staging area (%s), and preparations for the offensive have been delayed") % w.regions[region]["name"])
		if seen_by(op, f) >= SEEN:
			out["text"] = Words.pick(", подготовка наступления задержана", ", preparations for the offensive have been delayed")
	return out

# ------------------------------------------------------------------ end of turn

func _detect_gain(op: Dictionary, e: String) -> float:
	var size := 0
	for id in op["armies"]:
		if w.armies.has(id):
			size += w.army_size(w.armies[id])
	var k := DETECT * float(PLANS[op["plan"]]["detect"]) * intel_rating(e) * clampf(size / 30.0, 0.7, 1.4)
	return k * sim.weather.effect(op["staging"], "detect") / (float(doctrine(op["faction"])["secrecy"]) * (1.0 + float(op["hidden"])))

func _is_player(f: String) -> bool:
	return not w.factions[f].get("ai", true)

func end_turn() -> void:
	for op in w.offensives.duplicate():
		if not (op in w.offensives):
			continue
		op["armies"] = op["armies"].filter(func(id): return w.armies.has(id))
		var f: String = op["faction"]
		var target: Dictionary = w.regions[op["target"]]
		if not w.factions[f]["alive"]:
			w.offensives.erase(op)
			continue
		if target["owner"] == f or (op["stage"] == "assault" and w.allied(f, target["owner"])) or (op["stage"] == "assault" and str(target.get("core", "")) == target["owner"] and not w.at_war(f, target["owner"])):
			if op["plan"] == HASTY:
				_close(op, "success", Tx.t("%s is taken by an attack off the march") % target["name"])
				continue
			sim.wake(op["target"], op["faction"], op["enemy"], power_of(op))
			_close(op, "success", Tx.t("Operation “%s” succeeds: %s is taken") % [Tx.t(op["name"]), target["name"]])
			continue
		if not w.at_war(f, target["owner"]):
			cancel(op["id"], Tx.t("the war is over"))
			continue
		if op["armies"].is_empty():
			_close(op, "failed", Tx.t("Operation “%s” is over: its troops are gone") % Tx.t(op["name"]))
			continue
		op["enemy"] = target["owner"]
		if op["stage"] == "assault":
			_assault_turn(op)
		else:
			_prep_turn(op)

func _prep_turn(op: Dictionary) -> void:
	var f: String = op["faction"]
	if w.regions[op["staging"]]["owner"] != f or not _borders(op["staging"], op["target"]):
		var place := _staging(f, op["target"], op["armies"])
		if place == "":           # the report still has to say where they stood
			cancel(op["id"], Tx.t("the staging area is lost"))
			return
		op["staging"] = place
	if w.regions[op["depot"]]["owner"] != f:
		op["depot"] = _depot(f, op["staging"])
		op["stores"] = 0.5 * float(op["stores"])
	if general(f, str(op["commander"])) == null:
		op["commander"] = _commander(f, op["armies"])
	# Supplies roll to the depot; nothing gets through the week after a hit.
	if int(op["jam"]) <= 0:
		var st: Dictionary = w.factions[f]["stock"]
		var want := minf(float(op["stores_need"]) / maxf(1.0, int(op["turns"])), float(op["stores_need"]) - float(op["stores"]))
		var got: float = clampf(float(st["supply"]), 0.0, maxf(want, 0.0)) * (0.3 + 0.7 * sim.logistics.region_share(op["depot"]))   # as the roads allow
		st["supply"] = float(st["supply"]) - got
		op["stores"] = float(op["stores"]) + got
	op["prep"] = minf(MAX_READY, float(op["prep"]) + PREP_STEP * prep_speed(op))
	op["jam"] = maxi(0, int(op["jam"]) - 1)
	_detection(op)
	_decide(op)
	if op in w.offensives and op["stage"] == "prep" and w.turn + 1 < int(op["due"]):
		sim.field.roll_incident(op)

func _detection(op: Dictionary) -> void:
	for e in w.enemies_of(op["faction"]):
		if not sim.nation.active(e):
			continue
		_seed(op["id"], "seen|" + e)
		var old := seen_by(op, e)
		var now := minf(100.0, old + _detect_gain(op, e) * rng.randf_range(0.5, 1.5))
		op["intel"][e] = now
		if old < SEEN and now >= SEEN:
			_found(op, e, Tx.t("Reconnaissance reports that %s is gathering troops in %s") % [w._fname(op["faction"]), w.regions[op["staging"]]["name"]])
		elif old < AIM and now >= AIM:
			_found(op, e, Tx.t("Reconnaissance reports that %s is preparing an attack on %s") % [w._fname(op["faction"]), w.regions[shown_target(op, e)]["name"]])
		# An AI defender that knows the target digs faster there.
		var t := shown_target(op, e)
		if t != "" and not _is_player(e) and w.regions[t]["owner"] == e:
			w.regions[t]["dug_t"] = mini(sim.DUG_EVERY * sim.DUG_MAX, int(w.regions[t].get("dug_t", 0)) + 1)

func advice(op: Dictionary) -> String:
	## What the command of this country and this commander would do with the operation as it stands.
	var d := doctrine(op["faction"])
	var ready := readiness(op)
	var p := persistence(op)
	if op["stage"] == "assault":
		if int(op["failed"]) >= int(d["tries"]) or power_of(op) < 0.45 * float(op["power0"]):
			return "cancel"
		if int(op["failed"]) >= 2 and op["plan"] != "waves" and float(d["meat"]) >= 0.5:
			return "waves"
		return "go"
	var broken: bool = float(op["damage"]) >= 30.0 and ready < float(d["need"])
	if w.turn < int(op["due"]) and not (broken and p < 0.5 and float(op["damage"]) >= 45.0):
		return "wait"
	if ready >= float(d["need"]) or op["plan"] == "waves":
		return "go"
	if p >= 1.0:
		return "waves" if float(d["meat"]) >= 0.5 else "go"
	if int(op["postponed"]) < 2 and not broken:
		return "postpone"
	_seed(op["id"], "persist")
	if rng.randf() >= p:
		return "cancel"
	return "waves" if rng.randf() < float(d["meat"]) else "go"

func _decide(op: Dictionary) -> void:
	var what := advice(op)
	if _is_player(op["faction"]):
		var why := ""
		if float(op["damage"]) - float(op["asked"]) >= 15.0:
			why = "damage"
			op["asked"] = op["damage"]
		elif w.turn >= int(op["due"]) and not (bool(op["auto"]) and what == "go"):
			why = "ready"
		if why != "" and str(op["ask"]) == "":
			op["ask"] = why
			op["ask_turn"] = w.turn
			if w.turn >= int(op["due"]):
				op["stage"] = "ready"
			return
		if str(op["ask"]) != "" and w.turn - int(op["ask_turn"]) < PATIENCE:
			return
		if str(op["ask"]) == "incident":
			sim.field.answer(op["id"], 0)     # nobody answered: the staff takes the first way out
		if what in ["waves", "wait"]:
			what = "go" if w.turn >= int(op["due"]) and what == "waves" else "wait"    # waves only on the player's own word
	match what:
		"go":
			launch(op["id"])
		"waves":
			launch(op["id"], true)
		"postpone":
			postpone(op["id"], 1)
		"cancel":
			cancel(op["id"], Tx.t("the preparations are wrecked") if float(op["damage"]) >= 20.0 else Tx.t("the troops are not ready"))
		_:
			op["ask"] = ""

func _assault_turn(op: Dictionary) -> void:
	op["assault_turns"] = int(op["assault_turns"]) + 1
	for e in w.enemies_of(op["faction"]):
		op["intel"][e] = 100.0
	if op["plan"] == HASTY:       # one blow: beaten off, the armies are free again
		if not _troops(op).any(func(a): return a["region"] == op["target"]):
			_close(op, "failed", (Tx.t("The attack off the march on %s has been beaten off") if int(op["assaults"]) > 0 else Tx.t("The attack on %s did not take place: the troops could not advance")) % w.regions[op["target"]]["name"])
		return
	if _is_player(op["faction"]):
		_assault_player(op)
		return
	if _troops(op).any(func(a): return a["region"] == op["target"]):
		return     # they are in, taking the place block by block
	var what := advice(op)
	if int(op["assault_turns"]) >= ASSAULT_TURNS:
		what = "cancel"
	if what == "waves":
		launch(op["id"], true)
	elif what == "cancel":
		_run_down(op)

func _run_down(op: Dictionary) -> void:
	_close(op, "failed", Tx.t("Operation “%s” has been halted without taking its target: %s") % [Tx.t(op["name"]), w.regions[op["target"]]["name"]])

func _assault_player(op: Dictionary) -> void:
	## The player leads the assault: a card every week, or only after a repulse when the commander runs it.
	sim.field.week_over(op)
	if str(op["ask"]) != "" and w.turn - int(op["ask_turn"]) < PATIENCE:
		return
	if str(op["ask"]) == "incident":
		sim.field.answer(op["id"], 0)
	var inside: bool = _troops(op).any(func(a): return a["region"] == op["target"])
	# The staff ends it only when the player has left its question unanswered.
	if int(op["assault_turns"]) >= ASSAULT_TURNS or (str(op["ask"]) == "failed" and not inside and advice(op) == "cancel"):
		_run_down(op)
		return
	op["ask"] = ""
	if int(op["failed"]) > int(op.get("asked_failed", 0)) and not inside:
		op["asked_failed"] = op["failed"]
		op["ask"] = "failed"
	else:
		sim.field.roll_incident(op)
		if str(op["ask"]) == "" and not bool(op.get("delegate", false)):
			op["ask"] = "week"
	op["ask_turn"] = w.turn
