extends RefCounted
## Politics of a country at war. What the government decides changes how its army fights:
##   COURSES    five lines of policy, each with two sides and a middle (0). They last until changed.
##   promises   "we will take Warsaw by October": a public word that a battle has to make good
##   dilemmas   cards for the player after what happened at the front (politics.json next to the scenario, shown by gc_events)
## Everything ends in one sum per country, sum(fd, key): courses plus temporary effects. Its readers:
##   gc_offensive.doctrine   persist, need, meat, tries, intel, secrecy (added to the country's numbers)
##   gc_offensive.prep_speed prep          gc_logistics.params   repair, capacity, reach (added)
##   gc_battle_state         b_squads, b_armour, b_guns (the troops on the Defilade battlefield)
##   gc_sim._apply_loss      losses (men and vehicles lost in battle and operations)
##   gc_nation               grief (how hard bad news hits), men, works (income shares)
##   gc_sim                  aid (share of allied aid)          here  stability (points a week)
## The AI only turns the same courses by simple rules with numbers per country ("ai" in politics.json).
## State in factions[f]: courses {line: -1|0|1}, course_turn {line: turn}, course_next, pol_mods [{key, add, until, why}],
## promise {region, due}, promise_next, pol_next, pol_seen {dilemma: turn}.

const Tx := preload("gc_text.gd")
const Lang := preload("gc_lang.gd")
const Words := preload("gc_staff_words.gd")
const COURSES := {
	"lives": {"name": "Attitude to losses", "options": {
		-1: {"name": "Spare the men", "text": "A commander may stop an attack if losses are too heavy. The families of the dead are told how the battle went.",
			"fx": {"persist": -0.25, "meat": -1.0, "need": 8.0, "losses": -0.2, "b_squads": -0.05, "grief": -0.25, "aid": 0.05}},
		0: {"name": "As the war goes", "text": "Every commander decides for himself.", "fx": {}},
		1: {"name": "At any cost", "text": "An attack once begun continues until an order comes from above, even with heavy losses.",
			"fx": {"persist": 0.4, "meat": 0.5, "need": -8.0, "tries": 1.0, "prep": 0.15, "b_squads": 0.15, "losses": 0.1, "grief": 0.35, "aid": -0.08, "stability": -0.15}}}},
	"call": {"name": "Who goes to war", "options": {
		-1: {"name": "Volunteers", "text": "Only volunteers are taken into the army. There are fewer replacements, and less discontent at home.",
			"fx": {"men": -0.3, "b_squads": -0.05, "works": 0.06, "stability": 0.25, "grief": -0.1}},
		0: {"name": "Conscription", "text": "The usual call-up.", "fx": {}},
		1: {"name": "General mobilisation", "text": "Almost everyone fit for service is called up. The companies have enough men, but the factories are short of workers.",
			"fx": {"men": 0.35, "b_squads": 0.2, "works": -0.03, "stability": -0.35, "grief": 0.1}}}},
	"works": {"name": "What the factories make", "options": {
		-1: {"name": "Armour", "text": "The factories give priority to tanks and armoured vehicles. Fewer shells are produced.",
			"fx": {"b_armour": 0.3, "b_guns": -0.25, "prep": -0.05}},
		0: {"name": "A bit of everything", "text": "The orders are spread evenly.", "fx": {}},
		1: {"name": "Guns and shells", "text": "The factories give priority to guns, shells and observation aircraft. Tank repairs are put off.",
			"fx": {"b_guns": 0.3, "b_armour": -0.25, "intel": 0.08}}}},
	"word": {"name": "What people may know", "options": {
		-1: {"name": "A free press", "text": "War correspondents work at the front. The allies trust our reports, but the enemy also learns from them.",
			"fx": {"aid": 0.2, "secrecy": -0.15, "grief": 0.2, "stability": 0.1}},
		0: {"name": "Military censorship", "text": "No maps, no names, the rest may be written.", "fx": {}},
		1: {"name": "Official statements only", "text": "Newspapers, radio and newsreels carry only official statements. Losses are not mentioned, and the allies demand explanations.",
			"fx": {"secrecy": 0.2, "grief": -0.3, "aid": -0.12, "stability": -0.1}}}},
	"friends": {"name": "Whom the staff listens to", "options": {
		-1: {"name": "With the allies", "text": "The allies share their intelligence and send military missions. They may ask us to stop an operation that is failing.",
			"fx": {"aid": 0.2, "intel": 0.2, "persist": -0.15, "need": 4.0, "prep": -0.05}},
		0: {"name": "Allies are informed", "text": "They learn about the attack a day before.", "fx": {}},
		1: {"name": "Our own way", "text": "Nobody is asked and nobody is warned.",
			"fx": {"aid": -0.12, "secrecy": 0.15, "persist": 0.15, "prep": 0.2}}}},
}
## key -> [text, unit, +1 when more is better, -1 when less is better, 0 when it depends]
const KEYS := {
	"b_squads": ["squads in battle", "%", 1], "b_armour": ["armour in battle", "%", 1], "b_guns": ["artillery in battle", "%", 1],
	"aid": ["allied aid", "%", 1], "men": ["new recruits", "%", 1], "works": ["supply income", "%", 1],
	"prep": ["speed of preparing operations", "%", 1], "intel": ["reconnaissance", "%", 1], "secrecy": ["secrecy of our plans", "%", 1],
	"losses": ["losses in battle", "%", -1],
	"grief": ["pain of losses at home", "%", -1], "stability": ["stability a week", ".", 1],
	"persist": ["commanders go on at any price", "%", 0], "meat": ["use of frontal assaults", "%", -1],
	"need": ["readiness wanted before an attack", "", 0], "tries": ["assaults before giving up", "", 0],
	"repair": ["repair of roads", "%", 1], "capacity": ["capacity of roads", "%", 1], "reach": ["price of distance", "%", -1]}
