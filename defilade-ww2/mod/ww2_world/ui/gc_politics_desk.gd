extends "gc_offensive_menu.gd"
## The politics desk: the player's side of core/gc_politics.gd.
##   left   the courses of the country, three ways each, with everything they change spelled out
##   right  what it adds up to for the army, the public promise, what is still felt
## Uses the parts (panels, bars, buttons) of the operations headquarters.

const Politics := preload("../core/gc_politics.gd")

var _promise_at := ""
var _promise_weeks := 8

func start() -> void:
	resized.connect(_build)
	_build()

func _p():
	return campaign.sim.politics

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
	var fd: Dictionary = campaign.world.factions[player]
	var box := _v(_plate, 8)
	var head := _h(box, 8)
	_text(head, Tx.t("POLITICS"), 22, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	var bars := _h(box, 10)
	for k in [["stability", Say.pick("Страна", "The country")], ["war_support", Say.pick("Готовность воевать", "Will to fight")]]:
		var v := float(fd[k[0]])
		_bar(bars, k[1], v / 100.0, Say.steady(v) if k[0] == "stability" else Say.will(v), GOOD if v >= 55.0 else (GOLD if v >= 35.0 else BAD))
		bars.get_child(-1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pages(box)
	if _says != "":
		_text(box, _says, 14, BLUE)
	var cols := _h(box, 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content(cols)

func _pages(_box: Control) -> void:
	pass      # gc_state_desk: more pages for a country with a campaign book

func _content(cols: Control) -> void:
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_stretch_ratio = 2.6
	cols.add_child(_body)
	tab = "courses"
	_courses(_list())
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(_body)
	tab = "side"
	_side(_list())

func _fx(box: Control, key: String, add: float, tail := "") -> void:
	var good := Politics.fx_good(key, add)
	_text(box, Say.fx(key, add) + tail, 13, GOOD if good > 0 else (BAD if good < 0 else BLUE))

func _courses(list: Control) -> void:
	for line in Politics.COURSES:
		var l: Dictionary = Politics.COURSES[line]
		_text(list, Tx.t(l["name"]), 16, GOLD)
		var row := _h(list, 8)
		for to in [-1, 0, 1]:
			var o: Dictionary = l["options"][to]
			var now: bool = _p().course(player, line) == to
			var card := _panel(row, CARD, BAD if now else EDGE, 9)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.custom_minimum_size.x = 150
			var v := _v(card, 3)
			var chk: Dictionary = _p().can_set(player, line, to)
			var b := _button(v, Tx.t(o["name"]), func(): _do(_p().set_course(player, line, to)), GOLD if now else PALE)
			b.disabled = not chk["ok"]
			if now:
				b.add_theme_color_override("font_disabled_color", BAD)
				b.add_theme_font_override("font", Look.font("head"))
			b.tooltip_text = chk["text"]
			b.clip_text = true
			_text(v, Tx.t(o["text"]), 14, PALE)
			var law: Dictionary = {} if now else campaign.sim.home.law(player, line, to)
			if not law.is_empty():
				_text(v, law["text"], 12, BLUE if law["passes"] else BAD)
			for k in o["fx"]:
				_fx(v, k, float(o["fx"][k]))

func _side(list: Control) -> void:
	var fd: Dictionary = campaign.world.factions[player]
	var v := _v(_panel(list, CARD, EDGE, 10), 4)
	_text(v, Say.pick("Последствия нынешнего курса", "Effects of the present policy"), 16, GOLD)
	var any := false
	for k in Politics.KEYS:
		var x := Politics.sum(fd, k)
		if absf(x) >= 0.005:
			_fx(v, k, x)
			any = true
	if not any:
		_text(v, Tx.t("At present the policy leaves the army's usual practices unchanged."), 13, DIM)
	_promise(_v(_panel(list, CARD, EDGE, 10), 6))
	var mods: Array = fd.get("pol_mods", [])
	if not mods.is_empty():
		var m := _v(_panel(list, CARD, EDGE, 10), 4)
		_text(m, Tx.t("Still felt"), 15, GOLD)
		for x in mods:
			_fx(m, x["key"], float(x["add"]), " (%s)" % (Tx.one(Tx.t("%d weeks") % maxi(1, int(x["until"]) - campaign.world.turn))))
	_speak(_v(_panel(list, CARD, EDGE, 10), 6))

func _speak(t: Control) -> void:
	var d = campaign.sim.diplomacy
	_text(t, Tx.t("Speak to the country"), 15, GOLD)
	for a in [["Propaganda", d.PROPAGANDA, "war_support", func(): return d.propaganda(player)], ["Reforms", d.REFORMS, "stability", func(): return d.reforms(player)]]:
		var act: Callable = a[3]
		_button(t, Say.pick("%s (припасов: %d)", "%s (supplies: %d)") % [Say.pick("Выступить с обращением к стране", "Address the country") if a[2] == "war_support" else Say.pick("Увеличить социальные выплаты", "Raise wages and pensions"), int(a[1]["supply"])], func(): _do(act.call()))

func _promise(v: Control) -> void:
	_text(v, Tx.t("The public word"), 15, GOLD)
	var given: Dictionary = _p().promise_of(player)
	if not given.is_empty():
		_text(v, Tx.t("We promised to take %s. Weeks left: %d.") % [_name(given["region"]), maxi(0, int(given["due"]) - campaign.world.turn)], 13, PALE)
		return
	_text(v, Tx.t("Name a city and the date by which the army will take it."), 12, DIM)
	var ts: Array = campaign.sim.offensives.targets(player)
	if ts.is_empty():
		return
	if not (_promise_at in ts):
		_promise_at = ts[0]
	var pick_at := OptionButton.new()
	for i in ts.size():
		pick_at.add_item(_name(ts[i]))
		if ts[i] == _promise_at:
			pick_at.select(i)
	pick_at.item_selected.connect(func(i): _promise_at = ts[i])
	v.add_child(pick_at)
	var row := _flow(v)
	for n in Politics.PROMISE_WEEKS:
		var chk: Dictionary = _p().can_promise(player, _promise_at)
		var b := _button(row, Tx.one(Tx.t("%d weeks") % n), func(): _do(_p().promise(player, _promise_at, n)))
		b.disabled = not chk["ok"]
	_text(v, _p().can_promise(player, _promise_at)["text"], 12, DIM)
