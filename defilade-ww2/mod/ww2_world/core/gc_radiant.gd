extends RefCounted
## Repeated events: templates that come back with another place, officer and brigade (crisis2027/FORMAT.md, "Repeated events").
##   radiant.json, radiant_rus.json              the templates: ordinary events (gc_events) with "radiant": true, a pick and variants
##   radiant_words.json, radiant_words_rus.json  every form of every place, officer and unit in both languages: nothing is declined here
## They come only to the player's country. The save keeps the cast (who and where), never the finished text: the language can change.

const Tx := preload("gc_text.gd")
const Lang := preload("gc_lang.gd")
const FILES := ["radiant.json", "radiant_rus.json"]
const WORDS := ["radiant_words.json", "radiant_words_rus.json"]
const CHANCE := 0.55              # weeks that bring one
const BUSY := 2                   # with this many decisions waiting the week is full
const REGION_AGAIN := 26
const FRESH := 12                 # weeks a region counts as just taken
const LOCAL := ["weather", "hungry", "army", "near_core", "owner"]    # conditions that look at the place

var w = null
var sim = null
var ev = null                     # gc_events
var words := {"places": {}, "officers": {}, "units": {}}
var needs := {}                   # event -> names its texts use
var _pattern := RegEx.create_from_string("\\{(\\w+)(?:\\.(\\w+))?\\}")
var _start := RegEx.create_from_string("(^|\\n|[.!?…][»”\"]?\\s+|:\\s+(?=[«“\"]))[«“\"—\\s]*$")

func _init(world, simulation, events) -> void:
	w = world
	sim = simulation
	ev = events

func load_files(dir: String) -> void:
	for file in WORDS:
		var d = ev._read(dir.path_join(file))
		if d is Dictionary:
			for k in words:
				words[k].merge(d.get(k, {}))
	for file in FILES:
		var d = ev._read(dir.path_join(file))
		if d is Dictionary:
			for e in d.get("events", []):
				ev.events[str(e["id"])] = e
				needs[str(e["id"])] = used(e)

func used(e: Dictionary) -> Array:
	## The names in curly brackets of an event.
	var out := []
	for m in _pattern.search_all(JSON.stringify(e)):
		if not m.get_string(1) in out:
			out.append(m.get_string(1))
	return out

func _book() -> Dictionary:
	## In the save: when each event came last, to which regions, how often, which variants were shown, and the casts.
	for k in ["last", "region", "count", "seen", "cast"]:
		if not w.radiant.has(k):
			w.radiant[k] = {}
	return w.radiant

# ------------------------------------------------------------------ the week

func end_turn(f: String) -> void:
	if f == "" or w.player_events.size() >= BUSY or w.rng.randf() >= CHANCE:
		return
	var found := []
	var total := 0.0
	_picked = {}
	var ids: Array = needs.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = ev.events[id]
		if not _open(e, f):
			continue
		var cast := _cast(e, f)
		if cast.is_empty():
			continue
		var weight := float(e.get("weight", 1)) * (2.0 if int(_book()["count"].get(id, 0)) == 0 else 1.0)
		total += weight
		found.append([weight, e, cast])
	if found.is_empty():
		return
	var r: float = w.rng.randf() * total
	for x in found:
		r -= x[0]
		if r <= 0.0 or x == found[-1]:
			play(x[1], x[2])
			return

func _open(e: Dictionary, f: String) -> bool:
	## Everything that does not depend on the place.
	var c := str(e.get("country", ""))
	if e.get("chain_only", false) or (c != f and c != "ANY") or (e.has("pool") and not f in e["pool"]):
		return false
	var dk: String = w.date_key()
	if str(e.get("from", "0000-00")) > dk or str(e.get("to", "9999-99")) < dk:
		return false
	var b := _book()
	var id := str(e["id"])
	if w.turn - int(b["last"].get(id, -9999)) < int(e.get("cooldown", REGION_AGAIN)) or int(b["count"].get(id, 0)) >= int(e.get("limit", 9999)):
		return false
	if not ev.waiting(id).is_empty() or w.scheduled.any(func(s): return s.has("cast") and str(s.get("from", "")) == id):
		return false
	for k in [["officer", "officers"], ["unit", "units"]]:
		if k[0] in needs[id] and words[k[1]].get(f, []).is_empty():
			return false
	return e.get("when", []).all(func(x): return _local(x) or ev.condition(x, f, ""))

static func _local(c: Dictionary) -> bool:
	return LOCAL.any(func(k): return c.has(k))

func call_up(id: String, f: String) -> bool:
	## One event at once, wherever it fits (screenshots and tests).
	_picked = {}
	var cast := _cast(ev.events[id], f) if needs.has(id) else {}
	if not cast.is_empty():
		play(ev.events[id], cast)
	return not cast.is_empty()

