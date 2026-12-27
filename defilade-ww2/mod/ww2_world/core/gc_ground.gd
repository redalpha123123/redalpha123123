extends RefCounted
## The ground of a region remembers its battles: the same place every time, with the shell holes, the burnt machines and
## the trenches of the battles before. Defilade writes the holes and the wrecks of a match into its own front file
## (user://campaigns/mission.json, sectors[].craters and .wrecks); the region keeps the big ones, the next mission starts with them.
##
## region["ground"] = {"craters": [[x, y, radius] ...], "wrecks": [[hull, x, y, yaw] ...], "trench": 0..3, "faces": gc_layout side, "battles": n},
## front metres.

const Layout := preload("gc_layout.gd")
const TRENCH := [[1345, 1632], [1385, 1628], [1425, 1634], [1465, 1629], [1500, 1633]]
const CENTRE := 1400.0      # the file counts metres from the middle of the map, a mission from its corner
const FIELD := Rect2(967, 1190, 900, 900)      # the part of the map where our battles are fought
const BIG := 2.5            # metres: a hand grenade leaves nothing to remember
const SHELL := 3.5          # the hole of a howitzer shell
const CRATERS := 120
const WRECKS := 24

static func read(front: Dictionary, mission: String) -> Dictionary:
	## The holes and wrecks of one match; {} when the file tells of another one.
	if str(front.get("front", {}).get("mission", "")) != mission:
		return {}
	var out := {"craters": [], "wrecks": []}
	for s in front.get("sectors", []):
		var raw: PackedFloat32Array = Marshalls.base64_to_raw(str(s.get("craters", ""))).to_float32_array() if str(s.get("craters", "")) != "" else PackedFloat32Array()
		for i in raw.size() / 4:
			if raw[i * 4 + 2] >= BIG:
				_add(out["craters"], [snappedf(raw[i * 4] + CENTRE, 0.1), snappedf(raw[i * 4 + 1] + CENTRE, 0.1), snappedf(raw[i * 4 + 2], 0.1)], 0, 2.0)
		for x in s.get("wrecks", []):
			_add(out["wrecks"], [str(x[0]), snappedf(float(x[1]) + CENTRE, 0.1), snappedf(float(x[2]) + CENTRE, 0.1), snappedf(float(x[3]), 0.01)], 1, 3.0)
	return out

static func _add(list: Array, what: Array, at: int, apart: float) -> void:
	## `at`: where x stands in the entry. Two in one place count once.
	var p := Vector2(what[at], what[at + 1])
	if FIELD.has_point(p) and not list.any(func(o): return Vector2(o[at], o[at + 1]).distance_to(p) < apart):
		list.append(what)

static func remember(r: Dictionary, found: Dictionary, dug: int, side := 0) -> void:
	var g: Dictionary = r.get_or_add("ground", {"craters": [], "wrecks": [], "trench": 0, "battles": 0})
	g["battles"] = int(g["battles"]) + 1
	if dug > 0:
		g["trench"] = maxi(int(g["trench"]), mini(dug, 3))
		g["faces"] = side
	for k in [["craters", 0, 2.0, CRATERS], ["wrecks", 1, 3.0, WRECKS]]:
		var all: Array = found.get(k[0], []).duplicate()      # the new ones first: the oldest are the ones to go
		for old in g[k[0]]:
			_add(all, old, k[1], k[2])
		g[k[0]] = all.slice(0, k[3])

static func holes(m: Dictionary, order: Dictionary) -> Array:
	## All shell holes a field starts with, [x, y, radius]. main.gd puts them into the game's crater field:
	## of a mission's own map_edits nothing is seen on a generated map.
	return m.get("map_edits", []).filter(func(x): return x.has("crater")).map(func(x): return [x["crater"][0], x["crater"][1], SHELL]) + order.get("ground", {}).get("craters", [])

static func lay(m: Dictionary, order: Dictionary) -> Dictionary:
	var g: Dictionary = order.get("ground", {})
	if int(order.get("field", {}).get("old_trench", 0)) > 0:
		# It looks where the enemy of that day came from, whoever sits in it now.
		var faces := int(g.get("faces", 0))
		m.get_or_add("names", {})["THE OLD FRONT"] = {"point": Layout.at([1417, 1330], faces)}
		m.get_or_add("works", []).append({"name": "THE OLD TRENCH", "kind": "trench", "side": "ENEMY" if str(order.get("type", "hold")) == "take" else "PLAYER",
			"facing": "THE OLD FRONT", "points": TRENCH.map(func(p): return Layout.at(p, faces))})
	return m
