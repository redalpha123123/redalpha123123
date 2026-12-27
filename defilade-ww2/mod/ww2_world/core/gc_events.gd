extends RefCounted
## Events with decisions, world flags, chained events, movements (risings), landings, the opening situation
## and scenario operations. Data format: crisis2027/FORMAT.md (version 2). Files in the scenario's events
## folder (world.events_dir under world.data_dir):
##   start.json       the world in July 2027: country stats, alliances, peace, hotspots, rules
##   events.json      {"events": [...]}; main_ally.json adds the story of the unnamed main ally: events, flags, start effects
##   movements.json   {"movements": {id: {name_ru, color, type, stock, claims}}}
##   operations.json  {"operations": [...]} (run by gc_ops)
##   prologue.json    the story so far, for the intro
## The AI answers its own events at once (weighted by "ai"); the player's wait in world.player_events
## until answered, or until the next turn starts (then the option with the highest "ai" is taken).

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Lang := preload("gc_lang.gd")
const Radiant := preload("gc_radiant.gd")
const MAX_PER_COUNTRY := 1        # new events a country gets in one turn (generic ANY events not counted)
const MAX_WITH_CHAINS := 2        # steps of running stories always come; with this many a new event waits
const PLAYER_SHARE := 0.35        # how often a generic event picks the player's country when it fits
const REPEAT_DEFAULT := 16
const REPEAT_PLAYER := 72          # the player reads the page itself: the same words come to his country once in a campaign
const RERISE_CHANCE := 0.08       # a crushed movement goes underground and rises again in its old land
const RERISE_LIVES := 3
const RERISE_AFTER := 6           # turns underground at least
const RISE_FORT := 2.0            # a rising digs in at once
const MOVEMENT_DEFAULT := {"color": "#6b6b6b", "type": "rebels",
	"stock": {"supply": 200.0, "manpower": 300.0}}

var w = null
var sim = null
var radiant = null                # the repeated events (gc_radiant)
var events := {}                  # id -> event
var movements := {}               # id -> movement definition
var operations := []              # scenario operations (gc_ops runs them)
var start := {}                   # start.json
var main_ally := {}               # main_ally.json: the ally that left
var prologue := []                # [{month, title, text}]

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	radiant = Radiant.new(w, sim, self)
	load_files()

func folder() -> String:
	if w.events_dir == "":
		return ""
	return w.data_dir.path_join(w.events_dir)

func load_files() -> void:
	events = {}
	movements = {}
	operations = []
	start = {}
	main_ally = {}
	prologue = []
	var dir := folder()
	if dir == "":
		return
	for file in ["events.json", "main_ally.json"]:
		var ev = _read(dir.path_join(file))
		if ev is Dictionary:
			for e in ev.get("events", []):
				if e is Dictionary and e.has("id"):
					events[str(e["id"])] = e
			if file != "events.json":
				main_ally = ev
	radiant.load_files(dir)
	var mv = _read(dir.path_join("movements.json"))
	if mv is Dictionary:
		var list = mv.get("movements", {})
		if list is Array:
			for m in list:
				if m is Dictionary and m.has("id"):
					movements[str(m["id"])] = m
		elif list is Dictionary:
			for id in list:
				movements[str(id)] = list[id]
	var op = _read(dir.path_join("operations.json"))
	if op is Dictionary:
		operations = op.get("operations", [])
	var st = _read(dir.path_join("start.json"))
	if st is Dictionary:
		start = st
	var pr = _read(dir.path_join("prologue.json"))
	if pr is Dictionary:
		prologue = pr.get("entries", [])

