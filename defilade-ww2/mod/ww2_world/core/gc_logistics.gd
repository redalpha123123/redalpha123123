extends RefCounted
## Supply: where it comes from, how it travels, where the way breaks, and what a hungry army is worth.
##   sources   the capital and the big home cities joined to it by land or by sea; the player's front depots
##   way       every region costs by its roads (infrastructure), mud, unrest and broken bridges ("cut" 0..1)
##   capacity  the roads of a region feed only so many troops; a crowd shares what comes
##   level     0..1 per region: what reaches the troops standing there (1 = everything they need)
##   army.sup  0..1 per army: its own stores. They follow the level with a delay, so a pocket starves in weeks.
## A hungry army fights worse (World.army_power), recovers slower, and when cut off it melts away (gc_sim.attrition).
## An operation gathers and fills its depot at the pace the roads allow (gc_offensive asks work_pace()).
## Allied aid comes in through gateways: ports and borders with friends; broken gateways hold it up.
## The rules are the same for everyone, only the way in differs: the player acts by hand (act()), AI countries
## run on numbers from data/world2026/logistics.json. Politics plugs in through adjust(country, key, delta).
##
## Saved in the world: region.cut, region.guard_t (guarded until this turn), region.depot {owner, store},
## army.sup, faction.supply_front, faction.logistics_adj. level, traffic, parent are computed (update()).

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Politics := preload("gc_politics.gd")
const Machines := preload("gc_machines.gd")
const STEP := [0.30, 0.22, 0.14, 0.09, 0.06, 0.04]      # price of a region by infrastructure 0..5
const CAPACITY := [30.0, 60.0, 100.0, 145.0, 195.0, 250.0]   # upkeep points of troops the roads feed
const CUT_STEP := 0.55             # price of a completely broken route
const UNREST_STEP := 0.10
const SEA_STEP := 0.10
const SEA_DANGER := 0.45          # ... and what the enemy fleet adds to it
const BEACH := 0.7                # what comes over the beach to troops that have just landed
const CITY_SOURCE := 0.92          # big home cities feed the front almost like the capital
const CITY_INDUSTRY := 5
const FLOOR := 0.15                # while any way is open, something gets through
const ENOUGH := 0.75               # from this level on an army lacks nothing
const HUNGRY := 0.5
const LOCAL := 0.5                 # from this "forage" on a country's own regions get by without the capital: warlords, partisans
const FORWARD := 0.85              # what reaches an army in enemy land from the next region
const FALL := 0.35                 # stores an army uses up a week when little comes
const RISE := 0.4
const DEPOT_MAX := 400.0
const DEPOT_FILL := 100.0          # supply a week a depot draws from the country's stock
const DEPOT_CAPACITY := 1.35       # ... and it widens the bottleneck of its region
const DEPOTS := 3
const FRONT_MORE := 1.5            # the preferred direction: capacity there, and what the others give up
const FRONT_LESS := 0.85
const GUARD_TURNS := 4
const GUARD_STOP := 0.2
const AID_MIN := 0.35              # aid that finds a way even past broken gateways
const RESTORE_COST := 0.5          # rebuilding a wrecked level costs half of building a new one
const DEFAULT := {"reach": 1.0, "capacity": 1.0, "repair": 0.3, "cushion": 1.0, "interdict": 0.5, "forage": 0.0}
## The player's measures, each on a region (airdrop: for our armies standing there).
const ACTIONS := {
	"repair": {"name": "Repair crews", "supply": 60.0, "text": "Bridges and rail are mended at once instead of over weeks."},
	"depot": {"name": "Front depot", "supply": 200.0, "text": "A store near the front: the roads feed more troops here and next door, and when the way is cut the armies live on it. The enemy can blow it up or capture it."},
	"guard": {"name": "Guard the route", "supply": 70.0, "text": "For four weeks patrols and air defence will guard the road. It will be harder for the enemy to disrupt traffic."},
	"airdrop": {"name": "Convoy to the troops", "supply": 120.0, "text": "Supplies will be brought by convoy or dropped from aircraft and will last about two weeks. About a third of the cargo is lost on the way into an encirclement."},
	"front": {"name": "Main direction", "supply": 0.0, "text": "Trains go here first: half as much again for this region and its neighbours, a little less for every other."},
}

