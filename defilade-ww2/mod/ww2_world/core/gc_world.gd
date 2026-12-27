extends RefCounted
## Global Campaign world state: regions, factions, armies. Pure data, no game references.
## Everything lives in plain Dictionaries so the whole state saves to JSON as is.

const Tx := preload("gc_text.gd")
const Machines := preload("gc_machines.gd")
const SAVE_VERSION := 2         # 2: the war zone in districts (docs/design/16-districts.md)
const Saves := preload("gc_saves.gd")

var turn := 1
var month := 3                  # 1..12, one turn = one week, 4 turns a month
var seed := 0
var rng := RandomNumberGenerator.new()
var units := {}                 # unit type id -> def (data/units.json)
var regions := {}               # id -> {name, terrain, neighbors, industry, population, city, vp, fort, owner, supplied}
var factions := {}              # id -> {name, color, capital, stock{supply,manpower}, ai, side, alive}
var armies := {}                # id (String) -> {id, faction, region, units{type:count}, strength, org, xp, move_to}
var next_army := 1
var data_dir := ""
var events_dir := ""             # scenario events folder under data_dir (gc_events), "" = none               # folder of the scenario's data (portraits etc.)
var wars := []                  # ["A|B", ...] pairs at war, ids sorted; "" (neutral garrisons) fights everyone
var pending_battles := []       # battles waiting for a tactical result (see gc_bridge.gd)
var log := []                   # [{turn, kind, text, ...}]
var winner := ""
var difficulty := "officer"      # gc_difficulty.gd
var year := 1939
var flags := {}                  # world flags raised by events (gc_events)
var scheduled := []              # [{id, turn}] chained events waiting
var events_done := {}            # event id -> turn it happened
var radiant := {}                 # the repeated events: see gc_radiant._book()
var player_events := []          # [{id}] events waiting for the player's decision
var operations := []             # [{...}] special operations under way (gc_ops)
var hotspots := []               # [{region, country, type, level, title, text}] from the scenario start
var event_last := {}             # "event|country" -> turn, for generic events that repeat
var op_last := {}                # "op|country" -> turn, scenario operation cooldowns
var offensives := []             # [{...}] military operations under way (gc_offensive)
var offensives_done := []        # the last finished ones, for the operations window
var next_offensive := 0
var pacts := {}                  # "A|B" -> true: blocs that fight side by side (gc_total)
var quiet := {}                  # "A|B" -> week: a war between two countries that sleeps until then, for the AI (gc_total)
var changes := 0                 # goes up whenever a region gets another master: whoever keeps something about the map looks at it

# ------------------------------------------------------------------ setup

static func read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("gc_world: cannot open " + path)
		return null
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	return data

func setup(unit_defs: Dictionary, region_data: Dictionary, scenario: Dictionary, world_seed: int) -> void:
	seed = world_seed
	rng.seed = world_seed
	units = {}
	for k in unit_defs:
		if not str(k).begins_with("_"):
			units[k] = unit_defs[k]
	regions = {}
	for id in region_data["regions"]:
		var r: Dictionary = region_data["regions"][id].duplicate(true)
		r["owner"] = scenario.get("owners", {}).get(id, "")
		r["fort"] = float(scenario.get("forts", {}).get(id, r.get("fort", 0.0)))
		r["core"] = str(scenario.get("homes", {}).get(id, r.get("country", r["owner"])))     # whose land it is by right (a colony counts for the empire that runs it): income, home guard, who gets it back
		r["supplied"] = true
		regions[id] = r
	_lands_mark = -1
	factions = {}
	for id in scenario["factions"]:
		var f: Dictionary = scenario["factions"][id].duplicate(true)
		f["alive"] = true
		factions[id] = f
	wars = []
	_foes_mark = []
	if scenario.has("wars"):
		for pair in scenario["wars"]:
			if not at_war(pair[0], pair[1]):
				wars.append(war_key(pair[0], pair[1]))
				mark_aggressor(pair[0], pair[1])
	else:
		# Older scenarios (two blocs): everyone is at war with everyone.
		var ids: Array = factions.keys()
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				wars.append(war_key(ids[i], ids[j]))
	for id in factions:
		factions[id]["regions0"] = 0.0
	for id in regions:
		if factions.has(regions[id]["owner"]):
			factions[regions[id]["owner"]]["regions0"] = float(factions[regions[id]["owner"]]["regions0"]) + size(id)
	turn = int(scenario.get("start_turn", 1))
	month = int(scenario.get("start_month", 3))
	year = int(scenario.get("start_year", 1939))
	flags = {}
	for fl in scenario.get("flags", []):
		flags[str(fl)] = true
	scheduled = []
	events_done = {}
	player_events = []
	radiant = {}
	operations = []
	hotspots = []
	event_last = {}
	op_last = {}
	offensives = []
	offensives_done = []
	next_offensive = 0
	pacts = {}
	quiet = {}
	for x in scenario.get("quiet", []):
		quiet[war_key(x[0], x[1])] = int(x[2])
	armies = {}
	next_army = 1
	for a in scenario.get("armies", []):
		add_army(a["faction"], a["region"], a["units"])
	var garrison: Dictionary = scenario.get("neutral_garrison", {})
	if not garrison.is_empty():
		for id in regions:
			if regions[id]["owner"] == "":
				add_army("", id, garrison)
	pending_battles = []
	log = []
	winner = ""

