extends RefCounted
## The generals of the computer: they weigh threats and targets on the map of the world and turn them into the same orders a player gives
## (see gc_sim.gd). Deterministic for a given world and seed. One country's week:
##   attack    armies next to one target strike together when they are strong enough
##   hold      every stretch of the front gets troops against what stands opposite, from the nearest place that can spare them
##   ship      armies nobody needs where they are go over the sea to fronts that need them, or gather for a landing
## Two countries at war may let the front between them sleep (gc_total.asleep): then nobody attacks there first.

const MIN_ORG := 0.5
const IN_DISARRAY := 0.8        # below this fighting power (gc_world.edge) nobody attacks
const HOLD := 0.95              # a stretch of front wants this share of the threat opposite
const SPARE := 1.2              # what stands there above this share can be sent elsewhere
const COAST_GUARD := 6.0        # troops on an important coast the enemy could land on
const FRONTS := 16              # stretches of front looked after in a week
const PEACE_UPKEEP := 0.13
## Share of its income a country at war spends on its army; the others need theirs for ships and aircraft, or are not mobilised that far.
const UPKEEP := {"GBR": 0.36, "USA": 0.34, "FRA": 0.55, "ITA": 0.55, "DEU": 0.64, "SOV": 0.66, "JPN": 0.58, "CHI": 0.75, "CAN": 0.45}
const ARMING := {"SOV": 0.42, "USA": 0.17}      # ... in peace, once an event has told it to arm
const MASS_GOALS := 8           # stretches of front an offensive gathers at
const MASS_FULL := 1.15         # ... until the roads there feed no more
## Share of its strength a country never ships away from the land its capital stands on.
const HOME := {"GBR": 0.42, "USA": 0.25, "JPN": 0.05, "AUS": 0.45, "NZL": 0.4, "CAN": 0.35, "IND": 0.5, "ZAF": 0.4, "ITA": 0.5}
const HOME_ANY := 0.4
const EXPEDITION := 34.0         # troops the Western Allies ship together to a partner's land before the second front (NOT_BEFORE)
const EXPEDITIONS := {"FRA": 110.0, "BEL": 40.0, "NOR": 24.0, "NLD": 10.0, "POL": 0.0, "FIN": 0.0, "SOV": 0.0, "CHI": 8.0, "MMR": 90.0, "MYS": 40.0, "IDN": 45.0, "PHL": 70.0}
const ADVISER_KEEPS := 2000.0
const WAR_UPKEEP := 0.62
const RAISE_MAX := 4            # new armies a week
const RAISE := {"USA": 2, "GBR": 2, "FRA": 2}
const CROWD := 25.0
const LANDINGS := {"JPN": [4, 1], "USA": [2, 3], "GBR": [1, 4]}      # how many landings are prepared at a time, and every how many weeks a new one is planned
const LANDINGS_ANY := [1, 6]
const SHIPS_PER_ARMY := {"JPN": 9.0, "USA": 13.0}      # points of fleet for each army at sea; these two had transports to spare
const LANDING_PATIENCE := 8
## Coasts and partners' lands the Western Allies leave alone until that week: they do not have the ships and the men yet. By the homeland.
const NOT_BEFORE := {"FRA": 228, "BEL": 228, "NLD": 228, "LUX": 228, "DEU": 246, "DNK": 260, "NOR": 260, "ITA": 185, "GRC": 246, "YUG": 246, "ROU": 246, "BGR": 246, "HUN": 246,
	"POL": 260, "CZE": 260, "SVK": 260, "EST": 260, "LVA": 260, "LTU": 260, "FIN": 260, "SOV": 260, "ALB": 246, "SWE": 260,
	"SLB": 146, "PNG": 150, "KIR": 204, "MHL": 210, "MNP": 226, "GUM": 226, "PLW": 240, "PHL": 246, "FSM": 255, "MMR": 258, "IDN": 262, "BOR": 270, "TWN": 285, "CHI": 285,
	"MYS": 286, "HKG": 286, "THA": 290, "IDC": 290, "JPN": 291, "KOR": 291, "MAN": 291, "MEN": 291}
## What the generals of a country never planned to invade, whatever the map says. The player may.
const OUT_OF_REACH := {"JPN": ["AUS", "NZL", "USA", "CAN", "IND", "SOV", "MEX", "CHL", "PER", "HAW", "ALA", "LKA", "MDV", "MDG", "FJI", "NCL", "VUT", "WSM", "TON", "PYF"], "DEU": ["USA", "CAN", "BRA", "IRL"], "ITA": ["USA", "CAN", "BRA", "GBR", "IRL"]}
## Countries whose armies go overseas at all; the others guard their homes.
const SEAGOING := ["GBR", "USA", "JPN", "DEU", "ITA", "FRA", "CAN", "AUS", "NZL", "IND", "ZAF", "NLD"]
const WESTERN := ["ALLIES", "AMERICA"]