var w = null
var sim = null
var rng := RandomNumberGenerator.new()
var level := {}                    # region -> 0..1 for its owner's troops
var demand := {}                   # region -> upkeep of the troops standing there
var traffic := {}                     # region -> upkeep of the troops fed through it (their way to the source)
var parent := {}                   # region -> the previous region on the way from the source, "" = a source
var _way := {}                     # region -> level before crowding
var _book := {}
var _params := {}

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	var path: String = str(w.data_dir).path_join("logistics.json")
	if w.data_dir != "" and FileAccess.file_exists(path):
		var d = w.read_json(path)
		if d is Dictionary:
			_book = d

# ------------------------------------------------------------------ parameters of a country

func params(f: String) -> Dictionary:
	if not _params.has(f):
		var d: Dictionary = DEFAULT.duplicate()
		d.merge(_book.get("default", {}), true)
		d.merge(_book.get("regimes", {}).get(str(w.factions.get(f, {}).get("info", {}).get("government", {}).get("regime", "")), {}), true)
		d.merge(_book.get("countries", {}).get(f, {}), true)
		_params[f] = d
	var adj: Dictionary = w.factions.get(f, {}).get("logistics_adj", {})
	var politics: bool = not Politics.quiet(w.factions.get(f, {}))
	if adj.is_empty() and not politics:
		return _params[f]
	var out: Dictionary = _params[f].duplicate()
	for k in adj:
		out[k] = maxf(0.05, float(out[k]) + float(adj[k]))
	if politics:
		for k in ["repair", "capacity", "reach"]:
			out[k] = maxf(0.05, float(out[k]) + Politics.sum(w.factions[f], k))
	return out

func adjust(f: String, key: String, delta: float) -> void:
	## Politics' way in: shifts one parameter of the country for good (saved with the country).
	if not w.factions.has(f) or not DEFAULT.has(key):
		return
	if not w.factions[f].has("logistics_adj"):
		w.factions[f]["logistics_adj"] = {}
	w.factions[f]["logistics_adj"][key] = float(w.factions[f]["logistics_adj"].get(key, 0.0)) + delta

func _is_player(f: String) -> bool:
	return w.factions.has(f) and not w.factions[f].get("ai", true)

# ------------------------------------------------------------------ the network

func army_need(a: Dictionary) -> float:
	## Supply an army uses in a week; the country's bill (gc_sim.upkeep) is the sum of these.
	var u := 0.0
	var units: Dictionary = a["units"]
	for k in units:
		if not _upkeep.has(k):
			_upkeep[k] = float(w.units.get(k, {}).get("upkeep", 1))
		u += float(_upkeep[k]) * (Machines.units(a, k) if Machines.PER.has(k) else float(int(units[k])))
	return u

var _upkeep := {}                # unit type -> upkeep, the same for the whole campaign

func cut(id: String) -> float:
	return float(w.regions[id].get("cut", 0.0))

func guarded(id: String) -> bool:
	return int(w.regions[id].get("guard_t", -1)) >= w.turn

func depot(id: String) -> Dictionary:
	var d = w.regions[id].get("depot")
	return d if d is Dictionary else {}

func depots_of(f: String) -> Array:
	var out := []
	for id in w.regions_of(f):
		if str(depot(id).get("owner", "")) == f:
			out.append(id)
	return out

func _price(f: String, id: String, reach: float) -> float:
	## What it costs to bring supplies into the region.
	var r: Dictionary = w.regions[id]
	var span: float = w.span(id)
	var c: float = STEP[clampi(int(r.get("infra", 3)), 0, 5)] * span * reach * (2.0 - minf(1.0, sim.weather.effect(id, "prep")))
	c += CUT_STEP * cut(id) * span
	if int(r.get("unrest", 0)) > 0 and not guarded(id):
		c += UNREST_STEP * span
	return c