func add_army(faction: String, region: String, unit_counts: Dictionary) -> String:
	var id := "A%d" % next_army
	next_army += 1
	var counts := {}
	for k in unit_counts:
		counts[k] = int(unit_counts[k])
	armies[id] = {"id": id, "faction": faction, "region": region, "units": counts,
		"strength": 1.0, "org": 1.0, "xp": 0.0, "move_to": ""}
	Machines.men_of(armies[id])
	Machines.of(armies[id])
	_stale = true
	return id

# ------------------------------------------------------------------ queries

var hush := false                # many peaces at once: the one who makes them tells it in one sentence (gc_total)

func note(kind: String, text: String, extra := {}) -> void:
	if hush and kind == "peace":
		return
	var e := {"turn": turn, "kind": kind, "text": text}
	for k in extra:
		e.get_or_add(k, as_read(extra[k]) if extra[k] is float else extra[k])
	log.append(e)

const MONTH_WEEKS := 4

func date_at(t: int) -> Dictionary:
	## {month, year} of another week, counted from this one.
	var m: int = month - 1 + floori((t - 1) / float(MONTH_WEEKS)) - floori((turn - 1) / float(MONTH_WEEKS))
	return {"month": posmod(m, 12) + 1, "year": year + floori(m / 12.0)}

func next_week() -> void:
	## The only place where the calendar moves.
	var d := date_at(turn + 1)
	turn += 1
	month = d["month"]
	year = d["year"]

func season(t := -1) -> String:
	## Of this week, or of week t.
	var m: int = month if t < 0 else int(date_at(t)["month"])
	if m in [12, 1, 2]:
		return "winter"
	if m in [3, 4, 5]:
		return "spring"
	if m in [6, 7, 8]:
		return "summer"
	return "autumn"

func season_at(region: String, t := -1) -> String:
	## The season of the place: turned round in the south, no winter near the equator.
	var lat := float(regions[region].get("lonlat", [0, 50])[1])
	if absf(lat) < 28.0:
		return "summer"
	var s := season(t)
	return s if lat > 0.0 else {"winter": "summer", "summer": "winter", "spring": "autumn", "autumn": "spring"}[s]

const EMPTY_FIGHTS := 0.6         # battle power of an army without any stores

func army_power(a: Dictionary) -> float:
	var p := 0.0
	for k in a["units"]:
		p += float(units.get(k, {}).get("power", 1.0)) * (Machines.units(a, k) if Machines.PER.has(k) else float(a["units"][k]) * float(a["strength"]))
	return p * (0.5 + 0.5 * float(a["org"])) * (1.0 + 0.25 * float(a["xp"])) \
		* lerpf(EMPTY_FIGHTS, 1.0, float(a.get("sup", 1.0))) * edge(a["faction"], a["region"])     # its own stores (gc_logistics); the hour (events)

