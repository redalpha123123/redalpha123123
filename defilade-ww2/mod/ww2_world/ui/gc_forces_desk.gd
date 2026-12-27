extends "gc_offensive_menu.gd"
## Men and machines: the player's side of core/gc_machines.gd.
##   forces   every army in heads and machines, the reserve and the depot; men and machines go between them; what the works make
##   week     what came last week, what was lost, what is left, and what comes in the next weeks

const Machines := preload("../core/gc_machines.gd")
const ALL := ["people", "tank", "ifv", "artillery"]
const STEPS := {"people": [50, 500], "tank": [1, 10], "ifv": [1, 10], "artillery": [1, 6]}

var army := ""                   # the army in hand
var other := ""                  # where to and from: "" = the depot and the reserve, else an army next to it

func start(page := "forces", region := "") -> void:
	tab = page
	var mine: Array = _armies()
	army = str(mine[0]["id"]) if not mine.is_empty() else ""
	for a in mine:
		if a["region"] == region:
			army = a["id"]
			break
	resized.connect(_build)
	_build()

func _m():
	return campaign.sim.machines

func _armies() -> Array:
	var out: Array = campaign.world.armies_of(player)
	out.sort_custom(func(a, b): return campaign.sim.command.number(a) < campaign.sim.command.number(b))
	return out

static func kind_name(k: String) -> String:
	return {"people": Say.pick("Люди", "Men"), "tank": Say.pick("Танки", "Tanks"), "ifv": Say.pick("БМП", "Carriers"), "artillery": Say.pick("Орудия", "Guns")}[k]

static func num(n: float) -> String:
	return Say.num(n)

static func many(k: String, n: float) -> String:
	## Machines are counted one by one, men are shown in their thousands (gc_say.men).
	return Say.men(n) if k == "people" else Say.num(n)

func _title(a: Dictionary) -> String:
	return "%s, %s" % [campaign.sim.command.title(a), _name(a["region"])]

func _general(a: Dictionary) -> String:
	return Lang.person(campaign.sim.nation.general_of(a))