func capacity(id: String) -> float:
	return _capacity(id, float(params(w.regions[id]["owner"])["capacity"]), true)

func _capacity(id: String, k: float, stores: bool) -> float:
	## k: what the country makes of its roads; stores: there are front depots somewhere.
	var r: Dictionary = w.regions[id]
	var f: String = r["owner"]
	var c: float = CAPACITY[clampi(int(r.get("infra", 3)), 0, 5)] * k * (1.0 - 0.5 * cut(id)) * w.span(id)
	if stores:
		for n in [id] + Array(r["neighbors"]):
			if w.regions.has(n) and w.regions[n]["owner"] == f and float(depot(n).get("store", 0.0)) > 0.0:
				c *= DEPOT_CAPACITY
				break
	var front := str(w.factions.get(f, {}).get("supply_front", ""))
	if front != "":
		c *= FRONT_MORE if id == front or front in r["neighbors"] else FRONT_LESS
	return c

func update() -> void:
	## Recomputes levels, traffic and the "supplied" mark of every region.
	level = {}
	demand = {}
	traffic = {}
	parent = {}
	_way = {}
	_wet = {}
	_shared = {}
	_stores = false
	var own := {}
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		var o: String = r["owner"]
		r["supplied"] = o == ""      # neutrals supply themselves
		level[id] = 1.0 if o == "" else 0.0
		demand[id] = 0.0
		traffic[id] = 0.0
		_stores = _stores or r.has("depot") and float(depot(id).get("store", 0.0)) > 0.0
		if own.has(o):
			own[o].append(id)
		elif o != "":
			own[o] = [id]
	for a in w.armies.values():
		demand[a["region"]] = float(demand.get(a["region"], 0.0)) + army_need(a)
	for f in own:
		if w.factions.has(f):
			_update_country(f, own[f])
	_over_friends()

func _over_friends() -> void:
	## Land won beyond the land of a friend: his roads carry the supplies on to districts that no way of our own leads to.
	var row: Array = w.regions.keys().filter(func(id): return w.regions[id]["owner"] != "" and w.regions[id]["supplied"])
	while not row.is_empty():
		var next := []
		for cur in row:
			var host: String = w.regions[cur]["owner"]
			for n in w.regions[cur]["neighbors"]:
				var o: String = w.regions[n]["owner"]
				if o == "" or w.regions[n]["supplied"] or not w.factions.has(o) or not w.allied(host, o):
					continue
				var need := float(demand[n])
				var way := maxf(FLOOR, float(level[cur]) - _price(o, n, float(params(o)["reach"])))
				w.regions[n]["supplied"] = true
				level[n] = maxf(float(level[n]), way * (minf(1.0, capacity(n) / need) if need > 0.0 else 1.0))
				next.append(n)
		row = next

var _wet := {}                   # country -> waters its convoys can use (gc_sea.linked)
var _shared := {}                # "bloc|enemies" -> the same
var _stores := false             # there is a front depot with something in it

