extends RefCounted
## Allies of the player's country, each with an interest of its own (data/world2026/campaign_*.json).
## One number per ally, trust 0..100. It decides
##   the share of its income the ally sends (gc_nation.aid_share)   none below COLD, FULL at 50, double at 100
##   its gift from trust WARM on: roads, intelligence, armour... (state_fx, read by gc_politics.sum)
## Trust moves with what the player does anyway: courses, operations, strikes, land. What pleases one angers another.
## On top of that the player deals with them:
##   trips   one every TRIP_EVERY weeks: visit (trust) or plead (help now, paid with trust); a rival takes offence
##   deals   an ally asks for something for some weeks: half of the help at once, half when the word is kept
## State in factions[f].allies: {id: {trust, d, why: [[key, points]], deal}}, trip_next, ally_offer, offer_next, ally_seen.
## AI countries have none of this: their backers simply send gc_nation.AID_DEFAULT.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Lang := preload("gc_lang.gd")
const Politics := preload("gc_politics.gd")
const FULL := 0.045
const COLD := 20.0
const WARM := 65.0
const AT_HOME := 0.5            # an ally with a rising of its own sends half
const PULL := 0.03              # a week back toward the ally's usual attitude
const TRIP_EVERY := 3
const VISIT := {"trust": 7.0, "rival": -2.0, "supply": 30.0}
const PLEAD := {"trust": -10.0, "from": 40.0}
const OFFER_EVERY := [3, 5]
const OFFER_FROM := 30.0
const DEALS_MAX := 2
const KEPT := 8.0
const BROKEN := -15.0
const BROKEN_OTHERS := -3.0
const SIGN_RIVAL := -3.0
const REFUSED := -1.0
const HAGGLE := {"chance": 0.5, "more": 1.5, "trust": -4.0}
const LOW_STABILITY := 35.0
const CARD := "ally_deal"      # (the scenario has an event "ally_offer")
const WHY := {"op_success": "a successful operation", "op_failed": "a failed operation", "deep_strike": "a strike deep into the enemy's country",
	"foreign_land": "we hold foreign land", "land_back": "land taken back", "land_lost": "land lost", "unrest": "the country is restless",
	"kept": "a promise kept", "broken": "a promise broken", "vote": "free elections", "decree": "government by decree", "visit": "our visit", "plead": "we asked for help",
	"rival": "we went to a rival", "deal_kept": "a deal kept", "deal_broken": "a deal broken", "refused": "we turned an offer down", "fall": "the government fell", "event": "events"}

var w = null
var sim = null
var book := {}
var rng := RandomNumberGenerator.new()

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func of(f: String) -> Dictionary:
	return w.factions.get(f, {}).get("allies", {})