const CHANGE_EVERY := 3       # weeks between two changes of course
const CHANGE_LOCK := 8        # weeks a course must hold
const CHANGE_COST := 2.0      # stability per step
const PROMISE_WEEKS := [4, 8, 12]
const PROMISE_START := 4.0
const PROMISE_KEPT := {"war_support": 8.0, "stability": 4.0}
const PROMISE_BROKEN := {"war_support": -10.0, "stability": -6.0}
const PROMISE_AID := 0.2
const PROMISE_AFTER := 8
const FIRST_DILEMMA := 3
const DILEMMA_EVERY := [4, 6]
const DILEMMA_REPEAT := 26
const AI_EVERY := 6
const AI := {"mercy": 0.0, "zeal": 101.0, "call_men": 600.0, "call_stability": 45.0, "word": 0, "works": 0, "friends": 0}

var w = null
var sim = null
var dilemmas := []
var rng := RandomNumberGenerator.new()
var _book := {}

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	var path: String = str(w.data_dir).path_join("politics.json")
	if w.data_dir != "" and FileAccess.file_exists(path):
		var d = w.read_json(path)
		if d is Dictionary:
			_book = d.get("ai", {})
			dilemmas = d.get("dilemmas", [])
	for e in dilemmas:      # shown and answered by the event cards; never fired by gc_events itself
		e["chain_only"] = true
		e["country"] = "ANY"
		e["style"] = "country"
		sim.events.events[str(e["id"])] = e

# ------------------------------------------------------------------ what it all adds up to

static func sum(fd: Dictionary, key: String) -> float:
	var s := 0.0
	var c: Dictionary = fd.get("courses", {})
	for line in c:
		s += float(COURSES[line]["options"][int(c[line])]["fx"].get(key, 0.0))
	for m in fd.get("pol_mods", []):
		if m["key"] == key:
			s += float(m["add"])
	return s + float(fd.get("ally_fx", {}).get(key, 0.0)) + float(fd.get("home_fx", {}).get(key, 0.0))      # gc_allies, gc_home

static func quiet(fd: Dictionary) -> bool:
	## No politics at all: readers may skip the sums.
	return not fd.has("courses") and not fd.has("pol_mods") and fd.get("home_fx", {}).is_empty() and fd.get("ally_fx", {}).is_empty()

static func mult(fd: Dictionary, key: String, low := 0.2) -> float:
	return 1.0 if quiet(fd) else maxf(low, 1.0 + sum(fd, key))

func active(f: String) -> bool:
	return sim.nation.active(f) and w.factions[f]["alive"]

func _is_player(f: String) -> bool:
	return w.factions.has(f) and not w.factions[f].get("ai", true)

func add_mod(f: String, key: String, add: float, turns: int, why := "") -> void:
	if not w.factions.has(f) or not KEYS.has(key):
		return
	if not w.factions[f].has("pol_mods"):
		w.factions[f]["pol_mods"] = []
	w.factions[f]["pol_mods"].append({"key": key, "add": add, "until": w.turn + turns, "why": why})

