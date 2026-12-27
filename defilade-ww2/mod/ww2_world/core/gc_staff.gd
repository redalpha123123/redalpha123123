extends RefCounted
## The General Staff: the Russian campaign played as the head of it (political satire; docs/design/09-general-staff.md).
##   hydra    the old chief stays: fifteen invented generals and ministers steal and pass a share up to the player,
##            who lies to the Kremlin, drags the war out, moves billions abroad and then talks the Kremlin into a freeze
##   reform   a new chief cleans the same hydra out, wins the army over and takes power; then the fork (goal):
##            "peace" stops the war, "europe" goes for all of Europe. The player names one at the start and may change his mind.
## Nothing happens until choose() is called: Russia run by the AI, and every other country, never notice this module.
## The way to the war is gc_politics: stealing becomes temporary effects (pol_mods, why = "staff"), so battles, supply and
## recruits feel it through the usual keys. Money is counted in millions of dollars and never mixes with the country's supply.
## State: factions["RUS"].staff (see choose()), saved with the world. Own random generator, as in gc_offensive.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Lang := preload("gc_lang.gd")
const Stories := preload("gc_staff_stories.gd")
const Difficulty := preload("gc_difficulty.gd")
const F := "RUS"
const BRANCHES := {
	"rear": {"name": "The rear", "text": "Fuel, food and clothing.", "money": 11.0, "fx": {"works": -0.05, "stability": -0.03}},
	"arms": {"name": "Procurement", "text": "Tanks, drones and shells.", "money": 16.0, "fx": {"b_armour": -0.08, "b_guns": -0.06, "works": -0.01}},
	"build": {"name": "Construction", "text": "Fortifications, roads and bridges.", "money": 11.0, "fx": {"repair": -0.12, "capacity": -0.04, "losses": 0.03}},
	"staff": {"name": "Personnel", "text": "Recruiting, personnel files and payments to families.", "money": 11.0, "fx": {"men": -0.07, "b_squads": -0.04, "grief": 0.04}},
	"money": {"name": "Finance", "text": "The military budget, the bank and payments abroad.", "money": 13.0, "fx": {"works": -0.02, "stability": -0.08}},
}
const LEVELS := ["Take nothing", "Take a little", "Take as before", "Take it all"]
const NOISE := [0.0, 0.08, 0.21, 0.42]      # what the Kremlin learns a week from one branch, by level
const TRIBUTES := [{"share": 0.3, "loyal": 0.5}, {"share": 0.5, "loyal": -0.2}, {"share": 0.7, "loyal": -1.0}]
const HEAD_CUT := 0.2             # of what the men of a branch pass up, its head keeps this
const TONES := {
	0: {"name": "Report the truth", "text": "The president learns of losses and retreats. He does not like such reports.", "trust": -0.3, "knows": 0.3, "army": 0.3, "lie": 1.4},
	1: {"name": "Soften the bad news", "text": "Failures are reported cautiously, and a retreat is called a manoeuvre.", "trust": 0.0, "knows": -0.2, "army": 0.0, "lie": 1.0},
	2: {"name": "Report nothing but victories", "text": "In the reports the army is advancing everywhere. The president is pleased until he learns the truth.", "trust": 0.4, "knows": -0.7, "army": -0.4, "lie": 0.7},
}
const CHANNELS := {
	"crypto": {"name": "Coins on a memory stick", "limit": 40.0, "fee": 0.08, "knows": 0.3},
	"gold": {"name": "Gold in a diplomatic bag", "limit": 120.0, "fee": 0.18, "knows": 1.0},
	"bank": {"name": "A friendly bank", "limit": 300.0, "fee": 0.30, "knows": 2.4},
}
const GOAL := 3000.0              # abroad, for the victory of the hydra
const FREEZE_FROM := 40           # weeks of war before the Kremlin listens to a word about a freeze
const REFUSED := {"trust": -10.0, "every": 4}
const TALKS_FROM := 1000.0        # abroad, before anybody on the other side takes the calls
const TALKS_COST := 15.0
const TALKS_QUIET := 1            # weeks without a change on the map before the talks move
const LAND_SLACK := 4             # regions fewer than at the start that still count as "the front holds"
const GIFT := {"cash": 60.0, "knows": -8.0, "every": 4}
const PARADE := {"cash": 50.0, "trust": 8.0, "every": 4}
const HELP := {"cash": 50.0, "supply": 180.0, "manpower": 200.0}
const BONUS := {"cash": 30.0, "loyal": 20.0, "every": 4}
const SQUEEZE := {"share": 0.5, "loyal": -22.0, "every": 6}
const FILM := {"cash": 25.0, "supply": 60.0}
const VACANCY := 4                # weeks an empty desk waits for the next man
const TRAITOR := 20.0             # loyalty below which a man starts to write things down
const ORDER_EVERY := [2, 4]       # weeks between a report and the next order
const ORDER_TIME := [5, 8]
const CARD_EVERY := [3, 4]
const CARD_REPEAT := 24
const CASES := 2                  # investigations at a time
const CASE_STEP := 25.0
const CASE_JAIL := 60.0
const CASE_TURN := 40.0
const TURNED := 0.3               # a man won over still steals this much out of habit
const POWER_ARMY := 78.0          # what the officers must think of us before we may try
const POWER_DIRTY := 0.5
const POWER_WEEKS := 36           # the new government has at least this long, even when it came late
const VOLUNTEERS := 5000.0        # those who would not serve the old master
const CHEST := 1500.0
const RETURN := {"talks": 12.0, "army": -8.0, "stability": -3.0, "every": 2}
const RIOTS := -8.0
const WEARY := 1.2              # trust a week the honest chief loses: small fights bring him some every week, the Kremlin waits for big ones
const HONEST := 0.85            # a chief who does not steal is forgiven more: there is nobody to put in his place
const PEACE_STABILITY := 40.0
const RELIEF := 0.6               # stability a week: the country waits for the trains home
const DOMINO := 0.9               # the more of Europe follows us, the easier the rest gives in
const UNREST := 1.4               # what the army's support loses a week while a peace is being prepared
const EUROPE_GOAL := 0.52          # share of Europe's victory points, our own country left out
const EUROPE := ["europe_east", "europe_central", "europe_west", "europe_north", "balkans"]
const ULTIMATUM := {"supply": 80.0, "every": 4}
const LOG := 40

var w = null
var sim = null
var book := {}                    # general_staff.json
var stories = null                # gc_staff_stories.gd: long chains, their pages come as cards
var rng := RandomNumberGenerator.new()
var _europe := []

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	var path: String = str(w.data_dir).path_join("general_staff.json")
	if w.data_dir != "" and FileAccess.file_exists(path):
		var d = w.read_json(path)
		if d is Dictionary:
			book = d
	stories = Stories.new(self)

# ------------------------------------------------------------------ state

func on(f := F) -> bool:
	return f == F and w.factions.get(F, {}).has("staff")

func s() -> Dictionary:
	return w.factions.get(F, {}).get("staff", {})

func hydra() -> bool:
	return str(s().get("path", "")) == "hydra"

func in_power() -> bool:
	return str(s().get("phase", "")) == "power"

func over() -> bool:
	return str(s().get("ending", "")) != ""

func choice_due(f: String) -> bool:
	## A new campaign for Russia: who heads the General Staff?
	return f == F and not on() and not book.is_empty() and sim.nation.active(F) and not sim.outcome.aim(F).is_empty() and not sim.outcome.aim(F).has("told")

func choose(path: String) -> void:
	if on() or book.is_empty() or not path in ["hydra", "reform", "peace", "europe"]:
		return
	var goal: String = path if path in ["peace", "europe"] else ""
	if goal != "":
		path = "reform"
	var fd: Dictionary = w.factions[F]
	var people := []
	for p in book["people"]:
		var q: Dictionary = p.duplicate()
		q.merge({"state": "in", "dossier": 0.0, "case": false, "back": 0, "cool": {}})
		people.append(q)
	fd["staff"] = {"path": path, "goal": goal, "phase": "work", "start": w.turn, "trust": 55.0, "knows": 10.0 if path == "hydra" else 5.0, "army": 25.0,
		"cash": 40.0 if path == "hydra" else 0.0, "abroad": 0.0, "tribute": 1, "tone": 1, "levels": {}, "people": people, "lies": [],
		"order": {}, "order_next": w.turn + 1, "ask": {}, "talks": 0.0, "talking": false, "quiet": 0, "land": w.regions_of(F), "land0": w.land(F),
		"card_next": w.turn + 3, "seen": {}, "cool": {}, "log": [], "earned": {"schemes": 0.0, "writeoffs": 0.0, "battles": 0.0, "men": 0.0},
		"week": 0.0, "losses": fd.get("losses", {}).duplicate(), "boss": _leader(), "names": 0, "clients": [], "ending": "", "lost_land": 0, "jailed": 0, "gone": 0}
	for b in BRANCHES:
		s()["levels"][b] = 1 if path == "hydra" else 2
	# The chief of staff sits in Moscow: he commands no army and cannot fall with one.
	fd["generals"] = fd.get("generals", []).filter(func(g): return str(g.get("name", "")) != "Valery Gerasimov")
	sim.nation.assign_generals(F)
	var a: Dictionary = sim.outcome.aim(F)
	a["kind"] = path
	_press()