func play(e: Dictionary, cast: Dictionary) -> void:
	var b := _book()
	var id := str(e["id"])
	b["last"][id] = w.turn
	b["count"][id] = int(b["count"].get(id, 0)) + 1
	b["region"]["%s|%s" % [id, cast["here"]]] = w.turn
	b["seen"]["%s|%d" % [id, int(cast["variant"])]] = w.turn
	b["cast"][id] = cast
	if str(e.get("country", "")) == "RUS" and sim.staff.on():
		sim.staff.stories.came()
	ev.fire(e, str(cast["country"]), str(cast["here"]))

# ------------------------------------------------------------------ the cast

func _cast(e: Dictionary, f: String) -> Dictionary:
	## The first place, in random order, where everything fits; {} when there is none.
	var b := _book()
	var id := str(e["id"])
	var need: Array = needs[id]
	var local: Array = e.get("when", []).filter(_local)
	var places := []
	for r in candidates(str(e.get("pick", "ANY_OWN")), f):
		if e.has("regions") and not r in e["regions"]:
			continue
		if not words["places"].has(r) or w.turn - int(b["region"].get("%s|%s" % [id, r], -9999)) < int(e.get("cooldown_region", REGION_AGAIN)):
			continue
		# Big towns and places with troops are in the news more often than quiet ones.
		var k: float = (2.0 if w.hub(r) else 1.0) * (1.5 if not w.armies_in(r, f).is_empty() else 1.0)
		places.append([w.rng.randf() / k, r])
	places.sort()
	for p in places:
		var here: String = p[1]
		var ours: bool = local.any(func(c): return c.has("near_core"))
		var near := ""
		if "near" in need or ours:
			near = _near(here, f, str(e.get("pick", "")) == "LOST", ours)
			if near == "":
				continue
		if not local.all(func(c): return ev.condition(c, f, here)):
			continue
		var rear := ""
		if "rear" in need:
			rear = _rear(here, f)
			if rear == "":
				continue
		return {"country": f, "here": here, "near": near, "rear": rear, "officer": _one("officers", f), "unit": _one("units", f), "variant": _variant(e)}
	return {}

func _one(kind: String, f: String) -> int:
	## An officer or a unit, not one of those met lately.
	var all: Array = words[kind].get(f, [])
	if all.is_empty():
		return -1
	var late: Array = _book()["cast"].values().filter(func(c): return str(c["country"]) == f).map(func(c): return int(c[kind.trim_suffix("s")]))
	var free := range(all.size()).filter(func(i): return not i in late)
	if free.is_empty():
		free = range(all.size())
	return free[w.rng.randi() % free.size()]

func _variant(e: Dictionary) -> int:
	## The text that was not shown for the longest time.
	var seen: Dictionary = _book()["seen"]
	var best := 0
	var when := 1 << 30
	var from: int = w.rng.randi() % maxi(1, e["variants"].size())
	for k in e["variants"].size():
		var i: int = (from + k) % e["variants"].size()
		var t := int(seen.get("%s|%d" % [e["id"], i], -1))
		if t < when:
			when = t
			best = i
	return best

func _enemy(r: String, f: String) -> bool:
	return w.regions[r]["owner"] != "" and w.at_war(f, w.regions[r]["owner"])

func _taken(r: String, weeks: int) -> bool:
	return w.turn - int(w.regions[r].get("taken_t", -9999)) <= weeks

var _picked := {}                 # this week's lists, by pick

func candidates(pick: String, f: String) -> Array:
	if not _picked.has(pick):
		_picked[pick] = _candidates(pick, f)
	return _picked[pick]

func _candidates(pick: String, f: String) -> Array:
	var own: Array = w.regions_of(f)
	var front := func(r): return w.regions[r]["neighbors"].any(func(n): return _enemy(n, f))
	match pick:
		"FRONT":
			return own.filter(front)
		"REAR":
			return own.filter(func(r): return not front.call(r))
		"KEY":
			return own.filter(func(r): return w.hub(r))
		"PORT":
			return own.filter(func(r): return str(w.regions[r].get("port", "")) != "")
		"FREED":
			return own.filter(func(r): return str(w.regions[r].get("core", "")) == f and _taken(r, FRESH))
		"TAKEN":
			return own.filter(func(r): return str(w.regions[r].get("core", "")) != f and _taken(r, FRESH))
		"WON":
			var won := {}
			for i in range(w.log.size() - 1, -1, -1):
				var x: Dictionary = w.log[i]
				if int(x["turn"]) < w.turn - 2:
					break
				if x["kind"] == "battle" and str(x.get("winner", "")) == f:
					won[str(x["region"])] = true
			return own.filter(func(r): return won.has(r))
		"LOST":
			return own.filter(func(r): return w.regions[r]["neighbors"].any(func(n): return _just_lost(n, f)))
		"CUT_OFF":
			return own.filter(func(r): return not w.regions[r]["supplied"])
		"ENEMY_CUT_OFF":
			return own.filter(func(r): return w.regions[r]["neighbors"].any(func(n): return _enemy(n, f) and not w.regions[n]["supplied"]))
	return own

