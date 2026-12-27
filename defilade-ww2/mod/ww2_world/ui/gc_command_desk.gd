extends "gc_offensive_menu.gd"
## The windows of core/gc_command.gd: how to enter an enemy district, how to divide an army, all the armies and fronts.

signal plan_asked(target: String, armies: Array)
signal show_asked(region: String, army: String)
signal split_made(id: String)

const Machines := preload("../core/gc_machines.gd")
const Bar := preload("gc_army_bar.gd")
const Forces := preload("gc_forces_desk.gd")

func _k():
	return campaign.sim.command

func _list_armies(ids: Array) -> String:
	return ", ".join(ids.map(func(id): return _k().title_of(id)))

# ------------------------------------------------------------------ into an enemy district

func open_attack(ids: Array, target: String) -> void:
	var w = campaign.world
	var ops = _o()
	var K = _k()
	var able: Array = ids.filter(func(id): return K.can_attack(id, target)["ok"])
	var sea: bool = not able.is_empty() and able.all(func(id): return K.can_attack(id, target)["sea"])
	if not sea:
		able = able.filter(func(id): return not K.can_attack(id, target)["sea"])
	var from: String = w.armies[able[0] if not able.is_empty() else ids[0]]["region"]
	var box := _card()
	_text(box, Say.pick("Наступление на район: %s", "Advance on %s") % _name(target), 24, GOLD, true)
	_sketch(box, target, from, "", ids, Vector2(640, 170))
	var r: Dictionary = w.regions[target]
	_text(box, Say.up("%s, %s. " % [Tx.t(str(r["terrain"])), Say.trenches(campaign.sim.dug(target))]) + Say.balance(ops.balance(player, target, ids)), 14, DIM, true)
	var op: Dictionary = ops.op_on(player, target)
	if not op.is_empty() and op["plan"] != ops.HASTY:
		_text(box, Say.pick("Здесь уже идёт операция «%s». Войска можно включить в неё.", "Operation “%s” against this district is already under way. The troops can join it.") % Tx.t(op["name"]), 15, PALE)
		_wide(box, Say.pick("Присоединиться к операции: %s", "Join the operation: %s") % _list_armies(ids), func():
			for id in ids:
				if not id in op["armies"]:
					K.release(id)
					_f().reinforce(op["id"], id)
			changed.emit()
			_close(), GOOD)
	else:
		var row := _h(box, 12)
		var a := _v(_panel(row, CARD, EDGE, 10), 6)
		a.custom_minimum_size.x = 300
		_text(a, Say.pick("Высадка с моря", "A landing from the sea") if sea else Say.pick("Удар с ходу", "An attack off the march"), 17, GOLD)
		if able.is_empty():
			for id in ids:
				_text(a, K.can_attack(id, target)["text"], 14, BAD)
		else:
			var est: Dictionary = ops.preview_hasty(player, target, able, sea)
			_text(a, Say.pick("Войска пойдут в бой в конце этой недели, без подготовки. Если атаку отобьют, они вернутся.", "The troops will go into battle at the end of this week, without preparation. If they are beaten off, they will return."), 14, PALE)
			if sea:
				_text(a, _crossing_terms(able, target), 14, BLUE)
			_odds(a, float(est["odds"]))
			_text(a, Say.pick("Ожидаемые потери: %s", "Expected losses: %s") % Say.losses(float(est["loss"]) * 2.0), 14, DIM)
			_reasons(a, est["reasons"])
			if able.size() < ids.size():
				_text(a, Say.pick("Пойдут только: %s", "Only these will go: %s") % _list_armies(able), 13, BAD)
			_wide(a, Say.pick("Атаковать в конце недели", "Attack at the end of the week"), func():
				_says = K.attack(able, target)["text"]
				changed.emit()
				_close(), BAD if est["odds"] < 0.4 else GOOD)
		var b := _v(_panel(row, CARD, EDGE, 10), 6)
		b.custom_minimum_size.x = 300
		_text(b, Say.pick("Операция с подготовкой", "A prepared operation"), 17, GOLD)
		var near: Array = ops.free_armies(player, target).map(func(x): return x[0]).filter(func(id): return not K.at_sea(w.armies[id]))
		var go: Array = ids.filter(func(id): return id in near)
		if not target in ops.targets(player) or go.is_empty():
			_text(b, Say.pick("Для подготовки нужен наш район рядом с целью, куда войска могут дойти за три недели.", "This needs a district of ours next to the target that the troops can reach within three weeks."), 14, DIM)
		else:
			var est: Dictionary = ops.preview({"kind": "offensive", "faction": player, "target": target, "armies": go, "plan": "breakthrough", "turns": 3, "commander": "", "camouflage": false, "decoy": "", "name": ""})
			_text(b, Say.pick("Три недели на разведку, снаряды и сбор войск. План, сроки и командира выбираете вы.", "Three weeks for reconnaissance, shells and assembling the troops. You choose the plan, the date and the commander."), 14, PALE)
			_odds(b, float(est["odds"]))
			_text(b, Say.pick("Противник может заметить подготовку и усилить оборону.", "The enemy may notice the preparations and strengthen the defence."), 14, DIM)
			_wide(b, Say.pick("Составить план операции", "Draw up the plan"), func():
				closed.emit()
				plan_asked.emit(target, go)
				queue_free())
	_wide(_foot, Say.pick("Оставить войска на месте", "Leave the troops where they are"), _close)

