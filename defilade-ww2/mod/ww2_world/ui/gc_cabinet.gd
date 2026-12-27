extends "gc_offensive_menu.gd"
## The small windows over the map, in the look of all the others:
##   open_focus       the long work of the government (core/gc_focus.gd)
##   open_embassy     another country: war, peace, pacts, secret operations (the actions come from gc_screen)
##   open_strikes     missiles and drones against the selected region and the best targets in reach
##   open_papers      long text: sources and authors

signal clips_toggled(on: bool)
signal film_wanted(seasons: int)

const BEST := 5
const FOCUS := {
	"industry": ["Построить новые заводы вдали от фронта. Они увеличат поступление припасов.", "Build new factories far from the front. They will increase the flow of supplies."],
	"conscription": ["Обновить списки военнообязанных и работу призывных пунктов. В армию придёт больше людей.", "Update the lists of those liable for service and the work of the recruiting offices. More men will join the army."],
	"fortify": ["Построить укрепления вдоль границы.", "Build fortifications along the border."],
	"propaganda": ["Рассказывать о целях войны на телевидении и встречах с жителями. Готовность продолжать войну вырастет.", "Explain the aims of the war on television and at public meetings. Willingness to continue the war will grow."],
	"unity": ["Провести переговоры правительства, оппозиции и регионов. В стране станет спокойнее.", "Hold talks between the government, the opposition and the regions. The country will become calmer."],
	"debt": ["Договориться с кредиторами об отсрочке платежей. Долги государства сократятся.", "Agree with the creditors to postpone payments. The state's debts will shrink."],
	"army_reform": ["Провести учения и подготовить новых сержантов. Боевая подготовка всех армий улучшится.", "Hold exercises and train new sergeants. The training of all the armies will improve."],
	"roads": ["Отремонтировать шоссе и железные дороги в самых отсталых регионах.", "Repair highways and railways in the least developed regions."],
	"western_weapons": ["Получить бронетехнику от союзников. У столицы появится новая танковая армия.", "Receive armoured vehicles from the allies. A new tank army will be formed near the capital."],
	"mobilisation": ["Призвать несколько тысяч человек сразу. Это вызовет недовольство в стране.", "Call up several thousand men at once. This will cause discontent in the country."],
	"nato_path": ["Провести реформы и переговоры, необходимые для вступления в НАТО.", "Carry out the reforms and talks needed to join NATO."]}

