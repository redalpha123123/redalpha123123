extends CanvasLayer
## Films the strikes on the player's own computer: starts a match in Defilade that belongs to nobody, stages one strike after
## another and keeps the pictures (core/gc_reel.gd). No footage of the game has to come with the mod.
## Every clip is saved as soon as it is filmed, so the player can stop at any moment and go on another day.
## `over` fires when the match can be left.

signal over(filmed: int)

const Tx := preload("../core/gc_text.gd")
const Say := preload("gc_say.gd")
const Reel := preload("../core/gc_reel.gd")

const NAME := "ww2_film"
const FPS := 20.0
const BEFORE := 3.6                 # seconds of the clip before the hit
const AFTER := 4.6                  # ... and after it
const FEWEST := 60                  # pictures: a computer that gives fewer shows a slide show, not a strike
const STRIP := 84                   # height of the line with the progress, outside the picture
const WEAPONS := ["missile", "bomb", "rockets", "shahed"]
const LOOKS := {"summer": {"campaign_seed": 21, "style": 0, "autumn": true, "desert_map": false},
	"winter": {"campaign_seed": 7, "style": 1, "autumn": false, "desert_map": false},
	"desert": {"campaign_seed": 7, "style": 0, "autumn": false, "desert_map": true}}
const COLUMNS := {
	1: ["T72", "BMP", "BTR", "TRUCK", "TRUCK", "MTLB", "T72"],
	0: ["LEOPARD", "BRADLEY", "MAXXPRO", "TRUCK", "TRUCK", "MAXXPRO", "BRADLEY"]}
const LEAD := {"missile": 4.0, "bomb": 4.5, "rockets": 8.0, "shahed": 0.0}       # seconds from launch to impact
const EARLIEST := {"missile": 3.6, "bomb": 2.8, "rockets": 6.5, "shahed": 4.5}   # no blast before this is ours

var g = null
var notes := []                     # for the journal and the tests
var filmed := 0
var _api = null
var _takes := []
var _used := []
var _stopped := false
var _line: Label = null
var _aim := Vector3.INF
var _zoom := 70.0
var _rolling := false
var _t0 := 0
var _cost := 0.0                    # milliseconds the game waited for the pictures of the take
var _next := 0.0
var _shots := []                    # [moment, task id, slot] of the take
var _cans := {}                     # slot -> picture, filled by the workers
var _lock := Mutex.new()
var _tape: AudioEffectRecord = null
var _hidden := []                   # panels of the game and of the mod put away for the picture

static func ids(look: String) -> Array:
	## All clips of a season, the most different ones first.
	var out := []
	for pair in [["column", "red"], ["village", "blue"], ["column", "blue"], ["village", "red"]]:
		for w in WEAPONS:
			out.append("%s_%s_%s_%s" % [look, w, pair[0], pair[1]])
	return out

static func missing(look: String) -> Array:
	return ids(look).filter(func(id): return not FileAccess.file_exists(Reel.path_of(id)))

func _init(api, look: String, only := []) -> void:
	layer = 120
	_api = api
	_takes = missing(look) if only.is_empty() else only
	set_meta("look", look)

func note(s: String) -> void:
	notes.append(s)
	_api.log_info("gc_film: " + s)

func stop() -> void:
	_stopped = true
	_line.text = Say.pick("Съёмка останавливается…", "Stopping…")

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

# ------------------------------------------------------------------ the match

func mission() -> Dictionary:
	return {"version": 1, "name": NAME, "title": "STRIKES", "blurb": "Filming.",
		"map": {"from": "W2-1C4T-R1H1W1-F-4ZK2"},
		"rules": {"player": "WEST", "general": "OFF", "leave_out": ["economy", "reserve", "morale", "zones", "utility", "drops", "air"]},
		"names": {"OBJECTIVE": {"zone": [1417, 1640], "r": 55}, "START": {"point": [1417, 1330]}},
		"groups": [{"name": "OURS", "side": "PLAYER", "units": ["rifles"], "at": "START"},
			{"name": "THEIRS", "side": "ENEMY", "units": ["rifles", "rifles"], "at": "OBJECTIVE", "order": {"do": "DEFEND AN AREA", "place": "OBJECTIVE"}}],
		"objectives": [{"name": "TAKE THE OBJECTIVE", "do": "TAKE", "place": "OBJECTIVE"}], "triggers": []}