## How much more than the defence a country wants before it attacks.
const RATIO := {"DEU": 1.12, "JPN": 1.2, "SOV": 1.7, "FIN": 1.5, "ITA": 1.4, "GBR": 1.4, "USA": 1.3, "FRA": 2.0, "POL": 1.6, "CHI": 1.9, "CCP": 1.9}
const RATIO_ANY := 1.45

## A new army, by country.
const DOCTRINE := {
	"DEU": {"rifles": 6, "mg": 1, "at": 1, "mortar": 1},
	"SOV": {"rifles": 7, "mg": 1, "mortar": 1},
	"USA": {"rifles": 5, "mg": 1, "at": 1, "mortar": 1},
	"JPN": {"rifles": 5, "mg": 1, "mortar": 1},
	"CHI": {"rifles": 5, "mg": 1},
	"CCP": {"rifles": 4},
}
const DEFAULT := {"rifles": 5, "mg": 1, "at": 1}

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func orders_for(faction: String) -> Array:
	if not w.factions.has(faction) or not w.factions[faction]["alive"]:
		return []
	var out := []
	choose_posture(faction)
	sim.nation.ai_build(faction)
	out.append_array(recruit_orders(faction))
	out.append_array(move_orders(faction))
	return out

# ------------------------------------------------------------------ what everybody can see this week

var _key := ""
var _power := {}                 # army id -> power
var _touch := {}                 # region -> neighbours whose owner is at war with its owner
var _there := {}                 # region -> {country: power}
var _mass := {}                  # region -> number of its landmass

func look_anew() -> void:
	## Before the generals think: the player may have divided, joined or lost armies since the last look.
	_key = ""
	_look()                          # right away: the recruiting offices ask before the fronts do

func _look() -> void:
	var key := "%d|%d|%d|%d" % [w.turn, w.changes, w.wars.size(), w.armies.size()]
	if key == _key:
		return
	_key = key
	_power = {}
	_there = {}
	_touch = {}
	for a in w.armies.values():
		var p: float = w.army_power(a)
		_power[a["id"]] = p
		if a.has("voyage"):
			continue
		var here: Dictionary = _there.get_or_add(a["region"], {})
		here[a["faction"]] = float(here.get(a["faction"], 0.0)) + p
	var foes := {}
	for id in w.regions:
		var o: String = w.regions[id]["owner"]
		if o == "":
			continue
		if not foes.has(o):
			foes[o] = w._foes_of(o)
		if foes[o].is_empty():
			continue
		for n in w.regions[id]["neighbors"]:
			if foes[o].has(w.regions[n]["owner"]):
				_touch.get_or_add(id, []).append(n)
	if _mass.is_empty():
		var n := 0
		for id in w.regions:
			if _mass.has(id):
				continue
			n += 1
			_mass[id] = n
			var queue := [id]
			while not queue.is_empty():
				for x in w.regions[queue.pop_back()]["neighbors"]:
					if not _mass.has(x):
						_mass[x] = n
						queue.append(x)

func _hostile(region: String, f: String) -> float:
	var p := 0.0
	var here: Dictionary = _there.get(region, {})
	for g in here:
		if w.at_war(f, g):
			p += here[g]
	return p

func _friendly(region: String, f: String) -> float:
	var p := 0.0
	var here: Dictionary = _there.get(region, {})
	for g in here:
		if w.allied(f, g):
			p += here[g]
	return p

func threat_at(region: String, faction: String) -> float:
	_look()
	var p := _hostile(region, faction)
	for n in w.regions[region]["neighbors"]:
		p += _hostile(n, faction)
	return p

func defence_at(region: String, faction: String) -> float:
	## The ground and the works count as in the battle itself.
	_look()
	return _hostile(region, faction) * sim.cover_at(region) + (0.0 if w.regions[region]["owner"] == faction else sim.guard_at(region))