func _update_country(f: String, land: Array) -> void:
	## The cheapest way from the sources to every region of the country, over land and over the sea. Costs are counted in hundredths and
	## the open places lie in a row of buckets, so nobody has to be searched for.
	var cap: String = w.factions[f]["capital"]
	if not w.regions.has(cap) or w.regions[cap]["owner"] != f:
		return
	var side: String = w.alliance_of(f)
	var foes: Array = w.enemies_of(f)
	if side == "" and not foes.is_empty():
		side = f
	side += "|" + ",".join(foes)
	if not _shared.has(side):        # friends with the same enemies use the same waters
		_shared[side] = sim.sea.linked(f)
	_wet[f] = _shared[side]
	var wet: Dictionary = _wet[f]
	var rules := params(f)
	var reach := float(rules["reach"])
	var price := {}                  # region -> what it costs to bring supplies into it
	var harbours := {}               # connected water -> [[region, danger]]
	for id in land:
		price[id] = maxi(1, roundi(100.0 * _price(f, id, reach)))
		var here := {}
		for z in w.regions[id].get("seas", []):
			if wet.has(z):
				var k: int = wet[z][0]
				here[k] = minf(float(here.get(k, 1.0)), float(wet[z][1]))
		for k in here:
			harbours.get_or_add(k, []).append([id, here[k]])
	var far := {}
	var buckets := {}
	var left := 0
	for id in land:
		var c := -1
		if id == cap:
			c = 0
		elif str(w.regions[id].get("core", "")) == f and w.regions[id].get("city", false) and w.whole(id, "industry") >= CITY_INDUSTRY:
			c = 8
		if c >= 0:
			c += roundi(100.0 * CUT_STEP * cut(id))
			far[id] = c
			parent[id] = ""
			buckets.get_or_add(c, []).append(id)
			left += 1
	var order := []
	var done := {}
	var sailed := {}
	var at := 0
	while left > 0:
		if not buckets.has(at):
			at += 1
			continue
		var row: Array = buckets[at]
		buckets.erase(at)
		left -= row.size()
		for cur in row:
			if done.has(cur) or far[cur] != at:
				continue
			done[cur] = true
			order.append(cur)
			var here: Dictionary = w.regions[cur]
			for n in here["neighbors"]:
				if price.has(n) and not done.has(n):
					var x: int = at + price[n]
					if not far.has(n) or x < far[n]:
						far[n] = x
						parent[n] = cur
						buckets.get_or_add(x, []).append(n)
						left += 1
			for z in here.get("seas", []):
				if wet.has(z) and not sailed.has(wet[z][0]):
					sailed[wet[z][0]] = true
					var out: float = float(wet[z][1])
					for h in harbours.get(wet[z][0], []):
						var n: String = h[0]
						if done.has(n):
							continue
						var x: int = at + price[n] + roundi(100.0 * (SEA_STEP + SEA_DANGER * maxf(out, h[1])))
						if not far.has(n) or x < far[n]:
							far[n] = x
							parent[n] = cur
							buckets.get_or_add(x, []).append(n)
							left += 1
		at += 1
	# Crowding, and the traffic along the way.
	var roads := float(rules["capacity"])
	for id in order:
		_way[id] = maxf(FLOOR, 1.0 - far[id] * 0.01)
		w.regions[id]["supplied"] = true
		var need := float(demand[id])
		level[id] = float(_way[id]) * (minf(1.0, _capacity(id, roads, _stores) / need) if need > 0.0 else 1.0)
	var forage := float(rules["forage"])
	if forage > 0.0:                 # troops that live off their own land, with or without a road to the capital
		for id in land:
			var home := str(w.regions[id].get("core", ""))
			if home == f or w.alliance_of(f) != "" and w.alliance_of(home) == w.alliance_of(f):
				level[id] = maxf(level[id], forage)
				if forage >= LOCAL:
					w.regions[id]["supplied"] = true
	for i in range(order.size() - 1, -1, -1):
		var id: String = order[i]
		traffic[id] = float(traffic[id]) + float(demand[id])
		if parent[id] != "":
			traffic[parent[id]] = float(traffic[parent[id]]) + float(traffic[id])

func ready() -> void:
	## After loading a save nothing is computed yet.
	if level.is_empty():
		update()

