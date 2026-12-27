extends RefCounted
## The look of every window: a folder on the desk, sheets of paper, ink, photographs, stamps, red string on cork.
## Everything is drawn here in code; a photograph is shown when the data has one (gc_faces.gd).
## Colours are inks: they are made to be read on SHEET and FOLDER, never on black.

const HEAD := Color(0.34, 0.17, 0.07)        # titles, the chosen thing
const INK := Color(0.12, 0.11, 0.10)
const FAINT := Color(0.35, 0.30, 0.23)
const GREEN := Color(0.12, 0.35, 0.14)
const RED := Color(0.66, 0.10, 0.07)
const PEN := Color(0.10, 0.24, 0.50)
const FOLDER := Color(0.79, 0.69, 0.51)
const SHEET := Color(0.945, 0.91, 0.82)
const EDGE := Color(0.56, 0.46, 0.31)
const CORK := Color(0.63, 0.47, 0.31)

static var _tex := {}
static var _fonts := {}

# ------------------------------------------------------------------ fonts

static func font(kind := "text") -> Font:
	## text | head | type (typewriter) | hand (notes in the margin). System fonts: nothing is shipped with the mod.
	if not _fonts.has(kind):
		var f := SystemFont.new()
		f.font_names = {"text": ["Georgia", "PT Serif", "Times New Roman", "serif"], "head": ["Georgia", "PT Serif", "Times New Roman", "serif"],
			"type": ["Courier New", "PT Mono", "monospace"], "hand": ["Segoe Print", "Segoe Script", "Georgia"]}[kind]
		f.font_weight = 700 if kind in ["head", "type"] else 400
		f.allow_system_fallback = true
		_fonts[kind] = f
	return _fonts[kind]

# ------------------------------------------------------------------ paper