func chief() -> String:
	if hydra():
		return Tx.t("Valery Gerasimov")
	return _named(book.get("chief", {}))

func boss() -> String:
	return Lang.person(w.factions[F].get("leader", {}))

func _leader() -> String:
	return str(w.factions[F].get("leader", {}).get("name", ""))

func _named(p: Dictionary) -> String:
	return Lang.person(p)

func name_of(p: Dictionary) -> String:
	return _named(p)

func post_of(p: Dictionary) -> String:
	return str(p.get("post_ru", "")) if Tx.lang == "ru" else str(p.get("post", ""))

func person(id: String) -> Dictionary:
	for p in s().get("people", []):
		if p["id"] == id:
			return p
	return {}

func original(id: String) -> bool:
	## The man of the first day is still at his desk (the ones who came after him have other names).
	var p := person(id)
	return p.get("state", "") in ["in", "turned"] and book["people"].any(func(q): return q["id"] == id and q["name"] == p["name"])

func about(id: String) -> String:
	## Who he is, in a few lines.
	if not original(id):
		return ""
	return Lang.of(person(id).get("about", ""), "general_staff")

func present() -> Array:
	return s()["people"].filter(func(p): return p["state"] in ["in", "turned"])

func branch_of(b: String) -> Array:
	return s()["people"].filter(func(p): return p["branch"] == b)

func _log(text: String, good := 0) -> void:
	s()["log"].append({"turn": w.turn, "text": text, "good": good})
	while s()["log"].size() > LOG:
		s()["log"].pop_front()

func _add(key: String, d: float) -> void:
	var st := s()
	if (key == "knows" and d > 0.0) or (key in ["trust", "army"] and d < 0.0):
		d *= Difficulty.strain(w, F)      # patience
	if key == "trust" and d < 0.0 and on() and not hydra() and not in_power():
		d *= HONEST
	if key in ["trust", "knows", "army", "talks"]:
		st[key] = clampf(float(st[key]) + d, 0.0, 100.0)
	else:
		st[key] = maxf(0.0, float(st[key]) + d)

func _roll(tag: String) -> float:
	rng.seed = hash("%d|%d|staff|%s" % [w.seed, w.turn, tag])
	return rng.randf()

func _cool(key: String, weeks: int) -> void:
	s()["cool"][key] = w.turn + weeks

func _wait(key: String) -> int:
	return maxi(0, int(s()["cool"].get(key, 0)) - w.turn)

func _r(ok: bool, text: String) -> Dictionary:
	return {"ok": ok, "text": text}

func _ready_to_act() -> bool:
	return on() and not over()

static func money(x: float) -> String:
	var out: String = Tx.t("$%.2f bn") % (x / 1000.0) if absf(x) >= 1000.0 else Tx.t("$%d m") % int(round(x))
	return out.replace(".", ",").replace("-", "−") if Tx.lang == "ru" else out

# ------------------------------------------------------------------ the hydra: money up, damage down

func _dirt(p: Dictionary) -> float:
	## How much of a thief he is: 1, 0.3 once won over, 0 for an honest man or an empty desk.
	if p["state"] == "in" and not p.get("honest", false):
		return 1.0
	return TURNED if p["state"] == "turned" else 0.0

func _weight(p: Dictionary) -> float:
	return 0.4 if p["head"] else 0.3

func grip(b: String) -> float:
	## Share of the branch that steals, 0..1.
	var x := 0.0
	for p in branch_of(b):
		x += _weight(p) * _dirt(p)
	return x

func dirty() -> float:
	## Share of the whole hydra that is alive, 0..1.
	var x := 0.0
	for b in BRANCHES:
		x += grip(b) / BRANCHES.size()
	return x

func damage(b: String, level := -1) -> Dictionary:
	## What the stealing in this branch costs the army: politics keys.
	var lv: int = level if level >= 0 else int(s()["levels"][b])
	var out := {}
	for k in BRANCHES[b]["fx"]:
		out[k] = float(BRANCHES[b]["fx"][k]) * lv * grip(b)
	return out

func _press() -> void:
	## Puts the damage where the army feels it. Refreshed every week and after every change.
	var fd: Dictionary = w.factions[F]
	var mods: Array = fd.get("pol_mods", []).filter(func(m): return str(m["why"]) != "staff")
	var sum := {}
	for b in BRANCHES:
		var d := damage(b)
		for k in d:
			sum[k] = float(sum.get(k, 0.0)) + float(d[k])
	if in_power():
		for x in [["b_squads", 0.25], ["b_armour", 0.25], ["losses", -0.2], ["men", 0.6], ["works", 0.6], ["prep", 0.35], ["stability", 0.4]]:
			sum[x[0]] = float(sum.get(x[0], 0.0)) + float(x[1])
	elif not hydra() and float(s()["army"]) > 50.0:
		sum["b_squads"] = float(sum.get("b_squads", 0.0)) + 0.1      # they have somebody to fight for
	for k in sum:
		if absf(float(sum[k])) >= 0.005:
			mods.append({"key": k, "add": sum[k], "until": w.turn + 2, "why": "staff"})
	fd["pol_mods"] = mods
	if mods.is_empty():
		fd.erase("pol_mods")

func gross(p: Dictionary) -> float:
	return float(BRANCHES[p["branch"]]["money"]) * int(s()["levels"][p["branch"]]) * _weight(p) * float(p["greed"]) * _dirt(p)

func forecast() -> float:
	## What the branches bring the player in a week.
	if not hydra():
		return 0.0
	var t := 0.0
	for p in s()["people"]:
		t += _to_top(p)
	return t

func _to_top(p: Dictionary) -> float:
	var up := gross(p) * float(TRIBUTES[int(s()["tribute"])]["share"])
	return up if p["head"] or _head(p["branch"]).is_empty() else up * (1.0 - HEAD_CUT)

func _head(b: String) -> Dictionary:
	for p in branch_of(b):
		if p["head"] and p["state"] == "in":
			return p
	return {}

func _steal() -> void:
	var st := s()
	var share := float(TRIBUTES[int(st["tribute"])]["share"])
	var got := 0.0
	for p in st["people"]:
		var g := gross(p)
		if g <= 0.0:
			continue
		var keep := g * (1.0 - (share if hydra() else 0.0))
		p["account"] = float(p["account"]) + keep
		if not hydra():
			continue
		var top := _to_top(p)
		got += top
		var h := _head(p["branch"])
		if not h.is_empty() and not p["head"]:
			h["account"] = float(h["account"]) + g * share - top
	if hydra():
		_add("cash", got)
		st["earned"]["schemes"] = float(st["earned"]["schemes"]) + got
	st["week"] = got

const WRITE_OFF := {"infantry": 0.011, "tank": 0.17, "ifv": 0.08, "artillery": 0.17}      # a man, a machine

func _write_off() -> void:
	## One burnt tank, three written off: every loss at the front is money for the hydra.
	var st := s()
	var now: Dictionary = w.factions[F].get("losses", {})
	var x := 0.0
	for k in WRITE_OFF:
		x += maxf(0.0, float(now.get(k, 0.0)) - float(st["losses"].get(k, 0.0))) * float(WRITE_OFF[k])
	st["losses"] = now.duplicate()
	if not hydra() or x <= 0.0:
		return
	x = minf(60.0, x * 0.5 * (int(st["levels"]["arms"]) * grip("arms") + int(st["levels"]["staff"]) * grip("staff")))
	_add("cash", x)
	st["earned"]["writeoffs"] = float(st["earned"]["writeoffs"]) + x
	st["week"] = float(st["week"]) + x

func on_battle(d: Dictionary) -> void:
	## A battle the player has fought in Defilade (gc_showdown.last).
	if not _ready_to_act() or d.is_empty():
		return
	var g := str(d.get("grade", ""))
	var good: bool = bool(sim.showdown.GRADES.get(g, {}).get("good", false))
	var big: bool = g in ["heroic", "decisive"]
	s()["fight"] = {"turn": w.turn, "good": good}      # the stories talk about it
	var local: bool = bool(d.get("local", false))
	var k := (0.4 if hydra() else 0.15) if local else 1.0          # a fight for one trench: Moscow hardly notices, less is written off
	if in_power():
		if good:
			s()["fear"] = minf(40.0, float(s().get("fear", 0.0)) + (10.0 if big else 5.0) * k)
		if good and not local:
			_log(Words.pick("О крупной победе нашей армии сообщили газеты всех европейских столиц", "Newspapers in every European capital have reported our army's major victory") if big else Words.pick("Европейские газеты сообщили о нашей победе", "European newspapers have reported our victory"), 1)
		return
	if hydra():
		_add("trust", ((4.0 if big else 2.5) if good else -1.0) * k)
		var x := ((45.0 if big else 30.0) if good else 15.0) * k
		_add("cash", x)
		s()["earned"]["battles"] = float(s()["earned"]["battles"]) + x
		_log((Words.pick("Бой выигран. Вместе с подрядом на ремонт техники вы получили %s", "The battle is won. The contract for repairing equipment has brought you %s") if good else Words.pick("Бой проигран. При списании потерянной техники вы получили %s", "The battle is lost. Writing off the lost equipment has brought you %s")) % money(x), 1)
	else:
		_add("trust", ((6.0 if big else 4.0) if good else -2.0) * k)      # he has nothing but his battles to show
		var a := ((7.0 if big else 3.5) if good else -2.0) * k
		_add("army", a)
		_log(Words.pick("Офицеры на фронте хвалят вас за выигранный бой", "Officers at the front praise you for the battle you won") if good else Words.pick("Офицеры на фронте недовольны тем, как вы провели последний бой", "Officers at the front are unhappy with the way you led the last battle"), 1 if good else -1)
	_press()