func army_level(a: Dictionary) -> float:
	## What reaches the army where it stands. On allied land the host feeds it; in enemy land a short line from next door.
	ready()
	var f: String = a["faction"]
	var id: String = a["region"]
	var o: String = w.regions[id]["owner"]
	if o == f or (o != "" and w.allied(f, o)):
		return float(level.get(id, 0.0))
	var best := 0.0
	for n in w.regions[id]["neighbors"]:
		if w.regions.has(n) and w.regions[n]["owner"] != "" and w.allied(f, w.regions[n]["owner"]) and w.regions[n]["supplied"]:
			best = maxf(best, FORWARD * float(level.get(n, 0.0)))
	for z in w.regions[id].get("seas", []):
		if _wet.get(f, {}).has(z):
			best = maxf(best, BEACH * (1.0 - float(_wet[f][z][1])))
	return best

static func share(sup: float) -> float:
	## How much of its work an army or a depot does with these stores: 1 from ENOUGH on.
	return clampf(sup / ENOUGH, 0.0, 1.0)

func region_share(id: String) -> float:
	ready()
	return share(float(level.get(id, 1.0)))

func work_pace(op: Dictionary) -> float:
	## Speed of an operation's preparation: how the staging region is supplied.
	return 0.5 + 0.5 * region_share(op["staging"])

func route(id: String) -> Array:
	## The way supplies take to the region, source first; [] when nothing gets there.
	ready()
	if not parent.has(id):
		return []
	var out := [id]
	while parent[out[0]] != "" and out.size() < 60:
		out.push_front(parent[out[0]])
	return out

func problems(id: String) -> Array:
	## [[kind, region, text]] why the region gets less than it needs, the worst first.
	ready()
	var r: Dictionary = w.regions[id]
	var f: String = r["owner"]
	if f == "" or not w.factions.has(f):
		return []
	var way := route(id)
	if way.is_empty():
		return [["pocket", id, Tx.t("No way to the capital: this is a pocket")]]
	var out := []
	var cost := {}
	for x in way:
		if cut(x) >= 0.1:
			out.append(["cut", x, Words.pick("Дорога разбита: %s", "The route is broken: %s") % w.regions[x]["name"]])
			cost[x] = CUT_STEP * cut(x)
	out.sort_custom(func(a, b): return cost[a[1]] > cost[b[1]])
	if float(demand[id]) > capacity(id):
		out.push_front(["crowd", id, Tx.t("Too few supplies get through by road: %d needed, %d delivered") % [int(demand[id]), int(capacity(id))]])
	for x in way:
		if int(w.regions[x].get("unrest", 0)) > 0 and not guarded(x):
			out.append(["unrest", x, Tx.t("Partisans on the route in %s") % w.regions[x]["name"]])
		elif int(w.regions[x].get("infra", 3)) <= 2 and x != way[0]:
			out.append(["roads", x, Tx.t("Poor roads in %s") % w.regions[x]["name"]])
	if float(_way.get(id, 1.0)) < ENOUGH and out.is_empty():
		out.append(["far", id, Tx.t("The sources are far away")])
	return out

# ------------------------------------------------------------------ armies

func feed(a: Dictionary) -> float:
	## One week of an army: its stores move toward what reaches it. Returns the new stores.
	var f: String = a["faction"]
	var sup := float(a.get("sup", 1.0))
	var come := minf(1.0, army_level(a) / ENOUGH)
	if come < 1.0:
		come = _from_depot(a, come)
	if come < sup:
		sup = maxf(come, sup - FALL / maxf(0.2, float(params(f)["cushion"])))
	else:
		sup = minf(come, sup + RISE)
	a["sup"] = sup
	return sup

func _from_depot(a: Dictionary, come: float) -> float:
	## A front depot in the region or next door fills the gap while its stores last.
	for id in [a["region"]] + w.around(a["region"], a["faction"]):
		if not w.regions.has(id) or w.regions[id]["owner"] != a["faction"]:
			continue
		var d := depot(id)
		if str(d.get("owner", "")) != a["faction"] or float(d.get("store", 0.0)) <= 0.0:
			continue
		var gap := (1.0 - come) * army_need(a)
		var took := minf(gap, float(d["store"]))
		d["store"] = float(d["store"]) - took
		come += took / maxf(1.0, army_need(a))
		if come >= 0.999:
			return 1.0
	return come