static func grain(kind: String) -> Texture2D:
	## A seamless piece of paper, folder cardboard or cork.
	if _tex.has(kind):
		return _tex[kind]
	const N := 160
	var base: Color = {"sheet": SHEET, "folder": FOLDER, "cork": CORK}[kind]
	var soft: float = {"sheet": 0.035, "folder": 0.06, "cork": 0.10}[kind]
	var hard: float = {"sheet": 0.012, "folder": 0.03, "cork": 0.11}[kind]
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.02 if kind != "cork" else 0.16
	var blot := n.get_seamless_image(N, N)
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var im := Image.create(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var d := (blot.get_pixel(x, y).r - 0.5) * 2.0 * soft + rng.randf_range(-hard, hard)
			im.set_pixel(x, y, Color(base.r + d, base.g + d, base.b + d * 0.9))
	for i in {"cork": 60, "folder": 0, "sheet": 0}[kind]:         # fibres
		var x0 := rng.randi() % N
		var y0 := rng.randi() % N
		var c := base.darkened(rng.randf_range(0.05, 0.16 if kind != "cork" else 0.35))
		for k in rng.randi_range(2, 7):
			im.set_pixel((x0 + k) % N, (y0 + (k * i % 3) / 2) % N, c)
	_tex[kind] = ImageTexture.create_from_image(im)
	return _tex[kind]

class Paper extends StyleBox:
	## A sheet that lies on something: shadow, texture, a worn edge, and a coloured strip on the left when it matters.
	var kind := "sheet"
	var edge := Color(0.56, 0.46, 0.31)
	var strip := Color(0, 0, 0, 0)
	var shade := 4
	var light := 0.0
	var tex: Texture2D = null

	func _draw(ci: RID, r: Rect2) -> void:
		for i in shade:
			RenderingServer.canvas_item_add_rect(ci, Rect2(r.position + Vector2(-i * 0.5, 1), r.size + Vector2(i * 1.5, i * 1.3)), Color(0.08, 0.05, 0.02, 0.32 / shade))
		var t := tex
		RenderingServer.canvas_item_add_texture_rect(ci, r, t.get_rid(), true, Color(1.0 + light, 1.0 + light, 1.0 + light))
		for i in 3:
			var g := r.grow(-i)
			var c := Color(edge, [0.9, 0.22, 0.10][i])
			RenderingServer.canvas_item_add_rect(ci, Rect2(g.position, Vector2(g.size.x, 1)), c)
			RenderingServer.canvas_item_add_rect(ci, Rect2(g.position + Vector2(0, g.size.y - 1), Vector2(g.size.x, 1)), c)
			RenderingServer.canvas_item_add_rect(ci, Rect2(g.position, Vector2(1, g.size.y)), c)
			RenderingServer.canvas_item_add_rect(ci, Rect2(g.position + Vector2(g.size.x - 1, 0), Vector2(1, g.size.y)), c)
		if strip.a > 0.0:
			RenderingServer.canvas_item_add_rect(ci, Rect2(r.position, Vector2(4, r.size.y)), strip)

static func paper(kind: String, edge: Color, margin: float, shade := 4) -> StyleBox:
	var p := Paper.new()
	p.kind = kind
	p.tex = grain(kind)
	p.edge = edge
	p.shade = shade
	if edge != EDGE and kind == "sheet" and edge.s > 0.55:
		p.strip = edge
	p.set_content_margin_all(margin)
	return p

static func box(bg: Color, edge: Color, pad := 5, side := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = side
	sb.content_margin_right = side
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 14
	var plain := Color(0.975, 0.95, 0.88)
	for cls in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, box(plain, Color(0.60, 0.50, 0.35)))
		t.set_stylebox("hover", cls, box(Color(1.0, 0.965, 0.80), HEAD))
		var on := box(Color(0.36, 0.20, 0.10), Color(0.22, 0.11, 0.05))
		t.set_stylebox("pressed", cls, on)
		t.set_stylebox("hover_pressed", cls, on)
		t.set_stylebox("disabled", cls, box(Color(0.86, 0.80, 0.68, 0.55), Color(0.62, 0.54, 0.40, 0.5)))
		t.set_stylebox("focus", cls, box(Color(0, 0, 0, 0), Color(RED, 0.5)))
		t.set_color("font_color", cls, INK)
		t.set_color("font_hover_color", cls, INK)
		t.set_color("font_focus_color", cls, INK)
		t.set_color("font_pressed_color", cls, Color(0.99, 0.94, 0.80))
		t.set_color("font_hover_pressed_color", cls, Color(1, 0.97, 0.86))
		t.set_color("font_disabled_color", cls, Color(0.38, 0.33, 0.26, 0.75))
	t.set_stylebox("pressed", "OptionButton", box(plain, HEAD))
	t.set_color("font_pressed_color", "OptionButton", INK)
	for sb in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(sb, "CheckBox", box(Color(1.0, 0.965, 0.80, 0.55) if sb.begins_with("hover") else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 3, 4))
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(st, "CheckBox", INK)
	t.set_color("font_disabled_color", "CheckBox", FAINT)
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("bold_font", "RichTextLabel", font("head"))
	t.set_stylebox("normal", "LineEdit", box(Color(0.985, 0.97, 0.91), EDGE))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), RED))
	t.set_color("font_color", "LineEdit", PEN)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_stylebox("slider", "HSlider", box(Color(0.72, 0.63, 0.47), EDGE, 3, 0))
	t.set_stylebox("grabber_area", "HSlider", box(HEAD, HEAD, 3, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(RED, RED, 3, 0))
	var pop := paper("sheet", HEAD, 8)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("hover", "PopupMenu", box(Color(0.93, 0.82, 0.55), EDGE, 2, 4))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_stylebox("panel", "TooltipPanel", paper("sheet", HEAD, 9))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0))
	t.set_font("font", "TooltipLabel", font())
	t.set_font_size("font_size", "TooltipLabel", 14)
	t.set_stylebox("panel", "AcceptDialog", paper("folder", HEAD, 14))
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, box(Color(0.45, 0.35, 0.2, 0.16), Color(0, 0, 0, 0), 3, 3))
		t.set_stylebox("grabber", cls, box(Color(0.45, 0.33, 0.18, 0.65), Color(0, 0, 0, 0), 3, 3))
		t.set_stylebox("grabber_highlight", cls, box(HEAD, Color(0, 0, 0, 0), 3, 3))
		t.set_stylebox("grabber_pressed", cls, box(RED, Color(0, 0, 0, 0), 3, 3))
	for on in [false, true]:
		var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		im.fill(INK)
		im.fill_rect(Rect2i(1, 1, 14, 14), Color(0.985, 0.97, 0.91))
		if on:
			for i in 9:
				for w in 2:
					im.set_pixel(3 + i, (8 + i if i < 4 else 15 - i) - 1 + w, RED)
		t.set_icon("checked" if on else "unchecked", "CheckBox", ImageTexture.create_from_image(im))
	return t

