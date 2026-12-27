extends RefCounted
## The seas: 91 zones with lanes between them (seas.json), straits that somebody holds, fleets and what they do to each other.
##   way(f, a, b)      the way of a convoy from one coast to another: {ok, zones, miles, weeks, danger, text}
##   danger(f, zone)   0..1: how much of the strength at sea there belongs to the enemies of f
## Navies are one number a country (factions[f].fleet), shared out over four waters (factions[f].stations, the shares add up to 1).
## Near coasts of its own side a fleet counts for more: aircraft, mines, coastal guns.
## A convoy makes MILES_A_WEEK; the way is measured from the middle of one zone to the middle of the next. On it the convoy loses men by the
## danger of the worst zone it crosses.

const Words := preload("gc_staff_words.gd")
const WATERS := {"ATL": "Atlantic and northern seas", "MED": "Mediterranean and Black Sea", "IND": "Indian Ocean", "PAC": "Pacific"}
const OF_MED := ["wmed", "tyrrhenian", "cmed", "adriatic", "aegean", "emed", "black"]
const OF_IND := ["redsea", "aden", "gulf", "arabian", "ceylon", "bengal", "andaman", "eafrica", "madagascar", "mauritius", "indian", "waus"]
const OF_PAC := ["sumatra", "bight", "timor", "java", "banda", "celebes", "siam", "schina", "formosa", "echina", "yellow", "japan", "okhotsk", "tokyo", "philippine",
	"marianas", "carolines", "kurils", "kamchatka", "npacific", "alaska", "uswest", "mexwest", "epacific", "chile", "midway", "hawaii", "wake", "gilberts", "line",
	"solomons", "coral", "tasman", "nz", "fiji", "tahiti"]
const MILES_A_WEEK := 1700.0      # sea miles a convoy makes at ten knots, by day and by night
const COAST_MILES := 400.0        # out of the port at one end and into the port at the other
const ZONE_MILES := 1100.0        # an average step from zone to zone; a safe step of this length costs 1 on the way, danger comes on top
const LANDING_ZONES := 5          # a landing fleet does not go further than this ...
const LANDING_MILES := 2900.0     # ... nor further than this, which is about as far as the longest landing of the war (Norfolk to Morocco)
const CLOSED := {"arctic_ru": "SOV"}      # the ice of Siberia: only this country and its allies have the stations and icebreakers for a way through
const OPEN_SEA := 0.4             # what a fleet is worth far from its own coasts ...
const HOME_SEA := 1.2             # ... and what a coast that is all its own adds
const SAIL_LIMIT := 0.88          # nobody sends a convoy into this much danger
const LAND_LIMIT := 0.7
const SAFE := 0.3                 # up to here convoys get through whole
const SHIP_COST := 150.0          # supplies for one point of fleet strength
const WEAR := 0.006               # what a week at sea against an equal enemy costs a fleet
const CLASH := 0.05               # chance of a real battle at sea in a week, in each of the waters

var w = null
var sim = null
var zones := {}
var _key := ""
var _miles := {}                  # zone -> {next zone: sea miles from middle to middle}
var _ways := {}                   # "f|region" -> {zone: [cost, steps, previous zone, worst danger, miles]}
var _force := {}                  # zone -> {country: strength}
var _danger := {}                 # "f|zone" -> 0..1

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	var path: String = str(w.data_dir).path_join("seas.json")
	if w.data_dir != "" and FileAccess.file_exists(path):
		var d = w.read_json(path)
		zones = d.get("seas", d) if d is Dictionary else {}
	for z in zones:
		_miles[z] = {}
		for n in zones[z]["lanes"]:
			_miles[z][n] = miles(zones[z]["lonlat"], zones[n]["lonlat"])

static func miles(a: Array, b: Array) -> float:
	## Sea miles between two places given as [longitude, latitude], along the great circle.
	var y := sin(deg_to_rad(float(b[1]) - float(a[1])) / 2.0)
	var x := sin(deg_to_rad(float(b[0]) - float(a[0])) / 2.0)
	return 6880.0 * asin(minf(1.0, sqrt(y * y + cos(deg_to_rad(float(a[1]))) * cos(deg_to_rad(float(b[1]))) * x * x)))

static func water(zone: String) -> String:
	return "MED" if zone in OF_MED else ("IND" if zone in OF_IND else ("PAC" if zone in OF_PAC else "ATL"))

func look_anew() -> void:
	_key = ""

func _fresh() -> void:
	var key := "%d|%d|%d" % [w.turn, w.changes, w.wars.size()]
	if key != _key:
		_key = key
		_ways = {}
		_force = {}
		_danger = {}

