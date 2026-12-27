extends Control
## Event windows over the map, in the spirit of grand-strategy event cards (own look):
##  - a country event: headline, a big picture, the text, and the options as replies with a hint; after the
##    answer the same window tells what came of it;
##  - a world news item: a newspaper clipping with the paper's name, the dateline, a grey photo and one button.
## The card covers the map and stops clicks under it; `closed` fires when the player is done.

signal closed
signal answered

const Tx := preload("../core/gc_text.gd")
const Lang := preload("../core/gc_lang.gd")
const Look := preload("gc_style.gd")
const Say := preload("gc_say.gd")
const WIDTH := 680.0
const PHOTO_H := 300.0
const KIND := {"main": "MAIN STORY", "hybrid": "HYBRID WAR", "economy": "ECONOMY", "politics": "POLITICS",
	"separatism": "SEPARATISM", "jihadism": "JIHADISM", "unrest": "UNREST", "military": "WAR"}
const KIND_COLOR := {"main": Color(0.55, 0.12, 0.10), "hybrid": Color(0.25, 0.22, 0.45), "economy": Color(0.45, 0.38, 0.12),
	"politics": Color(0.15, 0.30, 0.50), "separatism": Color(0.45, 0.25, 0.10), "jihadism": Color(0.20, 0.32, 0.20),
	"unrest": Color(0.50, 0.20, 0.30), "military": Color(0.30, 0.30, 0.28)}
const GREY := "shader_type canvas_item;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); float g = dot(c.rgb, vec3(0.3, 0.59, 0.11)); COLOR = vec4(vec3(g) * vec3(1.0, 0.97, 0.9), c.a); }"

static var _credits := {}        # folder -> {image id -> credit}

var ev = null
var event_id := ""
var news := false
var _box: VBoxContainer = null
var _view: Control = null         # the picture: it gives up height first

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Look.theme()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

# ------------------------------------------------------------------ public

static func style_of(e: Dictionary) -> String:
	## "news" for world news (also old events without a country), else "country".
	if e.has("style"):
		return str(e["style"])
	return "news" if e.get("country", null) == null else "country"

