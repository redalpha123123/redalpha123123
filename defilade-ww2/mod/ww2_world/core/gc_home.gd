extends RefCounted
## The country behind the front: how tired people are and whether the government still has their consent.
## Only for a player's democracy that has a campaign book (data/world2026/campaign_*.json); loads the book for gc_allies too.
##   weary     0..100  grows with the length of the war, losses and call-up; falls with land taken back, rest, elections.
##                     Above TIRED it costs men, stability and the will to fight (state in home_fx, read by gc_politics.sum)
##   majority  0..100  votes the government has in parliament. Hard laws (HARD) need 50, otherwise only a decree is left
##   martial law       has to be prolonged every "martial_every" weeks; while it lasts there are no elections
##   elections         a campaign of some weeks, then the country judges; a lost one brings a new government and new courses
## Falls of the government (gc_nation) are counted: gc_outcome ends the campaign at the third.
## State in factions[f].home: {weary, majority, next, delays, vote_at, voted, result, d, why, rest_next, talk_next, lost, falls, card}.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Politics := preload("gc_politics.gd")
const Nation := preload("gc_nation.gd")
const Difficulty := preload("gc_difficulty.gd")
const TIRED := 30.0
const PROTEST := 65.0
const LOSS_WEARY := 0.04           # a point for 25 squads lost in a week
const LOSS_CAP := 1.2
const HARD := ["call:1", "word:1"]
const VOTES := 50.0
const VOTE_COST := 3.0             # a hard law passed costs votes
const DECREE := {"stability": -5.0, "weary": 3.0}
const DELAYS_FREE := 2             # prolongations nobody minds
const DELAY_COST := 6.0
const GREAT := {"stability": 1.2, "weary": -0.8}      # a decisive or heroic battle the player led himself
const LAND_CALM := 2.0             # stability for a region taken back
const REST := {"manpower": 400.0, "weary": -7.0, "every": 8}
const TALK := {"supply": 120.0, "majority": 7.0, "every": 4}
const CONCEDE := {"supply": 150.0, "majority": 5.0}
const WON := {"stability": 12.0, "war_support": 6.0, "weary": -15.0, "majority": 66.0}
const LOST := {"stability": 6.0, "war_support": -4.0, "weary": -10.0, "majority": 56.0}
const FALL_MAJORITY := 45.0
const FALL_STABILITY := 48.0       # people give a new government some time
const VOTE_PAUSE := 30             # weeks between two elections
const WHY := {"time": "the war goes on", "losses": "losses at the front", "land_back": "land taken back", "land_lost": "land lost", "rest": "the longest serving went home",
	"decree": "government by decree", "vote": "elections", "calm": "a calm rear", "event": "events", "win": "a great victory"}

var w = null
var sim = null
var book := {}
var rng := RandomNumberGenerator.new()

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func _load(f: String) -> void:
	var path: String = str(w.data_dir).path_join("campaign_%s.json" % f.to_lower())
	if not book.is_empty() or f == "" or w.data_dir == "" or not FileAccess.file_exists(path):
		return
	var d = w.read_json(path)
	if d is Dictionary and d.has("home"):
		book = d
		sim.allies.book = d.get("allies", {})
	for e in book.get("cards", []):
		e["chain_only"] = true
		e["country"] = "ANY"
		e["style"] = "country"
		sim.events.events[str(e["id"])] = e

func active(f: String) -> bool:
	return str(book.get("country", "-")) == f and w.factions.has(f) and w.factions[f]["alive"] and not w.factions[f].get("ai", true) and sim.nation.active(f)

func of(f: String) -> Dictionary:
	return w.factions.get(f, {}).get("home", {})

func begin(f: String) -> void:
	## Also for a save made before this module, and after loading: the cards that show the state are built anew.
	_load(f)
	if not active(f):
		return
	var fd: Dictionary = w.factions[f]
	if not fd.has("allies"):
		sim.allies.begin(f)
	if not fd.has("home"):
		var n: Dictionary = book["home"]
		fd["home"] = {"weary": float(n["weary"]), "majority": float(n["majority"]), "next": w.turn + int(n["martial_first"]), "delays": 0, "vote_at": 0, "voted": -99,
			"d": 0.0, "why": [], "rest_next": 0, "talk_next": 0, "lost": _lost(f), "falls": 0, "own": _own(f), "own0": _own(f), "support0": float(fd.get("war_support0", 60.0))}
	_spread(f)
	sim.allies.cards(f)
	_martial_card(f)