func begin(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	fd["allies"] = {}
	for a in book:
		if w.factions.has(a):
			fd["allies"][a] = {"trust": float(book[a]["base"]), "d": 0.0, "why": [], "deal": {}}
	fd["ally_seen"] = _count(f)
	fd["offer_next"] = w.turn + 2
	_spread(f)

func trust(f: String, a: String) -> float:
	return float(of(f).get(a, {}).get("trust", 50.0))

func add(f: String, a: String, points: float, why: String) -> void:
	## Trust changes for a reason; the reasons of the week are kept for the desk.
	if a == "ALL":
		for x in of(f):
			add(f, x, points, why)
		return
	var st: Dictionary = of(f).get(a, {})
	if st.is_empty() or points == 0.0:
		return
	st["trust"] = clampf(float(st["trust"]) + points, 0.0, 100.0)
	st["d"] = float(st["d"]) + points
	for x in st["why"]:
		if x[0] == why:
			x[1] = float(x[1]) + points
			return
	st["why"].append([why, points])

func happened(f: String, key: String, times := 1.0) -> void:
	## Something every ally has an opinion on ("likes" in the data).
	for a in of(f):
		add(f, a, float(book.get(a, {}).get("likes", {}).get(key, 0.0)) * times, key)

static func why_text(key: String) -> String:
	if key.begins_with("course:"):
		var p := key.split(":")
		return "«%s»" % Tx.t(Politics.COURSES[p[1]]["options"][int(p[2])]["name"])
	return Tx.t(WHY.get(key, key))

# ------------------------------------------------------------------ what trust is worth

static func share_at(t: float) -> float:
	return 0.0 if t < COLD else FULL * t / 50.0

func gives(f: String, a: String) -> float:
	## Supply a week from this ally as things stand.
	if not (f in sim.nation.aid_targets(a)):
		return 0.0
	return float(sim.nation.income(a)["supply"]) * sim.nation.aid_share(a)

func _spread(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	var fx := {}
	for a in fd["allies"]:
		if w.factions[a].get("ai", true):
			sim.nation.set_aid_share(a, share_at(trust(f, a)) * (1.0 if w.enemies_of(a).is_empty() else AT_HOME))
		if trust(f, a) >= WARM and w.factions[a]["alive"]:
			for k in book.get(a, {}).get("gift", {}):
				fx[k] = float(fx.get(k, 0.0)) + float(book[a]["gift"][k])
	fd["ally_fx"] = fx

# ------------------------------------------------------------------ the week

func _count(f: String) -> Dictionary:
	var own := []
	var foreign := 0.0
	for id in w.regions_of(f):
		if str(w.regions[id].get("core", "")) == f:
			own.append(id)
		elif w.enemies_of(f).has(str(w.regions[id].get("core", ""))):
			foreign += w.size(id)
	return {"own": own, "foreign": foreign}

func deep_strikes(f: String) -> int:
	## This week's strikes on the enemy's own country with deep weapons.
	var n := 0
	for i in range(w.log.size() - 1, -1, -1):
		var e: Dictionary = w.log[i]
		if int(e["turn"]) < w.turn:
			break
		if e["kind"] == "strike" and str(e.get("faction", "")) == f and str(sim.strikes.WEAPONS.get(str(e.get("weapon", "")), {}).get("tier", "")) == "deep" \
				and str(w.regions.get(str(e.get("region", "")), {}).get("core", f)) != f:
			n += 1
	return n

func end_turn(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	for a in fd["allies"]:
		var st: Dictionary = fd["allies"][a]
		st["shown"] = {"d": st["d"], "why": st["why"]}     # what the player did himself since the last week
		st["d"] = 0.0
		st["why"] = []
	var was: Dictionary = fd["ally_seen"]
	var now := _count(f)
	fd["ally_seen"] = now
	var back: float = w.land_in(now["own"].filter(func(id): return not (id in was["own"])))
	var lost: float = w.land_in(was["own"].filter(func(id): return not (id in now["own"])))
	var deep := deep_strikes(f)
	happened(f, "land_back", back)
	happened(f, "land_lost", lost)
	happened(f, "deep_strike", minf(2.0, deep))
	happened(f, "foreign_land", minf(4.0, float(now["foreign"])))
	if float(fd["stability"]) < LOW_STABILITY:
		happened(f, "unrest")
	for d in w.offensives_done:
		if d["faction"] == f and int(d["turn"]) == w.turn and d["result"] in ["success", "failed"]:
			happened(f, "op_" + str(d["result"]))
	for line in Politics.COURSES:
		var c: int = sim.politics.course(f, line)
		if c != 0:
			happened(f, "course:%s:%d" % [line, c])
	for a in fd["allies"]:
		var st: Dictionary = fd["allies"][a]
		st["trust"] = clampf(float(st["trust"]) + PULL * (float(book.get(a, {}).get("base", 50.0)) - float(st["trust"])), 0.0, 100.0)
		_check_deal(f, a, deep, int(now["foreign"]) - int(was["foreign"]))
		for x in st["shown"]["why"]:          # one list for the desk: the player's own steps and the week's events
			var met := false
			for y in st["why"]:
				if y[0] == x[0]:
					y[1] = float(y[1]) + float(x[1])
					met = true
			if not met:
				st["why"].append(x)
		st["shown"] = {"d": float(st["d"]) + float(st["shown"]["d"]), "why": st["why"]}
		st["d"] = 0.0
		st["why"] = []
	_spread(f)
	_offer(f)

# ------------------------------------------------------------------ trips

func can_trip(f: String, a: String, plead := false) -> Dictionary:
	if not of(f).has(a) or not w.factions[a]["alive"]:
		return {"ok": false, "text": Tx.t("There is nobody to talk to")}
	var left: int = int(w.factions[f].get("trip_next", -99)) - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("The next trip is possible in %d weeks") % left)}
	if plead:
		if not (f in sim.nation.aid_targets(a)):
			return {"ok": false, "text": Tx.t("This country has a war of its own")}
		if trust(f, a) < PLEAD["from"]:
			return {"ok": false, "text": Words.pick("Отношения пока недостаточно близкие, чтобы просить о срочной помощи.", "Relations are not yet close enough to ask for urgent help.")}
		var h := help(a)
		return {"ok": true, "text": Words.pick("Сразу пришлют припасов %d и людей %s. Частые просьбы портят отношения.", "They will send %d supplies and %s men at once. Frequent requests harm relations.") % [int(h["supply"]), Words.men(h["manpower"])]}
	if float(w.factions[f]["stock"]["supply"]) < VISIT["supply"]:
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % VISIT["supply"]}
	var t: String = Words.pick("Официальный визит улучшит отношения. Потребуется припасов: %d.", "An official visit will improve relations. Supplies needed: %d.") % int(VISIT["supply"])
	var r := rivals(f, a)
	return {"ok": true, "text": t + ("" if r.is_empty() else " " + Words.pick("Визитом будут недовольны: %s.", "The visit will displease: %s.") % ", ".join(r.map(func(x): return w._fname(x))))}

