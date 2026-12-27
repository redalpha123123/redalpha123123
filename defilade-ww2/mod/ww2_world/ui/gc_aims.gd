extends VBoxContainer
## The side targets in a running battle: a small list under the buttons of the battle, a mark over every target on the field, and the orders the
## player gives from the list: send a team, put the guns on it, look at it. Works under both commands: the orders are Defilade's own mission
## orders, like those of the officers (gc_lead.gd). What falls and when is said by core/gc_target_watch.gd.

const Watch := preload("../core/gc_target_watch.gd")
const Say := preload("gc_say.gd")
const Props := preload("gc_props.gd")
const PLACE := Vector2(520, 92)
const WIDE := 372.0
const INK := {"open": Color("f3d27a"), "done": Color("9fd08a"), "lost": Color("e58a74"), "post": Color("9cc4ee")}
const MARKS := "ww2_marks"      # whatever we put on the field to look at, main.gd's names of the places included
const LIFT := 60.0              # metres from the edge of a target: our guns stop when our own men are so near

var watch = null
var give: Callable              # (group, order, whether the player said it) -> void
var look: Callable              # (metres of the mission) -> void
var alive: Callable             # (group) -> how many of it still fight
var _head: Button = null
var _rows: VBoxContainer = null
var _marks := {}                # index of the target -> Label3D
var _props := {}                # ... -> what stands there
var _shown := ""
var _drag := false

static func start(layer: Node, mission: Dictionary, airfield: String, orders: Callable, alive_: Callable, camera: Callable) -> Control:
	## null when the battle has no side targets.
	var w = Watch.new(mission, airfield)
	if w.all.is_empty():
		return null
	var p = new()
	p.watch = w
	p.give = orders
	p.alive = alive_
	p.look = camera
	layer.add_child(p)
	return p

func _ready() -> void:
	position = PLACE
	custom_minimum_size.x = WIDE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)
	_head = _button(self, "", func():
		_rows.visible = not _rows.visible
		_shown = ""
		refresh())
	_head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_head.gui_input.connect(_on_head)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 3)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)
	refresh()

func has(c: Control) -> bool:
	## Is this control one of the list's? main.gd lets the clicks on it through, wherever the list lies.
	return c != null and (c == self or is_ancestor_of(c))

func _on_head(e: InputEvent) -> void:
	## The list lies where the player wants it: dragged by its head.
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		var room := get_viewport_rect().size - Vector2(120, 40)
		position = (position + e.relative).clamp(Vector2.ZERO, room)

func _button(parent: Control, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE           # the space bar pauses the battle
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func(): f.call_deferred())
	parent.add_child(b)
	return b

# ------------------------------------------------------------------ every second

func tick(units: Array, t: float, mine: bool, taken: bool) -> Array:
	## Returns the lines to show: what has fallen now. mine: the player gives the orders; taken: the main position is ours.
	var out := []
	for x in watch.tick(units, t, alive):
		var i: int = watch.all.find(x)
		out.append(_news(x))
		for g in x["shelled"] + x["cover"]:
			_cease(x, g, taken or mine)
		for g in x["sent"]:
			var next: Dictionary = watch.back(g, taken) if not mine and int(alive.call(g)) > 0 else {}
			if not next.is_empty():
				give.call(g, next, false)
		x["sent"] = []
		_fell(i, x)
	for x in watch.open():
		if x["hidden"] and taken:          # nobody had scouted it; now it has opened fire on the place we have taken
			x["hidden"] = false
			var at: int = watch.all.find(x)
			if _marks.has(at) and is_instance_valid(_marks[at]):
				_marks[at].visible = true
			out.append(Say.pick("Обнаружена новая цель: %s.", "A new target has been found: %s.") % x["name"])
		if not x["shelled"].is_empty() and _near(units, x):
			for g in x["shelled"].duplicate():
				_cease(x, g, taken or mine)
			out.append(Say.pick("Наши у самой цели, орудия прекращают огонь.", "Our men are close to the target, the guns cease fire."))
	refresh()
	return out

func _fell(i: int, x: Dictionary) -> void:
	## How a target looks on the field when it is no longer open.
	if _marks.has(i) and is_instance_valid(_marks[i]):
		_marks[i].text = ("✕ " if x["state"] == "lost" else "✓ ") + x["name"]
		_marks[i].modulate = INK["lost" if x["state"] == "lost" else "done"]
	if _props.has(i) and x["state"] == "done":
		Props.burn(_props[i])

func go_on(was: Dictionary) -> void:
	## A battle that waited goes on (core/gc_hold.gd): the list and the marks as they were. The orders themselves are in the game's save.
	watch.go_on(was)
	for i in watch.all.size():
		if _marks.has(i) and is_instance_valid(_marks[i]):
			_marks[i].visible = not watch.all[i]["hidden"]
		if watch.all[i]["state"] != "open":
			_fell(i, watch.all[i])
	refresh()

func _news(x: Dictionary) -> String:
	if x["state"] == "lost":
		return Say.pick("Передовой пост потерян.", "Our forward post is lost.")
	return Say.pick("Цель уничтожена: %s.", "Target taken out: %s.") % x["name"]

func _near(units: Array, x: Dictionary) -> bool:
	return not x["at"].is_empty() and units.any(func(u): return int(u["side"]) == 0 and int(u["men"]) > 0 and u.get("pos") is Vector2 \
		and Vector2(x["at"][0], x["at"][1]).distance_to(u["pos"]) < float(x["r"]) + LIFT)