func _lost(f: String) -> float:
	return float(w.factions[f].get("losses", {}).get("infantry", 0.0)) / sim.Machines.SQUAD_MEAN      # in squads: the numbers of the book are for them

func _great(f: String) -> int:
	var fights: Dictionary = sim.outcome.aim(f).get("fights", {})
	return int(fights.get("decisive", 0)) + int(fights.get("heroic", 0))

func _own(f: String) -> float:
	return w.land_in(w.regions_of(f).filter(func(id): return str(w.regions[id].get("core", "")) == f))

func tire(f: String, points: float, why: String) -> void:
	var h := of(f)
	if h.is_empty() or points == 0.0:
		return
	if points > 0.0:
		points *= Difficulty.strain(w, f)
	h["weary"] = clampf(float(h["weary"]) + points, 0.0, 100.0)
	for x in h["why"]:
		if x[0] == why:
			x[1] = float(x[1]) + points
			return
	h["why"].append([why, points])

static func why_text(key: String) -> String:
	if key.begins_with("course:"):
		var p := key.split(":")
		return "«%s»" % Tx.t(Politics.COURSES[p[1]]["options"][int(p[2])]["name"])
	return Tx.t(WHY.get(key, key))

func votes(f: String, add: float) -> void:
	if not of(f).is_empty():
		of(f)["majority"] = clampf(float(of(f)["majority"]) + add, 0.0, 100.0)

func voting(f: String) -> bool:
	return int(of(f).get("vote_at", 0)) > 0

# ------------------------------------------------------------------ what it does to the country

func effects(f: String) -> Dictionary:
	var h := of(f)
	var over := maxf(0.0, float(h["weary"]) - TIRED) / 100.0
	var fx := {}
	if over > 0.0:
		fx = {"men": -0.5 * over, "stability": -0.6 * over, "persist": -0.4 * over}
	if voting(f):
		for k in ["prep", "secrecy"]:
			fx[k] = float(fx.get(k, 0.0)) - 0.1
	return fx

func _spread(f: String) -> void:
	w.factions[f]["home_fx"] = effects(f)
	# A tired country does not get its first enthusiasm back.
	w.factions[f]["war_support0"] = float(of(f)["support0"]) - 0.5 * maxf(0.0, float(of(f)["weary"]) - TIRED)

func felt(f: String) -> void:
	## Weariness changed in the middle of a week (an event): the country feels it at once, as it does after a decision at the desk.
	if not of(f).is_empty():
		_spread(f)

func majority_target(f: String) -> float:
	var fd: Dictionary = w.factions[f]
	return clampf(20.0 + 0.45 * float(fd["stability"]) + 0.4 * float(fd["war_support"]) - 0.3 * float(of(f)["weary"]) - DELAY_COST * maxi(0, int(of(f)["delays"]) - DELAYS_FREE), 10.0, 85.0)

# ------------------------------------------------------------------ the week

func end_turn() -> void:
	for f in w.factions:
		if active(f):
			begin(f)
			sim.allies.end_turn(f)
			_week(f)