static func fx_text(key: String, add: float) -> String:
	var k: Array = KEYS[key]
	var v := "%+d%%" % int(round(add * 100)) if k[1] == "%" else ("%+.2f" % add if k[1] == "." else "%+d" % int(add))
	return "%s %s" % [v.replace("-", "−"), Tx.t(k[0])]

static func fx_good(key: String, add: float) -> int:
	return int(signf(add)) * int(KEYS[key][2])

# ------------------------------------------------------------------ courses

func course(f: String, line: String) -> int:
	return int(w.factions[f].get("courses", {}).get(line, 0))

func can_set(f: String, line: String, to: int) -> Dictionary:
	if not active(f) or not COURSES.has(line) or not COURSES[line]["options"].has(to):
		return {"ok": false, "text": Tx.t("No politics for this faction")}
	if course(f, line) == to:
		return {"ok": false, "text": Tx.t("This is our course now")}
	var fd: Dictionary = w.factions[f]
	var left: int = int(fd.get("course_turn", {}).get(line, -99)) + CHANGE_LOCK - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("Decided not long ago: can be changed in %d weeks") % left)}
	left = int(fd.get("course_next", -99)) - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("The government can take the next big decision in %d weeks") % left)}
	var l: Dictionary = sim.home.law(f, line, to)
	return {"ok": true, "text": ("" if l.is_empty() else l["text"] + " ") + Tx.one(Words.pick("Перемена не всем понравится. Передумать можно будет через %d нед.", "Not everybody will like the change. It can be undone in %d weeks.") % CHANGE_LOCK)}

func set_course(f: String, line: String, to: int, free := false) -> Dictionary:
	## free: decided on a card or by the scenario, without waiting and without its price.
	var chk := can_set(f, line, to)
	if not chk["ok"] and not (free and active(f) and COURSES.has(line) and course(f, line) != to):
		return chk
	var fd: Dictionary = w.factions[f]
	if not free:
		fd["stability"] = clampf(float(fd["stability"]) - CHANGE_COST * absi(to - course(f, line)), 0.0, 100.0)
		fd["course_next"] = w.turn + CHANGE_EVERY
		sim.home.passed(f, line, to)
	for k in ["courses", "course_turn"]:
		if not fd.has(k):
			fd[k] = {}
	fd["courses"][line] = to
	fd["course_turn"][line] = w.turn
	var o: Dictionary = COURSES[line]["options"][to]
	var text: String = Tx.t("%s changes course: %s — %s") % [w._fname(f), Tx.t(COURSES[line]["name"]).to_lower(), Tx.t(o["name"]).to_lower()]
	w.note("politics", text, {"faction": f, "line": line, "to": to})
	return {"ok": true, "text": text}

# ------------------------------------------------------------------ public promises

func promise_of(f: String) -> Dictionary:
	return w.factions[f].get("promise", {})

func can_promise(f: String, region: String) -> Dictionary:
	if not active(f) or not w.regions.has(region):
		return {"ok": false, "text": Tx.t("No politics for this faction")}
	if not promise_of(f).is_empty():
		return {"ok": false, "text": Tx.t("One word is given already")}
	var left: int = int(w.factions[f].get("promise_next", -99)) - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("Nobody would believe a new promise yet: %d weeks") % left)}
	if not w.at_war(f, w.regions[region]["owner"]):
		return {"ok": false, "text": Tx.t("The enemy does not hold it")}
	return {"ok": true, "text": Words.pick("Глава государства выступит по телевидению и пообещает взять город к названному сроку. Если обещание будет выполнено, поддержка вырастет, а союзники увеличат помощь. При неудаче доверие к правительству снизится. О планах узнает и противник.", "The head of the government will speak on the radio and promise to take the city by the date named. If the promise is kept, support will grow and the allies will increase their aid. If it fails, trust in the government will fall. The enemy will learn of the plans too.")}

func promise(f: String, region: String, weeks: int) -> Dictionary:
	var chk := can_promise(f, region)
	if not chk["ok"]:
		return chk
	weeks = clampi(weeks, PROMISE_WEEKS[0], PROMISE_WEEKS[-1])
	w.factions[f]["promise"] = {"region": region, "due": w.turn + weeks}
	_stat(f, {"war_support": PROMISE_START})
	add_mod(f, "secrecy", -0.15, weeks, "promise")
	var text: String = Tx.one(Tx.t("%s promises in public: %s will be ours within %d weeks") % [w._fname(f), w.regions[region]["name"], weeks])
	w.note("politics", text, {"faction": f, "region": region})
	return {"ok": true, "text": text}

