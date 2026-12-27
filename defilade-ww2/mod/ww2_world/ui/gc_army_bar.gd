extends PanelContainer
## The armies in hand, along the lower edge of the map: a card for each army of the chosen district, and the orders for those
## that are picked. It only shows and asks; the orders are kept in core/gc_command.gd.

signal picked(id: String, more: bool)
signal asked(what: String)           # send, stop, split, join, plan, close
signal front_chosen(key: String)

const Tx := preload("../core/gc_text.gd")
const Look := preload("gc_style.gd")
const Say := preload("gc_say.gd")
const Lang := preload("../core/gc_lang.gd")
const Machines := preload("../core/gc_machines.gd")
const Faces := preload("gc_faces.gd")
const CARD_W := 226.0

var campaign = null
var player := ""
var texture: Callable = Callable()
var says := ""                       # the answer to the last order
var sending := false                 # the next click on the map is the destination
var room := 900.0                    # how wide it may be
var _key := ""

func _init() -> void:
	theme = Look.theme()
	add_theme_stylebox_override("panel", Look.paper("folder", Look.EDGE, 8, 8))
	visible = false

static func machines_text(a: Dictionary) -> String:
	var out := []
	for k in Machines.KINDS:
		var n: int = int(Machines.of(a).get(k, 0))
		if n > 0:
			out.append(({"tank": Say.pick("танков %d", "tanks %d"), "ifv": Say.pick("БМП %d", "IFVs %d"), "artillery": Say.pick("орудий %d", "guns %d")}[k]) % n)
	return ", ".join(out) if not out.is_empty() else Say.pick("техники нет", "no vehicles or guns")

func show_armies(here: Array, hand: Array) -> void:
	## here: armies of the district, hand: ids of the picked ones (they may stand elsewhere too).
	visible = not here.is_empty()
	if not visible:
		_key = ""
		return
	var K = campaign.sim.command
	var key := str([here.map(func(a): return [a["id"], K.duty(a), Machines.men_of(a), Machines.of(a), a["org"], a.get("general", ""), a.get("front", "")]), hand, says, sending, room, Tx.lang, campaign.world.turn])
	if key == _key:
		return
	_key = key
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	add_child(box)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	sc.add_child(row)
	for a in here:
		_card(row, a, a["id"] in hand)
	_label(box, says if says != "" else _hint(here, hand), 14, Look.PEN)
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 5)
	acts.add_theme_constant_override("v_separation", 4)
	box.add_child(acts)
	var W = campaign.world
	var mine: Array = hand.map(func(id): return W.armies[id])
	var ashore: bool = mine.any(func(a): return not a.has("voyage"))
	_button(acts, Say.pick("Отправить", "Send"), "send", ashore, Say.pick("Затем щёлкните район на карте. Правый щелчок по району делает то же самое без этой кнопки.", "Then click a district on the map. A right click on a district does the same without this button."), sending)
	_button(acts, Say.pick("Стоять", "Halt"), "stop", mine.any(func(a): return K.duty(a)["kind"] in ["march", "attack", "operation", "front"]), Say.pick("Отменить приказ. Армия, занятая в операции, выйдет из неё.", "Cancel the order. An army taking part in an operation will leave it."))
	_button(acts, Say.pick("Подготовить операцию", "Prepare an operation"), "plan", ashore and not campaign.sim.offensives.targets(player).is_empty(), Say.pick("Открыть штаб операций с этими войсками.", "Open the operations headquarters with these troops."))
	var can: Dictionary = K.can_split(mine[0]) if mine.size() == 1 else {"ok": false, "text": Say.pick("Выберите одну армию", "Choose one army")}
	_button(acts, Say.pick("Разделить", "Divide"), "split", can["ok"], can["text"] if not can["ok"] else Say.pick("Выделить из армии часть людей и техники.", "Detach some of the men and vehicles."))
	var join: Dictionary = K.can_join(hand)
	_button(acts, Say.pick("Объединить", "Join"), "join", join["ok"], join["text"] if not join["ok"] else Say.pick("Все выбранные войска войдут в одну армию: %s.", "All the chosen troops will form one army: the %s.") % K.title(mine[0]))
	var ob := OptionButton.new()
	ob.add_theme_font_size_override("font_size", 14)
	ob.fit_to_longest_item = false
	ob.custom_minimum_size = Vector2(190, 30)
	ob.clip_text = true
	ob.tooltip_text = Say.pick("Войсками фронта командует штаб: он сам ставит их туда, где линия слабее всего.", "The staff commands the troops of a front and places them where the line is thinnest.")
	fill_fronts(ob, K, player, str(mine[0].get("front", "")) if not mine.is_empty() else "")
	ob.disabled = not ashore or ob.item_count < 2
	ob.item_selected.connect(func(i): front_chosen.emit.call_deferred(str(ob.get_item_metadata(i))))
	acts.add_child(ob)
	_button(acts, "✕", "close", true, Say.pick("Убрать с карты", "Put away"))
	var need := maxf(CARD_W * here.size() + 6.0 * (here.size() - 1), 790.0)
	box.custom_minimum_size.x = minf(need, room)
	var fit := func():               # the height of the cards is known when their words have been broken into lines
		sc.custom_minimum_size.y = row.get_combined_minimum_size().y + (12.0 if need > room else 0.0)
		reset_size.call_deferred()
	row.minimum_size_changed.connect(func(): fit.call_deferred())
	fit.call_deferred()