func _week(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	var h := of(f)
	if w.enemies_of(f).is_empty():
		tire(f, -1.0, "calm")
	else:
		tire(f, 0.7, "time")
	var lost := _lost(f)
	tire(f, minf(LOSS_CAP, LOSS_WEARY * maxf(0.0, lost - float(h["lost"]))) * Politics.mult(fd, "grief"), "losses")
	h["lost"] = lost
	var own := _own(f)
	var more: float = own - float(h["own"])
	if absf(more) > 0.001:
		tire(f, -3.0 * more if more > 0.0 else -2.0 * more, "land_back" if more > 0.0 else "land_lost")
		sim.politics._stat(f, {"stability": LAND_CALM * maxf(0.0, more)})
		h["own"] = own
	var great := _great(f)
	var fresh: int = great - int(h.get("great", 0))
	h["great"] = great
	if fresh > 0:
		tire(f, GREAT["weary"] * fresh, "win")
		sim.politics._stat(f, {"stability": GREAT["stability"] * fresh})
	for x in [["call", 1, 0.3], ["call", -1, -0.2], ["lives", 1, 0.15], ["lives", -1, -0.15]]:
		if sim.politics.course(f, x[0]) == x[1]:
			tire(f, x[2], "course:%s:%d" % [x[0], x[1]])
	if float(fd["stability"]) >= 55.0:
		tire(f, -0.25, "calm")
	# Victories lift the mood, a tired country comes down from it sooner.
	fd["war_support"] = clampf(float(fd["war_support"]) - 0.12 * maxf(0.0, float(fd["war_support"]) - float(fd["war_support0"]) - 15.0), 0.0, 100.0)
	h["majority"] = float(h["majority"]) + 0.1 * (majority_target(f) - float(h["majority"]))
	h["week"] = h["why"]
	h["why"] = []
	if int(fd.get("falls", 0)) > int(h["falls"]):
		_fallen(f)
	elif voting(f):
		if w.turn >= int(h["vote_at"]):
			_election(f)
	elif w.turn >= int(h["next"]) and w.player_events.is_empty() and not w.enemies_of(f).is_empty():
		_martial_card(f)
		sim.events.fire(sim.events.events["home_martial"], f, str(fd["capital"]))
		h["next"] = w.turn + int(book["home"]["martial_every"])
	_spread(f)

func _fallen(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	of(f)["falls"] = int(fd["falls"])
	of(f)["majority"] = FALL_MAJORITY
	fd["stability"] = FALL_STABILITY
	fd.erase("courses")
	sim.allies.add(f, "ALL", -4.0, "fall")
	sim.events.fire(sim.events.events["home_fall"], f, str(fd["capital"]))

# ------------------------------------------------------------------ hard laws

func law(f: String, line: String, to: int) -> Dictionary:
	## {} when parliament is not asked; else {passes, text}. Called by gc_politics.
	if of(f).is_empty() or not active(f) or not ("%s:%d" % [line, to] in HARD):
		return {}
	if float(of(f)["majority"]) >= VOTES:
		return {"passes": true, "text": Words.pick("В парламенте достаточно голосов для этого решения.", "There are enough votes in parliament for this decision.")}
	return {"passes": false, "text": Words.pick("Голосов в парламенте не хватает. Продлить военное положение можно указом, но это вызовет протесты и критику союзников.", "There are not enough votes in parliament. Martial law can be extended by decree, but this will bring protests and criticism from the allies.")}

func passed(f: String, line: String, to: int) -> void:
	var l := law(f, line, to)
	if l.is_empty():
		return
	if l["passes"]:
		votes(f, -VOTE_COST)
	else:
		_decree(f)

func _decree(f: String) -> void:
	sim.politics._stat(f, {"stability": DECREE["stability"]})
	tire(f, DECREE["weary"], "decree")
	_spread(f)
	sim.allies.happened(f, "decree")

# ------------------------------------------------------------------ the player's steps

func can_rest(f: String) -> Dictionary:
	var left: int = int(of(f)["rest_next"]) - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("Possible again in %d weeks") % left)}
	if float(w.factions[f]["stock"]["manpower"]) < REST["manpower"]:
		return {"ok": false, "text": Tx.t("There is nobody to replace them: %s men are needed") % Words.men(REST["manpower"])}
	return {"ok": true, "text": Words.pick("На замену нужно людей: %s. Возвращение солдат домой уменьшит усталость от войны.", "Replacements needed: %s men. The soldiers' return home will ease war weariness.") % Words.men(REST["manpower"])}