func set_level(b: String, level: int) -> void:
	if _ready_to_act() and hydra() and BRANCHES.has(b):
		s()["levels"][b] = clampi(level, 0, LEVELS.size() - 1)
		_press()

func set_tribute(i: int) -> void:
	if _ready_to_act() and hydra():
		s()["tribute"] = clampi(i, 0, TRIBUTES.size() - 1)

func set_tone(i: int) -> void:
	if _ready_to_act():
		s()["tone"] = clampi(i, 0, TONES.size() - 1)

# ------------------------------------------------------------------ one man

func can(action: String, id: String) -> Dictionary:
	var p := person(id)
	if not _ready_to_act() or p.is_empty():
		return _r(false, Tx.t("Not possible now"))
	if not p["state"] in ["in", "turned"]:
		return _r(false, Tx.t("The post is vacant"))
	if p.get("honest", false):
		return _r(false, Tx.t("The new chief was appointed recently, and there are no complaints about him."))
	var cool := maxi(0, int(p["cool"].get(action, 0)) - w.turn)
	if cool > 0:
		return _r(false, Words.wait(cool))
	if hydra():
		match action:
			"squeeze":
				return _r(true, Words.pick("Он передаст вам %s.", "He will hand you %s.") % money(float(p["account"]) * float(SQUEEZE["share"])))
			"bonus":
				return _r(float(s()["cash"]) >= float(BONUS["cash"]), Words.pick("Премия составит %s.", "The bonus is %s.") % money(float(BONUS["cash"])))
			"jail":
				return _r(true, Words.pick("При обыске у него можно изъять %s. %s Должность будет свободна около месяца.", "A search of his home should bring %s. %s The post will stay vacant for about a month.") % [money(0.6 * float(p["account"])), Words.talk(talk_risk(p))])
			"gone":
				return _r(true, Words.pick("Из его денег к вам перейдёт %s. Обстоятельства смерти могут привлечь внимание следователей.", "You will receive %s of his money. The circumstances of the death may attract the attention of investigators.") % money(0.3 * float(p["account"])))
		return _r(false, Tx.t("Not possible now"))
	match action:
		"case":
			if p["case"]:
				return _r(true, Tx.t("His friends in the Kremlin will stop complaining."))
			if s()["people"].filter(func(q): return q["case"]).size() >= CASES:
				return _r(false, Words.pick("Оба следователя уже ведут другие дела.", "Both investigators are already working on other cases."))
			return _r(p["state"] == "in" and float(p["dossier"]) < 100.0, Words.pick("Следователи будут каждую неделю собирать документы о его работе.", "Investigators will gather documents about his work every week."))
		"jail":
			return _r(float(p["dossier"]) >= CASE_JAIL, (Words.pick("Собранных улик достаточно, чтобы передать дело в суд.", "The evidence collected is enough to send the case to court.") if float(p["dossier"]) >= CASE_JAIL else Words.pick("Для суда улик пока не хватает.", "There is not yet enough evidence for a trial.")))
		"turn":
			return _r(p["state"] == "in" and float(p["dossier"]) >= CASE_TURN, (Words.pick("Ему покажут собранные улики и предложат помогать следствию в обмен на смягчение наказания.", "He will be shown the evidence and offered a lighter sentence in exchange for helping the investigation.") if float(p["dossier"]) >= CASE_TURN else Words.pick("Улик пока слишком мало, чтобы начинать такой разговор.", "There is too little evidence as yet to begin such a conversation.")))
	return _r(false, Tx.t("Not possible now"))

func talk_risk(p: Dictionary) -> float:
	return clampf(0.75 - float(p["loyalty"]) / 100.0, 0.05, 0.75)

func act(action: String, id: String) -> Dictionary:
	var chk := can(action, id)
	if not chk["ok"]:
		return chk
	var p := person(id)
	var text := ""
	match action:
		"squeeze":
			var x := float(p["account"]) * float(SQUEEZE["share"])
			p["account"] = float(p["account"]) - x
			_loyal(p, float(SQUEEZE["loyal"]))
			p["cool"]["squeeze"] = w.turn + int(SQUEEZE["every"])
			_add("cash", x)
			s()["earned"]["men"] = float(s()["earned"]["men"]) + x
			text = Tx.t("%s handed you %s and was unhappy about it.") % [_named(p), money(x)]
		"bonus":
			_add("cash", -float(BONUS["cash"]))
			_loyal(p, float(BONUS["loyal"]))
			p["cool"]["bonus"] = w.turn + int(BONUS["every"])
			text = Tx.t("%s received a bonus and thanked you.") % _named(p)
		"case":
			p["case"] = not p["case"]
			text = (Tx.t("An investigation is opened: %s") if p["case"] else Tx.t("The investigation is closed: %s")) % _named(p)
		"turn":
			p["state"] = "turned"
			p["case"] = false
			p["loyalty"] = 60.0
			_add("army", 1.0)
			text = Tx.t("%s has seen the evidence and agreed to help the investigation.") % _named(p)
		"jail", "gone":
			text = _remove(p, action)
	_log(text, 1)
	_press()
	return _r(true, text)

func _loyal(p: Dictionary, d: float) -> void:
	p["loyalty"] = clampf(float(p["loyalty"]) + d, 0.0, 100.0)

func _loyal_all(d: float, but := "") -> void:
	for q in present():
		if q["id"] != but:
			_loyal(q, d)

func _remove(p: Dictionary, how: String) -> String:
	## jail: arrested; gone: an accident; empty: he is simply not there any more. Returns the news.
	var text := ""
	var acc := float(p["account"])
	match how:
		"jail":
			s()["jailed"] = int(s()["jailed"]) + 1
			text = Tx.t("%s is arrested.") % _named(p)
			if hydra():
				_add("cash", 0.6 * acc)
				s()["earned"]["men"] = float(s()["earned"]["men"]) + 0.6 * acc
				_loyal_all(-6.0, p["id"])
				if _roll("talk" + str(p["id"])) < talk_risk(p):
					_add("knows", 9.0)
					text += " " + Tx.t("Under questioning he told them about you too.")
			else:
				_add("trust", -4.0 if p["head"] else -2.0)
				_add("army", 3.0 if p["head"] else 2.0)
				var back := minf(400.0, 2.0 * acc)
				w.factions[F]["stock"]["supply"] = float(w.factions[F]["stock"]["supply"]) + back
				text += " " + Words.pick("При обыске в его доме нашли армейское имущество. Его отправили на фронт.", "A search of his house turned up army property. It has been sent to the front.")
		"gone":
			s()["gone"] = int(s()["gone"]) + 1
			_add("cash", 0.3 * acc)
			s()["earned"]["men"] = float(s()["earned"]["men"]) + 0.3 * acc
			_loyal_all(-12.0, p["id"])
			text = Tx.t("%s has died. According to the official version he fell from a window.") % _named(p)
			if _roll("scandal" + str(p["id"])) < 0.25:
				_add("knows", 8.0)
				text += " " + Tx.t("Journalists and investigators have begun to ask questions about his death.")
		"empty":
			text = Tx.t("%s has been dismissed from the service.") % _named(p)
	p["state"] = "empty"
	p["case"] = false
	p["account"] = 0.0
	p["back"] = w.turn + VACANCY
	return text

func _fill_desks() -> void:
	for p in s()["people"]:
		if p["state"] != "empty" or w.turn < int(p["back"]):
			continue
		var list: Array = book["spare"] if hydra() else book["honest"]
		var n: Array = list[int(s()["names"]) % list.size()]
		s()["names"] = int(s()["names"]) + 1
		p.merge({"state": "in", "name_ru": n[0], "name": n[1], "account": 0.0, "loyalty": 50.0, "dossier": 0.0, "honest": not hydra(), "cool": {}}, true)
		_log(Tx.t("%s takes over: %s") % [_named(p), post_of(p)], 1 if p["honest"] else 0)

# ------------------------------------------------------------------ the player's money

func can_move(ch: String) -> Dictionary:
	if not _ready_to_act() or not hydra() or not CHANNELS.has(ch):
		return _r(false, Tx.t("Not possible now"))
	var c: Dictionary = CHANNELS[ch]
	if _wait(ch) > 0:
		return _r(false, Tx.t("A transfer has already been sent this week"))
	if float(s()["cash"]) < 1.0:
		return _r(false, Tx.t("There is nothing to transfer"))
	return _r(true, {"crypto": Words.pick("За один раз можно перевести небольшую сумму. Комиссия низкая, перевод трудно заметить.", "Only a small sum can be sent at a time. The fee is low, and the transfer is hard to notice."), "gold": Words.pick("Золото повезут курьеры. Они берут плату, и груз могут проверить на таможне.", "Couriers will carry the gold. They charge for it, and customs may inspect the cargo."), "bank": Words.pick("Банк переведёт крупную сумму сразу и оставит себе треть. Такой перевод заметен для проверяющих.", "The bank will send a large sum at once and keep a third. Inspectors can easily notice such a transfer.")}[ch])