func target_value(region: String, faction: String) -> float:
	var r: Dictionary = w.regions[region]
	var o: String = r["owner"]
	var v: float = 2.0 + float(r.get("vp", 1)) * 1.5 + float(r["industry"]) * 0.8
	if w.factions.has(o):
		if w.factions[o]["capital"] == region:
			v += 14.0
		if str(r.get("country", "")) == o:
			v += 2.0
		v += _nearer(region, o)
	if str(r.get("core", "")) == faction:
		v += 5.0
	# Pockets: a region that is nearly surrounded falls first.
	var ours := 0
	for n in r["neighbors"]:
		if w.allied(faction, w.regions[n]["owner"]):
			ours += 1
	return v + 4.0 * ours / maxf(1.0, r["neighbors"].size())

var _far := {}                   # capital -> {region: steps}, never changes

func _nearer(region: String, foe: String) -> float:
	## The road to the enemy's capital is worth more than the wilderness: up to 10 next to it.
	var cap: String = w.factions[foe]["capital"]
	if not w.regions.has(cap):
		return 0.0
	if not _far.has(cap):
		var d := {cap: 0}
		var queue := [cap]
		var i := 0
		while i < queue.size():
			var cur: String = queue[i]
			i += 1
			for n in w.regions[cur]["neighbors"]:
				if not d.has(n):
					d[n] = d[cur] + 1
					queue.append(n)
		_far[cap] = d
	return 10.0 / (1.0 + 0.35 * float(_far[cap].get(region, 99)))

# ------------------------------------------------------------------ recruiting

func choose_posture(faction: String) -> void:
	## Economy switch: war economy while the people back the war, mobilised when they waver. In peace the events decide.
	var nat = sim.nation
	if not nat.active(faction) or not nat.can_change_posture(faction) or w.enemies_of(faction).is_empty():
		return
	var fd: Dictionary = w.factions[faction]
	var want := "war" if float(fd["war_support"]) >= 35.0 else "mobilised"
	if want != fd["posture"] and not (want == "mobilised" and fd["posture"] == "peace"):
		nat.set_posture(faction, want)

func recruit_orders(faction: String) -> Array:
	var fd: Dictionary = w.factions[faction]
	var st: Dictionary = fd["stock"]
	var income: float = sim.week_supply(faction) + float(fd.get("aid_last", 0.0))
	var war: bool = not w.enemies_of(faction).is_empty()
	var used: float = sim.upkeep(faction)
	var room: float = (float(UPKEEP.get(faction, WAR_UPKEEP)) if war else PEACE_UPKEEP) * income - used
	if not war and w.flags.has("arming_" + faction):
		room = float(ARMING.get(faction, 0.3)) * income - used
	if room <= 0.0:
		return []
	var kept: float = ADVISER_KEEPS if not fd.get("ai", true) and war else 2.0 * used
	var pack: Dictionary = DOCTRINE.get(faction, DEFAULT)
	var c: Dictionary = sim.cost_of(pack)
	var need := 0.0
	for k in pack:
		need += float(w.units[k].get("upkeep", 1)) * int(pack[k])
	var n := int(minf(minf((float(st["supply"]) - kept) / c["supply"], float(st["manpower"]) / maxf(1.0, c["manpower"])), ceilf(room / need)))
	n = clampi(n, 0, int(RAISE.get(faction, RAISE_MAX)))
	if n <= 0:
		return []
	var towns := []
	for id in w.regions_of(faction):
		var r: Dictionary = w.regions[id]
		if r["supplied"] and str(r.get("core", "")) == faction and int(r["population"]) >= 2 and _hostile(id, faction) <= 0.0:
			towns.append([float(r["population"]) + (3.0 if r.get("city", false) else 0.0) - (6.0 if _touch.has(id) else 0.0) - 2.0 * w.armies_in(id, faction).size()
				- (0.0 if str(r.get("country", "")) == faction else 4.0), id])
	if towns.is_empty():
		if not w.regions.has(fd["capital"]) or w.regions[fd["capital"]]["owner"] != faction:
			return []
		towns.append([0.0, fd["capital"]])
	towns.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var out := []
	for i in n:
		out.append({"kind": "recruit", "faction": faction, "region": towns[i % towns.size()][1], "units": pack.duplicate(), "into": "new"})
	return out

# ------------------------------------------------------------------ moving