func rest(f: String) -> Dictionary:
	var chk := can_rest(f)
	if not chk["ok"]:
		return chk
	w.factions[f]["stock"]["manpower"] = float(w.factions[f]["stock"]["manpower"]) - REST["manpower"]
	of(f)["rest_next"] = w.turn + int(REST["every"])
	tire(f, REST["weary"], "rest")
	_spread(f)
	return _say(f, Tx.t("The soldiers who had served longest have returned home. New replacements have taken their place at the front."))

func can_talk(f: String) -> Dictionary:
	var left: int = int(of(f)["talk_next"]) - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("Possible again in %d weeks") % left)}
	if float(w.factions[f]["stock"]["supply"]) < TALK["supply"]:
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % TALK["supply"]}
	return {"ok": true, "text": Words.pick("На проекты в их округах уйдёт припасов: %d. В обмен фракции поддержат правительство.", "Projects in their districts will take supplies: %d. In exchange the parties will support the government.") % int(TALK["supply"])}

func talk(f: String) -> Dictionary:
	var chk := can_talk(f)
	if not chk["ok"]:
		return chk
	w.factions[f]["stock"]["supply"] = float(w.factions[f]["stock"]["supply"]) - TALK["supply"]
	of(f)["talk_next"] = w.turn + int(TALK["every"])
	votes(f, TALK["majority"])
	return _say(f, Tx.t("The parties received funds for their districts and promised to support the government."))

func can_call(f: String) -> Dictionary:
	if of(f).is_empty():
		return {"ok": false, "text": Tx.t("No politics for this faction")}
	if voting(f):
		return {"ok": false, "text": Tx.one(Tx.t("The campaign is under way: %d weeks to the vote") % maxi(0, int(of(f)["vote_at"]) - w.turn))}
	var left: int = int(of(f)["voted"]) + VOTE_PAUSE - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("The country voted not long ago: %d weeks") % left)}
	return {"ok": true, "text": Tx.one(Tx.t("The vote is in %d weeks. Until then operations are prepared more slowly and the enemy learns more.") % int(book["home"]["campaign"]))}

func call_election(f: String, weeks := 0) -> Dictionary:
	var chk := can_call(f)
	if not chk["ok"]:
		return chk
	of(f)["vote_at"] = w.turn + (weeks if weeks > 0 else int(book["home"]["campaign"]))
	_spread(f)
	return _say(f, Tx.t("Elections are called. Martial law is lifted for the day of the vote."))

func _say(f: String, text: String) -> Dictionary:
	w.note("politics", text, {"faction": f})
	return {"ok": true, "text": text}

# ------------------------------------------------------------------ elections

func forecast(f: String) -> float:
	## Votes for the government in percent, as the polls see it; the vote itself may differ by SURPRISE.
	var fd: Dictionary = w.factions[f]
	var h := of(f)
	return clampf(50.0 + 0.3 * (float(fd["war_support"]) - 60.0) + 0.3 * (float(fd["stability"]) - 42.0) - 0.35 * (float(h["weary"]) - 42.0) \
		+ 2.0 * (_own(f) - float(h["own0"])), 15.0, 85.0)

const SURPRISE := 5.0