func open_country(events, id: String, player: String, world) -> void:
	ev = events
	event_id = id
	var e: Dictionary = ev.card(id)
	var p: Dictionary = ev.waiting(id)
	var who := str(p.get("country", player))
	var here = p.get("region", e.get("region", null))
	var here_s := "" if here == null else str(here)
	if here_s in ["RANDOM", "RANDOM_PORT", "CAPITAL"] and world.factions.has(who):
		here_s = str(world.factions[who]["capital"])
	var card := _panel("folder")
	var head := Label.new()
	head.text = str(e.get("title", id))
	head.add_theme_font_size_override("font_size", 25)
	head.add_theme_font_override("font", Look.font("head"))
	head.add_theme_color_override("font_color", Look.HEAD)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD
	head.custom_minimum_size.x = WIDTH
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(head)
	var sub := Label.new()
	var bits := [world._fname(who), _date(world)]
	if here_s != "" and world.regions.has(here_s) and str(world.regions[here_s]["name"]) != world._fname(who):
		bits.append(str(world.regions[here_s]["name"]))
	sub.text = " · ".join(bits)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Look.FAINT)
	_box.add_child(sub)
	_photo(e, false)
	_text(e, Look.INK)
	var opts: Array = e.get("options", [])
	for i in opts.size():
		var o: Dictionary = opts[i]
		var b := Button.new()
		b.text = str(o.get("text", "?"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
		b.custom_minimum_size = Vector2(WIDTH, 34)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func(): _choose(i, who, here_s))
		b.set_meta("drop", true)
		_box.add_child(b)
		# Before the answer only what it feels like; what came of it is told afterwards.
		var note := str(o.get("hint", ""))
		if note != "":
			var l := Label.new()
			l.text = note
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.custom_minimum_size = Vector2(WIDTH, 0)
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_color", Look.FAINT)
			l.set_meta("drop", true)
			_box.add_child(l)
	_center(card)

func open_news(events, id: String, world, turn: int) -> void:
	ev = events
	event_id = id
	news = true
	var e: Dictionary = ev.card(id)
	var ink := Color(0.12, 0.10, 0.08)
	var card := _panel("sheet")
	var paper := Label.new()
	paper.text = str(e.get("paper", Tx.t("THE CONTINENTAL HERALD"))).to_upper()
	paper.add_theme_font_size_override("font_size", 30)
	paper.add_theme_color_override("font_color", ink)
	paper.add_theme_font_override("font", Look.font("head"))
	paper.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(paper)
	_box.add_child(_rule(ink))
	var line := Label.new()
	var dl := str(e.get("dateline", ""))
	line.text = (dl + " · " if dl != "" else "") + _date(world)
	line.add_theme_font_size_override("font_size", 13)
	line.add_theme_color_override("font_color", Color(ink, 0.75))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(line)
	var head := Label.new()
	head.text = str(e.get("title", id))
	head.autowrap_mode = TextServer.AUTOWRAP_WORD
	head.custom_minimum_size = Vector2(WIDTH, 0)
	head.add_theme_font_size_override("font_size", 26)
	head.add_theme_font_override("font", Look.font("head"))
	head.add_theme_color_override("font_color", ink)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(head)
	_photo(e, true)
	_text(e, ink)
	var b := Button.new()
	var opts: Array = e.get("options", [])
	b.text = str(opts[0].get("text", Tx.t("Close"))) if not opts.is_empty() else Tx.t("Close")
	b.custom_minimum_size = Vector2(WIDTH, 32)
	b.pressed.connect(_close)
	_box.add_child(b)
	_center(card)

# ------------------------------------------------------------------ parts

func _panel(kind: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Look.paper(kind, Look.EDGE, 18, 14))
	var sc := ScrollContainer.new()          # a story longer than the window scrolls
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(sc)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_box)
	var fit := func():
		var over: float = _box.get_combined_minimum_size().y - (size.y - 56.0)
		if over > 0.0 and _view != null and _view.custom_minimum_size.y > 130.0:
			_view.custom_minimum_size.y = maxf(130.0, _view.custom_minimum_size.y - over)
			return
		sc.custom_minimum_size.y = minf(_box.get_combined_minimum_size().y, size.y - 56.0)
	_box.minimum_size_changed.connect(func(): fit.call_deferred())
	resized.connect(fit)
	fit.call_deferred()
	add_child(card)
	return card

func _center(card: Control) -> void:
	var place := func():
		card.reset_size()
		var s: Vector2 = card.get_combined_minimum_size()
		card.size = s
		card.position = ((size - s) * 0.5).floor().max(Vector2(8, 8))
		if s.y > size.y - 16:
			card.position.y = 8.0
	place.call_deferred()
	card.minimum_size_changed.connect(func(): place.call_deferred())
	resized.connect(place)

func _rule(c: Color) -> Control:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(WIDTH, 2)
	return r

func _date(world) -> String:
	return Lang.date(world.date_at(world.turn))

func _text(e: Dictionary, col: Color) -> void:
	var body := Label.new()
	body.text = str(e.get("text", ""))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD
	body.custom_minimum_size = Vector2(WIDTH, 0)
	body.add_theme_font_size_override("font_size", 16)
	body.add_theme_color_override("font_color", col)
	body.set_meta("drop", true)
	_box.add_child(body)