func move_orders(f: String) -> Array:
	if w.enemies_of(f).is_empty():
		return []
	_look()
	var out := []
	var free := []
	for a in w.armies_of(f):
		if w.allied(f, w.regions[a["region"]]["owner"]) and not a.has("voyage") and _hostile(a["region"], f) <= 0.0 and sim.offensives.op_of_army(a["id"]).is_empty():
			free.append(a)
	_merge(f, free, out)
	var fronts := {}                 # region of our side -> enemy regions next to it
	var guest := {}                  # partner's land -> whether we have a place in its front line
	var stands := {}
	for a in w.armies_of(f):
		stands[str(w.regions[a["region"]].get("country", ""))] = true
	for id in _touch:
		if _ours(f, w.regions[id]["owner"]):
			var c := str(w.regions[id].get("country", ""))
			if w.regions[id]["owner"] != f:
				if not guest.has(c):
					guest[c] = stands.has(c) or _expedition(f, c) > 0.0
				if not guest[c]:
					continue
			var ts: Array = _touch[id].filter(func(n): return w.at_war(f, w.regions[n]["owner"]))
			if not ts.is_empty():
				fronts[id] = ts
	var used := {}
	_attacks(f, free, fronts, used, out)
	free = free.filter(func(a): return not used.has(a["id"]))
	var spare := _hold(f, free, fronts, out)
	if LANDINGS.has(f):              # a sea power first looks across the water, then along its roads
		_overseas(f, spare, fronts, out)
		_mass_up(f, spare, fronts, out)
	else:
		spare = _mass_up(f, spare, fronts, out)
		_overseas(f, spare, fronts, out)
	return out

func _ours(f: String, owner: String) -> bool:
	## Land this country's armies defend: its own and that of its bloc. The partners of a pact look after themselves.
	return owner == f or w.alliance_of(f) != "" and w.alliance_of(owner) == w.alliance_of(f)

func _merge(f: String, free: Array, out: Array) -> void:
	## Shattered armies in one place become one.
	var weak := {}
	for a in free.duplicate():
		if float(a["strength"]) >= 0.45:
			continue
		if weak.has(a["region"]):
			out.append({"kind": "merge", "army": a["id"], "into": weak[a["region"]]})
			free.erase(a)
		else:
			weak[a["region"]] = a["id"]

func _attacks(f: String, free: Array, fronts: Dictionary, used: Dictionary, out: Array) -> void:
	var beside := {}                 # target -> armies next to it
	for a in free:
		if float(a["org"]) < MIN_ORG:
			continue
		if w.edge(f, a["region"]) < IN_DISARRAY:      # an army caught out holds what it can
			continue
		for t in fronts.get(a["region"], []):
			beside.get_or_add(t, []).append(a)
	var base: float = float(RATIO.get(f, RATIO_ANY))
	if w.edge(f) >= 1.1:                   # an event has given its armies the upper hand: now or never
		base = minf(base, 1.2)
	var ratio: float = maxf(1.0, base - 0.04 * mini(int(w.factions[f].get("idle", 0)), 6))
	var list := []
	var strong := []                 # too well defended to be taken off the march: an operation
	for t in beside:
		if sim.total.rests(f, t):
			continue
		var need := defence_at(t, f)
		var have := 0.0
		for a in beside[t]:
			have += _power[a["id"]]
		var v := target_value(t, f)
		if have >= need * ratio:
			list.append([v * minf(2.0, have / maxf(need, 0.5)), t, need])
		elif have >= need * 0.75:
			strong.append([v, t, need])
	list.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	for x in list:
		var group := []
		var have := 0.0
		var all: Array = beside[x[1]].filter(func(a): return not used.has(a["id"]))
		all.sort_custom(func(a, b): return _power[a["id"]] > _power[b["id"]] if _power[a["id"]] != _power[b["id"]] else a["id"] < b["id"])
		for a in all:
			if have >= maxf(x[2] * ratio * 1.25, 0.5):
				break
			group.append(a)
			have += _power[a["id"]]
		if group.is_empty() or have < x[2] * ratio:
			continue
		for a in group:
			used[a["id"]] = true
			out.append({"kind": "move", "army": a["id"], "to": x[1]})
	if strong.is_empty() or not sim.nation.active(f) or not sim.offensives.can_start(f):
		return
	strong.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var t: String = strong[0][1]
	var group: Array = beside[t].filter(func(a): return not used.has(a["id"]))
	if not group.is_empty() and sim.offensives.op_on(f, t).is_empty() and not sim.offensives.stagings(f, t).is_empty():
		for a in group:
			used[a["id"]] = true
		out.append(sim.offensives.ai_plan(f, t, group.map(func(a): return a["id"])))