func move(ch: String) -> Dictionary:
	var chk := can_move(ch)
	if not chk["ok"]:
		return chk
	var c: Dictionary = CHANNELS[ch]
	var x := minf(float(s()["cash"]), float(c["limit"]))
	_add("cash", -x)
	_add("abroad", x * (1.0 - float(c["fee"])))
	_add("knows", float(c["knows"]) * x / float(c["limit"]))
	_cool(ch, 1)
	var text: String = Tx.t("%s has arrived abroad") % money(x * (1.0 - float(c["fee"])))
	return _r(true, text)

func can_gift() -> Dictionary:
	if not _ready_to_act() or not hydra():
		return _r(false, Tx.t("Not possible now"))
	if _wait("gift") > 0:
		return _r(false, Words.wait(_wait("gift")))
	return _r(float(s()["cash"]) >= float(GIFT["cash"]), Words.pick("Сотрудники канцелярии просят %s и обещают придержать донесения о вас.", "The clerks of the president's office ask for %s and promise to hold back reports about you.") % money(float(GIFT["cash"])))

func gift() -> Dictionary:
	var chk := can_gift()
	if chk["ok"]:
		_add("cash", -float(GIFT["cash"]))
		_add("knows", float(GIFT["knows"]))
		_cool("gift", int(GIFT["every"]))
		return _r(true, Tx.t("A Kremlin official removed some of the reports about you from the president's folder"))
	return chk

func can_parade() -> Dictionary:
	if not _ready_to_act() or not hydra():
		return _r(false, Tx.t("Not possible now"))
	if _wait("parade") > 0:
		return _r(false, Words.wait(_wait("parade")))
	return _r(float(s()["cash"]) >= float(PARADE["cash"]), Words.pick("Оркестр, техника и праздничная медаль обойдутся в %s.", "The band, the vehicles and a commemorative medal will cost %s.") % money(float(PARADE["cash"])))

func parade() -> Dictionary:
	var chk := can_parade()
	if chk["ok"]:
		_add("cash", -float(PARADE["cash"]))
		_add("trust", float(PARADE["trust"]))
		_cool("parade", int(PARADE["every"]))
		return _r(true, Tx.t("The president took the parade and accepted the medal. The Kremlin thanks you for the celebration."))
	return chk

func can_help() -> Dictionary:
	if not _ready_to_act() or not hydra():
		return _r(false, Tx.t("Not possible now"))
	return _r(float(s()["cash"]) >= float(HELP["cash"]), Words.pick("На %s из ваших денег закупят припасы и отправят их поездом на фронт.", "Supplies worth %s of your money will be bought and sent to the front by train.") % money(float(HELP["cash"])))

func help() -> Dictionary:
	var chk := can_help()
	if chk["ok"]:
		_add("cash", -float(HELP["cash"]))
		for k in ["supply", "manpower"]:
			w.factions[F]["stock"][k] = float(w.factions[F]["stock"][k]) + float(HELP[k])
		return _r(true, Tx.t("A train of supplies bought with your money has reached the front."))
	return chk

# ------------------------------------------------------------------ orders of the Kremlin and reports

func _held(region: String) -> bool:
	return w.regions[region]["owner"] == F

func _enemy_land(region: String) -> bool:
	var o: String = w.regions[region]["owner"]
	return o != "" and o != F and w.at_war(F, o) and str(w.factions.get(o, {}).get("movement", "")) == ""

func lie_at(region: String) -> Dictionary:
	for l in s()["lies"]:
		if l["region"] == region:
			return l
	return {}

func boss_regions() -> float:
	## How much land we hold on the map in the Kremlin.
	return w.land(F) + w.land_in(s()["lies"].map(func(l): return l["region"]))

func _give_order() -> void:
	var st := s()
	var pool := []
	# The next order starts from what he believes: beyond a town "taken" in a report lies only the enemy.
	for l in st["lies"]:
		for n in w.regions[l["region"]]["neighbors"]:
			if w.regions.has(n) and _enemy_land(n) and lie_at(n).is_empty() and not n in pool:
				pool.append(n)
	var kind := "take"
	if pool.is_empty() or _roll("deep") < 0.3:
		pool = sim.offensives.targets(F).filter(func(t): return _enemy_land(t) and lie_at(t).is_empty())
		if _roll("hold") < 0.35 or pool.is_empty():
			var front: Array = w.regions_of(F).filter(func(id): return w.hostile_power_in(id, F) > 0.0 or w.regions[id]["neighbors"].any(func(n): return w.regions.has(n) and _enemy_land(n)))
			if not front.is_empty():
				kind = "hold"
				pool = front
	if pool.is_empty():
		st["order_next"] = w.turn + 4
		return
	if pool.any(func(id): return w.hub(id)):
		pool = pool.filter(func(id): return w.hub(id))      # the Kremlin reads the names of towns, not of villages
	pool.sort()
	var region: String = pool[int(_roll("where") * pool.size()) % pool.size()]
	var weeks: int = ORDER_TIME[0] + int(_roll("weeks") * (ORDER_TIME[1] - ORDER_TIME[0] + 1))
	if float(st["trust"]) > 75.0:
		weeks -= 1          # appetite comes with good news
	st["order"] = {"kind": kind, "region": region, "due": w.turn + weeks, "given": w.turn, "far": kind == "take" and not region in sim.offensives.targets(F) and sim.offensives.stagings(F, region).is_empty()}
	st["ask"] = {"kind": "order"}
	_log(order_text(), 0)

func order_text() -> String:
	var o: Dictionary = s()["order"]
	if o.is_empty():
		return ""
	return (Tx.t("An order from the Kremlin: take %s") if o["kind"] == "take" else Tx.t("An order from the Kremlin: hold %s")) % w.regions[o["region"]]["name"]

func order_done() -> bool:
	return not s()["order"].is_empty() and _held(s()["order"]["region"])

func order_left() -> int:
	return maxi(0, int(s()["order"].get("due", 0)) - w.turn)

func can_report() -> bool:
	## Taking may be reported at any time; holding only when the time is up (or the place is lost).
	var o: Dictionary = s().get("order", {})
	return _ready_to_act() and not in_power() and not o.is_empty() and (o["kind"] == "take" or order_left() == 0 or not order_done())

func report_options() -> Array:
	## [{id, text, hint, ok}] for the report card.
	if not can_report():
		return []
	var o: Dictionary = s()["order"]
	if order_done():
		return [{"id": "done", "text": Tx.t("Report that the order has been carried out."), "hint": "", "ok": true}]
	var out := []
	var early: bool = order_left() > 0
	if not early:
		out.append({"id": "truth", "text": Tx.t("Report that the order has not been carried out"), "ok": true,
			"hint": ""})
	var lie := {"id": "lie", "text": Tx.t("Report: %s is ours") % w.regions[o["region"]]["name"], "ok": true}
	lie["hint"] = ""
	out.append(lie)
	if not early:
		var c := scapegoats()
		out.append({"id": "blame", "text": Tx.t("Blame a subordinate for the failure: %s") % (_named(c[0]) if not c.is_empty() else "—"), "ok": not c.is_empty(),
			"hint": ""})
	return out

func scapegoats() -> Array:
	## Who may be given away, the least loyal first.
	var c := present().filter(func(p): return not p.get("honest", false))
	c.sort_custom(func(a, b): return float(a["loyalty"]) < float(b["loyalty"]))
	return c

func report(id: String, who := "") -> Dictionary:
	var opts := report_options()
	var fit := opts.filter(func(x): return x["id"] == id and x["ok"])
	if fit.is_empty():
		return _r(false, Tx.t("Not possible now"))
	var st := s()
	var o: Dictionary = st["order"]
	var name: String = w.regions[o["region"]]["name"]
	var text := ""
	match id:
		"done":
			_add("trust", 10.0)
			if not hydra():
				_add("army", 2.0)
			text = Tx.t("%s: the order has been carried out and the report accepted. The president is pleased.") % name
		"truth":
			_add("trust", -11.0 if hydra() else -9.0)
			if hydra():
				_add("knows", 3.0)
			else:
				_add("army", 4.0)
			text = Tx.t("%s: you told the president that the order had not been carried out. He is displeased.") % name
		"lie":
			_add("trust", 7.0)
			if not hydra():
				_add("army", -7.0)
			st["lies"].append({"region": o["region"], "turn": w.turn, "film": false})
			text = Tx.t("%s: you reported a victory. The Kremlin marked the city on its map.") % name
		"blame":
			var p := person(who)
			if p.is_empty() or not p in scapegoats():
				p = scapegoats()[0]
			_add("trust", 2.0 if hydra() else 1.0)
			if hydra():
				_add("knows", -5.0)
				_loyal_all(-9.0, p["id"])
			else:
				_add("army", 1.0)
			st["jailed"] = int(st["jailed"]) + 1
			_remove(p, "empty")
			text = Tx.t("%s: %s was named as responsible for the failure. He has been arrested, and his money has gone to the state.") % [name, _named(p)]
	st["order"] = {}
	st["order_next"] = w.turn + ORDER_EVERY[0] + int(_roll("next") * (ORDER_EVERY[1] - ORDER_EVERY[0] + 1))
	if str(st["ask"].get("kind", "")) in ["report", "order"]:
		st["ask"] = {}
	_log(text, 1 if id == "done" else 0)
	_press()
	return _r(true, text)