func _just_lost(r: String, f: String) -> bool:
	return _enemy(r, f) and _taken(r, 3) and str(w.regions[r].get("taken_from", "")) == f

func _near(here: String, f: String, lost: bool, ours: bool) -> String:
	var all: Array = w.regions[here]["neighbors"].filter(func(n): return words["places"].has(n) and (_just_lost(n, f) if lost else _enemy(n, f)) \
		and (not ours or str(w.regions[n].get("core", "")) == f))
	return "" if all.is_empty() else str(all[w.rng.randi() % all.size()])

func _rear(here: String, f: String) -> String:
	## The nearest place of ours away from the front.
	var ways: Dictionary = w.roads(here, f)
	var best := ""
	for r in ways:
		if r == here or w.regions[r]["owner"] != f or not words["places"].has(r) or w.regions[r]["neighbors"].any(func(n): return _enemy(n, f)):
			continue
		if best == "" or ways[r][0] < ways[best][0]:
			best = r
	return best

# ------------------------------------------------------------------ the second step

func cast_of(id: String) -> Dictionary:
	return _book()["cast"].get(id, {})

func step(s: Dictionary, e: Dictionary) -> bool:
	## A scheduled second step with the cast of the first. False when the place is no longer theirs.
	var c: Dictionary = s["cast"].duplicate()
	var f := str(c["country"])
	c["variant"] = _variant(e)
	if not w.regions.has(c["here"]) or w.regions[c["here"]]["owner"] != f or not ev._alive(f) or not ev.conditions(e.get("when", []), f, str(c["here"])):
		return false
	play(e, c)
	return true

# ------------------------------------------------------------------ conditions about the place

func condition(c: Dictionary, this: String, here: String) -> bool:
	if c.has("staff"):
		return this == sim.staff.F and sim.staff.stories.open_to(str(c.get("path", "")), c["staff"])
	if not w.regions.has(here):
		return false
	if c.has("weather"):
		return sim.weather.at(here) in c["weather"]
	var ours: Array = w.armies_in(here, this)
	if c.has("army"):
		return ours.is_empty() != bool(c["army"])
	if c.has("hungry"):
		return ours.any(func(a): return float(a.get("sup", 1.0)) < sim.logistics.ENOUGH) == bool(c["hungry"])
	return true           # near_core: the cast has seen to it

# ------------------------------------------------------------------ the words

func shown(e: Dictionary) -> Dictionary:
	## The event as the player reads it: the variant of its cast, every name in its form, in the language of the interface.
	var id := str(e["id"])
	var c := cast_of(id)
	if c.is_empty():
		c = {"country": "", "here": "", "near": "", "rear": "", "officer": -1, "unit": -1, "variant": 0}
	var out: Dictionary = e.duplicate(true)
	var v: Dictionary = e["variants"][clampi(int(c["variant"]), 0, e["variants"].size() - 1)]
	out["title"] = fill(v["title"], c)
	out["text"] = fill(v["text"], c)
	for o in out.get("options", []):
		for k in ["text", "after", "hint"]:
			if o.has(k):
				o[k] = fill(o[k], c)
		for x in o.get("outcomes", []):
			if x.has("text"):
				x["text"] = fill(x["text"], c)
	return out

func fill(text, c: Dictionary) -> String:
	var t := Lang.of(text)
	var out := ""
	var at := 0
	for m in _pattern.search_all(t):
		out += t.substr(at, m.get_start() - at)
		at = m.get_end()
		var word := _word(m.get_string(1), m.get_string(2), c)
		if word == "":
			push_error("gc_radiant: no word for %s in: %s" % [m.get_string(), t.left(80)])
		if _start.search(out) != null:
			word = word.left(1).to_upper() + word.substr(1)
		out += word
	return out + t.substr(at)

func _word(name: String, form: String, c: Dictionary) -> String:
	var forms: Dictionary = {}
	match name:
		"city", "raion":
			forms = words["places"].get(c["here"], {}).get(name, {})
		"near", "rear":
			forms = words["places"].get(c[name], {}).get("city", {})
		"officer", "unit":
			var all: Array = words[name + "s"].get(c["country"], [])
			forms = all[int(c[name])] if int(c[name]) >= 0 and int(c[name]) < all.size() else {}
	return str(forms.get("ru" if Tx.lang == "ru" else "en", {}).get("nom" if form == "" else form, ""))