func start(cfg, packs: String) -> bool:
	## cfg is a match config of Defilade already cleaned of the menu's backdrop (main.gd).
	g = _api.get_game()
	var path := packs.path_join(NAME + ".zip")
	var z := ZIPPacker.new()
	if z.open(path) != OK:
		return false
	z.start_file("Assets/Missions/%s/mission.json" % NAME)
	z.write_file(JSON.stringify(mission()).to_utf8_buffer())
	z.close_file()
	z.close()
	if not _api.mount_pack(path, true):
		return false
	var look: Dictionary = LOOKS[get_meta("look")]
	for k in look:
		if k in cfg:
			cfg.set(k, look[k])
	cfg.set("mapgen", "")
	cfg.set("mission", NAME)
	cfg.set("mode", 10)
	if "factions" in cfg:
		cfg.set("factions", [0, 1])
	cfg.set("campaign_continue", false)
	cfg.set("campaign_start", "onemap")
	_strip()
	g.call("_start_match", cfg)
	_run.call_deferred()
	return true

func _strip() -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.08, 0.075, 0.06)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -STRIP
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	_line = Label.new()
	_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.add_theme_font_size_override("font_size", 19)
	_line.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	_line.text = Say.pick("Готовим площадку для съёмки…", "Preparing the set…")
	bar.add_child(_line)

func _input(e: InputEvent) -> void:
	## Nothing reaches the game while the camera rolls; Esc ends it.
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and not _stopped:
		stop()
	get_viewport().set_input_as_handled()

func _ready_to_film() -> bool:
	var a = g.get("arena")
	return g.get("campaign") is Object and a is Object and not (a.get("buildings") as Array).is_empty() and not _api.get_soldiers().is_empty()

func _run() -> void:
	await _wait(2.0)
	for i in 240:
		if _stopped or _ready_to_film():
			break
		await _wait(0.5)
	if not _stopped and _ready_to_film():
		await _wait(6.0)
		var bus := AudioServer.get_bus_index("Master")
		_tape = AudioEffectRecord.new()
		_tape.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(bus, _tape)
		var failed := 0
		for i in _takes.size():
			for attempt in 2:
				if _stopped:
					break
				_line.text = Say.pick("Снимаем удар %d из %d. Esc прервёт съёмку, готовые ролики останутся.", "Filming strike %d of %d. Esc stops, the finished clips stay.") % [i + 1, _takes.size()]
				if await _take(_takes[i]):
					filmed += 1
					failed = 0
					break
				failed += 1
			if _stopped or failed >= 6:      # this computer or this version of the game cannot do it
				break
		for i in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus, i) == _tape:
				AudioServer.remove_bus_effect(bus, i)
				break
	else:
		note("no match to film in" if not _stopped else "stopped before the first take")
	note("%d of %d clips filmed" % [filmed, _takes.size()])
	over.emit(filmed)

func _clean_picture() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n != self and n.visible:
			n.visible = false
			if not (n in _hidden):
				_hidden.append(n)

func show_again() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden = []

func stopped() -> bool:
	return _stopped

# ------------------------------------------------------------------ places

func _houses_near(p: Vector3, r: float) -> int:
	var n := 0
	for b in g.get("arena").get("buildings"):
		var q = _pos_of(b)
		if q != null and Vector2(q.x - p.x, q.z - p.z).length() < r:
			n += 1
	return n

func _pos_of(b):
	if b is Node3D:
		return b.global_position
	if b is Object or b is Dictionary:
		for k in ["center", "centre", "c", "pos", "at", "position"]:
			var v = b.get(k)
			if v is Vector3:
				return v
	return null

func _far_from_used(p: Vector3) -> bool:
	return not _used.any(func(u): return u.distance_to(p) < 130.0)

func _find_village() -> Vector3:
	var best := Vector3.INF
	var score := 2                 # fewer houses are no village
	var lim: float = g.get("arena").get("half") - 120.0
	for b in g.get("arena").get("buildings"):
		var p = _pos_of(b)
		if p == null or not _far_from_used(p) or absf(p.x) > lim or absf(p.z) > lim:
			continue
		var n := _houses_near(p, 38.0)
		if n > score:
			score = n
			best = p
	return best