func _crossing_terms(ids: Array, target: String) -> String:
	## What the sea asks of a landing: the danger, the supplies, the men who may not arrive.
	var sum := {"danger": 0.0, "cost": 0.0, "risk": 0}
	for id in ids:
		var x: Dictionary = _k().can_attack(id, target)["way"]
		sum["danger"] = maxf(sum["danger"], float(x["danger"]))
		sum["cost"] += float(x["cost"])
		sum["risk"] += int(x["risk"])
	return "The crossing: %s." % _k().sea_terms(sum).trim_prefix(", ")

func _odds(box: Control, x: float) -> void:
	_bar(box, Say.pick("Шансы на успех", "Chance of success"), x, Say.odds(x), GOOD if x >= 0.6 else (GOLD if x >= 0.4 else BAD))

# ------------------------------------------------------------------ one army into two

var _share := {}

func open_split(id: String) -> void:
	var a: Dictionary = campaign.world.armies[id]
	var K = _k()
	var men: int = Machines.men_of(a)
	var box := _card()
	_text(box, Say.pick("Разделить: %s", "Divide the %s") % K.title(a), 24, GOLD, true)
	_text(box, Say.pick("Новая армия останется в том же районе: %s. Командира ей назначит штаб.", "The new army will stay in the same district: %s. The staff will appoint its commander.") % _name(a["region"]), 14, DIM, true)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 10)
	box.add_child(g)
	for s in ["", Say.pick("Остаются", "Stay"), "", Say.pick("Уходят", "Leave")]:
		_text(g, s, 14, DIM)
	var rows := {}
	var note := Label.new()
	var ok: Button = null
	for k in ["people", "tank", "ifv", "artillery"]:
		var all: int = men if k == "people" else int(Machines.of(a).get(k, 0))
		_share[k] = all / 2
		if all == 0:
			continue
		_text(g, Forces.kind_name(k), 16, PALE).custom_minimum_size.x = 80
		var stay := _text(g, "", 18, PALE)
		stay.custom_minimum_size.x = 70
		var sl := HSlider.new()
		sl.name = k
		sl.max_value = all
		sl.step = 10 if k == "people" else 1
		sl.custom_minimum_size = Vector2(330, 30)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(sl)
		var leave := _text(g, "", 18, GOLD)
		leave.custom_minimum_size.x = 70
		rows[k] = [all, stay, leave, sl]
	var show := func():
		var p: Dictionary = K.split_plan(a, _share)
		for k in rows:
			var n: int = p["people"] if k == "people" else int(p["machines"][k])
			rows[k][1].text = Say.men(rows[k][0] - n) if k == "people" else str(rows[k][0] - n)
			rows[k][2].text = Say.men(n) if k == "people" else str(n)
		note.text = p["text"] if not p["ok"] else Say.pick("Отделения не дробят, поэтому число людей меняется ступенями.", "Squads are not broken up, so the number of men changes in steps.")
		note.add_theme_color_override("font_color", DIM if p["ok"] else BAD)
		var b = _foot.get_node_or_null("make")
		if b != null:
			b.disabled = not p["ok"]
	for k in rows:
		rows[k][3].set_value_no_signal(_share[k])
		rows[k][3].value_changed.connect(func(x):
			_share[k] = int(x)
			show.call())
	note.add_theme_font_size_override("font_size", 13)
	box.add_child(note)
	ok = _wide(_foot, Say.pick("Создать новую армию", "Form the new army"), func():
		var r: Dictionary = K.split(id, _share)
		changed.emit()
		if r["ok"]:
			split_made.emit(r["id"])
		_close(), GOOD)
	ok.name = "make"
	_wide(_foot, Say.pick("Не делить", "Do not divide"), _close)
	show.call()