func exposure_risk(l: Dictionary) -> float:
	## Chance a week that a lie comes out.
	var r: float = (0.02 + float(s()["knows"]) / 1200.0 + 0.004 * (w.turn - int(l["turn"]))) * float(TONES[int(s()["tone"])]["lie"])
	return clampf(r * (0.4 if l.get("film", false) else 1.0), 0.005, 0.5)

func can_film(region: String) -> Dictionary:
	var l := lie_at(region) if _ready_to_act() else {}
	if l.is_empty() or l["film"]:
		return _r(false, Tx.t("Not possible now"))
	if hydra():
		return _r(float(s()["cash"]) >= float(FILM["cash"]), Words.pick("Съёмка обойдётся в %s. Телевидение покажет улицу с нашим флагом и жителей, которые встречают войска.", "Filming will cost %s. Television will show a street with our flag and residents welcoming the troops.") % money(float(FILM["cash"])))
	return _r(float(w.factions[F]["stock"]["supply"]) >= float(FILM["supply"]), Words.pick("Для съёмки потребуются армейские грузовики и припасы. Телевидение покажет улицу с нашим флагом и жителей, которые встречают войска.", "Filming will take army lorries and supplies. Television will show a street with our flag and residents welcoming the troops."))

func film(region: String) -> Dictionary:
	var chk := can_film(region)
	if chk["ok"]:
		if hydra():
			_add("cash", -float(FILM["cash"]))
		else:
			w.factions[F]["stock"]["supply"] = float(w.factions[F]["stock"]["supply"]) - float(FILM["supply"])
		lie_at(region)["film"] = true
		return _r(true, Tx.t("The report from the city has been filmed and shown on television."))
	return chk

func _lies_week() -> void:
	var st := s()
	for l in st["lies"].duplicate():
		var name: String = w.regions[l["region"]]["name"]
		if _held(l["region"]):
			st["lies"].erase(l)
			_log(Tx.t("%s: our troops have occupied the city whose capture you reported earlier.") % name, 1)
		elif not _enemy_land(l["region"]):
			st["lies"].erase(l)
		elif _roll("lie" + str(l["region"])) < exposure_risk(l):
			st["lies"].erase(l)
			var size := 0.5 + 0.5 * _kremlin_worth(l["region"])      # a district is a smaller lie than a whole region
			_add("trust", -12.0 * size)
			_add("knows", 9.0 * size)
			_log(Words.pick("Президент узнал, что доклад был ложным: %s остаётся у противника", "The president has learned that the report was false: the enemy still holds %s") % name, -1)
			w.note("politics", Tx.t("The Kremlin has learned of a false report: %s") % name, {"faction": F})
			if st["ask"].is_empty():
				st["ask"] = {"kind": "news", "title": "The lie is out", "text": Tx.t("%s: you reported that the city had been taken. Today intelligence showed the president a recent photograph: the enemy is in the city. The Kremlin demands an explanation and is checking your other reports.") % name}

# ------------------------------------------------------------------ the end of the hydra: talks, the peace, his fate

func front_holds() -> bool:
	return w.land(F) >= float(s()["land0"]) - LAND_SLACK

func can_talk() -> Dictionary:
	if not _ready_to_act() or not hydra():
		return _r(false, Tx.t("Not possible now"))
	if float(s()["abroad"]) < TALKS_FROM:
		return _r(false, Tx.t("You need %s abroad to begin the talks") % money(TALKS_FROM))
	return _r(true, Words.pick("Работа посредников стоит %s в неделю. Переговоры идут, пока линия фронта не меняется.", "The go-betweens cost %s a week. The talks go on as long as the front line does not change.") % money(TALKS_COST))

func set_talking(yes: bool) -> void:
	if can_talk()["ok"]:
		s()["talking"] = yes

func talk_step() -> float:
	if int(s()["quiet"]) < TALKS_QUIET or not front_holds():
		return 0.0
	var tired := 0.0
	for e in sim.outcome.wars(F):
		if float(w.factions[e].get("war_support", 50.0)) < 45.0:
			tired = 2.0
	return 5.0 + tired + (2.0 if int(s()["quiet"]) >= 6 else 0.0)

func war_weeks() -> int:
	return w.turn - int(s()["start"])

func can_sign() -> Dictionary:
	if not _ready_to_act() or not hydra():
		return _r(false, Tx.t("Not possible now"))
	if float(s()["abroad"]) < GOAL:
		return _r(false, Tx.t("Saved abroad: %s of %s") % [money(float(s()["abroad"])), money(GOAL)])
	if war_weeks() < FREEZE_FROM:
		return _r(false, Words.pick("Война началась недавно, и президент пока не готов обсуждать перемирие.", "The war has only recently begun, and the president is not yet ready to discuss an armistice."))
	if float(s()["talks"]) < 100.0:
		return _r(false, Words.pick("Условия ещё не готовы: %s.", "The terms are not ready: %s.") % Words.terms(float(s()["talks"])))
	if not front_holds():
		return _r(false, Tx.t("The army has lost too much ground, and the other side refuses to talk"))
	if _wait("persuade") > 0:
		return _r(false, Words.pick("Президент недавно отказался обсуждать перемирие.", "The president recently refused to discuss an armistice.") + " " + Words.wait(_wait("persuade")))
	return _r(true, Words.pick("По оценке помощников: %s. После отказа президент станет меньше вам доверять.", "Your aides' estimate: %s. If he refuses, the president will trust you less.") % Words.up(Words.chance(persuade_chance())))

func arguments() -> Array:
	## What speaks for a freeze in his eyes: [[text, share of the chance], ...]
	var st := s()
	return [[Words.pick("Война продолжается уже долго", "The war has already lasted a long time"), clampf(0.006 * (war_weeks() - FREEZE_FROM), 0.0, 0.3)],
		[Tx.t("He trusts you"), (float(st["trust"]) - 40.0) / 100.0],
		[Words.pick("Президент уверен, что главные цели достигнуты", "The president is sure that the main aims have been achieved"), minf(0.2, 0.05 * st["lies"].size())],
		[Words.pick("Земли, занятые с начала войны", "The land taken since the war began"), clampf(0.05 * (w.land(F) - float(st["land0"])), -0.2, 0.2)],
		[Tx.t("What he knows about you"), -float(st["knows"]) / 250.0]]

func persuade_chance() -> float:
	var c := 0.35
	for x in arguments():
		c += float(x[1])
	return clampf(c, 0.05, 0.95)

func persuade() -> Dictionary:
	## The last conversation: a freeze along the line, he stays, the chief retires a hero.
	var chk := can_sign()
	if not chk["ok"]:
		return chk
	if _roll("persuade") >= persuade_chance():
		_add("trust", float(REFUSED["trust"]))
		_cool("persuade", int(REFUSED["every"]))
		_log(Words.pick("Президент отказался подписать перемирие", "The president refused to sign the armistice"), -1)
		return _r(true, Tx.t("The president heard you out and refused to sign the document. You can return to the subject later."))
	_silence()
	return _end("hero")

func _silence() -> void:
	## Peace with every state we are at war with, along the line.
	for e in sim.outcome.wars(F):
		w.make_peace(F, e)

func can_run() -> Dictionary:
	if not _ready_to_act() or not hydra():
		return _r(false, Tx.t("Not possible now"))
	return _r(float(s()["abroad"]) >= TALKS_FROM, (Words.pick("За границей готовы дом и документы на другое имя. Вернуться на службу уже не получится, кампания на этом закончится.", "A house and papers in another name are ready abroad. You will not be able to return to service, and the campaign will end here.") if float(s()["abroad"]) >= TALKS_FROM else Words.pick("За границей пока слишком мало денег, чтобы там скрыться.", "There is not yet enough money abroad to go into hiding there.")))

func run_away() -> Dictionary:
	var chk := can_run()
	return _end("fled") if chk["ok"] else chk

const ENDINGS := {
	"hero": "victory", "peacemaker": "victory", "europe": "victory", "fled": "peace", "late": "peace", "half": "peace",
	"poor": "lost", "tired": "lost", "jailed": "defeat", "fired": "defeat", "revanche": "defeat", "failed": "defeat", "fallen": "defeat"}

func _end(id: String) -> Dictionary:
	s()["ending"] = id
	s()["ask"] = {}
	s()["order"] = {}
	sim.outcome.check(F)
	return _r(true, "")