# ------------------------------------------------------------------ things on the paper

class Photo extends Control:
	## A photograph with a white border, a little crooked. What is thought of the man is written on the print itself.
	## Without a picture (`tex`) the studio print of a man nobody could name is drawn: an officer, or a civilian (`civil`); `who` varies hair and build.
	var tex: Texture2D = null
	var who := ""
	var civil := false
	var tilt := 0.0
	var mood := ""            # "" | cold (he is slipping away) | gone (behind glass, grey)
	var mark := ""            # "" | ring (red pencil round the face) | cross | tick
	var clip := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _shape(p: Rect2, pts: Array, col: Color, both := false) -> void:
		## A shape of the print: x from the middle in widths, y from the top in heights. both: its mirror image as well.
		for side in ([1.0, -1.0] if both else [1.0]):
			var v := PackedVector2Array()
			for q in pts:
				v.append(p.position + Vector2((0.5 + side * float(q[0])) * p.size.x, minf(float(q[1]), 1.0) * p.size.y))
			draw_colored_polygon(v, col)
			v.append(v[0])
			draw_polyline(v, col, 1.0, true)

	static func _round(x: float, y: float, rx: float, ry: float, from := 0.0, to := TAU) -> Array:
		var out := []
		for i in 25:
			var a := lerpf(from, to, i / 24.0)
			out.append([x + rx * cos(a), y + ry * sin(a)])
		return out

	func _stranger(p: Rect2) -> void:
		## Sepia, soft light from the left, no face to recognise and no badge to read.
		var n := absi(hash(who))
		var wide := 0.150 + 0.006 * (n % 4)
		var hair: Color = [Color(0.27, 0.22, 0.17), Color(0.36, 0.29, 0.21), Color(0.52, 0.48, 0.41), Color(0.22, 0.18, 0.15)][(n / 4) % 4]
		var skin := Color(0.78, 0.69, 0.56)
		var coat := Color(0.30, 0.27, 0.22) if civil else Color(0.42, 0.38, 0.29)
		draw_rect(p, Color(0.56, 0.51, 0.42))
		for i in 6:        # the lamp behind him
			_shape(p, _round(-0.04, 0.42, 0.46 - 0.05 * i, 0.40 - 0.05 * i), Color(0.80, 0.74, 0.62, 0.16))
		_shape(p, [[-0.5, 1.0], [-0.49, 0.89], [-0.42, 0.81], [-0.30, 0.76], [-0.13, 0.71], [0.13, 0.71], [0.30, 0.76], [0.42, 0.81], [0.49, 0.89], [0.5, 1.0]], coat)
		_shape(p, [[0.13, 0.71], [0.30, 0.76], [0.42, 0.81], [0.49, 0.89], [0.5, 1.0], [0.22, 1.0]], Color(0.0, 0.0, 0.0, 0.14))
		_shape(p, [[-0.085, 0.54], [0.085, 0.54], [0.105, 0.72], [0.0, 0.78], [-0.105, 0.72]], skin.darkened(0.22))
		if civil:
			_shape(p, [[-0.115, 0.695], [0.0, 0.775], [0.115, 0.695], [0.09, 0.84], [0.0, 1.0], [-0.09, 0.84]], Color(0.90, 0.86, 0.77))
			_shape(p, [[-0.03, 0.775], [0.03, 0.775], [0.022, 0.81], [0.042, 0.96], [0.0, 1.0], [-0.042, 0.96], [-0.022, 0.81]], [Color(0.24, 0.20, 0.17), Color(0.42, 0.30, 0.22), Color(0.33, 0.32, 0.29)][(n / 16) % 3])
			_shape(p, [[0.12, 0.69], [0.20, 0.735], [0.175, 0.83], [0.215, 0.85], [0.03, 1.0], [0.0, 1.0]], coat.lightened(0.10), true)
		else:
			_shape(p, [[0.0, 0.775], [0.115, 0.69], [0.15, 0.735], [0.055, 0.83], [0.0, 0.80]], coat.lightened(0.14), true)
			_shape(p, [[0.20, 0.755], [0.37, 0.80], [0.36, 0.835], [0.19, 0.785]], coat.lightened(0.18), true)
			for y in [0.86, 0.94]:
				_shape(p, _round(0.0, y, 0.016, 0.012), Color(0.76, 0.70, 0.55))
		_shape(p, _round(wide + 0.004, 0.43, 0.024, 0.036), skin.darkened(0.12), true)
		_shape(p, _round(0.0, 0.41, wide, 0.172), skin)
		_shape(p, _round(0.0, 0.41, wide, 0.172, -PI * 0.5, PI * 0.5) + [[0.045, 0.52], [0.06, 0.40], [0.035, 0.30]], Color(0.25, 0.17, 0.10, 0.20))
		_shape(p, _round(0.062, 0.395, 0.034, 0.016), Color(0.25, 0.17, 0.10, 0.34), true)
		_shape(p, [[0.030, 0.366], [0.098, 0.362], [0.096, 0.374], [0.032, 0.379]], hair, true)
		_shape(p, [[0.004, 0.40], [0.022, 0.462], [-0.012, 0.466]], Color(0.25, 0.17, 0.10, 0.22))
		_shape(p, [[-0.042, 0.513], [0.042, 0.513], [0.0, 0.524]], Color(0.30, 0.17, 0.11, 0.55))
		if civil:
			_shape(p, [[-wide - 0.004, 0.40], [-wide - 0.012, 0.31], [-0.11, 0.235], [0.0, 0.215], [0.11, 0.235], [wide + 0.012, 0.31], [wide + 0.004, 0.40], [wide - 0.022, 0.345], [0.07, 0.285], [-0.06, 0.300], [-wide + 0.024, 0.345]], hair)
		else:
			_shape(p, [[wide + 0.004, 0.42], [wide - 0.020, 0.42], [wide - 0.016, 0.33], [wide + 0.008, 0.33]], hair, true)
			_shape(p, [[-wide - 0.055, 0.245], [-0.10, 0.165], [0.0, 0.145], [0.10, 0.165], [wide + 0.055, 0.245], [wide + 0.010, 0.300], [-wide - 0.010, 0.300]], coat.lightened(0.06))
			_shape(p, [[-wide - 0.010, 0.290], [wide + 0.010, 0.290], [wide + 0.012, 0.335], [-wide - 0.012, 0.335]], coat.darkened(0.30))
			_shape(p, [[-wide - 0.006, 0.330], [wide + 0.006, 0.330], [0.09, 0.372], [0.0, 0.380], [-0.09, 0.372]], Color(0.16, 0.13, 0.11))

	func _draw() -> void:
		draw_set_transform(size * 0.5, deg_to_rad(tilt), Vector2.ONE)
		var r := Rect2(-size * 0.5, size)
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0.1, 0.06, 0.02, 0.35))
		draw_rect(r, Color(0.985, 0.975, 0.94))
		var b := maxf(3.0, size.x * 0.045)
		var p := r.grow(-b)
		if tex == null:
			_stranger(p)
		else:
			var ts := tex.get_size()
			var k := minf(ts.x / p.size.x, ts.y / p.size.y)
			var src := Rect2(Vector2((ts.x - p.size.x * k) * 0.5, (ts.y - p.size.y * k) * 0.25), p.size * k)
			draw_texture_rect_region(tex, p, src, {"cold": Color(0.72, 0.80, 0.90), "gone": Color(0.62, 0.62, 0.60)}.get(mood, Color(1.0, 0.975, 0.92)))
		draw_rect(p, Color(0, 0, 0, 0.35), false, 1.0)
		var c := Color(0.75, 0.08, 0.05, 0.9)
		match mark:
			"ring":
				var pts := PackedVector2Array()
				for i in 46:
					var a := TAU * i / 40.0
					pts.append(p.get_center() + Vector2(0, -p.size.y * 0.10) + Vector2(cos(a) * p.size.x * (0.40 + 0.0012 * i), sin(a) * p.size.y * (0.38 - 0.0009 * i)))
				draw_polyline(pts, c, 2.0, true)
			"cross":
				draw_line(p.position + p.size * 0.06, p.position + p.size * 0.95, c, 3.0, true)
				draw_line(p.position + p.size * Vector2(0.95, 0.05), p.position + p.size * Vector2(0.05, 0.96), c, 3.0, true)
			"tick":
				var q := p.position + p.size * Vector2(0.74, 0.86)
				draw_polyline(PackedVector2Array([q + Vector2(-6, -3), q, q + Vector2(10, -15)]), Color(0.10, 0.42, 0.14), 3.0, true)
		if clip:
			var o := Vector2(-size.x * 0.26, -size.y * 0.5 - 7)
			for w in [[4.0, Color(0.25, 0.25, 0.27)], [2.0, Color(0.78, 0.79, 0.82)]]:
				draw_polyline(PackedVector2Array([o + Vector2(0, 20), o, o + Vector2(3, -3), o + Vector2(8, -3), o + Vector2(11, 0), o + Vector2(11, 26), o + Vector2(8, 29), o + Vector2(5, 26), o + Vector2(5, 7)]), w[1], w[0], true)
		draw_set_transform(Vector2.ZERO)

