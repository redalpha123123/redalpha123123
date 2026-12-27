extends Control
## The task card of a battle in Russian. Defilade writes the sentences of its own card (mission/mission_card.gd) only in English,
## so ours lies on top of it as its child: it comes and goes with the game's card and has its place, size and paper.

const PAPER := Color(0.906, 0.878, 0.835)
const INK := Color(0.13, 0.12, 0.11)
const HAND := "res://Assets/UI/fonts/Caveat.ttf"

var title := ""
var tasks := []            # gc_text_field.gd tasks()
var states := {}           # objective name -> Defilade's state of it
var _head: Font
var _hand: Font

static func lay(card: Control, title_: String, tasks_: Array) -> Control:
	var c = new()
	c.title = title_
	c.tasks = tasks_
	card.self_modulate = Color(1, 1, 1, 0)
	card.add_child(c)
	return c

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_head = ThemeDB.fallback_font
	_hand = load(HAND) if ResourceLoader.exists(HAND) else null
	if _hand == null or not _hand.has_char("Ж".unicode_at(0)):
		_hand = _head

func show_states(objectives: Array) -> void:
	for o in objectives:
		states[str(o["name"])] = str(o["state"])
	queue_redraw()

func _draw() -> void:
	var w: float = maxf(360.0, get_parent().size.x)
	draw_rect(Rect2(2, 3, w, 42.0 + 21.0 * tasks.size()), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(0, 0, w, 42.0 + 21.0 * tasks.size()), PAPER)
	draw_string(_head, Vector2(14, 25), title, HORIZONTAL_ALIGNMENT_LEFT, w - 28.0, 15, INK)
	var now := true            # the first task that is not done is the one in hand
	for i in tasks.size():
		var state := str(states.get(tasks[i]["name"], ""))
		var over := state in ["done", "failed"]
		var y := 47.0 + 21.0 * i
		var ink := Color(INK, 0.95 if now and not over else 0.5)
		draw_string(_hand, Vector2(14, y), tasks[i]["text"], HORIZONTAL_ALIGNMENT_LEFT, w - 28.0, 19, ink)
		if over:
			var end := minf(_hand.get_string_size(tasks[i]["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x, w - 28.0)
			draw_line(Vector2(14, y - 5.0), Vector2(14 + end, y - 5.0), Color(INK, 0.6), 1.5)
		else:
			now = false
