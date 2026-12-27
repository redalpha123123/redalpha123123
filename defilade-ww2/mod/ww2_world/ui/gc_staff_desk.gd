extends "gc_offensive_menu.gd"
## The General Staff: the player's side of core/gc_staff.gd (political satire, see docs/design/09-general-staff.md).
##   open_choice   who heads the General Staff: the first card of a Russian campaign
##   desk          tree (the hydra), money (accounts, transfers, talks), kremlin (two maps, orders, reports), army (the takeover), europe
##   open_ask      what waits for an answer: a card, an order, a report, news
##   open_verdict  the end of the campaign
## Uses the parts (panels, bars, buttons) of the operations headquarters.

const Words := preload("../core/gc_staff_words.gd")
const Card := preload("gc_event_card.gd")
const Politics := preload("../core/gc_politics.gd")
const PURPLE := Color(0.38, 0.16, 0.42)

signal desk_wanted(page: String)

var page := "tree"
var chosen := ""                 # the man on the side panel of the tree
var _more := ""                  # the option that is being asked about once more

func _s():
	return campaign.sim.staff

func _st() -> Dictionary:
	return campaign.sim.staff.s()

func _knows(deed: String) -> bool:
	## What the story has not told yet has no place on the desk.
	return _s().stories.known(deed)