func _cease(x: Dictionary, g: String, rest: bool) -> void:
	x["shelled"].erase(g)
	x["cover"].erase(g)
	var next: Dictionary = watch.back(g, rest)
	if not next.is_empty() and int(alive.call(g)) > 0:
		give.call(g, next, false)

func close(won: bool, units: Array) -> Array:
	return watch.close(won, units)

# ------------------------------------------------------------------ orders

func send(x: Dictionary) -> bool:
	var g: String = watch.who(x, alive)
	var o: Dictionary = watch.order(x, alive) if g != "" else {}
	if o.is_empty():
		return false
	watch.sent(g, o)
	give.call(g, o, true)
	refresh()
	return true

func shell(x: Dictionary) -> void:
	for g in watch.guns(x, alive):
		var o := {"do": "FIRE MISSION", "place": x["place"]}
		watch.sent(g, o)
		x["cover"].erase(g)
		x["shelled"].append(g)
		give.call(g, o, true)
	refresh()

# ------------------------------------------------------------------ the list

func refresh() -> void:
	## Built anew only when something has changed: a button must not vanish under the mouse.
	if _rows == null:
		return
	var now := []
	for x in watch.all:
		var open: bool = x["state"] == "open"
		now.append([x["state"], x["sent"].size(), x["shelled"].size() + x["cover"].size(), open and watch.who(x, alive) != "" and not watch.order(x, alive).is_empty(), open and not watch.guns(x, alive).is_empty(), x["hidden"], x["manned"]])
	var key := JSON.stringify([now, _rows.visible])
	if key == _shown:
		return
	_shown = key
	var shown: Array = watch.all.filter(func(x): return not x["hidden"])
	visible = not shown.is_empty()
	var goals: Array = shown.filter(func(x): return x["kind"] != "post")         # the post is ours already: keeping it is no target taken
	_head.text = ("▾ " if _rows.visible else "▸ ") + (Say.pick("Цель рейда", "The target of the raid") if str(watch.mission["objectives"][0]["do"]) == "RAID" \
		else (Say.pick("Другие цели", "Other targets") + (": " + Say.pick("%d из %d", "%d of %d") % [goals.filter(func(x): return x["state"] == "done").size(), goals.size()] if not goals.is_empty() else "")))
	_head.tooltip_text = Say.pick("Правой кнопкой мыши список можно передвинуть", "Drag with the right mouse button to move the list")
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in watch.all.size():
		if not watch.all[i]["hidden"]:
			_row(watch.all[i], now[i][3], now[i][4])
	reset_size()

func _row(x: Dictionary, can_send: bool, can_shell: bool) -> void:
	var p := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.07, 0.06, 0.72)
	box.set_corner_radius_all(3)
	box.set_content_margin_all(5)
	p.add_theme_stylebox_override("panel", box)
	_rows.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", INK["post"] if x["kind"] == "post" and x["state"] == "open" else INK[x["state"]])
	l.text = "%s %s%s" % [{"open": "●", "done": "✓", "lost": "✕"}[x["state"]], x["name"], _state(x)]
	v.add_child(l)
	if x["state"] != "open":
		return
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	v.add_child(line)
	if can_send:
		var text := Say.pick("Послать помощь", "Send help") if x["kind"] == "post" else (Say.pick("Послать группу", "Send a team") if x["sent"].is_empty() else Say.pick("Послать ещё", "Send more"))
		_button(line, text, send.bind(x))
	if can_shell and x["shelled"].is_empty() and x["cover"].is_empty():
		_button(line, Say.pick("Обстрелять", "Shell it"), shell.bind(x))
	if not x["at"].is_empty() and look.is_valid():
		_button(line, Say.pick("Показать", "Show"), func(): look.call(Vector2(x["at"][0], x["at"][1])))

func _state(x: Dictionary) -> String:
	if x["state"] == "lost":
		return Say.pick(", потерян", ", lost")
	if x["state"] == "done":
		return Say.pick(", сделано", ", done")
	if x["kind"] == "post":
		return Say.pick(", удерживать", ", keep it") if x["manned"] else Say.pick(", там никого не осталось", ", nobody is left there")
	var out := ""
	if x["kind"] == "armour":
		out = Say.pick(", сжечь не меньше %d", ", burn at least %d") % Watch.wanted(x)
	if not x["sent"].is_empty():
		out += Say.pick(", группа в пути", ", a team is on its way")
	if not x["shelled"].is_empty() or not x["cover"].is_empty():
		out += Say.pick(", под обстрелом", ", under fire")
	return out

# ------------------------------------------------------------------ on the field

func mark(field: Node, ground: Callable, but: Array) -> void:
	## A name over every target, and the things that make it what it is. ground: metres of the mission -> Vector3 of the scene; but: places that have a mark already.
	for i in watch.all.size():
		var x: Dictionary = watch.all[i]
		if x["at"].is_empty():
			continue
		var at := Vector2(x["at"][0], x["at"][1])
		_props[i] = Props.put(field, x["kind"], at, ground)
		_props[i].add_to_group(MARKS)
		if x["place"] in but:
			continue
		var l := Label3D.new()
		l.text = x["name"] + "\n▼"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.font_size = 48
		l.outline_size = 14
		l.pixel_size = 0.06
		l.modulate = INK["post" if x["kind"] == "post" else "open"]
		l.visible = not x["hidden"]
		field.add_child(l)          # goes away with the match
		l.add_to_group(MARKS)
		l.global_position = ground.call(at) + Vector3(0, 1.0, 0)
		_marks[i] = l