func state(sup: float) -> String:
	return "good" if sup >= ENOUGH else ("short" if sup >= HUNGRY else ("hungry" if sup >= 0.2 else "empty"))

# ------------------------------------------------------------------ breaking and mending

func break_way(id: String, by: float) -> void:
	w.regions[id]["cut"] = clampf(cut(id) + by * (0.5 if guarded(id) else 1.0), 0.0, 1.0)

func on_strike(id: String, weapon: Dictionary, power: float, roads: bool) -> String:
	## A strike that got through hurts the traffic; one that found the bridges stops it for weeks. Burns a front depot.
	break_way(id, (0.8 if roads else 0.2) * power)
	var d := depot(id)
	if d.is_empty() or float(d["store"]) <= 0.0:
		return ""
	var burnt := minf(float(d["store"]), 1.5 * float(weapon["stores"]) * power)
	d["store"] = float(d["store"]) - burnt
	return Tx.t(", the front depot burns: -%d") % int(round(burnt))

func on_capture(id: String, taker: String) -> void:
	## Fighting leaves the roads broken; a depot left behind feeds the enemy. Before the region changes hands (gc_world.set_owner).
	w.regions[id]["cut"] = maxf(cut(id), 0.5)
	var d := depot(id)
	if d.is_empty():
		return
	if w.factions.has(taker) and float(d["store"]) > 0.0:
		w.factions[taker]["stock"]["supply"] = float(w.factions[taker]["stock"]["supply"]) + 0.5 * float(d["store"])
		w.note("supply", Tx.t("%s captures a depot in %s: +%d supply") % [w._fname(taker), w.regions[id]["name"], int(0.5 * float(d["store"]))], {"region": id, "faction": taker})

func junctions(f: String, enemy: String, n := 5) -> Array:
	## [[region, traffic]] where the enemy's supply is easiest to hurt: the most troops fed through one region.
	ready()
	var out := []
	for id in w.regions_of(enemy):
		if float(traffic.get(id, 0.0)) > 0.0 and id != w.factions[enemy]["capital"]:
			out.append([id, float(traffic[id]) * (1.0 - 0.7 * cut(id))])
	out.sort_custom(func(a, b): return a[1] > b[1] if a[1] != b[1] else a[0] < b[0])
	return out.slice(0, n)

func strike_worth(f: String, id: String, gates_of := {}) -> float:
	## What the AI adds to a target's worth for the troops fed through it. gates_of: kept by whoever asks for many regions at once.
	ready()
	var worth := 0.06 * float(traffic.get(id, 0.0))
	var o: String = w.regions[id]["owner"]
	var aid := float(w.factions.get(o, {}).get("aid_last", 0.0))
	if aid > 0.0:
		if not gates_of.has(o):
			gates_of[o] = {}
			for x in gateways(o):
				gates_of[o][x] = true
		var gates: Dictionary = gates_of[o]
		if gates.has(id):
			worth += 0.15 * aid / gates.size()
	return worth * float(params(f)["interdict"]) * (1.0 - cut(id))

func crowding(id: String, extra := 0.0) -> float:
	## How far the troops of a region (and those about to join) outgrow its roads: 0 = room left, 1 = twice too many.
	ready()
	return maxf(0.0, (float(demand.get(id, 0.0)) + extra) / maxf(1.0, capacity(id)) - 1.0)

func stop_bonus(id: String) -> float:
	return GUARD_STOP if guarded(id) else 0.0

# ------------------------------------------------------------------ allied aid

func gateways(f: String) -> Array:
	## Regions where aid enters: ports, and borders with countries that are neither at war with us nor allied to our enemies.
	var foes: Array = w.enemies_of(f)
	var out := []
	for id in w.regions_of(f):
		var r: Dictionary = w.regions[id]
		if str(r.get("core", f)) != f or not r["supplied"]:
			continue
		var good := str(r.get("port", "")) != ""
		for n in r["neighbors"]:
			var o: String = w.regions[n]["owner"] if w.regions.has(n) else ""
			if o != "" and o != f and w.factions.has(o) and not foes.any(func(e): return e == o or w.allied(e, o)) and _friend(f, o):
				good = true
		if good:
			out.append(id)
	return out