func verdict() -> String:
	## For gc_outcome: "" while the campaign goes on.
	var a: Dictionary = sim.outcome.aim(F)
	if not over():
		var fd: Dictionary = w.factions[F]
		var end := ""
		if not fd["alive"] or int(fd.get("capitulated", 0)) > 0 or sim.outcome.home(F).filter(_held).size() < sim.outcome.FALL * sim.outcome.home(F).size():
			end = "fallen"
		elif in_power():
			if goal() == "europe" and europe_share() >= EUROPE_GOAL:
				end = "europe"
			elif goal() == "peace" and float(s()["army"]) <= 0.0:
				end = "revanche"
			elif w.turn >= int(a["until"]):
				end = "half" if goal() == "europe" and europe_share() >= 0.5 * EUROPE_GOAL else "tired"
		elif float(s()["knows"]) >= 100.0:
			end = "jailed"
		elif float(s()["trust"]) <= 0.0:
			end = "fired"
		elif w.turn >= int(a["until"]):
			end = ("late" if float(s()["abroad"]) >= TALKS_FROM else "poor") if hydra() else "tired"
		if end == "":
			return ""
		s()["ending"] = end
	return ENDINGS[s()["ending"]]

# ------------------------------------------------------------------ the takeover and Europe

func power_chance() -> float:
	return clampf(0.35 + (float(s()["army"]) - POWER_ARMY) / 60.0 + (POWER_DIRTY - dirty()) * 0.7, 0.05, 0.97)

func can_take_power() -> Dictionary:
	if not _ready_to_act() or hydra() or in_power():
		return _r(false, Tx.t("Not possible now"))
	if float(s()["army"]) < POWER_ARMY:
		return _r(false, Words.pick("Командиры полков пока не готовы поддержать вас.", "The regimental commanders are not yet ready to support you."))
	if dirty() > POWER_DIRTY:
		return _r(false, Words.pick("В штабе слишком много людей, которые предупредят Кремль.", "There are too many people on the staff who would warn the Kremlin."))
	return _r(true, Words.pick("По оценке командиров полков: %s. В случае неудачи вас арестуют.", "The regimental commanders' estimate: %s. If it fails, you will be arrested.") % Words.up(Words.chance(power_chance())))

func take_power() -> Dictionary:
	var chk := can_take_power()
	if not chk["ok"]:
		return chk
	if _roll("power") >= power_chance():
		return _end("failed")
	var st := s()
	var fd: Dictionary = w.factions[F]
	st["phase"] = "power"
	st["order"] = {}
	st["ask"] = {"kind": "fork"}
	st["lies"] = []
	st["took"] = w.turn
	fd["leader"] = {"name": str(book["chief"]["name"]), "name_ru": str(book["chief"]["name_ru"]), "title": "head of state", "photo": ""}
	st["boss"] = _leader()
	fd["war_support"] = clampf(float(fd["war_support"]) + 15.0, 0.0, 100.0)
	fd["stability"] = clampf(float(fd["stability"]) + 15.0, 0.0, 100.0)
	fd["stock"]["manpower"] = float(fd["stock"]["manpower"]) + VOLUNTEERS
	var found := 0.0
	for p in st["people"]:
		if _dirt(p) > 0.0:
			found += float(p["account"])
			_remove(p, "empty")
	found = CHEST + minf(2000.0, 2.0 * found)
	fd["stock"]["supply"] = float(fd["stock"]["supply"]) + found
	_log(Words.pick("Счета арестованных генералов конфискованы, на эти деньги закуплены припасы для армии", "The accounts of the arrested generals have been confiscated, and the money has bought supplies for the army"), 1)
	# The new command does not throw men away.
	sim.offensives.adjust(F, "persist", -0.6)
	sim.offensives.adjust(F, "meat", -1.0)
	var a: Dictionary = sim.outcome.aim(F)
	a["until"] = maxi(int(a["until"]), w.turn + POWER_WEEKS)
	w.note("government", Tx.t("The army takes power in Russia: %s heads the state") % _named(book["chief"]), {"faction": F})
	_log(Tx.t("Power is taken"), 1)
	_press()
	return _r(true, Tx.t("Power is taken"))

func goal() -> String:
	## After the takeover: "peace" or "europe"; before it, what the player said at the start.
	return str(s().get("goal", ""))

func set_goal(g: String) -> void:
	## The fork. Open until the first ultimatum or the first region given back.
	if can_fork() and g in ["peace", "europe"]:
		if g != goal():
			s()["talks"] = 0.0          # the same word said twice does not start the talks anew
		s()["goal"] = g
		if str(s()["ask"].get("kind", "")) == "fork":
			s()["ask"] = {}
		_log(Tx.t("The new government opens peace talks") if g == "peace" else Tx.t("The new government has decided to continue the march west"), 1)

func can_fork() -> bool:
	return _ready_to_act() and in_power() and not s().get("acted", false)

func peace_step() -> float:
	## How fast the armistice ripens, a week.
	var x := 2.0 + (2.0 if int(s()["quiet"]) >= TALKS_QUIET else 0.0)
	for e in sim.outcome.wars(F):
		if float(w.factions[e].get("war_support", 50.0)) < 45.0:
			x += 2.0
			break
	return x

func foreign_land() -> Array:
	## Regions we hold that belong to a state we are at war with.
	var foes: Array = sim.outcome.wars(F)
	return w.regions_of(F).filter(func(id): return str(w.regions[id].get("core", "")) in foes)

func can_return(region: String) -> Dictionary:
	if not _ready_to_act() or not in_power() or goal() != "peace" or not region in foreign_land():
		return _r(false, Tx.t("Not possible now"))
	if _wait("return") > 0:
		return _r(false, Words.wait(_wait("return")))
	return _r(true, Words.pick("Возвращение региона ускорит переговоры, но вызовет недовольство в армии и в стране.", "Returning the region will speed up the talks but cause discontent in the army and the country."))

func give_back(region: String) -> Dictionary:
	var chk := can_return(region)
	if not chk["ok"]:
		return chk
	var home: Array = w.regions[region]["neighbors"].filter(func(n): return w.regions.has(n) and _held(n))
	for a in w.armies_in(region, F):
		w.move_army(a, home[0] if not home.is_empty() else w.factions[F]["capital"])
	w.set_owner(region, str(w.regions[region]["core"]))
	sim.roads_changed()
	s()["land"] = w.regions_of(F)
	s()["acted"] = true
	_cool("return", int(RETURN["every"]))
	var worth := _kremlin_worth(region)      # a village is not a town at the table either
	_add("talks", float(RETURN["talks"]) * worth)
	_add("army", float(RETURN["army"]) * worth)
	sim.events._stat(F, "stability", float(RETURN["stability"]) * worth)
	w.note("politics", Tx.t("Russia gives %s back") % w.regions[region]["name"], {"faction": F, "region": region})
	_log(Tx.t("Russia gives %s back") % w.regions[region]["name"], 0)
	return _r(true, Tx.t("The troops have left the region peacefully: %s.") % w.regions[region]["name"])

func can_stop() -> Dictionary:
	if not _ready_to_act() or not in_power() or goal() != "peace":
		return _r(false, Tx.t("Not possible now"))
	if float(s()["talks"]) < 100.0:
		return _r(false, Words.pick("Условия ещё не готовы: %s.", "The terms are not ready: %s.") % Words.terms(float(s()["talks"])))
	if float(w.factions[F]["stability"]) < PEACE_STABILITY:
		return _r(false, Words.pick("Сейчас страна %s. При таких беспорядках перемирие подписывать нельзя.", "At present the country is %s. An armistice cannot be signed amid such unrest.") % Words.steady(float(w.factions[F]["stability"])))
	return _r(true, Tx.t("An armistice has been announced"))

func stop_war() -> Dictionary:
	var chk := can_stop()
	if not chk["ok"]:
		return chk
	_silence()
	return _end("peacemaker")

func europe() -> Array:
	## Regions that count: Europe without Russia itself.
	if _europe.is_empty():
		for id in w.regions:
			var c := str(w.regions[id].get("core", ""))
			if c != F and str(w.factions.get(c, {}).get("info", {}).get("group", "")) in EUROPE:
				_europe.append(id)
	return _europe

func ours(f: String) -> bool:
	return f == F or (f in s()["clients"] and not w.at_war(F, f))

func europe_share() -> float:
	var x := 0.0
	var all := 0.0
	for id in europe():
		var v := float(w.regions[id].get("vp", 1))
		all += v
		if ours(w.regions[id]["owner"]):
			x += v
	return x / maxf(1.0, all)

func capital_taken(f: String) -> bool:
	return int(w.factions[f].get("capitals_lost", 0)) > 0 and w.at_war(F, f)

func candidates() -> Array:
	## Countries an ultimatum can be sent to: next to us or to a client, or already at war with us; the likeliest first.
	var out := []
	for id in europe():
		var f: String = w.regions[id]["owner"]
		if f in out or f == "" or ours(f) or not sim.nation.active(f) or not w.factions[f]["alive"]:
			continue
		if w.at_war(F, f) or w.regions_of(f).any(func(r): return w.regions[r]["neighbors"].any(func(n): return w.regions.has(n) and ours(w.regions[n]["owner"]))):
			out.append(f)
	out.sort_custom(func(a, b): return yield_chance(a) > yield_chance(b))
	return out

func might() -> float:
	## Our army, and half of what the countries that follow us have.
	var x: float = sim.diplomacy.power(F)
	for f in s()["clients"]:
		x += 0.5 * sim.diplomacy.power(f)
	return x