func coasts(id: String) -> Array:
	return w.regions[id].get("seas", [])

# ------------------------------------------------------------------ fleets

func fleet(f: String) -> float:
	return float(w.factions.get(f, {}).get("fleet", 0.0))

func station(f: String, water_id: String) -> float:
	return fleet(f) * float(w.factions.get(f, {}).get("stations", {}).get(water_id, 0.0)) * tide(f, water_id)

func tide(f: String, water_id: String) -> float:
	## A surprise at sea: for some weeks the ships of a country count for more or less in one of the waters (the event effect "tide").
	## factions[f].tides: [{"mult", "until" (week), "water", "why"}]
	var m := 1.0
	for e in w.factions.get(f, {}).get("tides", []):
		if w.turn < int(e["until"]) and str(e["water"]) == water_id:
			m *= float(e["mult"])
	return m

func force(zone: String) -> Dictionary:
	## {country: strength} in the zone.
	_fresh()
	if not _force.has(zone):
		var out := {}
		var coast: Array = zones[zone]["coast"]
		var wt := water(zone)
		var held := {}
		for id in coast:
			var o: String = w.regions[id]["owner"]
			held[o] = held.get(o, 0) + 1
		for f in w.factions:
			var x := station(f, wt)
			if x <= 0.0 or not (w.factions[f]["alive"]):
				continue
			var own := 0.0
			for o in held:
				if w.allied(f, o):
					own += held[o]
			out[f] = x * (OPEN_SEA + HOME_SEA * own / maxf(1.0, coast.size()))
		_force[zone] = out
	return _force[zone]

func danger(f: String, zone: String) -> float:
	_fresh()
	var key := f + "|" + zone
	if not _danger.has(key):
		var ours := 0.5
		var theirs := 0.0
		var there := force(zone)
		for g in there:
			if w.at_war(f, g):
				theirs += there[g]
			elif g == f or w.allied(f, g):
				ours += there[g]
		_danger[key] = theirs / (theirs + ours) if theirs > 0.0 else 0.0
	return _danger[key]

func gate_open(f: String, gate: String) -> bool:
	## A strait is closed to the enemies of whoever holds it; the Turkish straits also to every country at war that Turkey is not allied with.
	if gate == "" or not w.regions.has(gate):
		return true
	var o: String = w.regions[gate]["owner"]
	if o == "" or w.allied(f, o):
		return true
	return not w.at_war(f, o) and (gate != "istanbul" or w.enemies_of(f).is_empty())

func open_to(f: String, zone: String) -> bool:
	return not CLOSED.has(zone) or w.allied(f, CLOSED[zone])

# ------------------------------------------------------------------ the way

func reach(f: String, from: String) -> Dictionary:
	## Every zone a convoy of f can come to from a coastal region: zone -> [cost, steps, previous zone, worst danger, miles].
	_fresh()
	var key := f + "|" + from
	if _ways.has(key):
		return _ways[key]
	var out := {}
	var open := {}
	for z in coasts(from):
		if zones.has(z) and open_to(f, z):
			out[z] = [1.0 + 3.0 * danger(f, z), 1, "", danger(f, z), 0.0]
			open[z] = true
	while not open.is_empty():
		var cur := ""
		for z in open:
			if cur == "" or out[z][0] < out[cur][0]:
				cur = z
		open.erase(cur)
		var here: Array = out[cur]
		for n in zones[cur]["lanes"]:
			if out.has(n) and not open.has(n) or not open_to(f, n) or not gate_open(f, str(zones[cur]["lanes"][n])):
				continue
			var bad := danger(f, n)
			var c: float = here[0] + _miles[cur][n] / ZONE_MILES + 3.0 * bad
			if not out.has(n) or c < out[n][0]:
				out[n] = [c, here[1] + 1, cur, maxf(here[3], bad), here[4] + _miles[cur][n]]
				open[n] = true
	_ways[key] = out
	return out

func way(f: String, from: String, to: String) -> Dictionary:
	var out := {"ok": false, "zones": [], "miles": 0.0, "weeks": 0, "danger": 0.0, "text": Words.pick("Туда не дойти морем", "There is no way there by sea")}
	var goals := coasts(to)
	if coasts(from).is_empty() or goals.is_empty():
		out["text"] = Words.pick("Оба района должны лежать у моря", "Both places must lie on the coast")
		return out
	var r := reach(f, from)
	var best := ""
	for z in goals:
		if r.has(z) and (best == "" or r[z][0] < r[best][0]):
			best = z
	if best == "":
		return out
	var path := [best]
	while r[path[0]][2] != "":
		path.push_front(r[path[0]][2])
	return {"ok": true, "zones": path, "miles": r[best][4], "weeks": ceili((float(r[best][4]) + COAST_MILES) / MILES_A_WEEK), "danger": r[best][3], "text": ""}