static func photo(parent: Control, tex: Texture2D, h: float, tilt := 0.0, who := "", civil := false) -> Photo:
	var p := Photo.new()
	p.tex = tex
	p.who = who
	p.civil = civil
	p.tilt = tilt
	p.custom_minimum_size = Vector2(roundf(h * 0.8), h)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(p)
	return p

class Stamp extends Control:
	## A rubber stamp, never quite straight and never quite full of ink.
	var text := ""
	var col := Color(0.66, 0.10, 0.07)
	var fs := 15
	var tilt := -6.0
	var face: Font = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := face
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_set_transform(size * 0.5, deg_to_rad(tilt), Vector2.ONE)
		var r := Rect2(-w * 0.5 - Vector2(9, 3), w + Vector2(18, 6))
		draw_rect(r, Color(col, 0.75), false, 2.5)
		draw_rect(r.grow(-4), Color(col, 0.45), false, 1.0)
		draw_string(f, Vector2(-w.x * 0.5, w.y * 0.5 - f.get_descent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, 0.82))
		draw_set_transform(Vector2.ZERO)

static func stamp(parent: Control, text: String, col := RED, fs := 15, tilt := -6.0) -> Stamp:
	var s := Stamp.new()
	s.text = text.to_upper()
	s.col = col
	s.fs = fs
	s.face = font("type")
	s.tilt = tilt
	var w := font("type").get_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	s.custom_minimum_size = w + Vector2(26, 14 + absf(sin(deg_to_rad(tilt))) * w.x)
	parent.add_child(s)
	return s