func yield_chance(f: String) -> float:
	## Fear: our army against theirs and their allies', what their people think of the war, the flag over their capital.
	var fd: Dictionary = w.factions[f]
	var foe := 0.0
	for x in sim.diplomacy.coalition(f, F):
		foe += sim.diplomacy.power(x)
	var ratio: float = might() / maxf(1.0, foe)
	var c := 0.2 * (ratio - 1.0) + (45.0 - float(fd.get("war_support", 50.0))) / 150.0
	if w.at_war(F, f):
		c += 0.5 * (1.0 - w.land(f) / maxf(1.0, float(fd.get("regions0", 1))))
	elif w.land(f) > 2.0:
		c = minf(c, 0.4)          # a large country at peace wants to see it first
	c += 0.01 * float(s().get("fear", 0.0)) + DOMINO * europe_share()
	if capital_taken(f):
		c += 0.65
	return clampf(c, 0.0, 0.95)

func can_ultimatum(f: String) -> Dictionary:
	if not _ready_to_act() or not in_power() or goal() != "europe" or not f in candidates():
		return _r(false, Tx.t("Not possible now"))
	if _wait("ult_" + f) > 0:
		return _r(false, Words.wait(_wait("ult_" + f)))
	if float(w.factions[F]["stock"]["supply"]) < float(ULTIMATUM["supply"]):
		return _r(false, Words.pick("Не хватает припасов, чтобы подвести войска к их границе.", "There are not enough supplies to move the troops to their border."))
	return _r(true, Words.pick("Оценка разведки: %s. %s", "Intelligence estimate: %s. %s") % [Words.up(Words.chance(yield_chance(f))),
		Words.pick("Мы уже воюем с этой страной.", "We are already at war with this country.") if w.at_war(F, f) else Words.pick("После отказа начнётся война с этой страной и её союзниками.", "A refusal will mean war with this country and its allies.")])

func ultimatum(f: String) -> Dictionary:
	var chk := can_ultimatum(f)
	if not chk["ok"]:
		return chk
	w.factions[F]["stock"]["supply"] = float(w.factions[F]["stock"]["supply"]) - float(ULTIMATUM["supply"])
	s()["acted"] = true
	_cool("ult_" + f, int(ULTIMATUM["every"]))
	var yes: bool = _roll("ult" + f) < yield_chance(f)
	var text: String = (Tx.t("%s accepts the ultimatum and follows Moscow") if yes else Tx.t("%s rejects the ultimatum")) % w._fname(f)
	w.note("alliance" if yes else "politics", text, {"faction": f})
	_log(text, 1 if yes else -1)
	if yes:
		_subdue(f)
	elif not w.at_war(F, f):
		w.declare_war(F, f, "ultimatum")
	return _r(true, text)

func _subdue(f: String) -> void:
	## It keeps its land and its flag, leaves its alliance and fights nobody on our side any more.
	var side := [F]
	for x in w.factions:
		if x != F and w.factions[x]["alive"] and w.allied(F, x):
			side.append(x)
	side.append_array(s()["clients"])
	for x in side:
		w.make_peace(x, f)
	w.factions[f]["alliance"] = w.alliance_of(F)
	if not f in s()["clients"]:
		s()["clients"].append(f)
	for a in w.armies_of(f):
		if w.regions[a["region"]]["owner"] != f and w.regions_of(f).size() > 0:
			w.move_army(a, w.regions_of(f)[0])

# ------------------------------------------------------------------ cards

func facts() -> Dictionary:
	var st := s()
	var men := present()
	var level := 0
	for b in BRANCHES:
		level += int(st["levels"][b])
	return {"traitor": hydra() and men.any(func(p): return float(p["loyalty"]) < TRAITOR), "greedy": level >= 6, "cold": w.season() == "winter",
		"rich": float(st["cash"]) + float(st["abroad"]) >= 400.0, "abroad": float(st["abroad"]) >= 300.0, "trusted": float(st["trust"]) >= 60.0,
		"front": not w.enemies_of(F).is_empty(), "lies": not st["lies"].is_empty(), "behind": w.land(F) < float(st["land0"]) - 0.05,
		"dirty": men.any(func(p): return _dirt(p) >= 1.0), "cleaned": int(st["jailed"]) > 0, "europe": goal() == "europe"}

func fitting() -> Array:
	var have := facts()
	var path: String = "power" if in_power() else str(s()["path"])
	return book.get("cards", []).filter(func(c): return c["path"] == path and w.turn - int(s()["seen"].get(c["id"], -99)) >= (6 if c["id"] == "traitor" else CARD_REPEAT) \
		and c["need"].all(func(k): return have.get(k, false)))

func _pick(sel: String) -> String:
	var men := present().filter(func(p): return not p.get("honest", false))
	if sel == "dirty":
		men = men.filter(func(p): return p["state"] == "in")
	elif sel.begins_with("branch:"):
		var in_branch := men.filter(func(p): return p["branch"] == sel.get_slice(":", 1))
		men = in_branch if not in_branch.is_empty() else men
	if men.is_empty():
		return ""
	match sel:
		"lowest":
			men.sort_custom(func(a, b): return float(a["loyalty"]) < float(b["loyalty"]))
			return men[0]["id"]
		"richest":
			men.sort_custom(func(a, b): return float(a["account"]) > float(b["account"]))
			return men[0]["id"]
	return men[int(_roll("who") * men.size()) % men.size()]["id"]

func _card_week() -> void:
	var st := s()
	if stories.week() or not st["ask"].is_empty() or w.turn < int(st["card_next"]):
		return
	var fit := fitting()
	if fit.is_empty():
		return
	var hot := fit.filter(func(c): return c["id"] == "traitor")
	var c: Dictionary = hot[0] if not hot.is_empty() else fit[int(_roll("card") * fit.size()) % fit.size()]
	var who := _pick(str(c["who"]))
	if who == "" and "{who}" in str(c):
		return
	st["ask"] = {"kind": "card", "card": c["id"], "who": who}
	st["seen"][c["id"]] = w.turn
	st["card_next"] = w.turn + CARD_EVERY[0] + int(_roll("cards") * (CARD_EVERY[1] - CARD_EVERY[0] + 1))

func card(id: String) -> Dictionary:
	if Stories.is_page(id):
		return stories.card(id)
	for c in book.get("cards", []):
		if c["id"] == id:
			return Lang.all(c, "general_staff").merged({"image": stories.picture(str(c["image"]))}, true)
	return {}

func fill(text: String, who: String) -> String:
	var p := person(who)
	return text.replace("{who}", _named(p)).replace("{post}", post_of(p))

func can_answer(o: Dictionary) -> bool:
	return float(s()["cash"]) + minf(0.0, float(o["fx"].get("cash", 0.0))) >= 0.0

func why_closed(o: Dictionary) -> String:
	## Why an answer on the desk cannot be given; "" when it can. Money is the one thing told in numbers.
	if can_answer(o):
		return ""
	return Words.pick("Не хватает денег: нужно %s, в сейфе %s.", "Not enough money: %s is needed, there is %s in the safe.") % [money(-float(o["fx"]["cash"])), money(float(s()["cash"]))]

const FX := {"trust": ["his trust", 1], "knows": ["information about you", -1], "army": ["the army's support", 1], "loyal": ["the generals' attitude", 1], "who_loyal": ["his attitude to you", 1],
	"dossier": ["evidence against him, %", 1], "supply": ["supply", 1], "manpower": ["manpower", 1], "stability": ["stability", 1], "war_support": ["war support", 1],
	"talks": ["talks", 1], "fear": ["fear", 1]}

func describe(fx: Dictionary) -> Array:
	## [[text, +1 | 0 | -1], ...]
	var out := []
	for k in fx:
		if k == "cash":
			out.append([("+" if float(fx[k]) > 0 else "−") + money(absf(float(fx[k]))), 1 if float(fx[k]) > 0 else -1])
		elif k == "abroad_share":
			out.append([Tx.t("%d%% of the money abroad is lost") % int(round(-100.0 * float(fx[k]))), -1])
		elif k == "who_do":
			out.append([Tx.t({"jail": "he is arrested", "gone": "an accident", "empty": "he loses his post"}[fx[k]]), 0])
		elif k == "film":
			out.append([Tx.t("the report is backed by footage"), 1])
		elif k == "lie_out":
			out.append([Tx.t("the false report is corrected"), 1])
		elif FX.has(k):
			var label: String = Tx.t(FX[k][0])
			if not hydra() and k == "knows":
				label = Tx.t("suspicion")
			out.append(["%s %s%d" % [label, "+" if float(fx[k]) > 0 else "−", int(absf(float(fx[k])))], int(signf(float(fx[k]))) * int(FX[k][1])])
	return out

func apply(fx: Dictionary, who: String) -> String:
	var news := ""
	var p := person(who)
	for k in fx:
		var x = fx[k]
		match k:
			"cash", "trust", "knows", "army", "talks", "abroad":
				_add(k, float(x))
			"fear":
				s()["fear"] = clampf(float(s().get("fear", 0.0)) + float(x), 0.0, 40.0)
			"mod", "mod2":        # [politics key, how much, weeks]: what the army or the country feels for a while
				sim.politics.add_mod(F, str(x[0]), float(x[1]), int(x[2]), "story")
			"abroad_share":
				s()["abroad"] = float(s()["abroad"]) * (1.0 + float(x))
			"loyal":
				_loyal_all(float(x))
			"who_loyal":
				if not p.is_empty():
					_loyal(p, float(x))
			"dossier":
				if not p.is_empty():
					p["dossier"] = clampf(float(p["dossier"]) + float(x), 0.0, 100.0)
			"who_do":
				if not p.is_empty() and p["state"] != "empty":
					news = _remove(p, str(x))
			"film":
				for l in s()["lies"]:
					l["film"] = true
			"town_out":   # the town of the story about the lie
				var l := lie_at(stories.town())
				if not l.is_empty():
					s()["lies"].erase(l)
			"lie_out":
				if not s()["lies"].is_empty():
					s()["lies"].pop_front()
			"supply", "manpower", "stability", "war_support":
				sim.events._stat(F, k, float(x))
	return news