func too_far(steps: int, sea_miles: float) -> bool:
	## For a landing: from a port of ours straight onto an enemy coast.
	return steps > LANDING_ZONES or sea_miles > LANDING_MILES

static func danger_word(d: float) -> String:
	return "safe waters" if d < SAFE else ("some danger" if d < 0.5 else ("dangerous waters" if d < 0.7 else "the enemy rules the sea"))

func losses(d: float, landing := false) -> float:
	## Share of a convoy that goes down on the way.
	return clampf((d - SAFE) * (1.1 if landing else 0.75), 0.0, 0.6)

func convoy(a: Dictionary, d: float, landing := false) -> int:
	## The army puts to sea: what is lost on the way. Returns the men.
	var share: float = losses(d, landing) * w.rng.randf_range(0.5, 1.5)
	if share <= 0.01:
		return 0
	var before: int = sim.Machines.men_of(a)
	sim._apply_loss([a["id"]], share)
	return before - (sim.Machines.men_of(a) if w.armies.has(a["id"]) else 0)

func linked(f: String) -> Dictionary:
	## Waters f can use for its supplies: zone -> [number of the connected water, danger].
	_fresh()
	var out := {}
	var n := 0
	for start in zones:
		if out.has(start) or danger(f, start) >= SAIL_LIMIT or not open_to(f, start):
			continue
		n += 1
		var queue := [start]
		out[start] = [n, danger(f, start)]
		while not queue.is_empty():
			var cur: String = queue.pop_back()
			for z in zones[cur]["lanes"]:
				if not out.has(z) and danger(f, z) < SAIL_LIMIT and open_to(f, z) and gate_open(f, str(zones[cur]["lanes"][z])):
					out[z] = [n, danger(f, z)]
					queue.append(z)
	return out

# ------------------------------------------------------------------ the week at sea

func build(f: String, points: float) -> Dictionary:
	## Ships ordered on top of what the yards launch by themselves.
	var cost := points * SHIP_COST
	var st: Dictionary = w.factions[f]["stock"]
	if float(st["supply"]) < cost:
		return {"ok": false, "text": "Needs %d supply" % int(cost)}
	st["supply"] = float(st["supply"]) - cost
	w.factions[f]["fleet"] = fleet(f) + points
	return {"ok": true, "text": "The yards deliver: fleet strength %d" % int(round(fleet(f)))}

func move_station(f: String, to: String, share := 0.1) -> void:
	## A tenth of the fleet more to one of the waters, taken from the others in proportion.
	var st: Dictionary = _stations(f)
	var now := float(st.get(to, 0.0))
	var goal := minf(1.0, now + share)
	for k in st.keys():
		if k != to:
			st[k] = float(st[k]) * (1.0 - goal) / maxf(0.0001, 1.0 - now)
	st[to] = goal
	_key = ""

func end_turn() -> void:
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or not fd.has("yard") or not sim.nation.active(f):
			continue
		fd["fleet"] = fleet(f) + float(fd["yard"]) * sim.nation.income(f)["supply"] / maxf(1.0, float(fd["base_supply"]))
	for wt in WATERS:
		_clash(wt)

func _clash(wt: String) -> void:
	var there := {}
	for f in w.factions:
		if w.factions[f]["alive"] and station(f, wt) > 0.3:
			there[f] = station(f, wt)
	var hits := {}
	for f in there:
		var foes := 0.0
		var ours := 0.0
		for g in there:
			if w.at_war(f, g):
				foes += there[g]
			elif g == f or w.allied(f, g):
				ours += there[g]
		if foes > 0.0:
			hits[f] = [foes, ours]
	if hits.is_empty():
		return
	for f in hits:
		w.factions[f]["fleet"] = maxf(0.0, fleet(f) - there[f] / tide(f, wt) * WEAR * hits[f][0] / (hits[f][0] + hits[f][1]) * 2.0 * w.rng.randf())
	if w.rng.randf() >= CLASH:
		return
	# A battle: the two strongest enemies meet in a zone where both are.
	var a := ""
	var b := ""
	var most := 0.0
	for f in hits:
		for g in hits:
			if f < g and w.at_war(f, g) and minf(there[f], there[g]) > most:
				most = minf(there[f], there[g])
				a = f
				b = g
	if a == "" or most < 4.0:
		return
	var at := ""
	var close := -1.0
	for z in zones:
		if water(z) == wt:
			var x: float = minf(float(force(z).get(a, 0.0)), float(force(z).get(b, 0.0))) * w.rng.randf_range(0.5, 1.0)
			if x > close:
				close = x
				at = z
	var pa: float = force(at)[a] * w.rng.randf_range(0.6, 1.4)
	var pb: float = force(at)[b] * w.rng.randf_range(0.6, 1.4)
	var won := a if pa >= pb else b
	var lost := b if pa >= pb else a
	var scale := minf(there[a], there[b])
	var big: float = scale * w.rng.randf_range(0.08, 0.22)
	var small: float = scale * w.rng.randf_range(0.02, 0.1)
	w.factions[lost]["fleet"] = maxf(0.0, fleet(lost) - big)
	w.factions[won]["fleet"] = maxf(0.0, fleet(won) - small)
	sim.nation._news(won, 1.0)
	sim.nation._news(lost, -1.0)
	var coast: Array = zones[at]["coast"]
	w.note("naval", "Battle at sea, %s: the %s fleet beats the %s. The winner loses %d in strength, the loser %d" % [zones[at]["name"], adjective(won), adjective(lost), maxi(1, roundi(small)), maxi(1, roundi(big))],
		{"faction": won, "with": lost, "zone": at, "region": coast[0] if not coast.is_empty() else ""})

