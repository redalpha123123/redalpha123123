extends RefCounted
## Tank pits for our machines when we defend. Machines standing in the open ahead of the trench were shot in half a minute by eight tanks
## that came from the flank (Sumy: 9 of 9 lost, then the trench was overrun). Defilade digs its own pits 28 m behind the fire trench
## (defence_line.gd PIT_BACK); the pit, its bank and the way a machine sits in it are the game's (world/tank_pit.gd).
## A dug-in tank of theirs (gc_targets.gd) gets one too; if it will not sit in it, the pit goes away again.

const Ground := preload("gc_ground.gd")
const SCRIPT := "res://scripts/world/tank_pit.gd"
const BACK := 28.0
const APART := 16.0             # a pit is 5 m wide and 16 m long with its ramp
const FLANK_FROM := [1522, 1642]        # past the eastern end of the trench
const FLANK_STEP := [11.8, 10.8]        # across the way from the eastern entry
const NEAR := 30.0              # a machine this close to its place gets the pit
const TRIES := [[0, 0], [0, 6], [0, -6], [6, 0], [-6, 0], [0, 12], [8, 8], [-8, 8], [0, 18], [0, 24], [12, 16], [-12, 16]]

static func places(n: int, level: int, flank: bool) -> Array:
	## [[place, name of the place it looks at]]: one half watches the way of the first wave, the other the flank of the second.
	var aside := n / 2 if flank else 0
	var ahead := n - aside
	var y := (1662.0 if level >= 3 else 1632.0) + BACK
	var out := []
	for i in ahead:
		out.append([[1422.0 + (i - (ahead - 1) / 2.0) * APART, y], "APPROACH"])
	for i in aside:
		out.append([[FLANK_FROM[0] + FLANK_STEP[0] * i, FLANK_FROM[1] + FLANK_STEP[1] * i], "EAST ENTRY"])
	return out

static func dig(game: Object, mission: Dictionary) -> Dictionary:
	## Digs them on the live field and puts the machines in. {"dug", "seated", "left", "why"}: whoever finds no room stays as he stands.
	var out := {"dug": 0, "seated": 0, "left": 0}
	if not game.has_method("build_tank_pit") or not ResourceLoader.exists(SCRIPT):
		return out
	var pits = load(SCRIPT)
	var taken := []
	for g in mission.get("groups", []):
		if not g.has("pit"):
			continue
		var here := _world(g["at"])
		var there := _world(mission["names"][g["pit"]]["point"])
		var car = _nearest(game.get("vehicles"), here, taken, 0 if g["side"] == "PLAYER" else 1)
		if car == null:
			continue
		taken.append(car)
		var pit = _build(game, pits, here, there, int(car.get("kind")))
		if pit == null:
			out["left"] += 1
			out["why"] = str(pits.placement_error(game, here, 0, pits.yaw_of((there - here).normalized())))
			continue
		out["dug"] += 1
		pit.call("seat_now", car)
		if car.get("pit") != pit:
			car.call("enter_pit", pit)
		out["seated"] += 1 if car.get("pit") == pit else 0
		if car.get("pit") != pit and g["side"] != "PLAYER":
			pit.call("demolish")
			out["dug"] -= 1
			out["left"] += 1
	return out

static func _build(game: Object, pits, here: Vector3, there: Vector3, kind: int) -> Variant:
	for t in TRIES:
		var at := here + Vector3(t[0], 0, t[1])
		var yaw: float = pits.snap_yaw(pits.yaw_of((there - at).normalized()))
		var no = pits.placement_error(game, at, 0, yaw)
		if no != null and str(no) != "":
			continue
		var before: int = game.get("pits").size()
		game.call("build_tank_pit", at, 0, yaw)
		if game.get("pits").size() == before:
			continue
		var pit = game.get("pits")[-1]
		if pit.get("built") != true:
			pit.call("finish_now")
		if pit.call("fits", kind):
			return pit
		pit.call("demolish")
		return null
	return null

static func _nearest(cars: Array, at: Vector3, taken: Array, team := 0) -> Variant:
	var best = null
	var far := NEAR
	for v in cars:
		if not is_instance_valid(v) or v.get("team") != team or v.get("dead") == true or v in taken:
			continue
		var d := Vector2(v.global_position.x - at.x, v.global_position.z - at.z).length()
		if d < far:
			far = d
			best = v
	return best

static func _world(p: Array) -> Vector3:
	return Vector3(float(p[0]) - Ground.CENTRE, 0.0, float(p[1]) - Ground.CENTRE)