static func _read(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func intro() -> Array:
	## [{month, title, text}] of the story so far: the main ally first, then the rest, by month.
	var out := []
	for e in main_ally.get("prologue", []):
		out.append(e)
	for e in prologue:
		out.append(e)
	out.sort_custom(func(a, b): return str(a.get("month", "")) < str(b.get("month", "")))
	return Lang.all(out)

# ------------------------------------------------------------------ start

func apply_setup() -> void:
	## The opening situation, once after new_game(): start.json and the story of the main ally.
	if start.is_empty():
		return
	var log_from: int = w.log.size()
	_setup_body()
	w.log.resize(log_from)   # the opening is told by the intro and the map: no bookkeeping in the log

func _setup_body() -> void:
	for f in start.get("countries", {}):
		if not w.factions.has(f):
			continue
		var s: Dictionary = start["countries"][f]
		var fd: Dictionary = w.factions[f]
		if s.has("stability"):
			fd["stability"] = float(s["stability"])
		if s.has("war_support"):
			fd["war_support"] = float(s["war_support"])
			fd["war_support0"] = fd["war_support"]
		fd["debt"] = float(fd.get("debt", 50.0)) + float(s.get("debt_add", 0))
		if s.has("alliance"):
			fd["alliance"] = str(s["alliance"])
		fd["stock"]["supply"] = maxf(0.0, float(fd["stock"]["supply"]) + float(s.get("supply_add", 0)))
		if s.has("aid"):
			fd["aid"] = s["aid"]
		if s.has("leader"):
			fd["leader"] = s["leader"]
	for fl in start.get("flags", []):
		w.flags[str(fl)] = true
	for fl in main_ally.get("flags", []):
		w.flags[str(fl)] = true
	for x in main_ally.get("start_effects", []):
		for f in x.get("who", []):
			_stat(f, "stability", float(x.get("stability", 0)))
			_stat(f, "supply", float(x.get("supply", 0)))
	for p in start.get("peace", []):
		w.make_peace(str(p[0]), str(p[1]))
	w.hotspots = []
	for h in start.get("hotspots", []):
		apply_effects(h.get("effects", []), str(h.get("country", "")), str(h.get("region", "")))
		w.hotspots.append({"region": h.get("region", ""), "country": h.get("country", ""), "type": h.get("type", ""),
			"level": int(h.get("level", 1)), "title": h.get("title", ""), "text": h.get("text", ""), "movement": h.get("movement", "")})

func hotspot_at(region: String) -> Dictionary:
	for h in w.hotspots:
		if str(h["region"]) == region:
			return h
	return {}

# ------------------------------------------------------------------ turn

func end_turn() -> void:
	var drift := float(start.get("rules", {}).get("stability_drift", 0.0))
	if drift != 0.0:
		for f in start.get("countries", {}):
			_stat(f, "stability", drift)
	var dk: String = w.date_key()
	var got := {}
	var steps := {}
	# Chained events that are due (their conditions are checked now; if they fail, the chain ends).
	var keep := []
	for s in w.scheduled:
		if int(s["turn"]) > w.turn:
			keep.append(s)
			continue
		var e: Dictionary = events.get(str(s["id"]), {})
		if e.is_empty() or w.events_done.has(e["id"]) or sim.giant.muted(str(e["id"])):
			continue
		if s.has("cast"):
			if radiant.step(s, e):
				steps[str(s["cast"]["country"])] = int(steps.get(str(s["cast"]["country"]), 0)) + 1
			continue
		var c := _country(e)
		var h := _region(e)
		if _alive(c) and conditions(e.get("when", []), c, h) and not _against_friends(e, c):
			fire(e, c, h)
			steps[c] = int(steps.get(c, 0)) + 1
	w.scheduled = keep
	_underground()
	_spread()
	# Only those that come by themselves: a card made in the course of the game must not move the dice (a loaded save has not made it yet).
	var ids: Array = events.keys().filter(func(x): return not events[x].get("chain_only", false) and not events[x].get("radiant", false))
	ids.sort()
	for i in range(ids.size() - 1, 0, -1):       # a new order every week: no group of events takes all the places
		var j: int = w.rng.randi() % (i + 1)
		var x = ids[i]
		ids[i] = ids[j]
		ids[j] = x
	ids = ids.filter(func(x): return events[x].get("spine", false)) + ids.filter(func(x): return not events[x].get("spine", false))      # the main line first
	for id in ids:
		var e: Dictionary = events[id]
		if str(e.get("from", "0000-00")) > dk or str(e.get("to", "9999-99")) < dk:
			continue
		if str(e.get("country", "")) == "ANY":
			if w.rng.randf() < float(e.get("chance", 0.1)):
				_generic(e)
			continue
		if w.events_done.has(id) or sim.giant.muted(id):
			continue
		var c := _country(e)
		if int(got.get(c, 0)) >= MAX_PER_COUNTRY or int(steps.get(c, 0)) >= MAX_WITH_CHAINS or not _alive(c):
			continue
		if not conditions(e.get("when", []), c, _region(e)) or _against_friends(e, c):
			continue
		if w.rng.randf() >= float(e.get("chance", 0.1)):
			continue
		fire(e, c, _region(e))
		got[c] = int(got.get(c, 0)) + 1
	radiant.end_turn(_player())

func card(id: String) -> Dictionary:
	## An event as it is shown, in the language of the interface.
	var e: Dictionary = events.get(id, {})
	return radiant.shown(e) if e.get("radiant", false) else Lang.all(e)

func _country(e: Dictionary) -> String:
	var c = e.get("country", null)
	return "" if c == null else str(c)

func _region(e: Dictionary) -> String:
	var r = e.get("region", null)
	if str(r) == "FREED":       # a region of its own the player's country lost before the campaign and holds again
		var back: Array = w.factions.get(_country(e), {}).get("aim", {}).get("lost", []).filter(func(id): return w.regions[id]["owner"] == _country(e))
		return "" if back.is_empty() else str(back[0])
	return "" if r == null else str(r)

func _alive(c: String) -> bool:
	return c == "" or (w.factions.has(c) and w.factions[c]["alive"])

func _generic(e: Dictionary) -> void:
	## A generic event: one country that fits, picked at random (the player's more often), in a region of it.
	var pool := []
	var from: Array = e.get("pool", start.get("countries", w.factions).keys())
	var every := int(e.get("repeat", REPEAT_DEFAULT))
	var player := _player()
	if player != "":
		from = [player]               # the everyday events of other countries are not news
	for f in from:
		f = str(f)
		var k := "%s|%s" % [e["id"], f]
		if _alive(f) and w.factions.has(f) and w.factions[f].has("base_supply") \
				and w.turn - int(w.event_last.get(k, -9999)) >= (maxi(every, REPEAT_PLAYER) if f == player else every) \
				and conditions(e.get("when", []), f, ""):
			pool.append(f)
	if pool.is_empty():
		return
	pool.sort()
	var who: String = pool[w.rng.randi() % pool.size()]
	if player in pool and w.rng.randf() < PLAYER_SHARE:
		who = player
	var region := ""
	var spec := _region(e)
	if spec == "CAPITAL":
		region = str(w.factions[who]["capital"])
	elif spec == "RANDOM" or spec == "RANDOM_PORT":
		var rs: Array = w.regions_of(who).filter(func(r): return spec == "RANDOM" or str(w.regions[r].get("port", "")) != "")
		if rs.is_empty():
			return
		region = rs[w.rng.randi() % rs.size()]
	else:
		region = spec
	w.event_last["%s|%s" % [e["id"], who]] = w.turn
	fire(e, who, region)

func _player() -> String:
	for f in w.factions:
		if not w.factions[f].get("ai", true):
			return f
	return ""

func fire(e: Dictionary, who: String, region: String) -> void:
	if str(e.get("country", "")) != "ANY" and not e.get("radiant", false):
		w.events_done[e["id"]] = w.turn
	w.note("event", "%s: %s" % [w._fname(who) if who != "" else ("Мир" if Tx.lang == "ru" else "World"), str(card(str(e["id"])).get("title", e["id"]))],
		{"event": e["id"], "faction": who, "region": region})
	if who != "" and w.factions.has(who) and not w.factions[who].get("ai", true):
		w.player_events.append({"id": e["id"], "turn": w.turn, "country": who, "region": region})
		return
	choose(e["id"], ai_option(e), who, region)

const SELDOM := 0.15             # a road history did not take is taken so much more seldom while the war stays close to history

func ai_option(e: Dictionary) -> int:
	var opts: Array = e.get("options", [])
	var odds := opts.map(func(o): return maxf(0.0, float(o.get("ai", 1))))
	var total: float = odds.reduce(func(x, y): return x + y, 0.0)
	if total <= 0.0:
		return 0
	var next: Array = odds.duplicate()
	next.sort()
	if not w.flags.has("free_history") and str(e.get("country", "")) != "ANY" and odds.size() > 1 and odds.max() >= 1.5 * next[-2]:
		var real: int = odds.find(odds.max())
		for i in odds.size():
			if i != real:
				odds[i] *= SELDOM
		total = odds.reduce(func(x, y): return x + y, 0.0)
	var r: float = w.rng.randf() * total
	for i in odds.size():
		r -= odds[i]
		if r <= 0.0:
			return i
	return odds.size() - 1

func best_option(e: Dictionary) -> int:
	var opts: Array = e.get("options", [])
	var best := 0
	for i in opts.size():
		if float(opts[i].get("ai", 1)) > float(opts[best].get("ai", 1)):
			best = i
	return best

func waiting(id: String) -> Dictionary:
	for p in w.player_events:
		if str(p["id"]) == id:
			return p
	return {}

var _answered := ""               # the event being answered: the second step takes over its cast
var told := {}                    # what the last answer led to: {"text", "effects"}; the event window tells it

func choose(id: String, option: int, who = null, region = null) -> String:
	## Applies an option of an event; returns what came of it in words ("" when the option says nothing).
	## who/region default to the waiting entry of the player, else the event's own country and region.
	told = {"text": "", "effects": []}
	var e: Dictionary = events.get(id, {})
	if e.is_empty():
		return ""
	var p := waiting(id)
	var c: String = str(who) if who != null else str(p.get("country", _country(e)))
	var h: String = str(region) if region != null else str(p.get("region", _region(e)))
	if h in ["RANDOM", "RANDOM_PORT", "CAPITAL"] and w.factions.has(c):
		h = str(w.factions[c]["capital"])   # a generic event answered outside its queue entry
	w.player_events = w.player_events.filter(func(q): return str(q["id"]) != id)
	if e.get("radiant", false):
		e = radiant.shown(e)
	_answered = id
	var opts: Array = e.get("options", [])
	if opts.is_empty():
		return ""
	var o: Dictionary = opts[clampi(option, 0, opts.size() - 1)]
	var text := resolve(o, c, h, "")
	if text == "":
		text = Lang.of(o.get("after", told["text"]))
	told["text"] = text
	sim.giant.answered(id, o)
	sim.roads_changed()
	w.note("decision", "%s: %s%s" % [w._fname(c) if c != "" else ("Мир" if Tx.lang == "ru" else "World"), Lang.of(o.get("text", "")), (" — " + text) if text != "" else ""],
		{"event": id, "option": option, "faction": c})
	return text

func resolve(o: Dictionary, this: String, here: String, host: String) -> String:
	## Effects that always happen, then one outcome by chance; returns that outcome's text.
	apply_effects(o.get("effects", []), this, here, host)
	told["effects"] = o.get("effects", []).duplicate()
	var outs: Array = o.get("outcomes", [])
	if outs.is_empty():
		return ""
	var r: float = w.rng.randf()
	var pick: Dictionary = outs[outs.size() - 1]
	for out in outs:
		r -= float(out.get("chance", 0))
		if r <= 0.0:
			pick = out
			break
	apply_effects(pick.get("effects", []), this, here, host)
	told["effects"].append_array(pick.get("effects", []))
	return Lang.of(pick.get("text", ""))

func describe(o: Dictionary, this: String, here: String) -> String:
	## What an option does, in one short line each: effects that always happen, then the chances.
	if here in ["RANDOM", "RANDOM_PORT", "CAPITAL"] and w.factions.has(this):
		here = str(w.factions[this]["capital"])
	var parts := describe_effects(o.get("effects", []), this, here)
	var t := ", ".join(parts)
	for out in o.get("outcomes", []):
		var p := describe_effects(out.get("effects", []), this, here)
		t += ("\n" if t != "" else "") + "%d%%: %s" % [int(round(float(out.get("chance", 0)) * 100)), ", ".join(p) if not p.is_empty() else Tx.t("nothing more")]
	return t

func describe_effects(list: Array, this: String, here: String) -> Array:
	var out := []
	for ef in list:
		if not (ef is Dictionary):
			continue
		var r := _where(ef.get("region", "HERE"), here)
		var rn: String = str(w.regions[r]["name"]) if w.regions.has(r) else r
		var s := ""
		match str(ef.get("do", "")):
			"stat":
				var f := who(ef.get("of", "THIS"), this, here)
				var add := float(ef.get("add", 0))
				s = "%s %s%s" % [Tx.t("stat:" + str(ef["stat"])), "+" if add >= 0 else "−", Words.men(absf(add)) if str(ef["stat"]) == "manpower" else "%.0f" % absf(add)]
				if f != this:
					s = w._fname(f) + ": " + s
			"unrest":
				s = Tx.one(Tx.t("unrest in %s for %d turns") % [rn, int(ef.get("turns", 4))])
			"unrest_clear":
				s = Tx.t("order in %s") % rn
			"infra":
				s = Tx.t("roads in %s %+d") % [rn, int(ef.get("add", 0))]
			"fort":
				s = Tx.t("forts in %s %+d") % [rn, int(ef.get("add", 0))]
			"army", "reinforce":
				var f2 := who(ef.get("faction", "THIS"), this, here) if str(ef["do"]) == "army" else (str(w.regions[r]["owner"]) if w.regions.has(r) else "")
				var n := 0
				for k in ef.get("units", {}):
					n += int(ef["units"][k])
				s = Tx.t("new army for %s (%d squads)") % [w._fname(f2), n]
			"war":
				s = Tx.t("war: %s against %s") % [w._fname(who(ef["a"], this, here)), w._fname(who(ef["b"], this, here))]
			"peace":
				s = Tx.t("peace: %s and %s") % [w._fname(who(ef["a"], this, here)), w._fname(who(ef["b"], this, here))]
			"posture":
				s = Tx.t("economy of %s: %s") % [w._fname(who(ef.get("of", "THIS"), this, here)), Tx.t(str(ef["to"]))]
			"alliance":
				var to := str(ef.get("to", ""))
				s = (Tx.t("%s joins %s") % [w._fname(who(ef.get("of", "THIS"), this, here)), Tx.t(to)]) if to != "" else Tx.t("%s leaves its alliance") % w._fname(who(ef.get("of", "THIS"), this, here))
			"politics":
				s = sim.politics.describe(ef, who(ef.get("of", "THIS"), this, here))
			"ally":
				s = sim.allies.describe(ef, this)
			"home", "election":
				s = sim.home.describe(ef, this)
			"trust":
				if not sim.allies.of(this).is_empty():
					s = Tx.t("trust of %s %+d") % [Tx.t("all allies") if str(ef["ally"]) == "ALL" else w._fname(str(ef["ally"])), int(ef.get("add", 0))]
			"flag":
				if ef.has("set") and not str(ef["set"]).begins_with("mem_"):      # mem_*: the memory of the stories
					s = Tx.flag(str(ef["set"]))
			"event":
				pass      # the player finds out when it comes
			"giant":
				s = Tx.t("Russia: discontent grows" if float(ef.get("add", 0)) > 0.0 else "Russia: the government regains its footing")
			"fate":
				pass      # what comes of it is told by its own page
			"rise":
				var m: Dictionary = movements.get(str(ef["movement"]), {})
				s = Tx.t("rising: %s in %s") % [Lang.of(m.get("name_ru", m.get("name", ef["movement"])), "movements"), rn]
			"landing":
				s = Tx.t("landing: %s in %s") % [w._fname(who(ef["faction"], this, here)), rn]
			"aid":
				s = Tx.t("aid to %s: %d supply a turn") % [w._fname(who(ef.get("to", "THIS"), this, here)), int(ef.get("supply", 0))]
			_:
				s = sim.total.describe(ef, this)
		if s != "" and not (s in out):
			out.append(s)
	return out

func resolve_waiting() -> void:
	## The player did not answer by the end of the turn: the option with the highest "ai" weight.
	for p in w.player_events.duplicate():
		var e: Dictionary = events.get(str(p["id"]), {})
		if e.is_empty():
			w.player_events.erase(p)
		else:
			choose(e["id"], best_option(e))

# ------------------------------------------------------------------ conditions

func who(x, this: String, here := "", host := "") -> String:
	var s := str(x)
	match s:
		"THIS":
			return this
		"TARGET":
			if host != "":
				return host
			return str(w.regions[here]["owner"]) if w.regions.has(here) else ""
		"HOST":
			return str(w.regions[here].get("core", "")) if w.regions.has(here) else ""
		"MOVEMENT":
			return str(w.regions[here]["owner"]) if w.regions.has(here) else ""
	return s

func _where(x, here: String) -> String:
	var s := str(x)
	return here if s == "HERE" else s

func stat(f: String, name: String) -> float:
	var fd: Dictionary = w.factions.get(f, {})
	if name in ["supply", "manpower"]:
		return float(fd.get("stock", {}).get(name, 0.0))
	if name in ["weariness", "majority"]:
		return float(sim.home.of(f).get("weary" if name == "weariness" else name, 50.0))
	return float(fd.get(name, 50.0))

func _stat(f: String, name: String, add: float) -> void:
	if not w.factions.has(f) or not w.factions[f]["alive"] or add == 0.0:
		return
	var fd: Dictionary = w.factions[f]
	if name in ["supply", "manpower"]:
		fd["stock"][name] = maxf(0.0, float(fd["stock"][name]) + add)
	elif name in ["stability", "war_support"]:
		fd[name] = clampf(float(fd.get(name, 50)) + add, 0.0, 100.0)
	elif name == "weariness":
		sim.home.tire(f, add, "event")
		sim.home.felt(f)
	elif name == "majority":
		sim.home.votes(f, add)
	elif name == "debt":
		fd["debt"] = maxf(0.0, float(fd.get("debt", 0)) + add)

func conditions(list: Array, this: String, here: String, host := "") -> bool:
	for c in list:
		if not condition(c, this, here, host):
			return false
	return true

func _against_friends(e: Dictionary, this: String) -> bool:
	## An attack out of history does not come when the two countries have ended up in one bloc in this war: the event waits.
	## With several wars in it, it comes as long as most of them are against somebody else.
	var wars := 0
	var friends := 0
	for o in e.get("options", []):
		for ef in o.get("effects", []):
			if ef["do"] == "leave":          # it goes over to the other side first
				break
			if not ef["do"] in ["war", "wars"]:
				continue
			for x in (ef["a"] if ef["a"] is Array else [ef["a"]]):
				var a := w.alliance_of(who(x, this)) as String
				wars += 1
				if a != "" and a == w.alliance_of(who(ef["b"], this)):
					friends += 1
	return friends > 0 and friends * 2 >= wars

func condition(c: Dictionary, this: String, here: String, host := "") -> bool:
	if c.has("stat"):
		return _compare(stat(who(c.get("of", "THIS"), this, here, host), str(c["stat"])), c)
	if c.has("trust"):
		return not sim.allies.of(this).is_empty() and _compare(sim.allies.trust(this, str(c["trust"])), c)
	if c.has("voting"):
		return sim.home.voting(this) == bool(c["voting"])
	if c.has("month"):
		return c["month"].any(func(m): return int(m) == int(w.month))
	if c.has("flag"):
		return w.flags.has(str(c["flag"]))
	if c.has("no_flag"):
		return not w.flags.has(str(c["no_flag"]))
	if c.has("owner"):
		var r := _where(c["owner"], here)
		if r.begins_with("area:"):        # an old region cut into districts: most of its land
			return w.holds(who(c.get("is", "THIS"), this, here, host), r)
		return w.regions.has(r) and w.regions[r]["owner"] == who(c.get("is", "THIS"), this, here, host)
	if c.has("war"):
		var p: Array = c["war"]
		return w.at_war(who(p[0], this, here, host), who(p[1], this, here, host))
	if c.has("peace"):
		var q: Array = c["peace"]
		return not w.at_war(who(q[0], this, here, host), who(q[1], this, here, host))
	if c.has("movement"):
		var m := str(c["movement"])
		var n: int = w.regions_of(m).size() if w.factions.has(m) else 0
		return n >= int(c.get("holds", 1))
	if c.has("at_war"):
		return w.enemies_of(this).is_empty() != bool(c["at_war"])
	if c.has("turn"):
		return _compare(w.turn, {"op": c.get("op", ">="), "value": c["turn"]})
	if c.has("share"):            # how much of its homeland is in the hands of its own side
		var x := who(c["share"], this, here, host)
		return w.factions.has(x) and _compare(sim.total.home_share(x), c)
	if c.has("bloc"):
		return w.alliance_of(who(c.get("of", "THIS"), this, here, host)) == str(c["bloc"])
	if c.has("dead"):
		var g := who(c["dead"], this, here, host)
		return not w.factions.has(g) or not w.factions[g]["alive"]
	if c.has("done"):
		return w.events_done.has(str(c["done"]))
	if c.has("any"):
		return c["any"].any(func(x): return condition(x, this, here, host))
	if c.has("alive"):
		var f := who(c["alive"], this, here, host)
		return w.factions.has(f) and w.factions[f]["alive"]
	if c.has("giant") or c.has("fate") or c.has("near"):
		return sim.giant.condition(c)
	if c.has("weather") or c.has("hungry") or c.has("army") or c.has("near_core") or c.has("staff"):
		return radiant.condition(c, this, here)
	push_warning("gc_events: unknown condition %s" % str(c))
	return false

static func _compare(v: float, c: Dictionary) -> bool:
	var x := float(c.get("value", 0))
	match str(c.get("op", "<")):
		"<": return v < x
		"<=": return v <= x
		">": return v > x
		">=": return v >= x
		"==": return is_equal_approx(v, x)
	return false

# ------------------------------------------------------------------ effects

func apply_effects(list: Array, this: String, here: String, host := "") -> void:
	for ef in list:
		if ef is Dictionary:
			effect(ef, this, here, host)

func effect(ef: Dictionary, this: String, here: String, host := "") -> void:
	var r := _where(ef.get("region", "HERE"), here)
	match str(ef.get("do", "")):
		"stat":
			_stat(who(ef.get("of", "THIS"), this, here, host), str(ef["stat"]), float(ef.get("add", 0)))
		"unrest":
			if w.regions.has(r):
				w.regions[r]["unrest"] = maxi(int(w.regions[r].get("unrest", 0)), int(ef.get("turns", 4)))
		"unrest_clear":
			if w.regions.has(r):
				w.regions[r]["unrest"] = 0
		"infra":
			if w.regions.has(r):
				w.regions[r]["infra"] = clampi(int(w.regions[r].get("infra", 3)) + int(ef.get("add", 0)), 1, 5)
		"fort":
			if w.regions.has(r):
				w.regions[r]["fort"] = clampf(float(w.regions[r].get("fort", 0)) + float(ef.get("add", 0)), 0.0, 3.0)
		"army":
			# Only on land it may stand on; otherwise at its capital.
			var f := who(ef.get("faction", "THIS"), this, here, host)
			if w.factions.has(f) and w.factions[f]["alive"]:
				var at: String = r if w.regions.has(r) and w.may_enter(f, r) else str(w.factions[f]["capital"])
				if w.regions.has(at):
					sim.machines.gift(w.add_army(f, at, _units(ef.get("units", {}))))
		"reinforce":
			if w.regions.has(r) and w.factions.has(w.regions[r]["owner"]):
				sim.machines.gift(w.add_army(w.regions[r]["owner"], r, _units(ef.get("units", {}))))
		"war":
			var a := who(ef["a"], this, here, host)
			var b := who(ef["b"], this, here, host)
			if w.factions.has(a) and w.factions.has(b) and w.factions[a]["alive"] and w.factions[b]["alive"]:
				w.declare_war(a, b, str(ef.get("reason", "")))
		"peace":
			w.make_peace(who(ef["a"], this, here, host), who(ef["b"], this, here, host))
		"posture":
			var f3 := who(ef.get("of", "THIS"), this, here, host)
			if w.factions.has(f3):
				w.factions[f3]["posture"] = str(ef["to"])
		"doctrine":
			# A political decision changes how the country wages its operations (gc_offensive.adjust).
			sim.offensives.adjust(who(ef.get("of", "THIS"), this, here, host), str(ef.get("key", "")), float(ef.get("add", 0)))
		"politics":
			# Courses, temporary effects, promises, dismissals (gc_politics).
			sim.politics.effect(ef, who(ef.get("of", "THIS"), this, here, host))
		"ally":
			sim.allies.answer(this, str(ef.get("act", "")))
		"home", "election":
			sim.home.effect(ef, this)
		"trust":
			sim.allies.add(this, str(ef["ally"]), float(ef.get("add", 0)), "event")
		"flag":
			if ef.has("set"):
				w.flags[str(ef["set"])] = true
			if ef.has("clear"):
				w.flags.erase(str(ef["clear"]))
		"event":
			w.scheduled.append({"id": str(ef["id"]), "turn": w.turn + maxi(1, int(ef.get("in", 1)))})
			if events.get(str(ef["id"]), {}).get("radiant", false):
				w.scheduled[-1]["cast"] = radiant.cast_of(_answered)
				w.scheduled[-1]["from"] = _answered
		"giant", "fate":
			sim.giant.effect(ef)
		"staff":
			if sim.staff.on():
				sim.staff.apply(ef.get("fx", {}), "")
		"rise":
			rise(str(ef["movement"]), r, _units(ef.get("units", {"rifles": 3})))
		"landing":
			landing(who(ef["faction"], this, here, host), r, _units(ef.get("units", {"rifles": 4})))
		"alliance":
			var f4 := who(ef.get("of", "THIS"), this, here, host)
			if w.factions.has(f4):
				var to := str(ef.get("to", ""))
				var was: String = w.alliance_of(f4)
				w.factions[f4]["alliance"] = to
				w.note("alliance", "%s %s" % [w._fname(f4), (Tx.t("joins ") + Tx.t(to)) if to != "" else (Tx.t("leaves ") + Tx.t(was))], {"faction": f4})
		"aid":
			var f5 := who(ef.get("to", "THIS"), this, here, host)
			if w.factions.has(f5):
				w.factions[f5]["aid"] = {"supply": float(ef.get("supply", 0)), "manpower": float(ef.get("manpower", 0))}
		_:
			if str(ef.get("do", "")) in sim.total.EFFECTS:
				sim.total.effect(ef, this)
			else:
				push_warning("gc_events: unknown effect %s" % str(ef))

func _units(d) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for k in d:
			if w.units.has(k):
				out[k] = int(d[k])
	if out.is_empty():
		out["rifles"] = 3
	return out

# ------------------------------------------------------------------ movements and landings

func ensure_movement(id: String) -> void:
	## A movement becomes a side the first time it rises: no alliance, run by the AI, no national economy.
	if w.factions.has(id):
		if not w.factions[id]["alive"]:
			w.factions[id]["alive"] = true
		return
	var m: Dictionary = MOVEMENT_DEFAULT.duplicate(true)
	m.merge(movements.get(id, {}), true)
	var st: Dictionary = m.get("stock", {})
	var name := str(m.get("name_ru", m.get("name", "Повстанцы")))
	w.factions[id] = {"name": name, "color": str(m.get("color", "#6b6b6b")), "capital": "",
		"stock": {"supply": float(st.get("supply", 200)), "manpower": float(st.get("manpower", 300))},
		"ai": true, "alive": true, "alliance": "", "movement": str(m.get("type", m.get("kind", "rebels"))),
		"sponsor": str(m.get("sponsor", "")), "regions0": 1.0, "text": str(m.get("text", ""))}
	Lang.names(w.factions[id], name, str(m.get("name", "")))
	if m.has("claims"):
		w.factions[id]["claims"] = (m["claims"] as Array).duplicate()
	var aid = m.get("aid", null)
	if aid is Dictionary:
		w.factions[id]["aid"] = {"supply": float(aid.get("supply", 0)), "manpower": float(aid.get("manpower", 0))}

const SPREAD_CHANCE := 0.04     # per turn, a fighting movement sparks a rising in a restless claimed region next to it
const SPREAD_EVERY := 10          # ... at most once in this many turns
const SPREAD_COST := {"supply": 60.0, "manpower": 100.0}

func _spread() -> void:
	## Risings spread: next door, in a region the movement claims, where the state is weak, people riot or a
	## hotspot smoulders. Never a country's last region (rise() refuses it).
	var ids: Array = w.factions.keys()
	ids.sort()
	for f in ids:
		var fd: Dictionary = w.factions[f]
		if str(fd.get("movement", "")) == "" or not fd["alive"] or w.enemies_of(f).is_empty():
			continue
		if w.turn - int(fd.get("spread_turn", -99)) < SPREAD_EVERY:
			continue
		var st: Dictionary = fd["stock"]
		if float(st["supply"]) < SPREAD_COST["supply"] or float(st["manpower"]) < SPREAD_COST["manpower"]:
			continue
		if w.rng.randf() >= SPREAD_CHANCE:
			continue
		var best := ""
		var score := 0.0
		var mine: Array = w.regions_of(f)
		for r in fd.get("claims", []):
			if not w.regions.has(r) or w.regions[r]["owner"] == f:
				continue
			var near := false
			for n in w.regions[r]["neighbors"]:
				if n in mine:
					near = true
					break
			if not near:
				continue
			var o: String = w.regions[r]["owner"]
			var s := 10.0 * int(w.regions[r].get("unrest", 0)) + (15.0 if not hotspot_at(r).is_empty() else 0.0)
			if w.factions.has(o) and w.factions[o].has("stability"):
				s += maxf(0.0, 45.0 - float(w.factions[o]["stability"]))
			s -= 0.5 * w.power_in(r, o)
			if s > score:
				score = s
				best = r
		if best != "" and rise(f, best, {"rifles": 3}):
			fd["spread_turn"] = w.turn
			st["supply"] = float(st["supply"]) - SPREAD_COST["supply"]
			st["manpower"] = float(st["manpower"]) - SPREAD_COST["manpower"]

func _underground() -> void:
	## Movements are not wiped out by losing their land: they come back where people are restless or the
	## state is weak, a few times per campaign.
	var ids: Array = w.factions.keys()
	ids.sort()
	for f in ids:
		var fd: Dictionary = w.factions[f]
		if str(fd.get("movement", "")) == "":
			continue
		if fd["alive"]:
			fd["last_seen"] = w.turn
			continue
		if int(fd.get("lives", RERISE_LIVES)) <= 0 or w.turn - int(fd.get("last_seen", w.turn)) < RERISE_AFTER:
			continue
		if w.rng.randf() >= RERISE_CHANCE:
			continue
		var best := ""
		var score := -1e9
		for r in fd.get("home", []):
			if not w.regions.has(r):
				continue
			var o: String = w.regions[r]["owner"]
			var s: float = 10.0 * int(w.regions[r].get("unrest", 0)) - w.power_in(r, o)
			if w.factions.has(o) and w.factions[o].has("stability"):
				s += 50.0 - float(w.factions[o]["stability"])
			if s > score:
				score = s
				best = r
		if best != "":
			fd["lives"] = int(fd.get("lives", RERISE_LIVES)) - 1
			rise(f, best, {"rifles": 4})

func rise(movement: String, region: String, units: Dictionary) -> bool:
	## The region goes over to the movement, its army appears there, digs in, and it is at war with the old
	## owner, whose troops fall back to a neighbouring region. The region's core stays: the country takes
	## it back with an ordinary offensive. Never takes a country's last region.
	if not w.regions.has(region):
		return false
	var owner: String = w.regions[region]["owner"]
	if owner == movement:
		w.add_army(movement, region, units)
		return true
	if owner != "" and w.regions_of(owner).size() < 2:
		return false
	ensure_movement(movement)
	var fd: Dictionary = w.factions[movement]
	if not fd.has("home"):
		fd["home"] = []
	if not (region in fd["home"]):
		fd["home"].append(region)
	w.set_owner(region, movement)
	w.regions[region]["unrest"] = 0
	w.regions[region]["fort"] = maxf(RISE_FORT, float(w.regions[region].get("fort", 0)))
	if fd["capital"] == "" or not w.regions.has(fd["capital"]) or w.regions[fd["capital"]]["owner"] != movement:
		fd["capital"] = region
	if owner != "" and w.factions.has(owner):
		if not w.at_war(movement, owner):
			w.open_war(movement, owner)
		var fo: Dictionary = w.factions[owner]
		if fo.has("stability"):
			fo["stability"] = maxf(0.0, float(fo["stability"]) - 3.0)
		# Troops of the old owner fall back instead of fighting in the streets.
		var back := ""
		for n in w.regions[region]["neighbors"]:
			if w.regions[n]["owner"] == owner:
				back = n
				break
		if back == "":
			back = str(fo["capital"])
		for a in w.armies_in(region, owner):
			if w.regions.has(back) and w.regions[back]["owner"] == owner:
				w.move_army(a, back)
		if fo["capital"] == region:
			fo["capital"] = w.regions_of(owner)[0]
	w.add_army(movement, region, units)
	w.note("rising", Tx.t("%s rises in %s") % [fd["name"], w.regions[region]["name"]],
		{"faction": movement, "region": region, "against": owner})
	return true

func landing(faction: String, region: String, units: Dictionary) -> bool:
	## Troops come ashore in a coastal region; with the owner's armies there they fight next battle phase.
	if not w.factions.has(faction) or not w.regions.has(region) or not w.factions[faction]["alive"]:
		return false
	var owner: String = w.regions[region]["owner"]
	if owner == faction:
		return false
	if owner != "" and not w.allied(faction, owner) and not w.at_war(faction, owner):
		w.declare_war(faction, owner, "landing")
	if owner != "" and not w.at_war(faction, owner):
		return false
	var id: String = w.add_army(faction, region, units)
	sim.machines.gift(id)
	w.armies[id]["org"] = 0.8
	w.armies[id]["from"] = ""
	if w.armies_in(region).filter(func(a): return a["faction"] != faction and w.at_war(faction, a["faction"])).is_empty():
		w.set_owner(region, faction)     # an undefended shore is simply taken
	w.note("landing", Tx.t("%s lands troops in %s") % [w._fname(faction), w.regions[region]["name"]], {"faction": faction, "region": region})
	return true
