extends RefCounted
## What officers do in a battle besides leading squads: they have trenches dug where men hold ground, ours and the enemy's alike,
## and, while they are in command of our side, they call the reserve (gc_rear.gd) when the squads melt away.
## Trenches: Defilade's world/trench.gd plan_stroke; the soldiers near by take the spades themselves.

const Layout := preload("../core/gc_layout.gd")
const Ground := preload("../core/gc_ground.gd")
const CENTRE := 1400.0           # a mission counts metres from the corner of the map, the scene from its middle
const AHEAD := 14.0              # metres from the old line of the field (gc_ground.gd) towards the enemy
const EVERY := 60.0              # seconds between two calls to the reserve
const SHARE := 0.5               # of the purse the officers may spend; the rest is the player's
const LOST := 0.25               # of the men gone before anybody is called
const BEGUN := 0.8               # of the enemy's trench is dug when the battle begins
const WANTED := ["ifv", "tanks", "rifles", "at", "mg"]

var dug := {}                    # what has been staked: "ours", "theirs"
var _next := 0.0

func keep() -> Dictionary:
	## For a battle that waits (core/gc_hold.gd).
	return {"dug": dug, "next": _next}

func go_on(was: Dictionary) -> void:
	dug = was["dug"]
	_next = float(was["next"])

static func line(side: int, ahead := AHEAD) -> PackedVector2Array:
	## Before the objective, towards the quarter `side`; in metres of the scene.
	var out := PackedVector2Array()
	for p in Ground.TRENCH:
		var q := Layout.at([p[0], p[1] - ahead], side)
		out.append(Vector2(q[0] - CENTRE, q[1] - CENTRE))
	return out

static func front(side: int) -> Vector2:
	var a := Layout.at([Layout.CENTRE[0], Layout.CENTRE[1] - 1.0], side)
	return Vector2(a[0] - Layout.CENTRE[0], a[1] - Layout.CENTRE[1])

static func who_digs(type: String, mine: bool, taken: bool) -> Array:
	## [[name, team, half turn]]: the defender from the first minute, the attacker when the place is his, against those who come to take it back.
	## The player's own side digs by itself only while the officers have it.
	var out := []
	if type == "take":
		out.append(["theirs", 1, 0])
		if taken and not mine:
			out.append(["ours", 0, 2])
	elif type == "hold" and not mine:
		out.append(["ours", 0, 0])
	return out

func tick(game, order: Dictionary, mine: bool, taken: bool) -> Array:
	## The names of the lines staked now.
	var tr = game.get("trench")
	var out := []
	if order.has("sortie") or not (tr is Object) or not tr.has_method("plan_stroke"):
		return out
	for d in who_digs(str(order.get("type", "")), mine, taken):
		if dug.has(d[0]):
			continue
		var side := posmod(int(order.get("side", 0)) + int(d[2]), 4)
		var before: Array = tr.get("works").keys() if tr.get("works") is Dictionary else []
		dug[d[0]] = tr.call("plan_stroke", line(side), 0, front(side), int(d[1]), {})
		out.append(d[0])
		if d[0] == "theirs" and tr.get("works") is Dictionary:
			# He has been at it since yesterday: the first shot finds him with the spade in his hand, not with bare ground.
			for c in tr.get("works"):
				if not c in before and tr.get("works")[c] is Dictionary and tr.get("works")[c].has("done"):
					tr.get("works")[c]["done"] = maxf(float(tr.get("works")[c]["done"]), BEGUN)
	return out

func call_up(rear, t: float, men: int, start: int, type := "hold") -> String:
	## The id of the unit sent for, or "". Nobody is called to a place that is being given up (Kharkiv: six squads one after another, 39 dead).
	if type == "delay" or rear == null or t < _next or start <= 0 or men <= 0 or float(men) > float(start) * (1.0 - LOST):
		return ""
	for id in WANTED:
		if rear.points() + rear.price(id) <= float(rear.purse["supply"]) * SHARE and rear.send_for(id):
			_next = t + EVERY
			return id
	return ""