func _hold(f: String, free: Array, fronts: Dictionary, out: Array) -> Array:
	## Troops for the front from where they can be spared. Returns the armies nobody on this side of the sea has work for.
	var want := []                   # [how much is missing, region]
	var stays := {}                  # what the front needs of those who are there already
	var staying := {}                # region -> power of our free armies that stay
	for a in free:
		staying[a["region"]] = float(staying.get(a["region"], 0.0)) + _power[a["id"]]
	for id in fronts:
		var mine: bool = w.regions[id]["owner"] == f
		var threat := 0.0
		var awake := false
		for n in fronts[id]:
			threat += _hostile(n, f)
			awake = awake or not sim.total.rests(f, n)
		var have := _friendly(id, f)
		var need := maxf(threat * HOLD * (1.0 if awake else 0.8), 3.0 if mine else 0.0)
		# What makes a stretch worth more than its safety: the target behind it.
		var lure := 0.0
		for n in fronts[id]:
			lure = maxf(lure, target_value(n, f))
		stays[id] = need * SPARE + 2.0 * lure
		var gap := need - have + (0.7 * lure if awake else 0.0)
		if not mine:
			gap *= 0.6
		if gap > 0.0:
			want.append([gap, id])
	if sim.sea.fleet(f) < 1000.0:
		# A player lands where nobody stands; the computer's generals keep to their timetables (NOT_BEFORE). So against a player every coast is watched.
		var human: String = sim.total.sim_player()
		var bold: bool = human != "" and w.at_war(f, human) and sim.sea.fleet(human) > 10.0
		for id in w.regions_of(f):
			var r: Dictionary = w.regions[id]
			if fronts.has(id) or r.get("seas", []).is_empty() or int(r.get("vp", 1)) < (1 if bold else 3) and str(r.get("country", "")) == f:
				continue
			var bad := 0.0
			for z in r["seas"]:
				bad = maxf(bad, sim.sea.danger(f, z))
			if bad > (0.1 if bold else 0.3):
				var need: float = COAST_GUARD * (maxf(bad, 0.7) * (1.0 + w.turn / 150.0) if bold else bad) * (1.0 + 0.12 * float(r.get("vp", 1)))
				stays[id] = need
				if _friendly(id, f) < need:
					want.append([(need - _friendly(id, f)) * 0.8, id])
	want.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var pool := {}                   # who can go: region -> armies, the weakest first
	for a in free:
		pool.get_or_add(a["region"], []).append(a)
	for id in pool:
		pool[id].sort_custom(func(a, b): return _power[a["id"]] < _power[b["id"]] if _power[a["id"]] != _power[b["id"]] else a["id"] < b["id"])
	for x in want.slice(0, FRONTS):
		if pool.is_empty():
			break
		var to: String = x[1]
		var gap: float = x[0]
		if sim.logistics.crowding(to) > 0.0:
			continue
		var ways: Dictionary = w.roads(to, f)
		var near := []
		for id in pool:
			if id != to and ways.has(id):
				near.append([ways[id][0], id])
		near.sort()
		for y in near:
			if gap <= 0.0 or float(y[0]) > 14.0:
				break
			var from: String = y[1]
			for a in pool[from].duplicate():
				if gap <= 0.0:
					break
				var p: float = _power[a["id"]]
				if float(staying.get(from, 0.0)) - p < float(stays.get(from, 0.0)):
					continue           # it is needed where it is
				var step := _step(from, to, f, ways)
				if step != from:
					out.append({"kind": "move", "army": a["id"], "to": step})
				staying[from] = float(staying[from]) - p
				pool[from].erase(a)
				gap -= p
			if pool[from].is_empty():
				pool.erase(from)
	var spare := []
	for id in pool:
		for a in pool[id]:
			if float(staying.get(id, 0.0)) - _power[a["id"]] >= float(stays.get(id, 0.0)):
				spare.append(a)
				staying[id] = float(staying[id]) - _power[a["id"]]
	return spare