func _friend(f: String, o: String) -> bool:
	if w.allied(f, o):
		return true
	var blocs: Array = w.factions[o].get("blocs", [])
	return w.factions[f].get("aid_from", []).any(func(b): return b in blocs)

func aid_share(f: String) -> float:
	## Share of the allied aid that gets into the country.
	var gates := gateways(f)
	if gates.is_empty():
		return AID_MIN if sim.nation.active(f) else 1.0
	var open := 0.0
	var all := 0.0
	for id in gates:
		var k := float(int(w.regions[id].get("infra", 3)))
		all += k
		open += k * (1.0 - cut(id))
	return AID_MIN + (1.0 - AID_MIN) * open / maxf(all, 1.0)

# ------------------------------------------------------------------ the player's measures

func can_act(f: String, action: String, id: String) -> Dictionary:
	if not ACTIONS.has(action) or not w.regions.has(id) or not w.factions.has(f):
		return {"ok": false, "text": Tx.t("Unknown")}
	var r: Dictionary = w.regions[id]
	var price := cost(action, id)
	if action == "airdrop":
		var here: Array = w.armies_in(id, f)
		if here.is_empty():
			return {"ok": false, "text": Tx.t("None of our troops are there")}
		if not here.any(func(a): return float(a.get("sup", 1.0)) < 0.95):
			return {"ok": false, "text": Tx.t("The troops have all they need")}
	elif r["owner"] != f:
		return {"ok": false, "text": Tx.t("Not your region")}
	match action:
		"repair":
			if cut(id) < 0.05 and int(r.get("infra", 3)) >= int(r.get("infra0", 0)):
				return {"ok": false, "text": Tx.t("Nothing is broken here")}
		"depot":
			if not depot(id).is_empty():
				return {"ok": false, "text": Tx.t("There is a depot already")}
			if depots_of(f).size() >= DEPOTS:
				return {"ok": false, "text": Tx.t("No more than %d front depots") % DEPOTS}
			if not r["supplied"]:
				return {"ok": false, "text": Tx.t("No way to the capital: this is a pocket")}
		"guard":
			if int(r.get("guard_t", -1)) >= w.turn + GUARD_TURNS - 1:
				return {"ok": false, "text": Tx.t("The route is guarded")}
		"front":
			if str(w.factions[f].get("supply_front", "")) == id:
				return {"ok": true, "text": Tx.t("Click again: equal supply for everyone")}
	if int(r.get("supply_act", {}).get(action, -1)) == w.turn:
		return {"ok": false, "text": Tx.t("Done this turn")}
	if float(w.factions[f]["stock"]["supply"]) < price:
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % price}
	return {"ok": true, "text": Tx.t("%.0f supply") % price}

func cost(action: String, id: String) -> float:
	## Repair crews: a broken route is cheap, a road level wrecked by the war costs half of a new one.
	if action == "repair" and cut(id) < 0.05:
		return RESTORE_COST * sim.nation.infra_cost(id)
	return float(ACTIONS[action]["supply"])