# ------------------------------------------------------------------ all the armies and fronts

func open_fronts() -> void:
	resized.connect(_build)
	_build()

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
	_text(head, Say.pick("АРМИИ И ФРОНТЫ", "ARMIES AND FRONTS"), 22, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	_text(box, _says if _says != "" else Say.pick("Войсками, которые вы отдали фронту, командует штаб: он каждую неделю ставит их туда, где линия слабее всего. Наступать без вашего приказа он не будет.", "The staff commands the troops you give to a front and places them each week where the line is thinnest. It will not attack without your order."), 14, BLUE if _says != "" else DIM)
	var cols := _h(box, 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var line: Array = _k().fronts(player)
	for side in [0, 1]:
		_body = VBoxContainer.new()
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.size_flags_stretch_ratio = [1.0, 1.25][side]
		cols.add_child(_body)
		tab = "fronts%d" % side
		var list := _list()
		if side == 0:
			_fronts(list, line)
		else:
			_armies_list(list, line)

func _fronts(list: Control, line: Array) -> void:
	if line.is_empty():
		_text(list, Say.pick("Линии фронта нет: ни один наш район не граничит с противником.", "There is no front line: none of our districts borders the enemy."), 15, PALE)
	for f in line:
		var v := _v(_panel(list, CARD, EDGE, 10), 4)
		var h := _h(v, 8)
		_text(h, Say.pick("Фронт: %s", "Front: %s") % f["name"], 17, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(h, Say.pick("На карте", "On the map"), func():
			_close()
			show_asked.emit(f["districts"][0], ""))
		_text(v, Say.pick("Силы противника: %s", "Enemy forces: %s") % Say.strength(float(f["threat"]), float(f["power"])), 14, BAD if f["threat"] > 1.2 * f["power"] else PALE)
		if not f["bare"].is_empty():
			_text(v, Say.pick("Без войск: %s", "Without troops: %s") % ", ".join(f["bare"].map(func(id): return _name(id))), 13, BAD)
		_text(v, Say.pick("В распоряжении штаба: %s", "Under the staff's command: %s") % _list_armies(f["armies"]) if not f["armies"].is_empty() else Say.pick("Штабу войска не переданы", "No troops have been given to the staff"), 13, DIM)
		var here: Array = campaign.world.armies_of(player).filter(func(a): return a["region"] in f["districts"] and str(a.get("front", "")) == "" and _k().idle(a)).map(func(a): return a["id"])
		if not here.is_empty():
			_wide(v, Say.pick("Передать штабу войска, которые стоят здесь без приказа: %d", "Give the staff the troops standing here without orders: %d") % here.size(), func(): _do(_k().assign(here, f["key"])))
		if not f["armies"].is_empty():
			_wide(v, Say.pick("Вернуть войска под своё командование", "Take the troops back under your own command"), func(): _do(_k().assign(f["armies"], "")))

func _armies_list(list: Control, _line: Array) -> void:
	var mine: Array = campaign.world.armies_of(player)
	mine.sort_custom(func(a, b): return _k().number(a) < _k().number(b))
	if mine.is_empty():
		_text(list, Say.pick("Армий нет.", "There are no armies."), 14, DIM)
	for a in mine:
		var h := _h(_panel(list, CARD, EDGE, 8), 10)
		var g = campaign.sim.nation.general_of(a)
		if g != null:
			Look.photo(h, _face(g, player), 54.0, -1.5)
		var v := _v(h, 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(v, ("%s, from %s" if _k().at_sea(a) else "%s, %s") % [_k().title(a), _name(a["region"])], 16, GOLD)
		_text(v, "%s, %s, %s" % [Say.pick("людей %s", "men %s") % Say.men(Machines.men_of(a)), Bar.machines_text(a), Say.order(float(a["org"]))], 13, PALE)
		_text(v, _k().duty(a)["text"], 13, BLUE)
		var acts := _v(h, 4)
		var id: String = a["id"]
		_button(acts, Say.pick("На карте", "On the map"), func():
			_close()
			show_asked.emit(a["region"], id))
		var ob := OptionButton.new()
		ob.add_theme_font_size_override("font_size", 13)
		ob.fit_to_longest_item = false
		ob.clip_text = true
		ob.custom_minimum_size = Vector2(180, 28)
		Bar.fill_fronts(ob, _k(), player, str(a.get("front", "")))
		ob.disabled = _k().at_sea(a) or ob.item_count < 2
		ob.item_selected.connect(func(i): (func(): _do(_k().assign([id], str(ob.get_item_metadata(i))))).call_deferred())
		acts.add_child(ob)