func edge(f: String, region := "") -> float:
	## What the events have done to the fighting power of a country's armies: surprise, winter clothing, worn-out officers.
	## factions[f].edges: [{"mult", "until" (week), "in": [countries whose land it counts on, empty = everywhere], "why"}]
	var m := 1.0
	for e in factions.get(f, {}).get("edges", []):
		if turn < int(e["until"]) and (e["in"].is_empty() or region != "" and str(regions[region].get("country", "")) in e["in"]):
			m *= float(e["mult"])
	return m * (leaning.call(f, region) if region != "" and leaning.is_valid() else 1.0)

var leaning := Callable()        # gc_total.course, set by the simulation
var leans := {}                  # how far the great fronts are off their course this week (gc_total.read_course)

func army_size(a: Dictionary) -> int:
	var n := 0
	for k in a["units"]:
		n += int(a["units"][k])
	return n

# Who stands where, looked up instead of searched: hundreds of armies in more than a thousand regions. Rebuilt in the order of the armies
# whenever one moved (move_army), came or went, so a loaded save finds them in the same order.
var _spots := {}                 # region -> [army]
var _sides := {}                 # country -> [army]
var _stale := true
var _counted := -1
var _lands := {}                 # country -> [region id], sorted
var _lands_mark := -1

func _index() -> void:
	if not _stale and _counted == armies.size():
		return
	_stale = false
	_counted = armies.size()
	_spots = {}
	_sides = {}
	for a in armies.values():
		if _spots.has(a["region"]):
			_spots[a["region"]].append(a)
		else:
			_spots[a["region"]] = [a]
		if _sides.has(a["faction"]):
			_sides[a["faction"]].append(a)
		else:
			_sides[a["faction"]] = [a]

func move_army(a: Dictionary, region: String) -> void:
	## The only place where an army comes to stand elsewhere. Whoever stands somewhere is not at sea any more.
	a["region"] = region
	a.erase("voyage")
	_stale = true

func remove_army(id: String) -> void:
	armies.erase(id)
	_stale = true

func armies_in(region: String, faction = null) -> Array:
	## Who stands there. An army at sea ("voyage", gc_sim) has left its port: it holds nothing there, and nobody can fight it there.
	_index()
	var out := []
	for a in _spots.get(region, NONE):
		if (faction == null or a["faction"] == faction) and not a.has("voyage"):
			out.append(a)
	return out

const NONE := []

func armies_of(faction: String) -> Array:
	_index()
	return _sides.get(faction, NONE).duplicate()

func power_in(region: String, faction: String) -> float:
	var p := 0.0
	for a in armies_in(region, faction):
		p += army_power(a)
	return p

func hostile_power_in(region: String, faction: String) -> float:
	var p := 0.0
	for a in armies_in(region):
		if at_war(a["faction"], faction):
			p += army_power(a)
	return p

func threat_at(region: String, faction: String) -> float:
	## Enemy (not neutral) power that can reach the region next turn, plus what is already in it.
	var t := 0.0
	for n in [region] + Array(regions[region]["neighbors"]):
		for a in armies_in(n):
			if a["faction"] != "" and at_war(a["faction"], faction):
				t += army_power(a)
	return t

func set_owner(region: String, f: String) -> void:
	## The only place where a region gets another master. What a siege, a trench or a depot of the old one left is over;
	## the fighting's own consequences are in gc_sim.hand_over.
	var r: Dictionary = regions[region]
	if r["owner"] == f:
		return
	changes += 1
	r["taken_t"] = turn
	r["taken_from"] = r["owner"]
	r["owner"] = f
	for k in ["dug_t", "siege", "siege_left", "pocket_t", "guard_t", "depot"]:
		r.erase(k)

# ------------------------------------------------------------------ diplomacy

static func war_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]

func at_war(a: String, b: String) -> bool:
	if a == b:
		return false
	if a == "" or b == "":
		return true
	return _foes_of(a).has(b)

var _foes := {}                   # country -> {enemy: true}, rebuilt when the list of wars changes
var _foes_mark := []