func _photo(e: Dictionary, grey: bool) -> void:
	var folder: String = ev.folder()
	var img_id := str(e.get("image", ""))
	var tex: Texture2D = null
	if img_id != "" and folder != "":
		var path := folder.path_join("images/%s.jpg" % img_id)
		if FileAccess.file_exists(path):
			var im := Image.new()
			if im.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				tex = ImageTexture.create_from_image(im)
	var view: Control
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.clip_contents = true
		if grey:
			var m := ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = GREY
			m.shader = sh
			tr.material = m
		view = tr
	else:
		var ph := Placeholder.new()
		ph.kind = str(e.get("kind", "main"))
		ph.grey = grey
		view = ph
	# Short windows (720p) get a lower picture so the options stay on screen.
	var vh: float = get_viewport_rect().size.y if is_inside_tree() else 1080.0
	view.custom_minimum_size = Vector2(WIDTH, PHOTO_H if vh >= 860.0 else 170.0)
	_box.add_child(view)
	_view = view
	var c: Dictionary = credit(folder, img_id)
	if not c.is_empty():
		var cap := Label.new()
		var parts := []
		if str(c.get("shows", "")) != "":
			parts.append(Tx.t("In the photo: %s") % Lang.of(c["shows"], "captions"))
		parts.append(Tx.t("Photo: %s, %s") % [Lang.of(c.get("author", "?")), str(c.get("license", "?"))])
		cap.text = ". ".join(parts)
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD
		cap.custom_minimum_size = Vector2(WIDTH, 0)
		cap.add_theme_font_size_override("font_size", 11)
		cap.add_theme_color_override("font_color", Look.FAINT)
		cap.tooltip_text = str(c.get("source", ""))
		cap.mouse_filter = Control.MOUSE_FILTER_PASS
		_box.add_child(cap)

static func credit(folder: String, img_id: String) -> Dictionary:
	## images/credits.json entry for one picture ({} when unknown).
	if folder == "" or img_id == "":
		return {}
	if not _credits.has(folder):
		var all := {}
		var path := folder.path_join("images/credits.json")
		if FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and d.get("images") is Dictionary:
				all = d["images"]
		_credits[folder] = all
	var c = _credits[folder].get(img_id, {})
	return c if c is Dictionary else {}

static func all_credits(folder: String) -> Dictionary:
	credit(folder, "_")
	return _credits.get(folder, {})

func _choose(i: int, who: String, here: String) -> void:
	var out: String = ev.choose(event_id, i)
	answered.emit()
	# Keep the headline and the picture, swap the text and the options for the outcome.
	for ch in _box.get_children():
		if ch.has_meta("drop"):
			ch.queue_free()
	var res := Label.new()
	var led: String = Say.after(ev, who, here)
	res.text = out if out != "" else (led if led != "" else Tx.t("Done."))
	res.autowrap_mode = TextServer.AUTOWRAP_WORD
	res.custom_minimum_size = Vector2(WIDTH, 0)
	res.add_theme_font_size_override("font_size", 16)
	res.add_theme_color_override("font_color", Look.INK)
	_box.add_child(res)
	if out != "" and led != "":
		var l := Label.new()
		l.text = led
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(WIDTH, 0)
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", Look.FAINT)
		_box.add_child(l)
	var b := Button.new()
	b.text = Tx.t("Continue")
	b.custom_minimum_size = Vector2(WIDTH, 32)
	b.pressed.connect(_close)
	_box.add_child(b)
	b.grab_focus.call_deferred()

func _close() -> void:
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if news and event.is_pressed() and (event as InputEventKey).keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		_close()

class Placeholder extends Control:
	## Until the photo arrives: the event's theme as a toned plate with its name.
	var kind := "main"
	var grey := false

	func _init() -> void:
		clip_contents = true

	func _draw() -> void:
		var c: Color = KIND_COLOR.get(kind, Color(0.3, 0.3, 0.3))
		if grey:
			var g := c.get_luminance()
			c = Color(g, g * 0.97, g * 0.9)
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, c.darkened(0.35))
		for i in 24:
			var x := -size.y + i * (size.x + size.y) / 24.0
			draw_line(Vector2(x, size.y), Vector2(x + size.y, 0), Color(c.lightened(0.15), 0.25), 6.0)
		var f := get_theme_default_font()
		var label: String = Tx.t(KIND.get(kind, "MAIN STORY"))
		var fs := 34
		var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2((size.x - w) * 0.5, size.y * 0.5 + fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.55))
		draw_string(f, Vector2(12, size.y - 12), "", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.35))
		draw_rect(r, Color(0, 0, 0, 0.5), false, 1.0)