func _election(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	var h := of(f)
	rng.seed = hash("%d|%d|%s|vote" % [w.seed, w.turn, f])
	var got := clampf(forecast(f) + rng.randf_range(-SURPRISE, SURPRISE), 10.0, 90.0)
	var won := got >= 50.0
	var r: Dictionary = WON if won else LOST
	h["vote_at"] = 0
	h["voted"] = w.turn
	h["result"] = got
	h["delays"] = 0
	h["next"] = w.turn + int(book["home"]["martial_every"])
	h["majority"] = r["majority"]
	sim.politics._stat(f, {"stability": r["stability"], "war_support": r["war_support"]})
	tire(f, r["weary"], "vote")
	sim.allies.happened(f, "vote")
	if not won:
		fd.erase("courses")          # the new government starts from the middle
		fd.erase("promise")
		fd["leader"] = {"name": "Newly elected president", "name_ru": "Новый избранный президент", "title": "elected", "photo": ""}
	w.note("election", Words.pick("Выборы: правительство остаётся" if won else "Выборы: правительство уходит", "Elections: the government stays" if won else "Elections: the government goes"), {"faction": f})
	sim.events.fire(sim.events.events["home_result_won" if won else "home_result_lost"], f, str(fd["capital"]))

# ------------------------------------------------------------------ cards

func _martial_card(f: String) -> void:
	for id in ["home_result_won", "home_result_lost", "home_fall"]:
		var c: Dictionary = sim.events.events.get(id, {})
		if not c.is_empty():
			c["options"] = [{"text": str(c.get("option", "OK")), "ai": 1, "effects": []}]
	var e: Dictionary = sim.events.events.get("home_martial", {})
	if e.is_empty():
		return
	var sure: bool = float(of(f)["majority"]) >= VOTES
	e["options"] = [
		{"text": Tx.t("Put the extension to a vote.") if sure else Tx.t("Extend martial law by decree."), "ai": 2, "effects": [{"do": "home", "act": "prolong"}]},
		{"text": Tx.t("Make a deal with the parties and fund their districts."), "ai": 1, "effects": [{"do": "home", "act": "concede"}]},
		{"text": Tx.t("Call an election."), "ai": 0, "effects": [{"do": "home", "act": "call"}]}]

func effect(ef: Dictionary, f: String) -> void:
	## {"do": "home", "act": "prolong" | "concede" | "call"} and {"do": "election", "in": weeks} of event options.
	if of(f).is_empty():
		return
	match str(ef.get("act", "call")):
		"prolong":
			if float(of(f)["majority"]) < VOTES:
				_decree(f)
				sim.events.told["text"] = Words.pick("Глава государства продлил военное положение указом, без голосования в парламенте. Оппозиция назвала решение незаконным, в столице прошёл протест.", "The head of state extended martial law by decree, without a vote in parliament. The opposition called the decision unlawful, and there was a protest in the capital.")
			else:
				sim.events.told["text"] = Words.pick("Парламент большинством голосов продлил военное положение.", "Parliament has extended martial law by a majority vote.")
			of(f)["delays"] = int(of(f)["delays"]) + 1
		"concede":
			w.factions[f]["stock"]["supply"] = maxf(0.0, float(w.factions[f]["stock"]["supply"]) - CONCEDE["supply"])
			votes(f, CONCEDE["majority"])
			sim.events.told["text"] = Words.pick("Правительство выделило средства на мост и больницу в округах депутатов. В ответ две фракции пообещали поддержать его в парламенте.", "The government allotted funds for a bridge and a hospital in the deputies' districts. In return two parties promised to support it in parliament.")
			of(f)["delays"] = int(of(f)["delays"]) + 1
		"call":
			if call_election(f, int(ef.get("in", 0)))["ok"]:
				sim.events.told["text"] = Words.pick("Выборы назначены, предвыборная кампания началась. До дня голосования операции будут готовиться медленнее, а противнику станет легче узнавать наши планы.", "Elections have been called, and the campaign has begun. Until polling day operations will take longer to prepare, and it will be easier for the enemy to learn our plans.")
	_spread(f)

func describe(ef: Dictionary, f: String) -> String:
	if of(f).is_empty():
		return ""
	match str(ef.get("act", "call")):
		"prolong":
			var t: String = Tx.t("Votes: %d of 100, 50 are needed.") % int(of(f)["majority"])
			if float(of(f)["majority"]) < VOTES:
				t += " " + Tx.t("By decree: stability −%d, weariness +%d, allies will object.") % [int(-DECREE["stability"]), int(DECREE["weary"])]
			return t + " " + Tx.t("From the third time in a row on, parliament and people trust the government less.")
		"concede":
			return Tx.t("−%d supply, majority +%d, no decree is needed") % [int(CONCEDE["supply"]), int(CONCEDE["majority"])]
		"call":
			var chk := can_call(f)
			return chk["text"] + (" " + (Words.pick("По опросам, правительство устоит.", "The polls say the government will hold.") if forecast(f) >= 50.0 else Words.pick("По опросам, правительство проиграет.", "The polls say the government will lose.")) if chk["ok"] else "")
	return ""