func _has(id: String, k: String) -> int:
	if id == "":
		return int(float(campaign.world.factions[player]["stock"]["manpower"])) if k == "people" else int(_m().park(player)["depot"].get(k, 0))
	return _m().people([id]) if k == "people" else _m().count([id], k)

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_plate = _panel(self, PLATE, EDGE, 16)
	var s := (size - Vector2(40, 40)).min(Vector2(1320, 860)).max(Vector2(640, 420))
	_plate.size = s
	_plate.custom_minimum_size = s
	_plate.position = ((size - s) * 0.5).floor()
	var box := _v(_plate, 8)
	var head := _h(box, 8)
	_text(head, Say.pick("ЛЮДИ И ТЕХНИКА", "MEN AND MACHINES"), 22, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(head, Say.pick("На складах припасов: %s, помещается %s", "Supplies in the depots: %s, room for %s") % [num(float(campaign.world.factions[player]["stock"]["supply"])), num(campaign.sim.store_cap(player))], 14, DIM)
	_button(head, "✕", _close)
	var tabs := _h(box, 6)
	for t in [["forces", Say.pick("Армии и склад", "Armies and the depot")], ["week", Say.pick("Что пришло и что потеряно", "What came and what was lost")]]:
		var b := _button(tabs, t[1], func():
			tab = t[0]
			_says = ""
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(tab == t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 36
	var cols := _h(box, 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var page := tab
	for side in [0, 1]:
		_body = VBoxContainer.new()
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.size_flags_stretch_ratio = [1.25, 1.0][side]
		cols.add_child(_body)
		tab = page + str(side)       # each column keeps its own scroll
		var list := _list()
		match tab:
			"forces0": _army_list(list)
			"forces1": _hand(list)
			"week0": _week(list)
			"week1": _next(list)
	tab = page

func _grid(parent: Control, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 5)
	parent.add_child(g)
	return g

func _cell(g: Control, s: String, col := PALE, fs := 14, first := false) -> Label:
	var l := _text(g, s, fs, col)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_stretch_ratio = 2.4 if first else 1.0
	if first:
		l.clip_text = true
		l.custom_minimum_size.x = 176
	else:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.custom_minimum_size.x = 62
	return l

func _heads(g: Control, first: String) -> void:
	_cell(g, first, DIM, 13, true)
	for k in ALL:
		_cell(g, kind_name(k), DIM, 13)

# ------------------------------------------------------------------ armies and the depot

func _army_list(list: Control) -> void:
	var sum := _v(_panel(list, CARD, EDGE, 10), 4)
	var g := _grid(sum, 5)
	_heads(g, "")
	_cell(g, Say.pick("В запасе и на складе", "Reserve and depot"), GOLD, 15, true)
	for k in ALL:
		_cell(g, many(k, _has("", k)), GOLD, 15)
	_cell(g, Say.pick("Во всех армиях", "In all the armies"), PALE, 15, true)
	for k in ALL:
		_cell(g, many(k, _m().men(player) if k == "people" else _m().field(player, k)), PALE, 15)
	for a in _armies():
		var id: String = a["id"]
		var chosen := id == army
		var card := _panel(list, CARD, GOLD if chosen else EDGE, 8)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				army = id
				other = ""
				_says = ""
				_build.call_deferred())
		var v := _v(card, 2)
		var row := _grid(v, 5)
		_cell(row, campaign.sim.command.title(a), GOLD if chosen else PALE, 15, true)
		for k in ALL:
			_cell(row, many(k, _has(id, k)), PALE, 15)
		var short: int = Machines.establishment(a) - Machines.men_of(a)
		var said := [_name(a["region"])] + ([_general(a)] if _general(a) != "" else [])
		if short > 0:
			said.append(Say.pick("не хватает людей: %s", "men missing: %s") % Say.men(short))
		if campaign.sim.logistics.army_level(a) <= 0.0:
			said.append(Say.pick("дорога перерезана", "the road is cut"))
		if not said.is_empty():
			_text(v, ", ".join(said), 13, BAD if short > 0.3 * Machines.establishment(a) else DIM)
		for c in card.find_children("*", "Control", true, false):
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _hand(list: Control) -> void:
	if not campaign.world.armies.has(army):
		_text(list, Say.pick("Армий нет.", "There are no armies."), 14, DIM)
		return
	var a: Dictionary = campaign.world.armies[army]
	var v := _v(_panel(list, CARD, EDGE, 10), 6)
	_text(v, _title(a), 17, GOLD)
	var near: Array = _armies().filter(func(x): return x["id"] != army and campaign.world.in_march(a["region"], x["region"], player))
	if not near.any(func(x): return x["id"] == other):
		other = ""
	_text(v, Say.pick("Откуда брать и куда отдавать:", "Take from and give to:"), 13, DIM)
	var from := _flow(v)
	for x in [{"id": ""}] + near:
		var b := _button(from, _title(x) if x["id"] != "" else Say.pick("Склад и запас", "Depot and reserve"), func():
			other = x["id"]
			_says = ""
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(other == x["id"])
	for k in ALL:
		var row := _h(v, 5)
		var l := _text(row, "%s  %s" % [kind_name(k), many(k, _has(army, k))], 15, PALE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size.x = 120
		for step in [-STEPS[k][1], -STEPS[k][0], STEPS[k][0], STEPS[k][1]]:
			var b := _button(row, ("+" if step > 0 else "−") + many(k, absi(step)), func(): _send(k, step))
			b.custom_minimum_size.x = 48
			var no: String = _m().can_send(player, other if step > 0 else army, army if step > 0 else other, k)
			b.disabled = no != "" or _has(other if step > 0 else army, k) <= 0
			b.tooltip_text = no if no != "" else (Say.pick("Забрать у армии", "Take from the army") if step < 0 else Say.pick("Передать армии", "Give to the army"))
		var there := _text(row, Say.pick("там %s", "there %s") % many(k, _has(other, k)), 13, DIM)
		there.custom_minimum_size.x = 76
		there.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _says != "":
		_text(v, _says, 14, BLUE)
	_text(v, Say.pick("Чтобы вооружить людей из запаса и заправить технику, нужны припасы. Передача между армиями припасов не требует.", "Supplies are needed to arm men from the reserve and fuel the vehicles. Transfers between armies need no supplies."), 13, DIM)
	var p: Dictionary = _m().park(player)
	var h := _v(_panel(list, CARD, EDGE, 10), 6)
	_text(h, Say.pick("Кто раздаёт технику со склада", "Who hands out the machines"), 15, GOLD)
	var who := _h(h, 6)
	for x in [[false, Say.pick("Штаб, туда, где не хватает", "The staff, to units that are short")], [true, Say.pick("Я сам", "I do")]]:
		var b := _button(who, x[1], func():
			p["by_hand"] = x[0]
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(bool(p.get("by_hand", false)) == x[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_works(h, p)

func _works(h: Control, p: Dictionary) -> void:
	_text(h, Say.pick("Что заводам выпускать в первую очередь", "What the factories should produce first"), 15, GOLD)
	var row := _h(h, 6)
	for x in [["", Say.pick("Всего понемногу", "A bit of everything")], ["tank", kind_name("tank")], ["ifv", kind_name("ifv")], ["artillery", kind_name("artillery")]]:
		var b := _button(row, x[1], func():
			p["favour"] = x[0]
			changed.emit()
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(str(p.get("favour", "")) == x[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _send(k: String, step: int) -> void:
	var r: Dictionary = _m().transfer(player, other if step > 0 else army, army if step > 0 else other, k, absi(step))
	_says = str(r["text"]) if not r["ok"] else Say.pick("Передано. %s: %s", "Sent. %s: %s") % [kind_name(k), many(k, r["n"])]
	changed.emit()
	_build()

# ------------------------------------------------------------------ the week

## [ledger key of the men, ledger tail of the machines, ru, en, +1 came / -1 gone / 0 plain]
const LINES := [
	["men_call", "works", "Призыв, с заводов", "Called up and built", 1],
	["men_aid", "allies", "От союзников", "From the allies", 1],
	["", "stores", "Со старых складов", "Out of the old stores", 1],
	["men_healed", "repair", "Из госпиталей и ремонта", "Healed and repaired", 1],
	["men_away", "", "Вышли из разбитых армий", "Escaped broken armies", 1],
	["men_gift", "gift", "Новые соединения", "New formations", 1],
	["men_other", "", "Решения правительства", "Government decisions", 1],
	["men_lost", "lost", "Потеряно", "Lost", -1],
	["men_shop", "shop", "Из них вернутся позже", "Will return later", 0]]

func _week(list: Control) -> void:
	var weeks: Array = _m().park(player)["weeks"]
	if weeks.is_empty():
		_text(_panel(list, CARD, EDGE, 10), Say.pick("Первая неделя ещё не прошла.", "The first week is not over yet."), 14, DIM)
		return
	for i in range(weeks.size() - 1, -1, -1):
		var n: Dictionary = weeks[i]
		var ago := weeks.size() - 1 - i
		var v := _v(_panel(list, CARD, EDGE, 10), 5)
		_text(v, Say.pick("Прошлая неделя", "Last week") if ago == 0 else Say.pick("%s назад", "%s ago") % Say.over(ago + 1), 16, GOLD)
		var g := _grid(v, 5)
		_heads(g, "")
		for l in LINES:
			var row := ALL.map(func(k): return float(n.get(l[0], 0.0)) if k == "people" else (float(n.get("%s_%s" % [k, l[1]], 0.0)) if l[1] != "" else 0.0))
			if row.all(func(x): return absf(x) < 0.5):
				continue
			var col: Color = [PALE, GOOD, BAD][int(l[4])]
			_cell(g, Say.pick(l[2], l[3]), PALE, 14, true)
			for i2 in ALL.size():
				var x: float = row[i2]
				if absf(x) < 0.5:
					_cell(g, "·", DIM)
				else:
					_cell(g, ("+" if l[4] > 0 and x > 0 else ("−" if l[4] < 0 else "")) + many(ALL[i2], x), BAD if x < 0 else col)
		_cell(g, Say.pick("Осталось в армиях", "Left in the armies"), GOLD, 14, true)
		for k in ALL:
			_cell(g, many(k, float(n["men_field" if k == "people" else k + "_field"])), GOLD)
		_cell(g, Say.pick("В запасе и на складе", "Reserve and depot"), PALE, 14, true)
		for k in ALL:
			_cell(g, many(k, float(n["men_stock" if k == "people" else k + "_depot"])))

func _next(list: Control) -> void:
	var p: Dictionary = _m().park(player)
	var v := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(v, Say.pick("Что придёт дальше", "What comes next"), 16, GOLD)
	var g := _grid(v, 5)
	_heads(g, "")
	var plan: Array = _m().forecast(player, 6)
	var men: Array = _m().recruits_ahead(player, 6)
	for i in plan.size():
		_cell(g, Say.pick("На этой неделе", "This week") if i == 0 else (Say.pick("Через неделю", "In a week") if i == 1 else Say.pick("Через %s", "In %s") % Say.over(i)), PALE, 14, true)
		for k in ALL:
			var n := float(men[i]["call"] + men[i]["aid"]) if k == "people" else 0.0
			for s in plan[i]:
				n += float(plan[i][s].get(k, 0))
			_cell(g, "+" + many(k, n) if n >= 0.5 else "·", GOOD if n >= 0.5 else DIM)
	_text(v, Say.pick("Это прогноз при нынешних условиях. Удары по заводам, беспорядки и потеря городов уменьшат поступления, помощь союзников увеличит их.", "This is a forecast under present conditions. Raids on factories, unrest and the loss of cities will reduce deliveries; help from the allies will increase them."), 13, DIM)
	if _m().running(player) < 0.999:
		_text(v, Say.pick("Часть заводов стоит после ударов.", "Some of the works stand still after air raids."), 14, BAD)
	var s := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(s, Say.pick("Где ещё есть люди и машины", "Where else there are men and machines"), 16, GOLD)
	var gs := _grid(s, 5)
	_heads(gs, "")
	var later := {}
	for r in p["repair"]:
		later[r["kind"]] = int(later.get(r["kind"], 0)) + int(r["n"])
	for x in [[Say.pick("Лечатся и в ремонте", "Healing or in repair"), later], [Say.pick("На старых складах", "In the old stores"), p["reserve"]]]:
		_cell(gs, x[0], PALE, 14, true)
		for k in ALL:
			var n := int(x[1].get(k, 0))
			_cell(gs, many(k, n) if n > 0 else "·", PALE if n > 0 else DIM)
	_works(_v(_panel(list, CARD, EDGE, 10), 6), p)

static func brief(c, f: String) -> String:
	## One line for the panel of the map: what the last week brought and took.
	var weeks: Array = c.sim.machines.park(f).get("weeks", [])
	if weeks.is_empty():
		return ""
	var n: Dictionary = weeks[-1]
	var out := []
	for k in ALL:
		var came := 0.0
		for l in LINES:
			if l[4] > 0:
				came += float(n.get(l[0], 0.0)) if k == "people" else float(n.get("%s_%s" % [k, l[1]], 0.0))
		var lost := float(n.get("men_lost" if k == "people" else k + "_lost", 0.0))
		if came >= 0.5 or lost >= 0.5:
			out.append("%s %s" % [kind_name(k).to_lower(), " ".join(([("+" + many(k, came))] if came >= 0.5 else []) + ([("−" + many(k, lost))] if lost >= 0.5 else []))])
	return ", ".join(out)