func _mass_up(f: String, spare: Array, fronts: Dictionary, out: Array) -> Array:
	## Whoever is not needed elsewhere marches to the stretches of front with the best targets, or to a border an event has named,
	## as many as the roads there can feed: this is how an offensive gathers. Returns the armies that found no place.
	if spare.is_empty():
		return spare
	var goals := []                  # [worth, region]
	var g: Dictionary = w.factions[f].get("gather", {})
	if not g.is_empty() and w.turn >= int(g["until"]):
		w.factions[f].erase("gather")
	elif not g.is_empty():
		for id in g["regions"]:
			if w.allied(f, w.regions[id]["owner"]):
				goals.append([40.0, id])
	for id in fronts:
		var lure := 0.0
		for n in fronts[id]:
			if not sim.total.rests(f, n):
				lure = maxf(lure, target_value(n, f))
		if lure > 0.0:
			goals.append([lure * (1.0 if w.regions[id]["owner"] == f else 0.8), id])
	goals.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var open := []                   # [worth, region, room there, ways, power there, power wanted]
	var total := {}                  # enemy country -> power of all its armies
	var stretches := {}              # ... and how many of our regions face it
	for id in fronts:
		for o in _owners(fronts[id]):
			stretches[o] = int(stretches.get(o, 0)) + 1
	for x in goals.slice(0, MASS_GOALS + (g.get("regions", []).size() if not g.is_empty() else 0)):
		var room: float = sim.logistics.capacity(x[1]) * MASS_FULL - float(sim.logistics.demand.get(x[1], 0.0))
		if room <= 0.0:
			continue
		var most := INF                  # twice what the best target needs, and enough to go on against what the enemy has behind it
		if fronts.has(x[1]):
			most = 0.0
			for n in fronts[x[1]]:
				most = maxf(most, 2.0 * defence_at(n, f))
			for o in _owners(fronts[x[1]]):
				if not total.has(o):
					total[o] = 0.0
					for a in w.armies_of(o):
						total[o] += _power[a["id"]]
				most += 1.5 * float(total[o]) / int(stretches[o])
		open.append([x[0], x[1], room, w.roads(x[1], f), _friendly(x[1], f), most])
	var rest := []
	for a in spare:
		var best = null
		var most := 0.0
		for x in open:
			if x[2] <= 0.0 or x[4] > x[5] or not x[3].has(a["region"]):
				continue
			var s: float = x[0] / (1.0 + 0.04 * x[4]) / (1.0 + 0.12 * float(x[3][a["region"]][0]))
			if s > most:
				most = s
				best = x
		if best == null:
			rest.append(a)
			continue
		best[2] -= sim.logistics.army_need(a)
		best[4] += _power[a["id"]]
		if a["region"] != best[1]:
			out.append({"kind": "move", "army": a["id"], "to": _step(a["region"], best[1], f, best[3])})
	return rest

func _owners(ids: Array) -> Array:
	var out := []
	for id in ids:
		if not (w.regions[id]["owner"] in out):
			out.append(w.regions[id]["owner"])
	return out

func _step(from: String, to: String, f: String, ways: Dictionary) -> String:
	## How far a week takes an army along the road that `ways` (counted from the goal) knows.
	var at := from
	var start := float(ways[from][0])
	while at != to:
		var next: String = ways[at][1]
		if at != from and start - float(ways[next][0]) > w.MARCH + 0.0001 or _hostile(next, f) > 0.0:
			break
		at = next
	return at

# ------------------------------------------------------------------ over the sea

func lift(f: String) -> int:
	## Armies a country can have at sea in one week.
	return 1 + int(sim.sea.fleet(f) / float(SHIPS_PER_ARMY.get(f, 18.0)))

func _overseas(f: String, spare: Array, fronts: Dictionary, out: Array) -> void:
	var fd: Dictionary = w.factions[f]
	if not f in SEAGOING or sim.sea.fleet(f) < 1.0 or spare.is_empty() and not fd.has("landing"):
		return
	var room := lift(f)
	for a in w.armies_of(f):
		if a.has("voyage"):
			room -= 1
	room = _landing(f, spare, fronts, room, out)
	if room <= 0 or spare.is_empty():
		return
	# Fronts that no road from home leads to, the hardest pressed first.
	var need := []
	for id in fronts:
		var gap := 0.0
		for n in fronts[id]:
			if not sim.total.rests(f, n):
				gap += _hostile(n, f) * HOLD
				gap += 0.3 * target_value(n, f)
		gap -= _friendly(id, f)
		if w.regions[id]["owner"] != f:
			gap *= 0.6
		if gap > 2.0:
			need.append([gap, id])
	need.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var keep := _home_guard(f)
	var sent := {}
	for x in need.slice(0, 5):
		if room <= 0 or spare.is_empty():
			return
		var ways: Dictionary = w.roads(x[1], f, 8.0)
		for a in w.armies_of(f):        # those who are on their way there already
			if a.has("voyage") and ways.has(a["voyage"]["to"]):
				x[0] -= _power[a["id"]]
		var ports := []
		for id in ways:
			if not sim.sea.coasts(id).is_empty() and _hostile(id, f) <= 0.0:
				ports.append([ways[id][0], id])
		ports.sort()
		var gap: float = minf(x[0], _expedition(f, str(w.regions[x[1]].get("country", ""))) - float(sent.get(str(w.regions[x[1]].get("country", "")), 0.0)))
		for a in spare.duplicate():
			if room <= 0 or gap <= 0.0 or ports.is_empty():
				break
			if ways.has(a["region"]) or not _can_leave(a, keep):
				continue
			if _ship(f, a, ports.slice(0, 3).map(func(y): return y[1]), out):
				spare.erase(a)
				gap -= _power[a["id"]]
				keep[0] -= _power[a["id"]]
				sent[str(w.regions[x[1]].get("country", ""))] = float(sent.get(str(w.regions[x[1]].get("country", "")), 0.0)) + _power[a["id"]]
				room -= 1