func _check_promise(f: String) -> void:
	var p := promise_of(f)
	if p.is_empty():
		return
	var r: Dictionary = w.regions[p["region"]]
	var kept: bool = r["owner"] == f or (r["owner"] != "" and w.allied(f, r["owner"]))
	if not kept and w.turn < int(p["due"]) and w.at_war(f, r["owner"]):
		return
	var fd: Dictionary = w.factions[f]
	fd.erase("promise")
	fd["promise_next"] = w.turn + PROMISE_AFTER
	if not kept and w.turn < int(p["due"]):
		return      # peace, or a third country took it: nobody asks any more
	_stat(f, PROMISE_KEPT if kept else PROMISE_BROKEN)
	sim.allies.happened(f, "kept" if kept else "broken")
	add_mod(f, "aid", PROMISE_AID if kept else -PROMISE_AID, 8, "promise")
	w.note("politics", (Tx.t("%s: the promise has been kept, and our troops have taken %s. Crowds celebrated in the streets of the cities.") if kept else Tx.t("%s: the promised date has passed, and the enemy still holds %s. The opposition and the allies demand explanations.")) \
		% [w._fname(f), r["name"]], {"faction": f, "region": p["region"]})

func _stat(f: String, d: Dictionary) -> void:
	for k in d:
		w.factions[f][k] = clampf(float(w.factions[f].get(k, 50.0)) + float(d[k]), 0.0, 100.0)

# ------------------------------------------------------------------ end of turn

func end_turn() -> void:
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if fd.has("pol_mods"):
			fd["pol_mods"] = fd["pol_mods"].filter(func(m): return int(m["until"]) > w.turn)
			if fd["pol_mods"].is_empty():
				fd.erase("pol_mods")
		if not active(f):
			continue
		if not quiet(fd):
			_stat(f, {"stability": sum(fd, "stability")})
		_check_promise(f)
		if _is_player(f):
			_dilemma(f)
		elif (w.turn + absi(hash(f))) % AI_EVERY == 0:
			_ai(f)

# ------------------------------------------------------------------ dilemmas for the player

func facts(f: String) -> Dictionary:
	## What is going on, in the words the cards ask for ("need" / "not" in politics.json).
	var fd: Dictionary = w.factions[f]
	var out := {"war": not w.enemies_of(f).is_empty(), "op": not sim.offensives.prepared_of(f).is_empty(), "failed": false, "success": false,
		"promise": not promise_of(f).is_empty(), "aid": float(fd.get("aid_last", 0.0)) > 20.0,
		"low_support": float(fd["war_support"]) < 45.0, "low_stability": float(fd["stability"]) < 45.0,
		"few_men": float(fd["stock"]["manpower"]) < 600.0,
		"hungry": w.armies_of(f).any(func(a): return float(a.get("sup", 1.0)) < 0.5)}
	var d := last_operation(f)
	if not d.is_empty():
		out["failed"] = d["result"] == "failed"
		out["success"] = d["result"] == "success"
	for line in COURSES:
		out["%s:%d" % [line, course(f, line)]] = true
	var h: Dictionary = sim.home.of(f)
	if not h.is_empty():
		out["tired"] = float(h["weary"]) >= 50.0
		out["protest"] = float(h["weary"]) >= sim.home.PROTEST
		out["weak_parliament"] = float(h["majority"]) < sim.home.VOTES
		out["voting"] = sim.home.voting(f)
	for a in sim.allies.of(f):
		out["friend:%s" % a] = sim.allies.trust(f, a) >= sim.allies.WARM
		out["cold:%s" % a] = sim.allies.trust(f, a) < 35.0
	return out

func last_operation(f: String) -> Dictionary:
	for i in range(w.offensives_done.size() - 1, -1, -1):
		var d: Dictionary = w.offensives_done[i]
		if d["faction"] == f and w.turn - int(d["turn"]) <= 3:
			return d
	return {}

func fitting(f: String) -> Array:
	var have := facts(f)
	var seen: Dictionary = w.factions[f].get("pol_seen", {})
	return dilemmas.filter(func(e): return w.turn - int(seen.get(e["id"], -999)) >= DILEMMA_REPEAT \
		and e.get("need", []).all(func(k): return have.get(k, false)) and not e.get("not", []).any(func(k): return have.get(k, false)))