func _foes_of(f: String) -> Dictionary:
	if _foes_mark.is_empty() or _foes_mark[0] != wars.size() or (wars.size() > 0 and _foes_mark[1] != wars[-1]):
		_foes = {}
		for k in wars:
			var p: PackedStringArray = str(k).split("|")
			_foes.get_or_add(p[0], {})[p[1]] = true
			_foes.get_or_add(p[1], {})[p[0]] = true
		_foes_mark = [wars.size(), wars[-1] if wars.size() > 0 else ""]
	return _foes.get(f, NOBODY)

const NOBODY := {}

func alliance_of(f: String) -> String:
	return str(factions.get(f, {}).get("alliance", ""))

func allied(a: String, b: String) -> bool:
	## Same country, or members of the same alliance or of two that fight together (military access, shared defence).
	if a == b:
		return true
	if a == "" or b == "":
		return false
	var al: String = factions[a]["alliance"] if factions.has(a) else ""
	var bl: String = factions[b]["alliance"] if factions.has(b) else ""
	return al != "" and bl != "" and (al == bl or pacts.has(war_key(al, bl))) and not at_war(a, b)

func may_enter(faction: String, region: String) -> bool:
	## Own land, allied land (access), and land of countries we are at war with.
	var owner: String = regions[region]["owner"]
	return allied(faction, owner) or at_war(faction, owner)

func declare_war(attacker: String, target: String, reason := "") -> void:
	## The target's alliance comes to its defence; the attacker's allies stay out unless already at war.
	## Nobody makes war on its own bloc: who wants to has to leave it first.
	var al := alliance_of(target)
	if attacker == target or at_war(attacker, target) or al != "" and al == alliance_of(attacker):
		return
	var defenders := [target]
	if al != "":
		for f in factions:
			if f != target and alliance_of(f) == al and factions[f]["alive"] and f != attacker:
				defenders.append(f)
	for d in defenders:
		if not at_war(attacker, d):
			open_war(attacker, d)
			mark_aggressor(attacker, d)
	factions[attacker].get("truce", {}).erase(target)
	note("war", Tx.t("%s declares war on %s%s") % [_fname(attacker), _fname(target), (" (" + Tx.t(reason) + ")") if reason != "" else ""],
		{"attacker": attacker, "target": target, "joined": defenders.slice(1)})
	if drawn.is_valid():
		drawn.call(attacker, target)

var drawn := Callable()          # gc_total.drawn_in: who is attacked by one side of the great war joins the other

func open_war(a: String, b: String) -> void:
	## The only place where the list of wars grows (make_peace shortens it).
	if a != b and not at_war(a, b):
		wars.append(war_key(a, b))
		_foes_mark = []

func mark_aggressor(attacker: String, target: String) -> void:
	## Who started a war: the side that attacked fights for gains, the other only for its own land.
	if factions.has(attacker):
		if not factions[attacker].has("attacked"):
			factions[attacker]["attacked"] = {}
		factions[attacker]["attacked"][target] = turn

func aggressor(a: String, b: String) -> bool:
	return factions.has(a) and factions[a].get("attacked", {}).has(b)

func make_peace(a: String, b: String) -> void:
	var k := war_key(a, b)
	if k in wars:
		wars.erase(k)
		_foes_mark = []
		for p in [[a, b], [b, a]]:
			if factions.has(p[0]) and factions[p[0]].has("attacked"):
				factions[p[0]]["attacked"].erase(p[1])
		set_truce(a, b)
		note("peace", Tx.t("%s and %s make peace") % [_fname(a), _fname(b)], {"a": a, "b": b})

const TRUCE_TURNS := 52           # no new war between two countries this long after a peace

func set_truce(a: String, b: String) -> void:
	for p in [[a, b], [b, a]]:
		if factions.has(p[0]):
			factions[p[0]].get_or_add("truce", {})[p[1]] = turn + TRUCE_TURNS

func in_truce(a: String, b: String) -> bool:
	return int(factions[a].get("truce", {}).get(b, -1)) > turn

func _fname(f: String) -> String:
	return str(factions.get(f, {}).get("name", f if f != "" else Tx.t("neutrals")))