func _sheet(title: String, wide := 720.0) -> VBoxContainer:
	## A folder with a heading, a cross to close it and a list that scrolls when it is long.
	var box := _card()
	_plate.custom_minimum_size.x = wide
	var head := _h(box, 8)
	_text(head, title, 24, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var list := _v(sc, 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fit := func():
		sc.custom_minimum_size.y = minf(list.get_combined_minimum_size().y, maxf(200.0, size.y - 130.0))
	list.minimum_size_changed.connect(func(): fit.call_deferred())
	fit.call_deferred()
	return list

func _wipe() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()

func _done() -> void:
	changed.emit()
	_close()

func open_focus() -> void:
	var fo = campaign.sim.focus
	var list := _sheet(Say.pick("Государственная программа", "State programme"))
	var cur: Dictionary = fo.current(player)
	if not cur.is_empty():
		var v := _v(_panel(list, CARD, BAD, 12), 6)
		_text(v, Tx.t(fo.FOCUSES[cur["id"]]["name"]), 18, GOLD)
		_text(v, _focus(cur["id"]), 14, PALE)
		var whole := float(fo.FOCUSES[cur["id"]]["turns"])
		_bar(v, Say.pick("Осталось", "Left"), 1.0 - float(cur["left"]) / maxf(1.0, whole), Say.weeks(int(cur["left"])), GOOD)
		_button(v, Say.pick("Прекратить программу", "Stop the programme"), func():
			fo.cancel(player)
			_done(), BAD)
		return
	for id in fo.available(player):
		var v := _v(_panel(list, CARD, EDGE, 10), 4)
		var h := _h(v, 10)
		_text(h, Tx.t(fo.FOCUSES[id]["name"]), 16, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(h, Say.weeks(int(fo.FOCUSES[id]["turns"])), 14, DIM)
		_button(h, Say.pick("Начать программу", "Start the programme"), func():
			fo.start(player, id)
			_done())
		_text(v, _focus(id), 14, PALE)
	var done: Array = campaign.world.factions[player].get("focus_done", [])
	if not done.is_empty():
		_text(list, Say.pick("Уже сделано: ", "Done already: ") + ", ".join(done.map(func(x): return Tx.t(fo.FOCUSES[x]["name"]))), 13, DIM)

func _focus(id: String) -> String:
	return Say.pick(FOCUS[id][0], FOCUS[id][1]) if FOCUS.has(id) else ""

func open_embassy(target: String, actions: Callable, says := "") -> void:
	## actions(target) -> [[label, callable, enabled, hint], ...]
	var foreign: bool = target != "" and target != player
	var list := _sheet(_country(target) if foreign else Say.pick("Дипломатия и агенты", "Diplomacy and agents"))
	if foreign:
		var fd: Dictionary = campaign.world.factions[target]
		var l: Dictionary = fd["leader"] if fd.get("leader") is Dictionary else {}
		var row := _h(_panel(list, CARD, EDGE, 10), 14)
		var file: String = Faces.leader(l, target)
		Look.photo(row, texture.call(campaign.photo_path(file)) if texture.is_valid() and file != "" else null, 130.0, -2.0).clip = true
		var v := _v(row, 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if str(l.get("name", "")) not in ["", "<null>"]:
			_text(v, _gname(l), 18, GOLD)
		if str(l.get("title", "")) not in ["", "<null>"]:
			_text(v, Tx.t(str(l["title"])), 13, DIM)
		_text(v, Tx.t("at war") if campaign.world.at_war(player, target) else Tx.t("at peace"), 14, BAD if campaign.world.at_war(player, target) else GOOD)
		if fd.has("stability"):
			_text(v, Say.pick("Страна %s. Настроение в армии и тылу: %s.", "The country is %s. Mood in the army and at home: %s.") % [Say.steady(float(fd["stability"])), Say.will(float(fd["war_support"]))], 14, PALE)
	else:
		_text(list, Say.pick("Чтобы говорить с другой страной, выберите её на карте.", "To talk to another country, choose it on the map."), 14, DIM)
	if says != "":
		_text(list, says, 15, BLUE)
	var all: Array = actions.call(target)
	var shut := false
	for act in all.filter(func(x): return x[2]) + all.filter(func(x): return not x[2]):
		if not act[2] and not shut:
			shut = true
			_text(list, Say.pick("Пока недоступно", "Not available yet"), 16, GOLD)
		var b := _wide(list, act[0], func():
			var r: Dictionary = act[1].call()
			changed.emit()
			_wipe()
			open_embassy(target, actions, str(r["text"])))
		b.disabled = not act[2]
		if str(act[3]) != "":
			_text(list, "      " + str(act[3]), 13, DIM)

func open_strikes(region: String, clips_on: bool, has_clips: bool, can_film := false) -> void:
	var st = campaign.sim.strikes
	var w = campaign.world
	var list := _sheet(Say.pick("Дальние удары", "Long-range strikes"), 760.0)
	var ch: Dictionary = st.charges(player)
	_text(list, Say.pick("На пусковых: ближних ударов %d, дальних %d.", "On the launchers: middle strikes %d, deep strikes %d.") % [int(ch["mid"]), int(ch["deep"])], 15, PALE)
	var any := false
	if region != "" and st.victim_of(player, region) != "":
		_text(list, str(w.regions[region]["name"]), 17, GOLD)
		for k in st.WEAPONS:
			_shot(list, Tx.t(str(st.WEAPONS[k]["name"])), k, region)
		any = true
	var best := []
	for tier in ["mid", "deep"]:
		var seen := {}
		for o in st.options(player, tier):
			if not seen.has(o[1]) and seen.size() < BEST:
				seen[o[1]] = true
				best.append(o)
	if not best.is_empty():
		_text(list, Say.pick("Цели, предложенные разведкой", "Targets proposed by intelligence"), 17, GOLD)
		for o in best:
			var army: bool = not st.enemy_armies(player, o[1]).is_empty()
			_shot(list, "%s: %s. %s" % [w.regions[o[1]]["name"], Say.pick("войска", "troops") if army else Say.pick("склады", "depots"), Tx.t(str(st.WEAPONS[o[0]]["name"]))], o[0], o[1])
		any = true
	if not any:
		_text(list, Tx.t("No targets in reach now"), 14, DIM)
	if can_film:
		_text(list, Say.pick("Ролики ударов можно снять на этом компьютере: Defilade сама разыграет удары на полигоне.", "Clips of the strikes can be filmed on this computer: Defilade will stage them on a training ground."), 14, DIM)
		_button(list, Say.pick("Доснять ролики", "Film the rest") if has_clips else Say.pick("Снять ролики", "Film the clips"), _film.bind(2))
	if not has_clips:
		return
	var cb := CheckBox.new()
	cb.text = Tx.t("Show strike clips")
	cb.button_pressed = clips_on
	cb.toggled.connect(func(on): clips_toggled.emit(on))
	list.add_child(cb)

func _film(seasons: int) -> void:
	film_wanted.emit(seasons)
	_close()

func open_film() -> void:
	var list := _sheet(Say.pick("Съёмка ударов", "Filming the strikes"))
	_text(list, Say.pick("Ракеты, бомбы и дроны можно увидеть в деле: после удара на карте пойдёт короткий ролик.", "Missiles, bombs and drones can be seen at work: a short clip follows a strike on the map."), 16, PALE)
	_text(list, Say.pick("Ролики снимаются один раз, на вашем компьютере: Defilade разыграет удары на полигоне. На одно время года уходит около пяти минут. Съёмку можно прервать клавишей Esc и продолжить позже в окне «Дальние удары».", "The clips are filmed once, on your computer: Defilade stages the strikes on a training ground. One season takes about five minutes. Esc stops the filming, and it can be continued later from the window \"Long-range strikes\"."), 15, PALE)
	_text(list, Say.pick("Без роликов удары действуют так же.", "The strikes work just the same without the clips."), 14, DIM)
	var h := _h(list, 10)
	_button(h, Say.pick("Снять лето", "Film the summer") if campaign.world.season() != "winter" else Say.pick("Снять зиму", "Film the winter"), _film.bind(1))
	_button(h, Say.pick("Снять лето и зиму", "Film summer and winter"), _film.bind(2))
	_button(h, Say.pick("Не сейчас", "Not now"), _close)

func _shot(list: Control, label: String, weapon: String, target: String) -> void:
	var st = campaign.sim.strikes
	var chk: Dictionary = st.can_strike(player, weapon, target)
	var b := _wide(list, "%s (%s)" % [label, chk["text"]], func():
		var r: Dictionary = st.strike(player, weapon, target)
		if r["ok"]:
			strike_launched.emit(r["entry"])
		_close())
	b.disabled = not chk["ok"]

func open_papers(title: String, text: String) -> void:
	var list := _sheet(title, 860.0)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.selection_enabled = true
	rt.text = text
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(rt)