func _find_road() -> PackedVector3Array:
	## The straightest ~150 m stretch of road in the open.
	var net = load("res://scripts/vehicles/road_net.gd").call("of", g.get("arena"))
	var astar = net.get("_astar")
	var points: PackedInt64Array = astar.get_point_ids()
	var best := PackedVector3Array()
	var score := -1e9
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + _used.size()
	var lim: float = g.get("arena").get("half") - 130.0
	for i in 500:
		var a := _v3(astar.get_point_position(points[rng.randi() % points.size()]))
		if absf(a.x) > lim or absf(a.z) > lim or not _far_from_used(a):
			continue
		var b := a + Vector3(150, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
		if absf(b.x) > lim or absf(b.z) > lim:
			continue
		var way = net.call("way", a, b)
		if way == null or way.size() < 2:
			continue
		var pts := PackedVector3Array()
		for q in way:
			pts.append(_v3(q))
		var length := _length(pts)
		if length < 110.0 or length > 260.0:
			continue
		var s := pts[0].distance_to(pts[-1]) / length * 40.0 - _houses_near((pts[0] + pts[-1]) / 2.0, 70.0) * 3.0
		if s > score:
			score = s
			best = pts
	return best

func _v3(q) -> Vector3:
	return q if q is Vector3 else Vector3(q.x, 0, q.y)

func _along(pts: PackedVector3Array, d: float) -> Vector3:
	for i in range(1, pts.size()):
		var l := pts[i - 1].distance_to(pts[i])
		if d <= l:
			return pts[i - 1].lerp(pts[i], d / maxf(l, 0.01))
		d -= l
	return pts[-1]

func _length(pts: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l

# ------------------------------------------------------------------ a take

func _take(id: String) -> bool:
	var part := id.split("_")
	var weapon := part[1]
	var victim := 1 if part[3] == "red" else 0
	var kinds: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map()["Kind"]
	var col: Array = COLUMNS[victim].filter(func(k): return kinds.has(k))
	var hulls := []
	var road := PackedVector3Array()
	if part[2] == "column":
		road = _find_road()
		if road.is_empty():
			note(id + ": no road")
			return false
		_used.append((road[0] + road[-1]) / 2.0)
		for i in col.size():
			hulls.append(g.call("spawn_rts_vehicle", victim, _along(road, 13.0 * (col.size() - i)), kinds[col[i]], null))
		_aim = _along(road, minf(_length(road) - 13.0 * (col.size() / 2) - 8.0, 96.0))
	else:
		_aim = _find_village()
		if _aim == Vector3.INF:
			note(id + ": no village")
			return false
		_used.append(_aim)
		for i in 3:
			hulls.append(g.call("spawn_rts_vehicle", victim, _aim + Vector3(14, 0, 0).rotated(Vector3.UP, i * 2.1), kinds[col[[1, 3, 2][i]]], null))
		for i in 2:
			g.call("spawn_rts_infantry", victim, _aim + Vector3(9 + 6 * i, 0, 8), 0)
	hulls = hulls.filter(func(v): return v is Object)
	if hulls.is_empty():
		note(id + ": nobody came")
		return false
	_zoom = 70.0 if part[2] == "column" else 78.0
	await _wait(2.0)
	_clean_picture()
	var stop_at := _length(road) - 13.0 * (hulls.size() / 2) - 8.0
	for i in hulls.size():
		if road.size() > 1 and is_instance_valid(hulls[i]):
			var pts := PackedVector3Array()
			var d := 13.0 * (hulls.size() - i) + 8.0
			while d < _length(road) - 13.0 * i:
				pts.append(_along(road, d))
				d += 10.0
			if pts.size() > 0:
				hulls[i].call("follow_path", pts, false)
	await _wait(2.0)
	var at := _aim
	var mid = hulls[hulls.size() / 2]
	if road.size() > 1 and is_instance_valid(mid):
		# Where the middle of the column will be when the weapon lands.
		var first := 13.0 * (hulls.size() - hulls.size() / 2)
		var gone: float = (mid.get("velocity") as Vector3).length() * float(LEAD[weapon])
		at = _along(road, minf(stop_at, first + (mid.global_position - _along(road, first)).length() + gone))
	var old := _drones()
	var before := int(g.get("explosions"))
	_roll()
	_fire(weapon, 1 - victim, at, hulls)
	var drones := _drones().filter(func(d): return not old.has(d))
	var hit := false
	while _now() < 20.0 and not _stopped:
		if not drones.is_empty():
			hit = not drones.any(func(d): return is_instance_valid(d) and not d.is_queued_for_deletion())
		elif _now() < float(EARLIEST[weapon]):
			before = int(g.get("explosions"))      # a blast somewhere else on the map is not our hit
		else:
			hit = int(g.get("explosions")) != before
		if hit:
			break
		await get_tree().process_frame
	var moment := _now()
	if hit:
		while _now() < moment + AFTER and not _stopped:
			await get_tree().process_frame
	var ok: bool = await _cut(id, maxf(0.0, moment - BEFORE), moment + AFTER, hit and not _stopped)
	note("%s: hit %s after %.1f s, %d of %d machines, %s" % [id, hit, moment, hulls.filter(func(v): return not is_instance_valid(v) or v.get("dead")).size(), hulls.size(), "kept" if ok else "thrown away"])
	return ok

func _drones() -> Array:
	return g.find_children("*", "", true, false).filter(func(n):
		var s = n.get_script()
		return s != null and s.resource_path.contains("shahed"))

func _fire(weapon: String, team: int, at: Vector3, hulls: Array) -> void:
	var fx: Node = g.get("_fx")
	match weapon:
		"missile":
			var S = load("res://scripts/weapons/scud_missile.gd")
			var from := at + Vector3(-900, 0, -700)
			var fly: float = S.call("flight_time", from.distance_to(at))
			var m = S.new()
			fx.add_child(m)
			m.call("setup", g, null, team, from, Vector3.UP, at, fly, maxf(0.0, fly - 4.0))      # only the fall
		"bomb":
			# The game's own call-in wants eyes on the target, so the bomb is dropped directly.
			var B = load("res://scripts/fx/jdam_blast.gd")
			var take := int(B.call("next_take"))
			B.call("want", g.get("_explosions"), take)
			var from := at + Vector3(-330, 170, -250)
			var j = load("res://scripts/weapons/jdam_bomb.gd").new()
			fx.add_child(j)
			j.call("launch", g, null, team, from, (at - from).normalized() * 110.0, at, take, false)
		"shahed":
			# _spawn, not call_in: call_in refuses the side that has no drone corps.
			load("res://scripts/logistics/shahed_strike.gd").call("_spawn", g, team, at, hulls[hulls.size() / 2], 0, false)
		"rockets":
			var R = load("res://scripts/weapons/grad_rocket.gd")
			for i in 16:
				var to := at + Vector3(randf_range(-15, 15), 0, randf_range(-12, 12))
				var from := at + Vector3(-420, 0, -330)
				var r = R.new()
				fx.add_child(r)
				r.call("launch", g, null, team, from, R.call("solve", from, to, deg_to_rad(42.0)))
				await _wait(0.22)

# ------------------------------------------------------------------ the camera

func _now() -> float:
	return (Time.get_ticks_usec() - _t0) / 1e6

func _roll() -> void:
	_shots = []
	_cans = {}
	_cost = 0.0
	_next = 0.0
	_t0 = Time.get_ticks_usec()
	_tape.set_recording_active(true)
	_rolling = true

func _process(_d: float) -> void:
	if g == null or _aim == Vector3.INF:
		return
	# The cursor at the edge of the screen would push the camera away.
	g.call("look_at_ground", _aim)
	g.set("_cam_zoom", _zoom)
	g.set("_zoom_to", _zoom)
	if _rolling and _now() >= _next:
		_next = maxf(_next + 1.0 / FPS, _now())
		_shoot()

func _shoot() -> void:
	await RenderingServer.frame_post_draw
	if not _rolling:
		return
	var at := _now()
	var t := Time.get_ticks_usec()
	var img := get_viewport().get_texture().get_image()
	_cost += (Time.get_ticks_usec() - t) / 1000.0
	if img == null or img.is_empty() or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		return
	var slot := _shots.size()
	var crop := frame_of(img.get_size(), get_viewport().get_visible_rect().size.y)
	var id := WorkerThreadPool.add_task(func():
		var can := Reel.shrink(img, crop)
		_lock.lock()
		_cans[slot] = can
		_lock.unlock())
	_shots.append([at, id, slot])

static func frame_of(screen: Vector2i, height: float) -> Rect2i:
	## The largest 16:9 piece of the screen above the line with the progress.
	var room := Vector2(screen.x, screen.y - ceilf(STRIP * screen.y / maxf(1.0, height)))
	var w := minf(room.x, room.y * 16.0 / 9.0)
	var s := Vector2(w, w * 9.0 / 16.0).floor()
	return Rect2i(Vector2i(((room - s) / 2.0).floor()), Vector2i(s))

func _cut(id: String, from: float, to: float, keep: bool) -> bool:
	_rolling = false
	_tape.set_recording_active(false)
	var tape: AudioStreamWAV = _tape.get_recording() if keep else null
	for s in _shots:
		while not WorkerThreadPool.is_task_completed(s[1]):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(s[1])
	var times := PackedFloat32Array()
	var frames := []
	for s in _shots:
		if s[0] >= from and s[0] <= to and not _cans[s[2]].is_empty():
			times.append(s[0] - from)
			frames.append(_cans[s[2]])
	var gap := 0.0
	for i in range(1, times.size()):
		gap = maxf(gap, times[i] - times[i - 1])
	note("%s: %d pictures, longest gap %.2f s, %.1f ms a picture" % [id, frames.size(), gap, _cost / maxi(1, _shots.size())])
	_shots = []
	_cans = {}
	if not keep or frames.size() < FEWEST:
		return false
	var reel := {"times": times, "frames": frames, "length": to - from, "rate": Reel.RATE, "sound": PackedByteArray()}
	if tape != null and not tape.data.is_empty():
		var pcm := tape.data
		var rate := tape.mix_rate
		var stereo := tape.stereo
		var job := WorkerThreadPool.add_task(func(): reel["sound"] = Reel.sound(pcm, rate, stereo, from, to))
		while not WorkerThreadPool.is_task_completed(job):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(job)
	return Reel.write(Reel.path_of(id), reel)