func rivals(f: String, a: String) -> Array:
	return book.get(a, {}).get("rivals", []).filter(func(x): return of(f).has(x))

func help(a: String) -> Dictionary:
	var s := clampf(float(w.factions[a].get("base_supply", 200.0)) * 0.5, 80.0, 350.0)
	return {"supply": s, "manpower": roundf(s / 2.5)}

func trip(f: String, a: String, plead := false) -> Dictionary:
	var chk := can_trip(f, a, plead)
	if not chk["ok"]:
		return chk
	w.factions[f]["trip_next"] = w.turn + TRIP_EVERY
	var text := ""
	if plead:
		_pay(f, help(a), 1.0)
		add(f, a, PLEAD["trust"], "plead")
		text = Tx.t("%s: emergency aid has been sent") % w._fname(a)
	else:
		w.factions[f]["stock"]["supply"] = float(w.factions[f]["stock"]["supply"]) - VISIT["supply"]
		add(f, a, VISIT["trust"], "visit")
		for r in rivals(f, a):
			add(f, r, VISIT["rival"], "rival")
		text = Tx.t("The visit went well: %s trusts us more") % w._fname(a)
	_spread(f)
	w.note("allies", text, {"faction": f, "ally": a})
	return {"ok": true, "text": text}

func _pay(f: String, give: Dictionary, part: float) -> void:
	var st: Dictionary = w.factions[f]["stock"]
	st["supply"] = float(st["supply"]) + float(give.get("supply", 0.0)) * part
	st["manpower"] = float(st["manpower"]) + float(give.get("manpower", 0.0)) * part

# ------------------------------------------------------------------ deals

func deals(f: String) -> Array:
	return of(f).keys().filter(func(a): return not of(f)[a]["deal"].is_empty())

func terms(f: String, d: Dictionary) -> String:
	## What we have to do, in one line.
	var n := int(d["weeks"])
	match str(d["kind"]):
		"no_strikes":
			return Tx.t("no strikes deep inside the enemy's country, weeks: %d") % n
		"no_foreign":
			return Tx.one(Tx.t("take no more of the enemy's own land for %d weeks") % n)
		"take":
			return Tx.one(Tx.t("take %s within %d weeks") % [w.regions[d["region"]]["name"], n])
		"hold":
			return Tx.one(Tx.t("hold %s for %d weeks") % [w.regions[d["region"]]["name"], n])
		"course":
			return Tx.one(Tx.t("keep the course “%s” for %d weeks") % [Tx.t(Politics.COURSES[d["line"]]["options"][int(d["to"])]["name"]), n])
		"stability":
			return Tx.one(Words.pick("спокойная страна через %d нед.", "a calm country in %d weeks") % n)
		"vote":
			return Tx.one(Tx.t("hold elections within %d weeks") % n)
	return ""