func adjective(f: String) -> String:
	return str(w.factions.get(f, {}).get("adjective", w._fname(f)))

# ------------------------------------------------------------------ what the player sees and orders (ui/gc_navy_desk.gd, ui/gc_map_view.gd)
## The windows read a navy only through these functions and those above, so that a fleet may later be a list of ships instead of one number.

const RUSH := 3.0                 # the yards can take on so many times what they launch by themselves ...
const RUSH_LEAST := 0.2           # ... and at least this much strength a week in any country with a coast
const SLIPS := 8                  # weeks of orders that find room on the slips at once

func refresh() -> void:
	## Somebody has changed sides between two weeks: strength, dangers and ways are counted anew.
	_key = ""

func _stations(f: String) -> Dictionary:
	## Where the ships of f lie. A country that has never had a navy begins in the waters off its capital, or off most of its coast.
	var st: Dictionary = w.factions[f].get_or_add("stations", {})
	if st.is_empty():
		var n := {}
		for id in w.regions_of(f):
			for z in coasts(id):
				n[water(z)] = n.get(water(z), 0) + (100 if id == w.factions[f]["capital"] else 1)
		var home := "ATL"
		for wt in n:
			if n[wt] > n.get(home, 0):
				home = wt
		st[home] = 1.0
	return st

func has_coast(f: String) -> bool:
	return w.regions_of(f).any(func(id): return not coasts(id).is_empty())

func navies(f: String) -> Array:
	## Every navy worth naming, the strongest first: [{country, strength, side: "own" | "friend" | "foe" | "other"}].
	var out := []
	for g in w.factions:
		if w.factions[g]["alive"] and (g == f or fleet(g) >= 0.5):
			out.append({"country": g, "strength": fleet(g), "side": "own" if g == f else ("foe" if w.at_war(f, g) else ("friend" if w.allied(f, g) else "other"))})
	out.sort_custom(func(a, b): return a["strength"] > b["strength"] if a["strength"] != b["strength"] else a["country"] < b["country"])
	return out

func waters(f: String) -> Array:
	## The four waters as f sees them: [{id, name, share, ours, friends, foes, by: {country: strength}, danger, rule}].
	## danger: the average of its zones; rule: "we" | "foe" | "both" | "calm" (no enemy ships there).
	_fresh()
	var sums := {}
	for z in zones:
		var s: Array = sums.get_or_add(water(z), [0.0, 0])
		s[0] += danger(f, z)
		s[1] += 1
	var out := []
	for id in WATERS:
		var x := {"id": id, "name": WATERS[id], "share": float(w.factions.get(f, {}).get("stations", {}).get(id, 0.0)), "ours": station(f, id) if w.factions[f]["alive"] else 0.0, "friends": 0.0, "foes": 0.0, "by": {},
			"danger": float(sums[id][0]) / float(sums[id][1]) if sums.has(id) else 0.0, "rule": "calm"}
		for g in w.factions:
			if g == f or not w.factions[g]["alive"] or station(g, id) < 0.05:
				continue
			x["by"][g] = station(g, id)
			if w.at_war(f, g):
				x["foes"] += station(g, id)
			elif w.allied(f, g):
				x["friends"] += station(g, id)
		if x["foes"] >= 0.5:
			x["rule"] = "we" if x["danger"] < 0.4 else ("both" if x["danger"] < 0.6 else "foe")
		out.append(x)
	return out