func _home_guard(f: String) -> Array:
	## [power on the land of the capital, what has to stay there, that land]
	var cap: String = w.factions[f]["capital"]
	var here := 0.0
	var all := 0.0
	for a in w.armies_of(f):
		all += _power[a["id"]]
		if _mass.get(a["region"], 0) == _mass.get(cap, -1) and not a.has("voyage"):
			here += _power[a["id"]]
	return [here, all * float(HOME.get(f, HOME_ANY)), _mass.get(cap, -1)]

func _can_leave(a: Dictionary, keep: Array) -> bool:
	return _mass.get(a["region"], 0) != keep[2] or keep[0] - _power[a["id"]] >= keep[1]

func _expedition(f: String, c: String) -> float:
	## How much more the Western Allies would ship together to the land of this country.
	if not w.alliance_of(f) in WESTERN or c == f or w.turn >= int(NOT_BEFORE.get(c, 0)) or w.flags.has("free_history"):
		return INF
	var p := 0.0
	for a in w.armies.values():
		if a["faction"] != c and w.alliance_of(a["faction"]) in WESTERN and (str(w.regions[a["region"]].get("country", "")) == c \
				or a.has("voyage") and str(w.regions.get(str(a["voyage"].get("to", "")), {}).get("country", "")) == c):
			p += _power[a["id"]]
	return float(EXPEDITIONS.get(c, EXPEDITION)) - p

func _ship(f: String, a: Dictionary, ports: Array, out: Array) -> bool:
	## By sea to one of the ports, or first to the coast.
	var from := _coast_near(f, a["region"])
	if from == "":
		return false
	if from != a["region"]:
		var ways: Dictionary = w.roads(from, f)
		if ways.has(a["region"]):
			out.append({"kind": "move", "army": a["id"], "to": _step(a["region"], from, f, ways)})
			return true
		return false
	var best := ""
	var cost := INF
	for p in ports:
		var y: Dictionary = sim.sea.way(f, from, p)
		if y["ok"] and float(y["danger"]) < 0.55 and int(y["weeks"]) + 4.0 * float(y["danger"]) < cost:
			cost = int(y["weeks"]) + 4.0 * float(y["danger"])
			best = p
	if best == "":
		return false
	out.append({"kind": "sail", "army": a["id"], "to": best})
	return true

var _shore := {}

func _coast_near(f: String, from: String) -> String:
	## The nearest coast of our side by road.
	if not sim.sea.coasts(from).is_empty():
		return from
	var key := "%s|%s|%s" % [_key, f, from]
	if _shore.size() > 400:
		_shore.clear()
	if not _shore.has(key):
		var ways: Dictionary = w.roads(from, f, 5.0)
		var best := ""
		for id in ways:
			if not sim.sea.coasts(id).is_empty() and (best == "" or float(ways[id][0]) < float(ways[best][0])):
				best = id
		_shore[key] = best
	return _shore[key]

func _may_land(f: String, t: String) -> bool:
	var r: Dictionary = w.regions[t]
	if sim.total.rests(f, t):
		return false
	if str(r.get("country", "")) in OUT_OF_REACH.get(f, []) and not w.flags.has("free_history"):
		return false
	if not w.alliance_of(f) in WESTERN or r["owner"] != "JPN" and sim.total.home_share(r["owner"]) < 0.4:
		return true
	var c := str(r.get("country", ""))
	return w.turn >= int(NOT_BEFORE.get(c, 0)) or w.flags.has("free_history")

func _shore_defence(f: String, t: String) -> float:
	var p := defence_at(t, f)
	for n in w.regions[t]["neighbors"]:
		p += 0.35 * _hostile(n, f)
	return p