func start(at := "") -> void:
	if at != "":
		page = at
	elif _s().in_power():
		page = "europe"
	resized.connect(_build)
	_build()

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_plate = _panel(self, PLATE, EDGE, 14)
	var s := (size - Vector2(40, 30)).min(Vector2(1560, 980)).max(Vector2(640, 420))
	_plate.size = s
	_plate.custom_minimum_size = s
	_plate.position = ((size - s) * 0.5).floor()
	var box := _v(_plate, 8)
	var head := _h(box, 10)
	_text(head, Tx.t("THE GENERAL STAFF"), 22, GOLD)
	_text(head, _s().chief(), 16, PALE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	var st := _st()
	var bars := _h(box, 8)
	var items := []
	if _s().in_power():
		var fd: Dictionary = campaign.world.factions[player]
		var peace: bool = _s().goal() == "peace"
		items = [[Tx.t("The armistice"), float(st["talks"]) / 100.0, Words.terms(float(st["talks"])), GOLD] if peace else [Tx.t("Europe"), _s().europe_share() / _s().EUROPE_GOAL, Words.share(_s().europe_share()), GOLD],
			[Words.pick("Страна", "The country"), float(fd["stability"]) / 100.0, Words.steady(float(fd["stability"])), GOOD], [Words.pick("Готовность воевать", "Will to fight"), float(fd["war_support"]) / 100.0, Words.morale(float(fd["war_support"])), GOOD]]
		if peace:
			items.append([Words.pick("Армия", "The army"), float(st["army"]) / 100.0, Words.army(float(st["army"])), GOOD if float(st["army"]) >= 30.0 else BAD])
	else:
		var t := float(st["trust"])
		var k := float(st["knows"])
		items = [[Words.pick("Кремль", "The Kremlin"), t / 100.0, Words.trust(t), GOOD if t >= 50.0 else (GOLD if t >= 25.0 else BAD)],
			[Words.pick("Что известно о вас", "What is known about you") if _s().hydra() else Words.pick("Отношение Кремля", "The Kremlin's view of you"), k / 100.0, Words.knows(k) if _s().hydra() else Words.suspicion(k), BLUE if k < 40.0 else (GOLD if k < 70.0 else BAD)]]
		if _s().hydra():
			items.append([Tx.t("In your pocket"), minf(1.0, float(st["cash"]) / 500.0), _s().money(float(st["cash"])), GOLD])
			items.append([Tx.t("Abroad"), float(st["abroad"]) / _s().GOAL, _s().money(float(st["abroad"])) + (" / " + _s().money(_s().GOAL) if _knows("exit") else ""), GOLD])
		else:
			items.append([Words.pick("Армия", "The army"), float(st["army"]) / 100.0, Words.army(float(st["army"])), GOOD if float(st["army"]) >= _s().POWER_ARMY else GOLD])
			items.append([Words.pick("Кражи в армии", "Thefts in the army"), _s().dirty(), Words.hydra(_s().dirty()), PURPLE])
	for x in items:
		_bar(bars, x[0], x[1], x[2], x[3])
		bars.get_child(-1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tabs := _h(box, 6)
	var pages := [["europe", Tx.t("Europe")]] if _s().in_power() else ([["tree", Words.pick("Подчинённые", "Subordinates")], ["money", Words.pick("Деньги", "Money")], ["kremlin", Tx.t("The Kremlin")]] if _s().hydra() \
		else [["tree", Words.pick("Отделы", "Departments")], ["kremlin", Tx.t("The Kremlin")], ["army", Words.pick("Армия", "The army")]])
	if pages.size() == 1:
		page = "europe"
		tabs.visible = false
	for t in pages:
		var b := _button(tabs, t[1], func():
			page = t[0]
			_says = ""
			_more = ""
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(page == t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 34
	if _says != "":
		_text(box, _says, 14, BLUE)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_body)
	tab = page
	match page:
		"money": _money()
		"kremlin": _kremlin()
		"army": _army()
		"europe": _peace_page() if _s().goal() == "peace" else _europe_page()
		_: _tree()

func _col(row: Control, stretch: float) -> void:
	## The next _list() goes into a new column of this row.
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_stretch_ratio = stretch
	row.add_child(_body)

func _cols() -> HBoxContainer:
	var row := _h(_body, 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return row

func _act(box: Control, label: String, chk: Dictionary, f: Callable, col := PALE) -> Button:
	## A button with its price or its reason under it.
	var b := _wide(box, label, func(): _do(f.call()), col)
	b.disabled = not chk["ok"]
	if str(chk["text"]) != "":
		_text(box, chk["text"], 12, DIM)
	return b

func _twice(box: Control, key: String, label: String, chk: Dictionary, f: Callable, col := PALE) -> void:
	## An action that ends the campaign or a life asks once more.
	if _more == key and chk["ok"]:
		var row := _h(box, 6)
		var yes := _button(row, Tx.t("Yes, do it"), func():
			_more = ""
			_do(f.call()), BAD)
		yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(row, Tx.t("No"), func():
			_more = ""
			_build())
		_text(box, chk["text"], 12, DIM)
	else:
		_act(box, label, chk, func():
			_more = key
			return {"text": ""}, col)

func _do(r: Dictionary) -> void:
	if campaign.sim.staff.over():
		changed.emit()
		_close()          # the verdict is the next card
		return
	super(r)

# ------------------------------------------------------------------ the tree

func _tree() -> void:
	var row := _cols()
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", Look.paper("cork", Color(0.30, 0.19, 0.09), 12, 2))
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.size_flags_stretch_ratio = 3.6
	row.add_child(board)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	board.add_child(sc)
	var pile := MarginContainer.new()
	pile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(pile)
	var v := _v(pile, 16)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var top := _h(v, 10)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	var me := _panel(top, CARD, GOLD, 8)
	var mh := _h(me, 12)
	_portrait(mh, "valery_gerasimov.jpg" if _s().hydra() else Faces.chief(), 96.0 if size.y >= 860.0 else 74.0, -2.0)
	var mv := _v(mh, 4)
	mv.custom_minimum_size.x = 400
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	if _s().hydra():
		_text(mv, Words.pick("Начальник Генштаба. Ожидается на этой неделе: %s", "Chief of the General Staff. Expected this week: %s") % _s().money(_s().forecast()), 16, GOLD)
		var sh := _h(mv, 6)
		_text(sh, Tx.t("Your share"), 13, DIM)
		for i in _s().TRIBUTES.size():
			var b := _button(sh, [Words.pick("треть", "a third"), Words.pick("половина", "half"), Words.pick("почти всё", "nearly all")][i], func():
				_s().set_tribute(i)
				_do({"text": ""}))
			b.toggle_mode = true
			b.set_pressed_no_signal(int(_st()["tribute"]) == i)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.tooltip_text = _greedy(i)
		_text(mv, _greedy(int(_st()["tribute"])), 13, DIM)
	else:
		_text(mv, _s().chief(), 17, GOLD)
		var n: int = _st()["people"].filter(func(p): return p["case"]).size()
		_text(mv, [Words.pick("Оба следователя свободны.", "Both investigators are free."), Words.pick("Один следователь занят, второй свободен.", "One investigator is busy, the other is free."), Words.pick("Оба следователя ведут дела.", "Both investigators are working on cases.")][clampi(n, 0, 2)], 13, DIM)
	var branches := _h(v, 12)
	var string := Web.new()          # over the cards: the pins hold them
	string.hydra = _s().hydra()
	for b in _s().BRANCHES:
		var c := _v(branches, 13)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.custom_minimum_size.x = 160
		var above := _branch(c, b)
		string.links.append([above, me])
		for p in _s().branch_of(b):
			var card := _man(c, p)
			string.links.append([card, above])
			above = card
	pile.add_child(string)
	_col(row, 1.0)
	_body.custom_minimum_size.x = 290
	_side(_list())

func _greedy(i: int) -> String:
	## What the men say about our share.
	return [Words.pick("Генералы довольны: большую часть они оставляют себе.", "The generals are pleased: they keep the greater part."), Words.pick("Генералы согласны отдавать вам половину.", "The generals agree to give you half."), Words.pick("Генералы недовольны тем, сколько им приходится отдавать.", "The generals are unhappy about how much they have to hand over.")][i]

func _branch(c: Control, b: String) -> Control:
	var info: Dictionary = _s().BRANCHES[b]
	var level: int = int(_st()["levels"][b])
	var p := _panel(c, CARD, EDGE, 6)
	var v := _v(p, 2)
	_text(v, Tx.t(info["name"]), 16, GOLD, true)
	if _s().hydra():
		var row := _h(v, 2)
		var less := _button(row, "‹", func():
			_s().set_level(b, level - 1)
			_do({"text": ""}))
		less.disabled = level == 0
		less.tooltip_text = Words.pick("Пусть берут меньше", "Let them take less")
		var l := _text(row, Tx.t(_s().LEVELS[level]), 13, [GOOD, PALE, GOLD, BAD][level], true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		var more := _button(row, "›", func():
			_s().set_level(b, level + 1)
			_do({"text": ""}))
		more.disabled = level == _s().LEVELS.size() - 1
		more.tooltip_text = Words.pick("Пусть берут больше", "Let them take more")
		for x in [less, more]:
			x.custom_minimum_size = Vector2(26, 26)
	else:
		_text(v, Words.steals(_s().grip(b)), 13, BAD if _s().grip(b) > 0.5 else GOOD, true)
	var tip := Tx.t(info["text"])
	var d: Dictionary = _s().damage(b)
	for k in d:
		if absf(float(d[k])) >= 0.005:
			tip += "\n" + Words.harm(k, float(d[k]))
	p.tooltip_text = tip
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _nerve(p: Dictionary) -> Array:
	## What can be read in his face: [line, colour, mood of the photograph, pencil mark on it].
	var l := float(p["loyalty"])
	if p.get("honest", false):
		return [Words.pick("докладывает открыто", "reports openly"), GOOD, "", "tick"]
	if p["state"] == "turned":
		return [Words.pick("помогает следствию", "helps the investigation"), GOOD, "", "tick"]
	if not _s().hydra():
		if p["case"]:
			return [Words.pick("уничтожает документы", "is destroying documents"), BAD, "cold", "ring"]
		return [Words.pick("ведёт себя как обычно", "behaves as usual"), DIM, "", ""] if float(p["dossier"]) < 40.0 else [Words.pick("заметно нервничает", "is visibly nervous"), GOLD, "cold", ""]
	if l < _s().TRAITOR:
		return [Words.pick("записывает ваши разговоры", "writes down your conversations"), BAD, "cold", "ring"]
	if int(p["cool"].get("squeeze", 0)) > campaign.world.turn:
		return [Words.pick("опасается новой встречи с вами", "fears another meeting with you"), GOLD, "cold", ""]
	if l < 35.0:
		return [Words.pick("избегает разговора", "avoids conversation"), BAD, "cold", ""]
	if l >= 70.0:
		return [Words.pick("во всём вас поддерживает", "supports you in everything"), GOOD, "", "tick"]
	if float(p["greed"]) >= 1.2:
		return [Words.pick("просит увеличить его долю", "asks for a larger share"), GOLD, "", ""]
	return [Words.pick("вежлив и осторожен", "is polite and cautious") if l < 50.0 else Words.pick("хорошо к вам относится", "is well disposed to you"), DIM if l < 50.0 else GOOD, "", ""]

func _notes(p: Dictionary) -> int:
	## Bundles of notes: what he has put aside.
	var a := float(p["account"])
	return 0 if a < 5.0 else clampi(int(ceil(sqrt(a) / 2.6)), 1, 12)

func _man(c: Control, p: Dictionary) -> Control:
	var here: bool = p["state"] in ["in", "turned"]
	var card := _panel(c, CARD, BAD if chosen == p["id"] else EDGE, 6)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			chosen = p["id"]
			_more = ""
			_build.call_deferred())
	var h := _h(card, 7)
	var tall := size.y >= 860.0
	var ph := _portrait(h, Faces.staff(p, _s().book) if here else "", (104.0 if p["head"] else 96.0) if tall else 78.0, float(absi(hash(p["id"])) % 7 - 3) * 0.7)
	var v := _v(h, 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if here:
		var n := _nerve(p)
		ph.mood = n[2]
		ph.mark = n[3]
		var nm := _text(v, _s().name_of(p), 15 if tall else 13, PALE)
		nm.add_theme_font_override("font", Look.font("head"))
		if tall:
			_text(v, _s().post_of(p), 13, DIM)
		var say := _text(v, n[0], 13, n[1])
		say.add_theme_font_override("font", Look.font("hand"))
		say.add_theme_constant_override("line_spacing", -7)
		if not p.get("honest", false) and _notes(p) > 0 and tall:
			var m := Look.Bundles.new()
			m.n = _notes(p)
			m.custom_minimum_size = Vector2(100, 20)
			m.size_flags_vertical = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
			v.add_child(m)
		card.tooltip_text = "%s, %s" % [_s().name_of(p), _s().post_of(p)] + ("\n" + Words.pick("Накопил %s", "Has saved %s") % _s().money(float(p["account"])) if _s().hydra() else "")
	else:
		ph.mood = "gone"
		ph.mark = "cross"
		_text(v, _s().post_of(p), 13, DIM)
		_text(v, Words.pick("Нового начальника пока не назначили", "A new chief has not yet been appointed"), 13, DIM)
	for x in card.find_children("*", "Control", true, false):
		(x as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card

func _side(list: Control) -> void:
	var p: Dictionary = _s().person(chosen)
	if p.is_empty():
		var v0 := _v(_panel(list, CARD, EDGE, 12), 6)
		_text(v0, Words.pick("Доклад адъютанта", "The adjutant's report"), 16, GOLD)
		for x in (["Every week the generals pass part of their income to their superior. The heads of department bring the money to you.", "The front is again complaining of a shortage of equipment, boots and shells. These deliveries have been paid for but do not reach the troops in full.",
				"Discontented subordinates may tell the Kremlin about your income. See that their number does not grow.", "The heads of department report to you on Mondays. The other generals are subordinate to them."] if _s().hydra() else
				["An investigation takes several weeks. Once there is enough evidence, a general can be put on trial or persuaded to help the investigation.", "The heads of department have acquaintances in the Kremlin. If they learn of an investigation they will send a complaint there.",
				"The fewer thefts there are in a department, the more supplies and equipment reach the troops.", "The front complains of missing cargoes and faulty equipment. One of these generals is responsible for every delivery."]):
			_text(v0, Tx.t(x), 14, PALE)
		_harm(list)
		_diary(list, 8)
		return
	var v := _v(_panel(list, CARD, EDGE, 12), 6)
	var here: bool = p["state"] in ["in", "turned"]
	var top := _h(v, 10)
	var ph := _portrait(top, Faces.staff(p, _s().book) if here else "", 170.0, -2.0)
	ph.clip = true
	var tv := _v(top, 4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(tv, Words.pick("Личное дело", "Personal file"), 13, DIM)
	if here:
		_text(tv, _s().name_of(p), 18, GOLD)
	_text(tv, _s().post_of(p), 14, PALE)
	if not here:
		ph.mood = "gone"
		ph.mark = "cross"
		_text(v, Tx.t("The post is vacant"), 14, DIM)
	else:
		var n := _nerve(p)
		ph.mood = n[2]
		ph.mark = n[3]
		if p.get("honest", false):
			Look.stamp(tv, Words.pick("честный", "honest"), GOOD, 16)
		elif p["state"] == "turned":
			Look.stamp(tv, Words.pick("помогает", "helping"), GOOD, 16)
		elif p["case"]:
			Look.stamp(tv, Words.pick("дело №%d", "case %d") % (100 + absi(hash(p["id"])) % 800), BAD, 14)
		elif _s().hydra() and float(p["loyalty"]) < _s().TRAITOR:
			Look.stamp(tv, Words.pick("недоволен", "unhappy"), BAD, 15)
		var say := _text(v, Words.pick("Адъютант сообщает, что он ", "The adjutant reports that he ") + n[0] + ".", 14, n[1])
		say.add_theme_font_override("font", Look.font("hand"))
		if _s().about(chosen) != "":
			_text(v, _s().about(chosen), 14, PALE)
		if _s().hydra():
			if _notes(p) > 0:
				var m := Look.Bundles.new()
				m.n = _notes(p)
				m.custom_minimum_size = Vector2(100, 21)
				v.add_child(m)
			_text(v, Words.pick("Накопил %s и каждую неделю получает ещё %s.", "He has saved %s and receives another %s every week.") % [_s().money(float(p["account"])), _s().money(_s().gross(p))], 14, PALE)
			_act(v, Tx.t("Demand half his money"), _s().can("squeeze", chosen), func(): return _s().act("squeeze", chosen))
			_act(v, Tx.t("Let him have a bonus"), _s().can("bonus", chosen), func(): return _s().act("bonus", chosen))
			_twice(v, "jail", Tx.t("Hand him over to the investigators"), _s().can("jail", chosen), func(): return _s().act("jail", chosen), BAD)
			_twice(v, "gone", Tx.t("Arrange an accident"), _s().can("gone", chosen), func(): return _s().act("gone", chosen), BAD)
		elif p.get("honest", false):
			_text(v, Tx.t("The new chief was appointed recently, and there are no complaints about him."), 14, GOOD)
		else:
			_bar(v, Tx.t("The evidence collected"), float(p["dossier"]) / 100.0, Words.file(float(p["dossier"])), BLUE)
			_act(v, Tx.t("Close the case") if p["case"] else Tx.t("Open a case"), _s().can("case", chosen), func(): return _s().act("case", chosen))
			_act(v, Tx.t("Persuade him to help the investigation"), _s().can("turn", chosen), func(): return _s().act("turn", chosen))
			_act(v, Tx.t("Put on trial"), _s().can("jail", chosen), func(): return _s().act("jail", chosen), GOLD)
	_button(list, Tx.t("Back to the overview"), func():
		chosen = ""
		_build())

func _harm(list: Control) -> void:
	## What all of it does to the army.
	var v := _v(_panel(list, CARD, EDGE, 10), 3)
	_text(v, Tx.t("Reports from the front"), 15, GOLD)
	var any := false
	for m in campaign.world.factions[player].get("pol_mods", []):
		if str(m["why"]) == "staff":
			var good := Politics.fx_good(m["key"], float(m["add"]))
			_text(v, Words.harm(m["key"], float(m["add"])), 12, GOOD if good > 0 else BAD)
			any = true
	if not any:
		_text(v, Tx.t("The troops report that they are receiving everything they need."), 13, GOOD)

func _diary(list: Control, n: int) -> void:
	var log: Array = _st()["log"]
	if log.is_empty():
		return
	var v := _v(_panel(list, CARD, EDGE, 10), 3)
	_text(v, Tx.t("Events of the week"), 15, GOLD)
	for i in mini(n, log.size()):
		var e: Dictionary = log[-1 - i]
		_text(v, "%s  %s" % [Tx.t("w.%d") % int(e["turn"]), Retell.say(str(e["text"]), campaign.world)], 12, [DIM, GOOD, BAD][int(e["good"])])

# ------------------------------------------------------------------ the money and the way out

func _money() -> void:
	var st := _st()
	var row := _cols()
	_col(row, 1.0)
	var a := _list()
	var v := _v(_panel(a, CARD, EDGE, 10), 4)
	_text(v, Tx.t("Your accounts"), 16, GOLD)
	_text(v, Tx.t("In the safe: %s. Received last week: %s.") % [_s().money(float(st["cash"])), _s().money(float(st["week"]))], 14, PALE)
	for k in [["schemes", "From subordinates: %s"], ["writeoffs", "Written off as losses at the front: %s"], ["battles", "Contracts after your battles: %s"], ["men", "Taken from those dismissed and arrested: %s"]]:
		if float(st["earned"][k[0]]) > 0.0:
			_text(v, "·  " + Tx.t(k[1]) % _s().money(float(st["earned"][k[0]])), 13, DIM)
	_text(v, Words.pick("Деньги в сейфе могут найти при обыске. Переведённые за границу средства останутся у вас и после отставки.", "Money in the safe can be found in a search. Funds sent abroad will remain yours even after you leave office."), 13, BLUE)
	var c := _v(_panel(a, CARD, EDGE, 10), 5)
	_text(c, Tx.t("Transfer abroad"), 16, GOLD)
	for ch in _s().CHANNELS:
		_act(c, "%s: %s" % [Tx.t(_s().CHANNELS[ch]["name"]), _s().money(minf(float(st["cash"]), float(_s().CHANNELS[ch]["limit"])))], _s().can_move(ch), func(): return _s().move(ch))
	if _knows("exit"):
		_col(row, 1.0)
		_silence_panel()
	_col(row, 0.9)
	tab = "money_right"
	var d := _list()
	var g := _v(_panel(d, CARD, EDGE, 10), 5)
	_text(g, Tx.t("Spend it here"), 16, GOLD)
	_act(g, Tx.t("Pay Kremlin officials"), _s().can_gift(), func(): return _s().gift())
	_act(g, Tx.t("Hold a parade in the president's honour"), _s().can_parade(), func(): return _s().parade())
	_act(g, Tx.t("Buy supplies for the front"), _s().can_help(), func(): return _s().help())
	if _knows("exit"):
		var r := _v(_panel(d, CARD, EDGE, 10), 5)
		_text(r, Tx.t("Leave the country"), 16, GOLD)
		_twice(r, "run", Tx.t("Fly out tonight"), _s().can_run(), func(): return _s().run_away(), BAD)
	_diary(d, 7)

func _silence_panel() -> void:
	## What the man by the lake has told: the price of silence, and later the talk that is left.
	var st := _st()
	tab = "money_mid"
	var b := _list()
	var p := _v(_panel(b, CARD, GOLD.darkened(0.3), 10), 5)
	_text(p, Tx.t("An armistice along the front line"), 16, GOLD)
	_text(p, Words.pick("Посредники готовы начать тайные переговоры о перемирии. Когда за границей наберётся нужная сумма, вы сможете предложить президенту остановить войну и уйти в отставку.", "The go-betweens are ready to open secret talks on an armistice. Once the necessary sum has been saved abroad, you will be able to propose to the president that the war be halted, and then retire."), 13, PALE)
	_bar(p, Tx.t("Money abroad"), float(st["abroad"]) / _s().GOAL, "%s / %s" % [_s().money(float(st["abroad"])), _s().money(_s().GOAL)], GOLD)
	_bar(p, Tx.t("Terms of the armistice"), float(st["talks"]) / 100.0, Words.terms(float(st["talks"])), BLUE)
	_bar(p, Tx.t("The front"), minf(1.0, float(st["quiet"]) / _s().TALKS_QUIET), Words.pick("не меняется", "unchanged") if int(st["quiet"]) >= _s().TALKS_QUIET else Words.pick("меняется", "changing"), GOOD if int(st["quiet"]) >= _s().TALKS_QUIET else GOLD)
	_text(p, Words.pick("Линия фронта устойчива. Если город перейдёт из рук в руки, условия придётся обсуждать заново.", "The front line is stable. If a town changes hands, the terms will have to be discussed again.") if _s().front_holds() else Words.pick("Армия потеряла слишком много земли. Другая сторона не станет обсуждать перемирие, пока мы не вернём позиции.", "The army has lost too much ground. The other side will not discuss an armistice until we recover our positions."), 13, GOOD if _s().front_holds() else BAD)
	_act(p, Tx.t("Break off the talks") if st["talking"] else Tx.t("Start secret talks"), _s().can_talk(), func():
		_s().set_talking(not st["talking"])
		return {"text": ""})
	if float(st["talks"]) < 100.0:
		return           # whom it will have to be shown to, the player learns when the paper is ready
	_text(p, Tx.t("The conversation with the president"), 15, GOLD)
	_text(p, Words.pick("Проект перемирия готов. Войска остановятся на нынешней линии фронта, президент сохранит должность, вы выйдете в отставку. Документ должен подписать президент.", "The draft armistice is ready. The troops will halt on the present front line, the president will keep his post, and you will retire. The document needs the president's signature."), 13, PALE)
	for x in _s().arguments():
		_text(p, ("▲  " if float(x[1]) > 0.0 else ("▼  " if float(x[1]) < 0.0 else "·  ")) + str(x[0]), 12, GOOD if float(x[1]) > 0.0 else (BAD if float(x[1]) < 0.0 else DIM))
	_twice(p, "persuade", Tx.t("Persuade the president to sign the armistice"), _s().can_sign(), func(): return _s().persuade(), GOLD)

# ------------------------------------------------------------------ the Kremlin: two maps, an order, a tone

func _kremlin() -> void:
	var st := _st()
	var row := _cols()
	_col(row, 2.1)
	var left := _body
	var maps := _h(left, 10)
	maps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for real in [false, true]:
		var v := _v(maps, 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(v, Words.pick("Положение на фронте", "The situation at the front") if real else Words.pick("Карта в кабинете президента", "The map in the president's office"), 17, PALE if real else GOLD, true)
		var m := TwoMaps.new()
		m.world = campaign.world
		m.staff = _s()
		m.geo = geo
		m.real = real
		m.size_flags_vertical = Control.SIZE_EXPAND_FILL
		m.custom_minimum_size = Vector2(260, 220)
		v.add_child(m)
	if st["lies"].is_empty():
		_text(left, Tx.t("There are no false reports at present."), 13, DIM, true)
	else:
		var lies := _flow(left)
		for l in st["lies"]:
			var c := _v(_panel(lies, CARD, BAD.darkened(0.3), 6), 2)
			_text(c, Words.pick("Доклад о взятии города %s: %s", "The report on the capture of %s: %s") % [_name(l["region"]), Words.danger(_s().exposure_risk(l))], 13, BAD).autowrap_mode = TextServer.AUTOWRAP_OFF
			var chk: Dictionary = _s().can_film(l["region"])
			var b := _button(c, Tx.t("The report has been shown") if l["film"] else Tx.t("Film a report from this city"), func(): _do(_s().film(l["region"])))
			b.disabled = not chk["ok"]
			b.tooltip_text = chk["text"]
	_col(row, 1.0)
	_body.custom_minimum_size.x = 320
	var list := _list()
	var o := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(o, Tx.t("The order"), 16, GOLD)
	if st["order"].is_empty():
		_text(o, Tx.t("There is no order from the Kremlin at present."), 13, DIM)
	else:
		_text(o, _s().order_text(), 14, PALE)
		_text(o, Tx.t("Weeks left: %d") % _s().order_left(), 13, DIM)
		if st["order"].get("far", false):
			_text(o, Tx.t("The city is far behind the front line."), 12, BAD)
		for x in _s().report_options():
			_act(o, x["text"], {"ok": x["ok"], "text": x["hint"]}, func(): return _s().report(x["id"]), GOOD if x["id"] == "done" else PALE)
	var t := _v(_panel(list, CARD, EDGE, 10), 4)
	_text(t, Tx.t("The tone of the daily reports"), 16, GOLD)
	for i in _s().TONES:
		var x: Dictionary = _s().TONES[i]
		var now: bool = int(st["tone"]) == i
		var b := _wide(t, ("● " if now else "") + Tx.t(x["name"]), func():
			_s().set_tone(i)
			_do({"text": ""}), GOLD if now else PALE)
		b.disabled = now
		b.add_theme_color_override("font_disabled_color", GOLD)
		_text(t, Tx.t(x["text"]), 12, DIM)
	_diary(list, 6)

# ------------------------------------------------------------------ the honest path: the army, power, Europe

func _army() -> void:
	var row := _cols()
	_col(row, 1.2)
	var list := _list()
	var v := _v(_panel(list, CARD, GOLD.darkened(0.3), 12), 6)
	var army := float(_st()["army"])
	var plot := _knows("plot")
	_text(v, Words.pick("Командиры полков", "The regimental commanders") if plot else Words.pick("Настроения на фронте", "The mood at the front"), 18, GOLD)
	_text(v, Words.pick("Несколько командиров полков считают, что при нынешней власти кражи в армии не прекратятся. Они предлагают сменить правительство силами армии и спрашивают, готовы ли вы её возглавить.", "Several regimental commanders believe that theft in the army will not stop under the present government. They propose that the army change the government, and ask whether you are ready to lead it.") if plot else
		Words.pick("Офицеры на фронте пока мало знают о новом начальнике Генштаба. За время войны это уже седьмой. Они ждут, станет ли при нём лучше снабжение.", "Officers at the front know little as yet about the new Chief of the General Staff. He is the seventh since the war began. They are waiting to see whether supply improves under him."), 14, PALE)
	_bar(v, Words.pick("Армия", "The army"), army / 100.0, Words.army(army), GOOD if army >= _s().POWER_ARMY else GOLD)
	_bar(v, Words.pick("Кражи в армии", "Thefts in the army"), _s().dirty(), Words.hydra(_s().dirty()), GOOD if _s().dirty() <= _s().POWER_DIRTY else PURPLE)
	if plot:
		_twice(v, "power", Tx.t("Take power tonight"), _s().can_take_power(), func(): return _s().take_power(), GOLD)
	_col(row, 1.0)
	tab = "army_right"
	var r := _list()
	var w := _v(_panel(r, CARD, EDGE, 10), 4)
	_text(w, Tx.t("What the officers respect you for"), 16, GOLD)
	for x in ["For victories in battles you commanded yourself.", "For the trials of those who robbed the army.", "For order in the departments where bribes are no longer taken.", "For truthful reports to the president, even about failures.", "Officers do not forgive false reports of captured cities."]:
		_text(w, "·  " + Tx.t(x), 13, PALE)
	_harm(r)
	_diary(r, 7)

func _peace_page() -> void:
	var st := _st()
	var row := _cols()
	_col(row, 1.4)
	var list := _list()
	var v := _v(_panel(list, CARD, GOLD.darkened(0.3), 10), 5)
	_text(v, Tx.t("Stop the war"), 18, GOLD)
	_text(v, Words.pick("Делегации обсуждают условия перемирия. Переговоры идут быстрее, когда на фронте тихо. Часть офицеров против мира и ищет сторонников в полках. Если армия перестанет вас поддерживать, они попытаются отстранить вас от власти.", "The delegations are discussing the terms of an armistice. The talks go faster when the front is quiet. Some officers are against peace and are looking for support in the regiments. If the army stops supporting you, they will try to remove you from power."), 14, PALE)
	_bar(v, Tx.t("The armistice"), float(st["talks"]) / 100.0, Words.terms(float(st["talks"])), GOLD)
	_act(v, Tx.t("Sign the armistice"), _s().can_stop(), func(): return _s().stop_war(), GOLD)
	var land: Array = _s().foreign_land()
	var g := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(g, Tx.t("Give land back to hurry the terms"), 16, GOLD)
	if land.is_empty():
		_text(g, Tx.t("All the occupied regions have already been returned."), 13, DIM)
	else:
		# Dozens of districts: the towns first, one line about the price for all of them.
		var w = campaign.world
		_text(g, _s().can_return(land[0])["text"], 13, DIM)
		land.sort_custom(func(a, b): return _name(a) < _name(b) if w.hub(a) == w.hub(b) else w.hub(a))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		g.add_child(grid)
		for id in land:
			var b := _button(grid, _name(id), func(): _do(_s().give_back(id)), GOLD if w.hub(id) else PALE)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = not _s().can_return(id)["ok"]
	_col(row, 1.0)
	tab = "peace_right"
	var r := _list()
	_change_mind(r)
	_harm(r)
	_diary(r, 8)

func _change_mind(list: Control) -> void:
	if not _s().can_fork():
		return
	var other: String = "europe" if _s().goal() == "peace" else "peace"
	_button(list, Tx.t("Break off the talks and continue the march") if other == "europe" else Tx.t("Halt the march and open talks"), func():
		_s().set_goal(other)
		_do({"text": ""}))

func _europe_page() -> void:
	var row := _cols()
	_col(row, 1.6)
	var list := _list()
	_text(list, Words.pick("Чтобы закончить поход, большая часть Европы должна быть занята или принять ваши условия. До конца кампании: %s. Сейчас: %s.", "To end the campaign, most of Europe must be occupied or accept your terms. Time left: %s. Now: %s.") % [Words.time(campaign.sim.outcome.weeks_left(player)), Words.share(_s().europe_share())], 14, PALE)
	var who: Array = _s().candidates()
	if who.is_empty():
		_text(list, Tx.t("All the countries have already answered."), 14, DIM)
	for f in who:
		var line := _h(_panel(list, CARD, BAD if campaign.world.at_war(player, f) else EDGE, 8), 12)
		var l: Dictionary = campaign.world.factions[f]["leader"] if campaign.world.factions[f].get("leader") is Dictionary else {}
		_portrait(line, Faces.leader(l, f), 120.0, -1.5)
		var v := _v(line, 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := _h(v, 8)
		_text(h, _country(f), 16, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(h, Tx.t("at war") if campaign.world.at_war(player, f) else Tx.t("at peace"), 13, BAD if campaign.world.at_war(player, f) else DIM)
		var c: float = _s().yield_chance(f)
		_bar(v, Tx.t("Will accept an ultimatum"), c, Words.chance(c), GOOD if c >= 0.5 else (GOLD if c >= 0.2 else BAD))
		var side: Array = campaign.sim.diplomacy.coalition(f, player)
		_text(v, Words.pick("Силы их союза: %s.%s", "The forces of their alliance: %s.%s") % [Say.strength(side.reduce(func(a, x): return a + campaign.sim.diplomacy.power(x), 0.0), _s().might()),
			Words.pick(" Их столица занята.", " Their capital is occupied.") if _s().capital_taken(f) else ""], 13, DIM)
		_act(v, Words.pick("Послать ультиматум", "Send an ultimatum"), _s().can_ultimatum(f), func(): return _s().ultimatum(f))
	_col(row, 1.0)
	tab = "europe_right"
	var r := _list()
	_change_mind(r)
	var h2 := _v(_panel(r, CARD, EDGE, 10), 4)
	_text(h2, Words.pick("Доклад разведки", "The intelligence report"), 16, GOLD)
	_bar(h2, Tx.t("How Europe regards us"), float(_st().get("fear", 0.0)) / 40.0, Words.fear(float(_st().get("fear", 0.0))), GOLD)
	for x in ["After losing its capital a country is more willing to accept your terms.", "The more allies you have, the easier it is to come to terms with the next country.", Words.pick("После побед нашей армии другие страны охотнее соглашаются на переговоры.", "After our army's victories other countries are more willing to negotiate."), "A country that accepts the ultimatum keeps its land and becomes your ally.", "A refusal means war with its whole alliance."]:
		_text(h2, "·  " + Tx.t(x), 13, PALE)
	var cl: Array = _st()["clients"]
	if not cl.is_empty():
		_text(h2, Tx.t("Your allies: %s") % ", ".join(cl.map(func(f): return _country(f))), 13, GOOD)
	_harm(r)
	_diary(r, 8)

# ------------------------------------------------------------------ the choice at the start

func _portrait(row: Control, file: String, h: float, tilt := 0.0) -> Look.Photo:
	return Look.photo(row, texture.call(campaign.photo_path(file)) if texture.is_valid() and file != "" else null, h, tilt)

func open_choice() -> void:
	var box := _card()
	_plate.custom_minimum_size.x = minf(1240.0, size.x - 40.0)
	_text(box, Words.pick("Кто возглавит Генеральный штаб?", "Who will head the General Staff?"), 28, GOLD, true)
	_text(box, Words.pick("Идёт война. Начальник Генштаба руководит армией, отвечает за её снабжение и каждую неделю докладывает в Кремль. Выберите, за кого вы будете играть.", "The country is at war. The Chief of the General Staff commands the army, answers for its supply and reports to the Kremlin every week. Choose whom you will play."), 15, PALE, true)
	var row := _h(box, 14)
	# Who he is today, and not a word of where it may lead: that is for the campaign to tell.
	for x in [["hydra", "valery_gerasimov.jpg", Tx.t("Valery Gerasimov"), Words.pick("Играть за Герасимова", "Play as Gerasimov"), Words.pick("Начальник Генерального штаба", "Chief of the General Staff"),
				[Words.pick("Он много лет руководит Генеральным штабом и хорошо знает своих генералов и порядки в Кремле.", "He has headed the General Staff for many years and knows his generals and the ways of the Kremlin well."),
				Words.pick("Ему подчиняются пятнадцать генералов, которые отвечают за снабжение, вооружение, строительство, кадры и финансы армии.", "Fifteen generals report to him. They are responsible for the army's supply, weapons, construction, personnel and finances."),
				Words.pick("Войска просят технику и снаряды, Кремль требует новых успехов. Решать, что делать дальше, предстоит ему.", "The troops are asking for equipment and shells, and the Kremlin demands new successes. He must decide what to do next.")]],
			["reform", Faces.chief(), _s().name_of(_s().book["chief"]), Words.pick("Играть за нового начальника", "Play as the new chief"), Words.pick("Новый начальник Генерального штаба", "The new Chief of the General Staff"),
				[Words.pick("Ещё вчера он командовал войсками на фронте. Сегодня его назначили начальником Генерального штаба, под его началом пятнадцать генералов.", "Only yesterday he was commanding troops at the front. Today he has been appointed Chief of the General Staff, with fifteen generals under him."),
				Words.pick("Его части не раз получали меньше снарядов, чем было указано в документах. Он намерен выяснить почему.", "More than once his units received fewer shells than the documents stated. He intends to find out why."),
				Words.pick("Он почти не знает ни своих новых подчинённых, ни людей в Кремле. Первый доклад назначен на эту неделю.", "He hardly knows his new subordinates or the people in the Kremlin. His first report is due this week.")]]]:
		var p := _panel(row, CARD, EDGE, 12)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := _v(p, 6)
		var h := _h(v, 10)
		_portrait(h, x[1], 150.0 if size.y >= 860.0 else 110.0, -2.0).clip = true
		var hv := _v(h, 2)
		hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hv.alignment = BoxContainer.ALIGNMENT_CENTER
		_text(hv, x[2], 20, PALE)
		_text(hv, x[4], 15, GOLD)
		for line in x[5]:
			_text(v, line, 15, PALE)
		v.get_child(-1).size_flags_vertical = Control.SIZE_EXPAND_FILL
		var b := _button(v, x[3], func():
			_s().choose(x[0])
			campaign.sim.outcome.aim(player)["told"] = true
			changed.emit()
			desk_wanted.emit.call_deferred("tree")
			_close(), GOLD)
		b.custom_minimum_size.y = 42
	_text(box, Words.pick("Политическая сатира. События, разговоры и подчинённые вымышлены. Настоящие люди показаны только на своих должностях, и о том, что они делали на самом деле, здесь ничего не сказано.", "Political satire. The events, the conversations and the subordinates are invented. Real people appear only in their posts, and nothing here claims to describe what they did."), 12, DIM, true)

func _unhandled_key_input(event: InputEvent) -> void:
	if not campaign.sim.staff.on() or str(_st()["ask"].get("kind", "")) == "fork":
		return           # the choice and the fork cannot be closed without choosing
	super(event)

# ------------------------------------------------------------------ what waits for an answer

func open_ask() -> void:
	var a: Dictionary = _st()["ask"]
	match str(a.get("kind", "")):
		"card": _open_card(a)
		"report": _open_report()
		"order": _open_order()
		"fork": _open_fork()
		_:
			var box := _card()
			_text(box, Tx.t(str(a.get("title", ""))), 24, GOLD, true)
			for part in str(a.get("text", "")).split("\n\n"):
				_text(box, part, 16, PALE)
			_ok(box)
			_st()["ask"] = {}

func _ok(box: Control, label := "") -> void:
	_wide(box, label if label != "" else Tx.t("Back to the map"), _close, GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER

func _picture(box: Control, id: String) -> void:
	var folder: String = campaign.sim.events.folder()
	var tex: Texture2D = texture.call(folder.path_join("images/%s.jpg" % id)) if texture.is_valid() else null
	if tex == null:
		return
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.clip_contents = true
	tr.custom_minimum_size = Vector2(680, 250 if size.y >= 860.0 else 130)
	box.add_child(tr)
	var c: Dictionary = Card.credit(folder, id)
	if not c.is_empty():
		var l := _text(box, Tx.t("Photo: %s, %s") % [str(c.get("author", "?")), str(c.get("license", "?"))], 10, DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _open_card(a: Dictionary) -> void:
	var c: Dictionary = _s().card(str(a["card"]))
	var box := _card()
	_text(box, str(c["title"]), 24, GOLD, true)
	_picture(box, str(c.get("image", "")))
	var who: Dictionary = _s().person(str(a["who"]))
	var row := _h(box, 14)
	if not who.is_empty() and who["state"] in ["in", "turned"]:
		var pv := _v(row, 2)
		_portrait(pv, Faces.staff(who, _s().book), 140.0, -2.0)
		_text(pv, _s().name_of(who), 13, DIM, true)
	var tv := _v(row, 8)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var parts := str(c["text"]).split("\n\n")
	for i in parts.size():
		var l := _text(tv, _s().fill(parts[i], str(a["who"])), 15, PALE)
		if i == 0 and c.has("story") and str(_s().stories.tales().get(c["story"], {}).get("past", "")) != "":
			l.add_theme_color_override("font_color", BLUE)          # what the player did before
			l.add_theme_font_override("font", Look.font("hand"))
	for i in c["options"].size():
		var o: Dictionary = c["options"][i]
		var b := _wide(box, _s().fill(str(o["text"]), str(a["who"])), func(): _answered(i))
		b.disabled = not _s().can_answer(o)
		if b.disabled:
			_text(box, "      " + _s().why_closed(o), 13, BAD)
	for x in c.get("closed", []):          # what could be answered on a better day
		_wide(box, _s().fill(str(x["text"]), str(a["who"])), func(): pass).disabled = true
		_text(box, "      " + str(x["why"]), 13, BAD)

func _answered(i: int) -> void:
	var out: String = _s().answer(i)
	changed.emit()
	if out == "":
		_close()
		return
	_wipe()
	var box := _card()
	_text(box, out, 17, PALE, true)
	_ok(box)

func _wipe() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()

func _open_fork() -> void:
	var box := _card()
	_text(box, Tx.t("The First Morning of the New Government"), 26, GOLD, true)
	_picture(box, "winter_city")
	for part in Tx.t("By six in the morning the army had taken control of the Kremlin, television and communications. There was no shooting. The former president is alive; he has signed his resignation and is outside the city under guard.\n\nYou now lead the country. The war goes on, and the commanders are waiting for orders. Some officers ask you to stop it; others propose going further west. You must choose.").split("\n\n"):
		_text(box, part, 15, PALE)
	for x in [["peace", "Stop the war", Words.pick("Начать переговоры о перемирии и вернуть войска домой.", "Open talks on an armistice and bring the troops home.")], ["europe", "Continue the march to the ocean", Words.pick("Продолжить наступление и подчинить себе большую часть Европы.", "Continue the offensive and bring most of Europe under your control.")]]:
		_wide(box, ("● " if _s().goal() == x[0] else "") + Tx.t(x[1]), func():
			_s().set_goal(x[0])
			changed.emit()
			desk_wanted.emit.call_deferred("europe")
			_close(), GOLD if _s().goal() == x[0] else PALE)
		_text(box, "      " + x[2], 12, DIM)

func _open_order() -> void:
	var box := _card()
	var row := _h(box, 14)
	_portrait(row, Faces.leader(campaign.world.factions[player]["leader"], player), 150.0, -2.0)
	var v := _v(row, 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(v, Tx.t("From the Kremlin"), 14, DIM)
	_text(v, _s().order_text(), 22, GOLD)
	_text(v, Tx.t("Weeks for it: %d") % _s().order_left(), 14, PALE)
	if _st()["order"].get("far", false):
		_text(box, Tx.t("The city lies deep behind the front line. The Kremlin believes that the neighbouring cities have already been taken: your earlier reports said so."), 14, BAD)
	_text(box, Tx.t("The president expects a report by the date set."), 14, PALE)
	_st()["ask"] = {}
	_ok(box, Tx.t("Accept the order"))

func _open_report() -> void:
	if not _s().can_report():
		_st()["ask"] = {}
		_close.call_deferred()
		return
	var o: Dictionary = _st()["order"]
	var box := _card()
	_text(box, Tx.t("Report to the president"), 26, GOLD, true)
	_text(box, _s().order_text(), 16, PALE, true)
	_text(box, Tx.t("The report is due. %s") % (Tx.t("The order is carried out.") if _s().order_done() else Tx.t("The order has not been carried out. The president is waiting for your call.")), 15, PALE, true)
	for x in _s().report_options():
		if x["id"] == "blame" and x["ok"]:
			_wide(box, Tx.t("Who will answer for the failure?"), func():
				_more = "blame"
				_wipe()
				_open_blame())
			if str(x["hint"]) != "":
				_text(box, "      " + str(x["hint"]), 12, DIM)
			continue
		var b := _wide(box, x["text"], func(): _reported(_s().report(x["id"])), GOOD if x["id"] == "done" else PALE)
		b.disabled = not x["ok"]
		if str(x["hint"]) != "":
			_text(box, "      " + str(x["hint"]), 12, DIM)
	if o["kind"] == "take" and not _s().order_done():
		_text(box, Words.pick("В Кремле считают нашими и те города, о взятии которых вы доложили раньше.", "The Kremlin also counts as ours the towns whose capture you reported earlier.") if not _s().s()["lies"].is_empty() else "", 13, BLUE, true)

func _open_blame() -> void:
	var box := _card()
	_text(box, Tx.t("Whom will the report name?"), 26, GOLD, true)
	var faces := GridContainer.new()
	faces.columns = 4
	box.add_child(faces)
	for p in _s().scapegoats().slice(0, 8):
		var c := _v(_panel(faces, CARD, EDGE, 8), 3)
		c.custom_minimum_size.x = 150
		var n := _nerve(p)
		var ph := _portrait(c, Faces.staff(p, _s().book), 110.0, float(absi(hash(p["id"])) % 5 - 2))
		ph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ph.mood = n[2]
		_text(c, _s().name_of(p), 14, PALE, true)
		_text(c, _s().post_of(p), 13, DIM, true)
		_text(c, n[0], 13, n[1], true).add_theme_font_override("font", Look.font("hand"))
		_button(c, Words.pick("Назвать его", "Name him"), func(): _reported(_s().report("blame", p["id"])), BAD)
	_wide(box, Tx.t("Back to the report"), func():
		_wipe()
		_open_report(), DIM)

func _reported(r: Dictionary) -> void:
	changed.emit()
	_wipe()
	var box := _card()
	_text(box, r["text"], 17, PALE, true)
	_ok(box)

# ------------------------------------------------------------------ the end

const ENDS := {
	"hero": ["The War Has Been Halted, and the General Has Retired", "The armistice has been signed along the line where the armies stood. The president announced a victory and stayed in power, and Europe restored relations with Moscow. At a ceremony in the Kremlin you were called a hero and seen into retirement. Nobody asked about your accounts abroad. Next week you are flying to the sea."],
	"peacemaker": ["The Armistice Has Come into Force", "Last night, for the first time, there was no firing at the front. Trains are taking soldiers home, and the exchange of prisoners has begun. The government has called elections and promised open trials for those who robbed the army. Rebuilding the country will take many years, but the war is over."],
	"revanche": ["Generals Have Wrecked the Armistice", "The day before the armistice was to be signed you were arrested by officers who demanded that the war go on. Several regiments supported them. The new military leadership recalled the delegation and announced that the offensive will resume."],
	"europe": ["The Army Has Reached the Ocean", "The campaign is over. The countries of Europe have been occupied or have recognised your authority, and the troops have reached the Atlantic. The old bribe-takers are gone from the staff. The new marshal in charge of supply reported the other day that contractors are offering him money again. Keeping order is now your task."],
	"fled": ["The General Has Left the Country", "Your plane landed at dawn. Under new papers you have settled in a house by the sea and live on the money you managed to transfer. Moscow announced the disappearance of the Chief of the General Staff a week later. The war goes on under another general."],
	"late": ["The Talks Were Not Finished in Time", "The campaign has ended, and the terms of the armistice were never signed. Another general has replaced you. The money is still in the accounts abroad, but the new chief has already ordered a check of the financial documents."],
	"half": ["Europe Is Divided in Half", "By the end of the campaign half the countries of Europe had accepted your terms or been occupied. The rest have united and are building fortifications along the new border. Both sides have halted, but nobody has signed a peace treaty."],
	"poor": ["The Chief of the General Staff Has Retired", "The campaign has ended, and you have been retired on an ordinary general's pension. You did not manage to build up a large fortune abroad. The subordinates who shared their income with you are still serving under the new chief."],
	"tired": ["The Changes on the Staff Have Been Halted", "During your service the army came to be better supplied, and some of the bribe-takers were convicted. At the end of the campaign another general replaced you. On his very first day he sent for the former contractors, and the unfinished cases were closed."],
	"jailed": ["The Chief of the General Staff Has Been Arrested", "The president was given a folder of documents about your accounts. In the morning investigators came to your home and charged you with embezzling the military budget. Several of your subordinates are among the witnesses."],
	"fired": ["The Chief of the General Staff Has Been Dismissed", "The president lost confidence in you and signed an order for your dismissal. It gives no reasons. The same evening another general took over your office."],
	"failed": ["The Attempt to Change the Government Has Failed", "Two regiments you had counted on stayed in their barracks. By morning those involved had been arrested. Television changed its programme and did not report what had happened."],
	"fallen": ["The Front Has Been Broken", "Enemy troops have broken through the defences, and there is no organised resistance any more. The government has asked for peace. The General Staff has been dissolved, and its chief has been removed from service."]}

func open_verdict(d: Dictionary, again: Callable) -> void:
	var st := _st()
	var a: Dictionary = campaign.sim.outcome.aim(player)
	var e: Array = ENDS[st["ending"]]
	var v := str(d["verdict"])
	var box := _card()
	_text(box, Tx.t({"victory": "Victory", "peace": "A draw", "lost": "A loss", "defeat": "Defeat"}[v]), 16, {"victory": GOLD, "peace": BLUE}.get(v, BAD), true)
	_text(box, Tx.t(e[0]), 32, {"victory": GOLD, "peace": BLUE}.get(v, BAD), true)
	_text(box, Tx.t(e[1]), 16, PALE, true)
	if _s().hydra():
		_text(box, Tx.t("Weeks of war under your command: %d") % _s().war_weeks(), 14, PALE)
		_bar(box, Tx.t("Money abroad"), float(st["abroad"]) / _s().GOAL, _s().money(float(st["abroad"])), GOLD)
		_text(box, Tx.t("Received from subordinates %s, written off as losses at the front %s, taken from those dismissed and arrested %s") % [_s().money(float(st["earned"]["schemes"])), _s().money(float(st["earned"]["writeoffs"])), _s().money(float(st["earned"]["men"]))], 14, PALE)
		_text(box, Tx.t("Sent to prison: %d. Died in strange circumstances: %d.") % [int(st["jailed"]), int(st["gone"])], 14, PALE)
	elif _s().in_power() and _s().goal() == "europe":
		_bar(box, Tx.t("Europe"), _s().europe_share() / _s().EUROPE_GOAL, Words.share(_s().europe_share()), GOLD)
	else:
		_text(box, Words.pick("Осуждено генералов: %d. Кражи в армии %s. Армия %s.", "Generals convicted: %d. Thefts in the army %s. The army %s.") % [int(st["jailed"]), Words.hydra(_s().dirty()), Words.army(float(st["army"]))], 14, PALE)
	var n := 0
	var won := 0
	for g in a["fights"]:
		n += int(a["fights"][g])
		if bool(campaign.sim.showdown.GRADES.get(g, {}).get("good", false)):
			won += int(a["fights"][g])
	_text(box, Words.pick("Боёв под вашим командованием: %d, выиграно: %d", "Battles under your command: %d, won: %d") % [n, won], 14, GOOD if won * 2 >= n else PALE)
	_text(box, Tx.t("Lost at the front: %.0f men") % float(d["ours"].get("infantry", 0.0)), 14, BAD)
	var ends: Array = _s().stories.ends()
	if not ends.is_empty():
		_text(box, Words.pick("Чем закончились события кампании", "How the events of the campaign ended"), 17, GOLD, true)
		for x in ends:
			_text(box, str(x), 14, PALE)
	_wide(box, Tx.t("Play on from here"), _close).alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wide(box, Tx.t("New campaign"), func():
		_close()
		again.call_deferred(), GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER

const SOON := 20                 # weeks before the end when the player hears that time is short

static func line(campaign_) -> String:
	## Two lines for the screen: what the campaign is about now.
	var S = campaign_.sim.staff
	var st: Dictionary = S.s()
	if S.over():
		return "[b][color=#572b12]%s[/color][/b]\n" % (Tx.t("The campaign is over: %s") % Tx.t(ENDS[st["ending"]][0]))
	var left: int = campaign_.sim.outcome.weeks_left(S.F)
	var a: String
	var b: String
	var time: String = ", " + Words.time(left) if S.in_power() or left <= SOON else ""
	if S.in_power() and S.goal() != "europe":
		a = Words.pick("Переговоры о перемирии: %s", "Armistice talks: %s") % Words.terms(float(st["talks"])) + time
	elif S.in_power():
		a = Words.pick("Поход в Европу: %s", "The march on Europe: %s") % Words.share(S.europe_share()) + time
	elif S.hydra():
		a = Words.pick("В сейфе %s, за границей %s", "In the safe %s, abroad %s") % [S.money(float(st["cash"])).replace(" ", "\u00a0"), S.money(float(st["abroad"])).replace(" ", "\u00a0")] + time
	else:
		a = Words.pick("Армия %s", "The army %s") % Words.army(float(st["army"])) + time
	if S.in_power():
		return "[b][color=#572b12]%s[/color][/b]\n" % a
	b = Words.pick("Президент %s. О ваших доходах ему известно: %s", "The president %s. He knows about your income: %s") % [Words.trust(float(st["trust"])), Words.knows(float(st["knows"]))] if S.hydra() else Words.pick("Президент %s и %s", "The president %s and %s") % [Words.trust(float(st["trust"])), Words.suspicion(float(st["knows"]))]
	if not st["order"].is_empty():
		b += "\n%s (%s)" % [S.order_text(), Tx.one(Tx.t("%d weeks") % S.order_left())]
	return "[b][color=#572b12]%s[/color][/b]\n[color=%s]%s[/color]\n" % [a, "#a01c14" if float(st["knows"]) > 70.0 or float(st["trust"]) < 20.0 else "#332c24", b]

# ------------------------------------------------------------------ drawing

class Web extends Control:
	## Red string from pin to pin, from every man to the one above him; notes run up it.
	var links := []
	var hydra := true
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(d: float) -> void:
		_t += d
		queue_redraw()

	func _draw() -> void:
		var at := get_global_rect().position
		var red := Color(0.70, 0.07, 0.06)
		for l in links:
			if not is_instance_valid(l[0]) or not is_instance_valid(l[1]):
				continue
			var a: Rect2 = l[0].get_global_rect()
			var b: Rect2 = l[1].get_global_rect()
			var from := Vector2(a.get_center().x, a.position.y + 2) - at
			var to := Vector2(clampf(a.get_center().x, b.position.x + 14, b.end.x - 14), b.end.y - 4) - at
			draw_line(from + Vector2(1, 2), to + Vector2(1, 2), Color(0.1, 0.05, 0.02, 0.35), 2.0, true)
			draw_line(from, to, red, 2.0, true)
			for p in [from, to]:
				draw_circle(p + Vector2(1, 2), 4.0, Color(0, 0, 0, 0.35), true, -1.0, true)
				draw_circle(p, 4.0, red, true, -1.0, true)
				draw_circle(p + Vector2(-1, -1), 1.4, Color(1, 0.8, 0.75), true, -1.0, true)
			if hydra:
				var q := from.lerp(to, fmod(_t * 0.5 + from.x * 0.013, 1.0))
				draw_rect(Rect2(q - Vector2(6, 3), Vector2(12, 6)), Color(0.27, 0.42, 0.28))
				draw_rect(Rect2(q - Vector2(6, 3), Vector2(12, 6)), Color(0.12, 0.22, 0.13), false, 1.0)

class TwoMaps extends Control:
	## The front as it is, or as the Kremlin sees it: the towns "taken" in the reports are ours there.
	const SQUASH := 0.66
	const F := "RUS"
	var world = null
	var staff = null
	var geo := {}
	var real := true

	func _init() -> void:
		clip_contents = true

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.74, 0.80, 0.80))
		var st: Dictionary = staff.s()
		var box := Rect2()
		var first := true
		var foes: Array = staff.sim.outcome.wars(F)
		var line := func(id): return world.regions[id]["owner"] == F and world.regions[id]["neighbors"].any(func(n): return world.regions.has(n) and world.regions[n]["owner"] in foes)
		for id in world.regions:
			var r: Dictionary = world.regions[id]
			if line.call(id) or not staff.lie_at(id).is_empty() or (not st["order"].is_empty() and st["order"]["region"] == id):
				var v := Vector2(float(r["lonlat"][0]) * SQUASH, float(r["lonlat"][1]))
				box = Rect2(v, Vector2.ZERO) if first else box.expand(v)
				first = false
		box = box.grow(1.2)
		var k := minf(size.x / box.size.x, size.y / box.size.y)
		var at := box.get_center()
		var view := Rect2(at - size / k * 0.5, size / k)
		var polys: Dictionary = geo.get("polys", {})
		var f := get_theme_default_font()
		for id in polys:
			if not world.regions.has(id):
				continue
			var b: Rect2 = geo["boxes"][id]
			if not Rect2(b.position * Vector2(SQUASH, 1.0), b.size * Vector2(SQUASH, 1.0)).intersects(view):
				continue
			var lie: bool = not staff.lie_at(id).is_empty()
			var ours: bool = world.regions[id]["owner"] == F or (lie and not real)
			var col := Color(0.80, 0.45, 0.36) if ours else (Color(0.55, 0.66, 0.78) if world.at_war(F, world.regions[id]["owner"]) else Color(0.87, 0.82, 0.69))
			draw_mesh(geo["meshes"][id], null, Transform2D(Vector2(SQUASH * k, 0), Vector2(0, -k), size * 0.5 + Vector2(-at.x, at.y) * k), col)
			for poly in polys[id]:
				var pts := PackedVector2Array()
				for p in poly:
					var q := size * 0.5 + Vector2(p.x * SQUASH - at.x, at.y - p.y) * k
					if pts.is_empty() or q.distance_squared_to(pts[-1]) > 2.0:
						pts.append(q)
				if pts.size() >= 3:
					pts.append(pts[0])
					draw_polyline(pts, Color(0, 0, 0, 0.5), 1.0, true)
					if lie:
						draw_polyline(pts, Color(0.72, 0.05, 0.05), 3.0, true)
		for l in st["lies"]:
			_label(f, l["region"], at, k, "✓" if not real else "?", Color(0.62, 0.05, 0.05))
		if not st["order"].is_empty():
			_label(f, st["order"]["region"], at, k, "★", Look.INK)

	func _label(f: Font, id: String, at: Vector2, k: float, mark: String, col: Color) -> void:
		var p = world.regions[id]["lonlat"]
		var q := size * 0.5 + Vector2(float(p[0]) * SQUASH - at.x, at.y - float(p[1])) * k
		var s := "%s %s" % [mark, world.regions[id]["name"]]
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string_outline(f, q + Vector2(-w * 0.5, 4), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.97, 0.93, 0.84, 0.9))
		draw_string(f, q + Vector2(-w * 0.5, 4), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