func launches(f: String) -> float:
	## The strength the yards add every week by themselves (the same sum as end_turn's).
	var fd: Dictionary = w.factions[f]
	if not fd.has("yard") or not sim.nation.active(f):
		return 0.0
	return float(fd["yard"]) * sim.nation.income(f)["supply"] / maxf(1.0, float(fd["base_supply"]))

func slips_a_week(f: String) -> float:
	return maxf(RUSH_LEAST, RUSH * launches(f)) if has_coast(f) else 0.0

func slips(f: String) -> float:
	## The strength that can be ordered now. What is not used is kept, up to SLIPS weeks of it.
	var most := SLIPS * slips_a_week(f)
	var s: Dictionary = w.factions[f].get("slips", {})
	return most if s.is_empty() else minf(most, float(s["free"]) + slips_a_week(f) * (w.turn - int(s["turn"])))

func yard_list(_f: String) -> Array:
	## What the yards of the country can build: [{id, name, text, points, cost}]. One entry until the types of ships are known;
	## the navy desk shows whatever stands here and orders it by its id.
	return [{"id": "fleet", "name": "Warships and escorts", "text": "Strength for the whole fleet, shared out over the waters like the ships it has.", "points": 1.0, "cost": SHIP_COST}]

func order_ships(f: String, id: String, n: float) -> Dictionary:
	## n of an entry of yard_list, as far as the slips have room.
	for x in yard_list(f):
		if x["id"] != id:
			continue
		var points: float = n * float(x["points"])
		var free := slips(f)
		if not has_coast(f):
			return {"ok": false, "text": "Our country has no coast and builds no warships."}
		if points <= 0.0 or points > free + 0.001:
			return {"ok": false, "text": "The slips are full: there is room for %.1f more now, and for %.1f more every week." % [free, slips_a_week(f)]}
		var r := build(f, points)
		if not r["ok"]:
			return {"ok": false, "text": "This order costs %d supplies, and the depots hold %d." % [roundi(points * SHIP_COST), int(w.factions[f]["stock"]["supply"])]}
		w.factions[f]["slips"] = {"turn": w.turn, "free": maxf(0.0, free - points)}
		_stations(f)
		_key = ""
		return {"ok": true, "text": "The yards deliver %.1f more. The strength of our fleet is now %.1f." % [points, fleet(f)]}
	return {"ok": false, "text": ""}

func crossing(f: String) -> Array:
	## The armies of f that are at sea.
	return w.armies_of(f).filter(func(a): return a.has("voyage"))

func battles(n := 6) -> Array:
	## The last battles at sea, the newest first (entries of the log).
	var out := []
	for i in range(w.log.size() - 1, -1, -1):
		if str(w.log[i]["kind"]) == "naval":
			out.append(w.log[i])
			if out.size() >= n:
				break
	return out

func track(from: String, to: String, through: Array) -> Array:
	## The line of a voyage in degrees, [Vector2(lon, lat)], from coast to coast through the zones. Each step takes the short way round the
	## world, so the longitude may run past 180 instead of jumping back. The middle of the first or the last zone is left out when the line
	## would have to turn back there: a convoy from London to the Channel does not go up to the middle of the North Sea first.
	var out := []
	var stops: Array = [w.regions[from].get("lonlat", [0, 0])] + through.filter(func(z): return zones.has(z)).map(func(z): return zones[z]["lonlat"]) + [w.regions[to].get("lonlat", [0, 0])]
	for s in stops:
		var p := Vector2(float(s[0]), float(s[1]))
		if not out.is_empty():
			p.x = out[-1].x + wrapf(p.x - out[-1].x, -180.0, 180.0)
		out.append(p)
	for i in [out.size() - 2, 1]:
		if out.size() > 3 and (out[i] - out[i - 1]).normalized().dot((out[i + 1] - out[i]).normalized()) < -0.2:
			out.remove_at(i)
	return out

func voyage_track(a: Dictionary) -> Dictionary:
	## Where an army at sea is: {line: track(), zones, done: the part of the way behind it, 0..1}. It is never drawn in a port.
	var v: Dictionary = a["voyage"]
	var through: Array = v.get("zones", [])
	var weeks := int(v.get("weeks", 0))
	if through.is_empty():
		var x := way(a["faction"], a["region"], v["to"])
		through = x["zones"]
		weeks = int(x["weeks"])
	weeks = maxi(maxi(weeks, int(v["left"])), 1)
	return {"line": track(a["region"], v["to"], through), "zones": through, "done": clampf(float(weeks - int(v["left"])) / weeks, 0.12, 0.88)}