func _landing(f: String, spare: Array, fronts: Dictionary, room: int, out: Array) -> int:
	## Landings are plans: a target, a port to gather in, and enough troops there before the fleet leaves. The sea powers work on several at once.
	var fd: Dictionary = w.factions[f]
	var plans: Array = fd.get("landings", []).filter(func(p): return w.turn <= int(p["until"]) and w.at_war(f, w.regions[p["to"]]["owner"]) and w.allied(f, w.regions[p["from"]]["owner"]))
	var pace: Array = LANDINGS.get(f, LANDINGS_ANY)
	if plans.size() < int(pace[0]) and w.turn % int(pace[1]) == abs(hash(f)) % int(pace[1]) and spare.size() >= 2:
		var plan := _pick_landing(f, spare, plans)
		if not plan.is_empty():
			plans.append(plan)
	for plan in plans.duplicate():
		var left := _land(f, plan, spare, room, out)
		if left[1]:
			plans.erase(plan)
		room = left[0]
	if plans.is_empty():
		fd.erase("landings")
	else:
		fd["landings"] = plans
	return room

func _land(f: String, plan: Dictionary, spare: Array, room: int, out: Array) -> Array:
	## One step of a plan: [the room that is left on the ships, is the plan over?]
	var from: String = plan["from"]
	var to: String = plan["to"]
	var y: Dictionary = sim.sea.way(f, from, to)
	if not y["ok"] or float(y["danger"]) > 0.55 or sim.sea.too_far(y["zones"].size(), y["miles"]):
		return [room, true]
	var need: float = _shore_defence(f, to) * 1.35 / (1.0 - sim.sea.losses(y["danger"], true))
	var ready := []
	var have := 0.0
	for a in spare:
		if a["region"] == from and float(a["org"]) >= 0.7:
			ready.append(a)
			have += _power[a["id"]]
	if have >= need and not ready.is_empty():
		ready.sort_custom(func(a, b): return _power[a["id"]] > _power[b["id"]] if _power[a["id"]] != _power[b["id"]] else a["id"] < b["id"])
		var sent := 0.0
		for a in ready:
			if sent >= need * 1.6 or room <= -2:
				break
			out.append({"kind": "land", "army": a["id"], "to": to})
			spare.erase(a)
			sent += _power[a["id"]]
			room -= 1
		return [room, true]
	# Not enough yet: more troops to the port.
	var ways: Dictionary = w.roads(from, f, 10.0)
	var keep := _home_guard(f)
	for a in spare.duplicate():
		if have >= need * 1.25:
			break
		if a["region"] != from and not ways.has(a["region"]) and not _can_leave(a, keep):
			continue
		if a["region"] == from:
			spare.erase(a)
			continue
		if ways.has(a["region"]):
			out.append({"kind": "move", "army": a["id"], "to": _step(a["region"], from, f, ways)})
		elif room <= 0 or not _ship(f, a, [from], out):
			continue
		else:
			room -= 1
		spare.erase(a)
		have += _power[a["id"]]
	return [room, false]

func _pick_landing(f: String, spare: Array, plans: Array) -> Dictionary:
	## The best coast for what we have: valuable, weakly held, within a week's sail of a port of ours.
	var total := 0.0
	var bases := {}                  # landmass -> a port of ours there with troops to spare near it
	for a in spare:
		total += _power[a["id"]]
	var ports := {}
	for a in spare:
		var c := _coast_near(f, a["region"])
		if c != "":
			ports[c] = true
	for id in w.regions_of(f):          # forward bases: islands and coasts of ours the troops could be shipped to first
		if ports.size() >= 14:
			break
		if not sim.sea.coasts(id).is_empty() and not ports.has(id) and int(w.regions[id].get("vp", 1)) >= 2:
			ports[id] = true
	var best := {}
	var most := 3.0
	for p in ports:
		var ways: Dictionary = w.roads(p, f, 10.0)
		var near := 0.0                 # what stands close enough to march to the ships
		for a in spare:
			if ways.has(a["region"]):
				near += _power[a["id"]]
		var r: Dictionary = sim.sea.reach(f, p)
		for z in r:
			if sim.sea.too_far(int(r[z][1]), r[z][4]) or float(r[z][3]) > 0.5:
				continue
			for t in sim.sea.zones[z]["coast"]:
				if not w.at_war(f, w.regions[t]["owner"]) or not _may_land(f, t) or plans.any(func(x): return x["to"] == t):
					continue
				var need: float = _shore_defence(f, t) * 1.35 / (1.0 - sim.sea.losses(r[z][3], true))
				if need > total * 0.9:
					continue
				var s: float = target_value(t, f) * 1.5 - 0.35 * need - 1.0 * int(r[z][1]) - (4.0 if near < need else 0.0)
				if s > most:
					most = s
					best = {"from": p, "to": t, "until": w.turn + LANDING_PATIENCE}
	return best
