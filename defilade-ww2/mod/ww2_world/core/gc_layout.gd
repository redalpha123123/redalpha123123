extends RefCounted
## From which side the battle comes. A region is always the same field (gc_ground.gd); the attack arrives from where the
## attacker's land lies on the map, so the same town is fought for from the north in one week and from the east in another.
## The whole mission is written as an attack from the north and then turned about the objective in quarters.

const CENTRE := [1417, 1640]        # gc_mission.gd OBJECTIVE
const NORTH := 0
const EAST := 1
const SOUTH := 2
const WEST := 3

static func side_of(here: Array, there: Array) -> int:
	## The quarter in which `there` lies, both [longitude, latitude].
	if here.size() < 2 or there.size() < 2:
		return NORTH
	var x := (float(there[0]) - float(here[0])) * cos(deg_to_rad(float(here[1])))
	var y := float(there[1]) - float(here[1])
	if is_zero_approx(x) and is_zero_approx(y):
		return NORTH
	if absf(x) > absf(y):
		return EAST if x > 0.0 else WEST
	return NORTH if y >= 0.0 else SOUTH

static func at(p: Array, side: int) -> Array:
	## A point of the northern plan as it lies when the attack comes from `side`; the map's y grows to the south.
	var v := Vector2(p[0] - CENTRE[0], p[1] - CENTRE[1])
	for i in posmod(side, 4):
		v = Vector2(-v.y, v.x)
	return [CENTRE[0] + v.x, CENTRE[1] + v.y]

static func turn(m: Dictionary, side: int) -> Dictionary:
	if posmod(side, 4) == NORTH:
		return m
	for n in m.get("names", {}):
		for k in ["zone", "point"]:
			if m["names"][n].has(k):
				m["names"][n][k] = at(m["names"][n][k], side)
	for g in m.get("groups", []):
		if g.get("at") is Array:
			g["at"] = at(g["at"], side)
		for k in ["order", "auto"]:
			if g.get(k, {}).get("place") is Array:
				g[k]["place"] = at(g[k]["place"], side)
	for x in m.get("works", []):
		x["points"] = x["points"].map(func(p): return at(p, side))
	for x in m.get("map_edits", []):
		if x.has("crater"):
			x["crater"] = at(x["crater"], side)
	# What the radio and the briefing call the east lies elsewhere now.
	var flank: String = ["the east", "the south", "the west", "the north"][posmod(side, 4)]
	for t in m.get("triggers", []):
		for x in t["then"]:
			if x.has("radio"):
				x["radio"] = str(x["radio"]).replace("the east", flank)
	for x in m.get("briefing", []):
		if x.has("note"):
			x["note"] = str(x["note"]).replace("the east", flank)
	return m