func act(f: String, action: String, id: String) -> Dictionary:
	var chk := can_act(f, action, id)
	if not chk["ok"]:
		return chk
	var r: Dictionary = w.regions[id]
	var st: Dictionary = w.factions[f]["stock"]
	st["supply"] = float(st["supply"]) - cost(action, id)
	if not r.has("supply_act"):
		r["supply_act"] = {}
	r["supply_act"][action] = w.turn
	var text := ""
	match action:
		"repair":
			if cut(id) >= 0.05:
				r["cut"] = 0.0
				text = Tx.t("The route through %s is open again") % r["name"]
			else:
				r["infra"] = int(r.get("infra", 3)) + 1
				text = Tx.t("Infrastructure in %s: %d") % [r["name"], int(r["infra"])]
		"depot":
			r["depot"] = {"owner": f, "store": 0.0}
			text = Tx.t("A front depot has been set up (%s), and supplies are being brought in") % r["name"]
		"guard":
			r["guard_t"] = w.turn + GUARD_TURNS - 1
			text = Tx.t("Patrols and air defence cover %s") % r["name"]
		"airdrop":
			rng.seed = hash("%d|%d|airdrop|%s" % [w.seed, w.turn, id])
			var pocket: bool = r["owner"] != f or not r["supplied"]
			if pocket and rng.randf() < 0.33:
				text = Tx.t("The convoy came under fire and did not get through: %s") % r["name"]
			else:
				for a in w.armies_in(id, f):
					a["sup"] = minf(1.0, float(a.get("sup", 1.0)) + 0.6)
				text = Tx.t("The troops in %s have stores again") % r["name"]
		"front":
			if str(w.factions[f].get("supply_front", "")) == id:
				w.factions[f].erase("supply_front")
				text = Tx.t("Supply is shared equally again")
			else:
				w.factions[f]["supply_front"] = id
				text = Tx.t("Trains go to %s first") % r["name"]
	update()
	return {"ok": true, "text": text}

# ------------------------------------------------------------------ end of turn

func end_turn() -> void:
	## Repairs, depots fill up, and word of armies that run dry reaches the player.
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		var o: String = r["owner"]
		if r.has("cut"):
			r["cut"] = float(r["cut"]) - (float(params(o)["repair"]) if w.factions.has(o) else 0.3)
			if float(r["cut"]) <= 0.02:
				r.erase("cut")
	for f in w.factions:
		if not w.factions[f]["alive"]:
			continue
		if _is_player(f):
			_fill_depots(f)
			_warn(f)
		elif sim.nation.active(f) and w.turn % 4 == 0 and not w.enemies_of(f).is_empty():
			_ai_restore(f)
		if not w.regions.has(str(w.factions[f].get("supply_front", "x"))) or w.regions[w.factions[f]["supply_front"]]["owner"] != f:
			w.factions[f].erase("supply_front")
	update()

func _fill_depots(f: String) -> void:
	var st: Dictionary = w.factions[f]["stock"]
	for id in depots_of(f):
		var d := depot(id)
		if not w.regions[id]["supplied"]:
			continue
		var got := clampf(float(st["supply"]), 0.0, minf(DEPOT_FILL * region_share(id), DEPOT_MAX - float(d["store"])))
		st["supply"] = float(st["supply"]) - got
		d["store"] = float(d["store"]) + got

func _warn(f: String) -> void:
	for a in w.armies_of(f):
		var bad: bool = float(a.get("sup", 1.0)) < HUNGRY
		if bad and not a.get("sup_told", false):
			w.note("supply", Tx.t("Supply: the %s in %s is running dry") % [sim.command.title(a), w.regions[a["region"]]["name"]], {"faction": f, "army": a["id"], "region": a["region"]})
		a["sup_told"] = bad

func _ai_restore(f: String) -> void:
	## AI at war: a month rebuilds one wrecked road level where most troops are fed from.
	var best := ""
	for id in w.regions_of(f):
		var r: Dictionary = w.regions[id]
		if int(r.get("infra", 3)) < int(r.get("infra0", 0)) and (best == "" or float(traffic.get(id, 0.0)) > float(traffic.get(best, 0.0))):
			best = id
	var st: Dictionary = w.factions[f]["stock"]
	if best != "" and float(st["supply"]) >= 400.0 + RESTORE_COST * sim.nation.infra_cost(best):
		st["supply"] = float(st["supply"]) - RESTORE_COST * sim.nation.infra_cost(best)
		w.regions[best]["infra"] = int(w.regions[best].get("infra", 3)) + 1