static func fill_fronts(ob: OptionButton, K, who: String, now: String) -> void:
	ob.add_item(Say.pick("Без фронта", "No front"))
	ob.set_item_metadata(0, "")
	for f in K.fronts(who):
		ob.add_item(Say.pick("Фронт: %s", "Front: %s") % f["name"])
		ob.set_item_metadata(ob.item_count - 1, f["key"])
		if f["key"] == now:
			ob.select(ob.item_count - 1)

func _hint(here: Array, hand: Array) -> String:
	if sending:
		return Say.pick("Щёлкните район, куда идти.", "Click the district to go to.")
	if hand.is_empty():
		return Say.pick("В районе несколько армий. Выберите нужную.", "Several armies stand here. Choose the one you need.")
	if hand.all(func(id): return campaign.world.armies[id].has("voyage")):
		return "An army at sea takes no orders until it has landed."
	if hand.size() == 1 and here.size() > 1:
		return Say.pick("Правый щелчок по карте отправит армию. Щелчок с Shift добавит к ней другую.", "Right-click the map to send the army. Shift-click adds another one.")
	if hand.all(func(id): return not campaign.sim.sea.coasts(campaign.world.armies[id]["region"]).is_empty()):
		return "Right-click a district on the map to send the troops there. From this coast they can also go by sea: to a distant port of our side, or to an enemy coast."
	return Say.pick("Правый щелчок по карте отправит войска в этот район.", "Right-click a district on the map to send the troops there.")

func _label(p: Control, s: String, fs: int, col: Color, bold := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_font_override("font", Look.font("head"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return l

func _button(p: Control, s: String, what: String, on: bool, tip: String, held := false) -> void:
	var b := Button.new()
	b.text = s
	b.name = what
	b.add_theme_font_size_override("font_size", 14)
	b.custom_minimum_size.y = 30
	b.disabled = not on
	b.tooltip_text = tip
	if held:
		b.add_theme_stylebox_override("normal", Look.box(Look.SHEET, Look.RED, 5, 10))
	b.pressed.connect(func(): asked.emit.call_deferred(what))
	p.add_child(b)

func _card(p: Control, a: Dictionary, on: bool) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Look.box(Look.SHEET, Look.RED if on else Look.EDGE, 6, 8))
	card.custom_minimum_size.x = CARD_W
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.set_meta("army", a["id"])
	card.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked.emit.call_deferred(a["id"], e.shift_pressed or e.ctrl_pressed))
	p.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	card.add_child(h)
	var g = campaign.sim.nation.general_of(a)
	if g != null and texture.is_valid():
		var ph = Look.photo(h, texture.call(campaign.photo_path(Faces.general(g, player))), 58.0, -1.5)
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_label(v, campaign.sim.command.title(a), 16, Look.HEAD, true)
	_label(v, "%s, %s" % [Say.pick("людей %s", "men %s") % Say.men(Machines.men_of(a)), Say.order(float(a["org"]))], 13, Look.INK)
	_label(v, machines_text(a), 13, Look.INK)
	_label(v, campaign.sim.command.duty(a)["text"], 13, Look.PEN)
	if g != null:
		card.tooltip_text = "%s\n%s" % [Lang.person(g), Say.up(Say.general(g))]
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