func regions_of(faction: String) -> Array:
	if _lands_mark != changes:
		_lands_mark = changes
		_lands = {}
		var ids: Array = regions.keys()
		ids.sort()
		for id in ids:
			var o: String = regions[id]["owner"]
			if _lands.has(o):
				_lands[o].append(id)
			else:
				_lands[o] = [id]
	return _lands.get(faction, NONE).duplicate()

func is_frontier(region: String, faction: String) -> bool:
	## Next to land we may attack (an enemy at war, or neutral garrison land).
	for n in regions[region]["neighbors"]:
		if at_war(faction, regions[n]["owner"]):
			return true
	return false

# ------------------------------------------------------------------ districts
# The war zone is cut into districts (region field "area": the old region they were cut from, "size": their part of it). Everything
# counted in regions counts sizes instead, so a country cut into many pieces weighs as much as it did whole.

func size(region: String) -> float:
	return float(regions[region].get("size", 1.0))

func span(region: String) -> float:
	## How far it is across, next to an undivided region: the week's march, the price of the road, the crowd its roads feed.
	return sqrt(size(region))

func whole(region: String, key: String) -> float:
	## Industry or people as if the district were a region of full size: for the thresholds that tell a big town from a village.
	return float(regions[region].get(key, 0.0)) / size(region)

func land(faction: String) -> float:
	## Land held, in undivided regions.
	var n := 0.0
	for id in regions_of(faction):
		n += size(id)
	return n

func land_in(ids: Array) -> float:
	var n := 0.0
	for id in ids:
		n += size(id)
	return n

func hub(region: String) -> bool:
	## A key point: every undivided region, and the districts with the big towns and junctions.
	return bool(regions[region].get("hub", true))

func area(id: String) -> Array:
	## "area:ukr_dnipro" -> the districts of the old region; a plain id -> itself.
	if not id.begins_with("area:"):
		return [id] if regions.has(id) else []
	var a := id.trim_prefix("area:")
	var out: Array = regions.keys().filter(func(r): return str(regions[r].get("area", r)) == a)
	out.sort()
	return out

func holds(faction: String, id: String) -> bool:
	## The region is theirs; an area is, when most of its land is.
	var all := area(id)
	return not all.is_empty() and land_in(all.filter(func(r): return regions[r]["owner"] == faction)) > 0.5 * land_in(all)

func roads(from: String, faction: String, limit := INF) -> Dictionary:
	## Every region of the faction (or its allies) the army can march to: {id: [weeks on the road, previous region]}.
	## Good railways take an army through several regions in a week. The weeks are counted in STEPS parts and the open places
	## lie in a row of buckets, one for every part: nobody has to be searched for.
	var far := {from: 0}
	var out := {from: [0.0, ""]}
	var friend := {}
	var most := 1000000 if limit == INF else int(limit * STEPS + 0.001)
	var buckets := {0: [from]}
	var left := 1
	var at := 0
	while left > 0:
		if not buckets.has(at):
			at += 1
			continue
		var row: Array = buckets[at]
		buckets.erase(at)
		left -= row.size()
		for cur in row:
			if far[cur] != at:
				continue
			for n in regions[cur]["neighbors"]:
				var r: Dictionary = regions[n]
				var o: String = r["owner"]
				if not friend.has(o):
					friend[o] = allied(faction, o)
				if not friend[o]:
					continue
				var d: int = at + ROAD[int(r.get("infra", 3))]
				if d <= most and (not far.has(n) or d < far[n]):
					far[n] = d
					out[n] = [d / float(STEPS), cur]
					if buckets.has(d):
						buckets[d].append(n)
					else:
						buckets[d] = [n]
					left += 1
		at += 1
	return out

const STEPS := 12
const ROAD := [12, 10, 6, 4, 3, 2]     # parts of a week to cross a region, by its infrastructure
const MARCH := 1.0               # a week on the road