func fits(f: String, d: Dictionary) -> bool:
	## Is the request worth making now: neither done already nor against another deal.
	for a in deals(f):
		var o: Dictionary = of(f)[a]["deal"]
		if o["kind"] == d["kind"] and (o["kind"] != "course" or o["line"] == d["line"]):
			return false
	match str(d["kind"]):
		"no_strikes":
			return sim.strikes.armed(f)
		"take":
			return not _targets(f).is_empty()
		"hold":
			return w.regions.has(d["region"]) and w.regions[d["region"]]["owner"] == f
		"course":
			return sim.politics.course(f, d["line"]) != int(d["to"])
		"stability":
			return float(w.factions[f]["stability"]) < float(d["value"]) + 4.0
		"vote":
			return sim.home.can_call(f)["ok"]
	return true

func _targets(f: String) -> Array:
	return sim.offensives.targets(f).filter(func(id): return str(w.regions[id].get("core", "")) == f)

func _offer(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	if fd.has("ally_offer") and sim.events.waiting(CARD).is_empty():
		fd.erase("ally_offer")
	if w.turn < int(fd.get("offer_next", 0)) or not w.player_events.is_empty() or w.enemies_of(f).is_empty() or deals(f).size() >= DEALS_MAX:
		return
	rng.seed = hash("%d|%d|%s|allies" % [w.seed, w.turn, f])
	var pool := []
	for a in of(f):
		if of(f)[a]["deal"].is_empty() and trust(f, a) >= OFFER_FROM and f in sim.nation.aid_targets(a) and a != str(fd.get("offer_last", "")):
			for d in book[a]["deals"]:
				if fits(f, d):
					pool.append([a, d])
	if pool.is_empty():
		return
	var x: Array = pool[rng.randi() % pool.size()]
	var o: Dictionary = x[1].duplicate(true)
	o["ally"] = x[0]
	if o["kind"] == "take":
		var ts := _targets(f)
		o["region"] = ts[rng.randi() % ts.size()]
	fd["ally_offer"] = o
	fd["offer_last"] = x[0]
	fd["offer_next"] = w.turn + rng.randi_range(OFFER_EVERY[0], OFFER_EVERY[1])
	cards(f)
	sim.events.fire(sim.events.events[CARD], f, str(fd["capital"]))

func cards(f: String) -> void:
	## The card of the offer on the table, rebuilt from the saved state (also after loading).
	var o: Dictionary = w.factions[f].get("ally_offer", {})
	if o.is_empty():
		return
	var g: Dictionary = o["give"]
	var body: String = Lang.of(book[o["ally"]].get("voice", "")) + "\n\n" + Tx.t("The condition: %s.") % terms(f, o) + "\n" \
		+ Tx.t("The aid: %d supplies and %s men. The first half comes at once, the second when the condition is met.") % [int(g["supply"]), Words.men(g["manpower"])]
	sim.events.events[CARD] = {"id": CARD, "country": "ANY", "chain_only": true, "kind": "politics", "style": "country", "image": str(book[o["ally"]].get("image", "")),
		"title": Tx.t("%s offers an aid agreement") % w._fname(o["ally"]), "text": body, "options": [
			{"text": Tx.t("Sign the agreement."), "ai": 1, "effects": [{"do": "ally", "act": "sign"}]},
			{"text": Tx.t("Ask for more aid."), "ai": 0, "effects": [{"do": "ally", "act": "haggle"}]},
			{"text": Tx.t("Decline the offer."), "ai": 2, "effects": [{"do": "ally", "act": "refuse"}]}]}

func answer(f: String, act: String) -> void:
	var fd: Dictionary = w.factions[f]
	var o: Dictionary = fd.get("ally_offer", {})
	if o.is_empty() or not of(f).has(o["ally"]):
		return
	fd.erase("ally_offer")
	var a: String = o["ally"]
	if act == "refuse":
		add(f, a, REFUSED, "refused")
		sim.events.told["text"] = Words.pick("Посол принял отказ. Отношения немного ухудшились.", "The ambassador accepted the refusal. Relations have cooled slightly.")
		return
	if act == "haggle":
		rng.seed = hash("%d|%d|%s|haggle" % [w.seed, w.turn, f])
		if rng.randf() >= HAGGLE["chance"]:
			add(f, a, HAGGLE["trust"], "refused")
			w.note("allies", Tx.t("%s: the talks have been broken off, and no agreement has been signed") % w._fname(a), {"faction": f, "ally": a})
			sim.events.told["text"] = Words.pick("Посол счёл ваши требования слишком высокими и прервал переговоры. Соглашение не подписано.", "The ambassador considered your demands too high and broke off the talks. No agreement has been signed.")
			return
		for k in o["give"]:
			o["give"][k] = float(o["give"][k]) * HAGGLE["more"]
	if o["kind"] == "course":
		sim.politics.set_course(f, o["line"], int(o["to"]), true)
	o["due"] = w.turn + int(o["weeks"])
	of(f)[a]["deal"] = o
	_pay(f, o["give"], 0.5)
	for r in rivals(f, a):
		add(f, r, SIGN_RIVAL, "rival")
	w.note("allies", Tx.t("A deal with %s: %s") % [w._fname(a), terms(f, o)], {"faction": f, "ally": a})
	sim.events.told["text"] = (Words.pick("Стороны договорились увеличить поставки. ", "The parties agreed to increase the deliveries. ") if act == "haggle" else Words.pick("Соглашение подписано на предложенных условиях. ", "The agreement was signed on the terms offered. ")) \
		+ Words.pick("Первая партия помощи уже отправлена. Вы обязались: %s.", "The first shipment is already on its way. You have undertaken: %s.") % terms(f, o)

func describe(ef: Dictionary, f: String) -> String:
	var o: Dictionary = w.factions[f].get("ally_offer", {})
	if o.is_empty():
		return ""
	var a: String = o["ally"]
	var tail := Words.pick("если вы выполните обязательство, придёт вторая часть помощи; если нарушите, доверие сильно снизится", "if you keep the commitment, the second part of the aid will arrive; if you break it, trust will fall sharply")
	var r := rivals(f, a)
	if not r.is_empty():
		tail += "; " + Tx.t("%s takes offence: −%d") % [", ".join(r.map(func(x): return w._fname(x))), int(-SIGN_RIVAL)]
	match str(ef.get("act", "")):
		"sign":
			return tail
		"haggle":
			return Words.pick("посол может увеличить помощь или прервать переговоры", "the ambassador may increase the aid or break off the talks") + "; " + tail
		"refuse":
			return Words.pick("%s: отношения немного ухудшатся", "%s: relations will cool slightly") % w._fname(a)
	return ""

func _check_deal(f: String, a: String, deep: int, more_foreign: int) -> void:
	var d: Dictionary = of(f)[a]["deal"]
	if d.is_empty():
		return
	var due: bool = w.turn >= int(d["due"])
	var state := ""       # "" while it runs
	match str(d["kind"]):
		"no_strikes":
			state = "broken" if deep > 0 else ("kept" if due else "")
		"no_foreign":
			state = "broken" if more_foreign > 0 else ("kept" if due else "")
		"take":
			state = "kept" if w.regions[d["region"]]["owner"] == f else ("broken" if due else "")
		"hold":
			state = "broken" if w.regions[d["region"]]["owner"] != f else ("kept" if due else "")
		"course":
			state = "broken" if sim.politics.course(f, d["line"]) != int(d["to"]) else ("kept" if due else "")
		"stability":
			state = "" if not due else ("kept" if float(w.factions[f]["stability"]) >= float(d["value"]) else "broken")
		"vote":
			state = "kept" if int(w.factions[f].get("home", {}).get("voted", -99)) >= int(d["due"]) - int(d["weeks"]) else ("broken" if due else "")
	if state == "":
		return
	of(f)[a]["deal"] = {}
	if state == "kept":
		_pay(f, d["give"], 0.5)
		add(f, a, KEPT, "deal_kept")
		w.note("allies", Tx.t("The condition has been met (%s), and the second half of the aid has been sent") % w._fname(a), {"faction": f, "ally": a})
	else:
		add(f, a, BROKEN, "deal_broken")
		for x in of(f):
			if x != a:
				add(f, x, BROKEN_OTHERS, "deal_broken")
		w.note("allies", Tx.t("The agreement has been broken (%s): %s. The other allies have also expressed their displeasure.") % [w._fname(a), terms(f, d)], {"faction": f, "ally": a})