func answer(i: int) -> String:
	## The player's choice on the card; returns what came of it.
	var a: Dictionary = s()["ask"]
	if str(a.get("kind", "")) != "card":
		s()["ask"] = {}
		return ""
	var c := card(str(a["card"]))
	var o: Dictionary = c["options"][clampi(i, 0, c["options"].size() - 1)]
	var who := str(a["who"])
	s()["ask"] = {}
	var out := fill(str(o.get("after", "")), who)
	var news := apply(o["fx"], who)
	if out == "":
		out = news          # a page that tells the news itself needs no second telling
	var hit: bool = o.has("risk") and _roll("risk" + str(c["id"])) < float(o["risk"]["chance"])
	if hit:
		out = fill(str(o["risk"]["text"]), who) if Stories.is_page(str(c["id"])) else (out + "\n\n" + fill(str(o["risk"]["text"]), who)).strip_edges()
		apply(o["risk"]["fx"], who)
	if Stories.is_page(str(c["id"])):
		stories.answered(str(c["id"]), o, hit)
	_log("%s: %s" % [c["title"], fill(str(o["text"]), who)])
	_press()
	return out

func pass_ask() -> void:
	## Nobody answered before the next turn: the cheapest way out.
	var a: Dictionary = s()["ask"]
	if str(a.get("kind", "")) == "card":
		var c := card(str(a["card"]))
		for i in c["options"].size():
			if float(c["options"][i]["fx"].get("cash", 0.0)) >= 0.0:
				answer(i)
				return
		answer(0)
	elif str(a.get("kind", "")) == "fork":
		set_goal(goal() if goal() != "" else "peace")
	elif str(a.get("kind", "")) == "report":
		report("done" if order_done() else "truth")
	s()["ask"] = {}

# ------------------------------------------------------------------ end of turn

func end_turn() -> void:
	if not on() or over() or not w.factions[F]["alive"]:
		return
	var st := s()
	if not st["ask"].is_empty():
		pass_ask()
	_steal()
	_write_off()
	_land_week()
	_riots_week()
	if not in_power():
		_boss_week()
		_lies_week()
		if hydra():
			_hydra_week()
		else:
			_reform_week()
		if st["order"].is_empty() and w.turn >= int(st["order_next"]) and st["ask"].is_empty() and not sim.outcome.wars(F).is_empty():
			_give_order()
		elif not st["order"].is_empty() and w.turn + 1 >= int(st["order"]["due"]) and st["ask"].is_empty():
			st["order"]["due"] = w.turn + 1
			st["ask"] = {"kind": "report"}
	_fill_desks()
	_card_week()
	_press()

func _land_week() -> void:
	var st := s()
	var now: Array = w.regions_of(F)
	var lost: Array = st["land"].filter(func(id): return not id in now)
	var got: Array = now.filter(func(id): return not id in st["land"])
	var moved: Array = lost + got      # a village changing hands does not break the silence of the front, a town does
	st["quiet"] = 0 if moved.any(func(id): return w.hub(id)) or w.land_in(moved) >= 0.2 else int(st["quiet"]) + 1
	st["land"] = now
	if in_power():
		st["fear"] = maxf(0.0, float(st.get("fear", 0.0)) - 1.0)
		if goal() == "peace":
			_add("army", -UNREST)
			sim.events._stat(F, "stability", RELIEF)
			_add("talks", peace_step())
		return
	for id in lost:
		_add("trust", -5.0 * _kremlin_worth(id))
		st["lost_land"] = float(st["lost_land"]) + w.size(id)
		_log(Words.pick("Наши войска оставили регион: %s", "Our troops have left the region: %s") % w.regions[id]["name"], -1)
	for id in got:
		_add("trust", 5.0 * _kremlin_worth(id))
		_log(Words.pick("Наши войска заняли регион: %s", "Our troops have occupied the region: %s") % w.regions[id]["name"], 1)
	if hydra() and int(st["quiet"]) == 0:      # by the same rule as the silence: on the map of districts some village changes hands almost every week
		_add("talks", -6.0)

func _kremlin_worth(id: String) -> float:
	## What a region is worth in the Kremlin: a district with a key town almost half of an old region, a rural one its own size.
	return 1.0 if not w.regions[id].has("area") else clampf(w.size(id) * 1.3, 0.35 if w.hub(id) else 0.1, 1.0)

func _riots_week() -> void:
	## The country at its limit: the man in the Kremlin stays, and somebody has to answer.
	if not s().has("riots"):
		return
	s().erase("riots")
	_add("army" if in_power() else "trust", RIOTS)
	_log(Words.pick("В столице прошли беспорядки, на улицы вывели солдат", "There were riots in the capital, and soldiers were brought onto the streets") if in_power() else Words.pick("В столице прошли беспорядки. Президент требует от вас объяснений", "There were riots in the capital. The president demands an explanation from you"), -1)

func _boss_week() -> void:
	var st := s()
	var t: Dictionary = TONES[int(st["tone"])]
	_add("trust", float(t["trust"]) - (0.3 if hydra() else WEARY))
	_add("knows", float(t["knows"]))
	if _leader() != str(st["boss"]):
		# The old master has fallen without us; the new one starts with a clean sheet.
		st["boss"] = _leader()
		st["trust"] = 45.0
		st["knows"] = 0.5 * float(st["knows"])
		st["lies"] = []
		st["order"] = {}
		st["ask"] = {"kind": "news", "title": "Power Changes Hands in the Kremlin", "text": Tx.t("The country has a new president. On his very first day he asked for the maps of the front and the General Staff's financial documents. Your report is scheduled for tomorrow.")}
		_log(Tx.t("There is a new president in the Kremlin"), 0)

func _hydra_week() -> void:
	var st := s()
	var level := 0.0
	for b in BRANCHES:
		level += float(NOISE[int(st["levels"][b])]) * grip(b)
	_add("knows", level)
	for p in present():
		_loyal(p, float(TRIBUTES[int(st["tribute"])]["loyal"]) + 0.15 * (int(st["levels"][p["branch"]]) - 1))
	if st["talking"]:
		if float(st["cash"]) < TALKS_COST:
			st["talking"] = false
			_log(Tx.t("The talks have stopped: the go-betweens have not been paid"), -1)
		else:
			_add("cash", -TALKS_COST)
			_add("knows", 0.8)
			st["talks"] = clampf(float(st["talks"]) + talk_step(), 0.0, 100.0)
			if float(st["talks"]) >= 100.0 and not st.has("talks_told"):
				st["talks_told"] = true
				_log(Tx.t("The terms of the armistice are agreed. Now the president's signature is needed."), 1)

func _reform_week() -> void:
	var st := s()
	_add("army", float(TONES[int(st["tone"])]["army"]))
	_add("knows", 0.2 + (0.4 if float(st["army"]) > 50.0 else 0.0))
	for p in st["people"]:
		if not p["case"]:
			continue
		p["dossier"] = minf(100.0, float(p["dossier"]) + CASE_STEP)
		_add("knows", 0.5 if p["head"] else 0.25)
		if float(p["dossier"]) >= 100.0:
			p["case"] = false
			_log(Tx.t("The investigation is complete: %s") % _named(p), 1)
	for b in BRANCHES:
		if grip(b) <= 0.0 and not st["seen"].has("clean_" + str(b)):
			st["seen"]["clean_" + str(b)] = w.turn
			_add("army", 4.0)
			_add("trust", 4.0)
			_log(Words.pick("Проверка отдела закончена, нарушения устранены: %s", "The inspection of the department is complete, and the violations have been dealt with: %s") % Tx.t(BRANCHES[b]["name"]).to_lower(), 1)
	# The hydra bites back.
	if _roll("bite") < 0.35 * dirty():
		var i := int(_roll("bites") * 3.0) % 3
		match i:
			0:
				_add("trust", -4.0)
				_log(Words.pick("Генералы отправили в Кремль жалобу на ваши расследования", "The generals have sent the Kremlin a complaint about your investigations"), -1)
			1:
				var gone := minf(120.0, float(w.factions[F]["stock"]["supply"]))
				w.factions[F]["stock"]["supply"] = float(w.factions[F]["stock"]["supply"]) - gone
				_log(Words.pick("Поезд с припасами не прибыл к месту назначения", "A supply train did not arrive at its destination"), -1)
			2:
				for op in sim.offensives.ops_of(F):
					for e in op["intel"]:
						op["intel"][e] = minf(100.0, float(op["intel"][e]) + 20.0)
				_log(Tx.t("The enemy has learned of our plans; the source of the leak is being sought"), -1)