func week_march(from: String, to: String, faction: String, way := {}) -> String:
	## How far along the road to `to` one week takes an army: always one region, more while they are small and nobody bars the way.
	var ways: Dictionary = roads(from, faction) if way.is_empty() else way
	if from == to or not ways.has(to):
		return from
	var path := [to]
	while str(ways[path[0]][1]) != from:
		path.push_front(str(ways[path[0]][1]))
	var at: String = path[0]
	if hostile_power_in(at, faction) > 0.0:
		return at
	for id in path.slice(1):
		if float(ways[id][0]) > MARCH + 0.0001 or hostile_power_in(id, faction) > 0.0:
			break
		at = id
	return at

func around(region: String, faction: String) -> Array:
	## The places next door on the scale of the war: the neighbours, and the faction's districts within a week's march.
	var out: Array = Array(regions[region]["neighbors"]).filter(func(n): return regions.has(n))
	if regions[region].has("area"):
		for id in roads(region, faction, MARCH):
			if id != region and not id in out:
				out.append(id)
	return out

func in_march(from: String, to: String, faction: String) -> bool:
	## Next door, or within a week's march through our own and allied districts.
	if to in regions[from]["neighbors"] or to == from:
		return true
	return allied(faction, regions[to]["owner"]) and roads(from, faction, MARCH).has(to)

func enemies_of(faction: String) -> Array:
	var out := []
	var foes := _foes_of(faction)
	if foes.is_empty():
		return out
	for id in factions:
		if foes.has(id) and factions[id]["alive"]:
			out.append(id)
	return out

