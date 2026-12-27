extends Control
## Plays the clip of a strike over the map: footage filmed in Defilade beforehand, on this computer (ui/gc_film.gd,
## core/gc_reel.gd) or on the author's (data/strikes/*.ogv, tools/film_strikes.py). No battle is started. Click, Esc or Space skips.
## `closed` fires when the clip ends, is skipped, or there is none to show.

signal closed

const Tx := preload("../core/gc_text.gd")
const Strikes := preload("../core/gc_strikes.gd")
const Reel := preload("../core/gc_reel.gd")
const SIZE := Vector2(960, 540)
const VOLUME_DB := -6.0

var video: Control = null            # VideoStreamPlayer for .ogv, TextureRect for a reel
var _reel := {}
var _voice: AudioStreamPlayer = null
var _shown := -1
var _t := 0.0
var clip := ""
var _done := false

static func find_clip(dir: String, entry: Dictionary) -> String:
	## Path of the best clip for a strike log entry, "" when none is installed.
	var theora := ClassDB.class_exists("VideoStreamTheora")
	for id in Strikes.clip_ids(entry):
		var p := dir.path_join("strikes/%s.ogv" % id)
		if theora and FileAccess.file_exists(p):
			return p
		if FileAccess.file_exists(Reel.path_of(id)):
			return Reel.path_of(id)
	return ""

static func any_clip(dir: String) -> bool:
	## False while nothing is filmed and the mod came without footage: the switch for it stays out of the window.
	if DirAccess.dir_exists_absolute(Reel.DIR):
		for f in DirAccess.get_files_at(Reel.DIR):
			if f.ends_with(".reel"):
				return true
	return shipped(dir)

static func shipped(dir: String) -> bool:
	var folder := dir.path_join("strikes")
	if not ClassDB.class_exists("VideoStreamTheora") or not DirAccess.dir_exists_absolute(folder):
		return false
	for f in DirAccess.get_files_at(folder):
		if f.ends_with(".ogv"):
			return true
	return false

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func open(path: String, entry: Dictionary) -> void:
	clip = path
	if path.ends_with(".reel"):
		_load_reel(path)
	else:
		var stream = ClassDB.instantiate("VideoStreamTheora")
		stream.file = path
		var v := VideoStreamPlayer.new()
		v.stream = stream
		v.expand = true
		v.volume_db = VOLUME_DB
		v.finished.connect(_close)
		video = v
	video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(video)
	var title := _label(Tx.t(str(Strikes.TIERS[entry["tier"]])).to_upper() + " · " + Tx.t(str(Strikes.WEAPONS[entry["weapon"]]["name"])), 20, Color(1, 0.82, 0.45))
	title.set_meta("row", "top")
	var text := _label(str(entry.get("text", "")), 15, Color(0.95, 0.93, 0.88))
	text.set_meta("row", "text")
	var hint := _label(Tx.t("Click to skip"), 12, Color(1, 1, 1, 0.5))
	hint.set_meta("row", "hint")
	resized.connect(_place)
	_place()
	if video is VideoStreamPlayer:
		video.play()
	elif _reel.is_empty():             # a damaged file: no clip, the campaign goes on
		DirAccess.remove_absolute(path)
		_close.call_deferred()
	else:
		_turn(0)
		if _voice != null:
			_voice.play()

func _load_reel(path: String) -> void:
	_reel = Reel.read(path)
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	video = t
	var s: AudioStreamWAV = null if _reel.is_empty() else Reel.stream(_reel)
	if s != null:
		_voice = AudioStreamPlayer.new()
		_voice.stream = s
		_voice.volume_db = VOLUME_DB
		add_child(_voice)

func _turn(i: int) -> void:
	if i == _shown:
		return
	_shown = i
	var img := Image.new()
	if img.load_webp_from_buffer(_reel["frames"][i]) != OK:
		return
	if video.texture == null:
		video.texture = ImageTexture.create_from_image(img)
	else:
		video.texture.update(img)

func position_now() -> float:
	return video.stream_position if video is VideoStreamPlayer else _t

func _process(delta: float) -> void:
	if _reel.is_empty() or _done:
		return
	_t += delta
	if _t >= float(_reel.get("length", 0.0)):
		_close()
	else:
		_turn(Reel.frame_at(_reel["times"], _t))

func _label(s: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _frame() -> Rect2:
	var room := size - Vector2(40, 150)
	var k := clampf(minf(room.x / SIZE.x, room.y / SIZE.y), 0.2, 1.4)
	var s := (SIZE * k).floor()
	return Rect2(((size - s) * 0.5).floor(), s)

func _place() -> void:
	var r := _frame()
	video.position = r.position
	video.size = r.size
	for c in get_children():
		if c is Label:
			c.size = Vector2(r.size.x, 0)
			match str(c.get_meta("row")):
				"top": c.position = r.position + Vector2(0, -34)
				"text": c.position = Vector2(r.position.x, r.end.y + 8)
				"hint":
					c.position = r.position + Vector2(0, -26)
					c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72))
	draw_rect(_frame().grow(3.0), Color(0.55, 0.5, 0.38), false, 2.0)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		_close()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and (event as InputEventKey).keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	if _done:
		return
	_done = true
	if video is VideoStreamPlayer:
		video.stop()
	elif _voice != null:
		_voice.stop()
	closed.emit()
	queue_free()