class Bundles extends Control:
	## What a man has put aside, as he would show it himself: bundles of notes.
	var n := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in n:
			var p := Vector2((i % 6) * 14.0, 9.0 - (i / 6) * 7.0)
			draw_rect(Rect2(p, Vector2(17, 9)), Color(0.27, 0.42, 0.28))
			draw_rect(Rect2(p, Vector2(17, 9)), Color(0.12, 0.22, 0.13), false, 1.0)
			draw_rect(Rect2(p + Vector2(6.5, 0), Vector2(4, 9)), Color(0.88, 0.83, 0.68))

class Gauge extends Control:
	## A line on a form filled in with ink: how much of it there is, and what that means in words.
	var label := ""
	var value := ""
	var share := 0.0
	var col := Color.BLACK

	func _draw() -> void:
		var f := get_theme_default_font()
		draw_rect(Rect2(0, size.y - 6, size.x, 5), Color(0.45, 0.35, 0.20, 0.22))
		var w := size.x * share
		draw_rect(Rect2(0, size.y - 6, w, 5), Color(col, 0.85))
		for i in int(w / 5.0):
			draw_line(Vector2(i * 5.0, size.y - 1), Vector2(i * 5.0 + 4.0, size.y - 6), Color(1, 0.97, 0.88, 0.25), 1.0)
		var fs := 14
		var vw := f.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var room := maxf(20.0, size.x - vw - 10.0)
		var ls := fs
		while ls > 10 and f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x > room:      # smaller before it is cut off
			ls -= 1
		draw_string(f, Vector2(1, size.y - 11), label, HORIZONTAL_ALIGNMENT_LEFT, room, ls, Color(0.35, 0.30, 0.23))
		draw_string(f, Vector2(0, size.y - 11), value, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 1, fs, col.darkened(0.25))