func _dilemma(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	if not fd.has("pol_next"):
		fd["pol_next"] = w.turn + FIRST_DILEMMA
	if w.turn < int(fd["pol_next"]) or not w.player_events.is_empty() or w.enemies_of(f).is_empty():
		return
	var fit := fitting(f)
	if fit.is_empty():
		return
	# The more a card asks for, the closer it is to what has just happened.
	var most := 0
	for e in fit:
		most = maxi(most, int(e.get("weight", e.get("need", []).size())))
	fit = fit.filter(func(e): return int(e.get("weight", e.get("need", []).size())) >= most - 1)
	rng.seed = hash("%d|%d|%s|politics" % [w.seed, w.turn, f])
	var e: Dictionary = fit[rng.randi() % fit.size()]
	if not fd.has("pol_seen"):
		fd["pol_seen"] = {}
	fd["pol_seen"][e["id"]] = w.turn
	fd["pol_next"] = w.turn + rng.randi_range(DILEMMA_EVERY[0], DILEMMA_EVERY[1])
	sim.events.fire(e, f, str(fd["capital"]))

func effect(ef: Dictionary, f: String) -> void:
	## Effects of the cards: {"do": "politics", ...} in an event option (gc_events.effect).
	if not active(f):
		return
	if ef.has("key"):
		add_mod(f, str(ef["key"]), float(ef["add"]), int(ef.get("turns", 8)), "card")
	elif ef.has("line"):
		set_course(f, str(ef["line"]), int(ef["to"]), true)
	elif ef.has("promise"):
		var ops: Array = sim.offensives.prepared_of(f)
		if not ops.is_empty():
			promise(f, ops[0]["target"], int(ef["promise"]))
	elif ef.has("dismiss"):
		var g := blamed(f)
		if not g.is_empty():
			w.factions[f]["generals"].erase(g)
			for a in w.armies_of(f):
				if a.get("general", "") == g["id"]:
					a["general"] = ""
			sim.nation.assign_generals(f)
			w.note("general", Tx.t("%s dismisses general %s") % [w._fname(f), _gname(g)], {"faction": f})

func blamed(f: String) -> Dictionary:
	## The commander of the last operation, when he is still in the army.
	var gid := str(last_operation(f).get("commander", ""))
	for g in w.factions[f].get("generals", []):
		if g["id"] == gid:
			return g
	return {}

func _gname(g: Dictionary) -> String:
	return Lang.person(g)

func describe(ef: Dictionary, f: String) -> String:
	if ef.has("key"):
		return Tx.one(Tx.t("%s for %d weeks") % [fx_text(str(ef["key"]), float(ef["add"])), int(ef.get("turns", 8))])
	if ef.has("line"):
		var l: Dictionary = COURSES[str(ef["line"])]
		return Tx.t("new course: %s — %s") % [Tx.t(l["name"]).to_lower(), Tx.t(l["options"][int(ef["to"])]["name"]).to_lower()]
	if ef.has("promise"):
		var ops: Array = sim.offensives.prepared_of(f)
		return Tx.one(Tx.t("a public promise: %s within %d weeks") % [w.regions[ops[0]["target"]]["name"], int(ef["promise"])]) if not ops.is_empty() and can_promise(f, ops[0]["target"])["ok"] else ""
	if ef.has("dismiss"):
		var g := blamed(f)
		return Tx.t("general %s leaves the army") % _gname(g) if not g.is_empty() else ""
	return ""

# ------------------------------------------------------------------ the AI: the same courses, plain rules

func ai_numbers(f: String) -> Dictionary:
	var d: Dictionary = AI.duplicate()
	d.merge(_book.get("default", {}), true)
	d.merge(_book.get("regimes", {}).get(sim.diplomacy.regime_of(f), {}), true)
	d.merge(_book.get("countries", {}).get(f, {}), true)
	return d

func _ai(f: String) -> void:
	## At peace everything returns to the middle; at war each line follows one number of the country.
	var fd: Dictionary = w.factions[f]
	var want := {}
	if w.enemies_of(f).any(func(e): return sim.nation.active(e)):
		var n := ai_numbers(f)
		var ws := float(fd["war_support"])
		want["lives"] = 1 if ws >= float(n["zeal"]) else (-1 if ws < float(n["mercy"]) else 0)
		want["call"] = 1 if float(fd["stock"]["manpower"]) < float(n["call_men"]) and float(fd["stability"]) >= float(n["call_stability"]) else 0
		for line in ["word", "works", "friends"]:
			want[line] = int(n[line])
	elif quiet(fd):
		return
	for line in COURSES:
		if course(f, line) != int(want.get(line, 0)) and can_set(f, line, int(want.get(line, 0)))["ok"]:
			set_course(f, line, int(want.get(line, 0)))
			return