func distance(from: String, to: String, through_owner = null) -> int:
	## BFS hops between regions; with through_owner, only via regions of that owner (target excluded).
	if from == to:
		return 0
	var seen := {from: 0}
	var queue := [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for n in regions[cur]["neighbors"]:
			if seen.has(n):
				continue
			seen[n] = seen[cur] + 1
			if n == to:
				return seen[n]
			if through_owner == null or regions[n]["owner"] == through_owner:
				queue.append(n)
	return -1

func next_step(from: String, to: String, faction: String) -> String:
	## First region on a shortest path from `from` to `to`, preferring own territory.
	if from == to:
		return from
	var prev := {from: ""}
	var queue := [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var ns: Array = regions[cur]["neighbors"].duplicate()
		ns.sort_custom(func(x, y): return int(regions[x]["owner"] == faction) > int(regions[y]["owner"] == faction))
		for n in ns:
			if prev.has(n):
				continue
			prev[n] = cur
			if n == to:
				var step: String = n
				while prev[step] != from:
					step = prev[step]
				return step
			queue.append(n)
	return from

# ------------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "scale": Machines.SCALE["people"], "turn": turn, "month": month, "seed": seed,
		"rng_state": str(rng.state), "units": units, "regions": regions, "factions": factions,
		"armies": armies, "next_army": next_army, "wars": wars, "data_dir": data_dir, "pending_battles": pending_battles,
		"log": log, "winner": winner, "year": year, "flags": flags, "scheduled": scheduled,
		"events_done": events_done, "events_dir": events_dir, "player_events": player_events, "radiant": radiant, "operations": operations,
		"hotspots": hotspots, "event_last": event_last, "op_last": op_last,
		"pacts": pacts, "quiet": quiet, "offensives": offensives, "offensives_done": offensives_done, "next_offensive": next_offensive, "difficulty": difficulty, "leans": leans}

func _old_numbers() -> void:
	## Old saves count men in tenths of what stands on the map now (gc_machines.SCALE).
	var k := float(Machines.SCALE["people"])
	for u in units.values():
		if u is Dictionary and u.has("men"):
			u["men"] = float(u["men"]) * k
			u["cost"]["manpower"] = float(u["cost"]["manpower"]) * k
	for r in regions.values():
		if r.has("base_manpower"):
			r["base_manpower"] = float(r["base_manpower"]) * k
	for f in factions.values():
		f.erase("park")
		f.erase("wear")
		f["stock"]["manpower"] = roundf(float(f["stock"].get("manpower", 0.0)) * k)
		if f.has("base_manpower"):
			f["base_manpower"] = float(f["base_manpower"]) * k
		if f.get("aid", {}).has("manpower"):
			f["aid"]["manpower"] = float(f["aid"]["manpower"]) * k

func from_dict(d: Dictionary) -> void:
	if int(d.get("version", 0)) != SAVE_VERSION:
		push_error("gc_world: unsupported save version %s" % str(d.get("version")))
		return
	turn = int(d["turn"])
	month = int(d["month"])
	seed = int(d["seed"])
	rng.seed = seed
	rng.state = int(d["rng_state"])
	units = d["units"]
	regions = d["regions"]
	factions = d["factions"]
	armies = {}
	for id in d["armies"]:
		var a: Dictionary = d["armies"][id]
		var counts := {}
		for k in a["units"]:
			counts[k] = int(a["units"][k])
		a["units"] = counts
		for k in a.get("machines", {}):
			a["machines"][k] = int(a["machines"][k])
		if a.has("people"):
			a["people"] = int(a["people"])
		if not d.has("scale"):      # a save from before men and machines were counted by heads
			a.erase("people")
			a.erase("machines")
		armies[id] = a
	next_army = int(d["next_army"])
	_stale = true
	_lands_mark = -1
	if not d.has("scale"):
		_old_numbers()
	wars = d.get("wars", [])
	_foes_mark = []
	data_dir = str(d.get("data_dir", ""))
	pending_battles = d.get("pending_battles", [])
	log = d.get("log", [])
	winner = d.get("winner", "")
	year = int(d.get("year", 1939))
	flags = d.get("flags", {})
	scheduled = d.get("scheduled", [])
	events_done = d.get("events_done", {})
	events_dir = str(d.get("events_dir", ""))
	player_events = d.get("player_events", [])
	radiant = d.get("radiant", {})
	operations = d.get("operations", [])
	hotspots = d.get("hotspots", [])
	event_last = d.get("event_last", {})
	op_last = d.get("op_last", {})
	offensives = d.get("offensives", [])
	offensives_done = d.get("offensives_done", [])
	next_offensive = int(d.get("next_offensive", 0))
	pacts = d.get("pacts", {})
	quiet = d.get("quiet", {})
	_foes_mark = []
	difficulty = str(d.get("difficulty", "officer"))
	leans = d.get("leans", {})

func apply_lang(lang: String) -> void:
	## Region and country names in the interface language: name_en is kept, name_ru used when there is one.
	for group in [regions, factions]:
		for id in group:
			var d: Dictionary = group[id]
			if not d.has("name_en"):
				d["name_en"] = str(d.get("name", id))
			var ru := str(d.get("name_ru", "")) if d.get("name_ru") != null else ""
			d["name"] = ru if lang == "ru" and ru != "" else str(d["name_en"])

func date_key() -> String:
	## "2027-03": the month events use for their windows.
	return "%04d-%02d" % [year, month]

func save_json(path: String) -> bool:
	## The order of the keys and every digit are kept: the week after a loaded save is the week it would have been.
	rounded = false
	for x in [regions, factions, armies, offensives, operations, pending_battles, radiant]:
		rounded = _exact(x) or rounded
	return Saves.write(path, JSON.stringify(to_dict(), "\t", false, true))

var rounded := false             # the last save changed the last digit of some number (gc_campaign.save_game)

const AS_READ := ["info", "officers", "neighbors", "lonlat", "seas"]      # out of the files of the scenario, nobody counts with them anew

static func _exact(x) -> bool:
	## A number with sixteen digits comes back from a file a hair's breadth off, and a hair's breadth decides which of two equal armies
	## marches. The running world takes the numbers as the save will give them. True when one was changed.
	var other := false
	for k in (x if x is Dictionary else x.size()):
		var v = x[k]
		if v is float:
			if v != roundf(v):
				var back := as_read(v)
				if back != v:
					x[k] = back
					other = true
		elif (v is Dictionary or v is Array) and not v.is_empty() and not (k is String and k in AS_READ):
			other = _exact(v) or other
	return other

static func as_read(v: float) -> float:
	for i in 40:
		var back := var_to_str(v).to_float()
		if back == v:
			break
		v = back
	return v

func load_json(path: String) -> bool:
	var d: Dictionary = Saves.read(path, SAVE_VERSION)
	if d.is_empty():
		return false
	from_dict(d)
	return true
