extends "gc_politics_desk.gd"
## The politics desk of a country with a campaign book (core/gc_home.gd, core/gc_allies.gd): two pages more.
##   courses   the desk as every country has it
##   allies    who helps, what each one wants, trust and its reasons, deals, trips
##   country   weariness, parliament, elections, and what is needed to win

var page := "allies"

func _pages(box: Control) -> void:
	var row := _h(box, 6)
	for p in [["allies", Tx.t("Allies · agreements: %d") % campaign.sim.allies.deals(player).size()], ["country", Tx.t("The country")], ["courses", Tx.t("Courses")]]:
		var b := _button(row, p[1], func():
			page = p[0]
			_says = ""
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(page == p[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 34

func _content(cols: Control) -> void:
	if page == "courses":
		super._content(cols)
		return
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(_body)
	tab = page
	var list := _list()
	if page == "allies":
		_allies(list)
	else:
		_country_page(list)

static func _col(share: float) -> Color:
	return GOOD if share >= 0.6 else (GOLD if share >= 0.35 else BAD)

func _why(box: Control, list: Array, good_up: bool, name: Callable) -> void:
	## Reasons of the last week, the strongest first.
	var ws: Array = list.filter(func(x): return absf(float(x[1])) >= 0.05)
	ws.sort_custom(func(x, y): return absf(float(x[1])) > absf(float(y[1])))
	for x in ws.slice(0, 3):
		_text(box, ("▲  " if float(x[1]) > 0.0 else "▼  ") + name.call(str(x[0])), 13, GOOD if (float(x[1]) > 0.0) == good_up else BAD)

# ------------------------------------------------------------------ allies

func _allies(list: Control) -> void:
	var A = campaign.sim.allies
	var grid := GridContainer.new()
	grid.columns = 2 if size.x < 1200.0 else 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for a in A.of(player):
		_ally(grid, a)

func _ally(grid: Control, a: String) -> void:
	var A = campaign.sim.allies
	var st: Dictionary = A.of(player)[a]
	var t := float(st["trust"])
	var card := _panel(grid, CARD, EDGE, 10)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := _v(card, 4)
	v.custom_minimum_size.x = 250
	var top := _h(v, 10)
	var l: Dictionary = campaign.world.factions[a].get("leader", {}) if campaign.world.factions[a].get("leader") is Dictionary else {}
	var file: String = Faces.leader(l, a)
	var ph := Look.photo(top, texture.call(campaign.photo_path(file)) if texture.is_valid() and file != "" else null, 104.0, float(absi(hash(a)) % 5 - 2))
	ph.mood = "cold" if t < A.COLD + 10.0 else ""
	var tv := _v(top, 2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(tv, _country(a), 18, GOLD)
	if not l.is_empty() and str(l.get("name", "")) not in ["", "<null>"]:
		_text(tv, _gname(l), 13, DIM)
	_text(tv, Tx.t(str(A.book.get(a, {}).get("wants", ""))), 13, PALE)
	_bar(v, Say.pick("Отношения", "Relations"), t / 100.0, Say.ally(t), _col(t / 100.0))
	var g: float = A.gives(player, a)
	_text(v, Say.pick("Каждую неделю присылают припасов: %.0f", "Supplies sent every week: %.0f") % g if g > 0.0 else Tx.t("Sends nothing"), 13, GOOD if g > 0.0 else BAD)
	if g > 0.0 and not campaign.world.enemies_of(a).is_empty():
		_text(v, Tx.t("There is unrest in that country, so the aid is halved"), 12, DIM)
	for k in A.book.get(a, {}).get("gift", {}):
		var x := float(A.book[a]["gift"][k])
		if t >= A.WARM:
			_fx(v, k, x)
		else:
			_text(v, Say.pick("При более близких отношениях добавят: %s.", "With closer relations they would add: %s.") % Say.fx(k, x).to_lower(), 13, DIM)
	_why(v, st.get("shown", {}).get("why", []), true, func(k): return A.why_text(k))
	if not st["deal"].is_empty():
		var d: Dictionary = st["deal"]
		_text(v, Tx.t("Deal: %s. Weeks left: %d.") % [A.terms(player, d), maxi(0, int(d["due"]) - campaign.world.turn)], 13, BLUE)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	var row := _h(v, 6)
	for p in [["Pay a visit", false], ["Ask for help", true]]:
		var chk: Dictionary = A.can_trip(player, a, p[1])
		var b := _button(row, Tx.t(p[0]), func(): _do(A.trip(player, a, p[1])))
		b.disabled = not chk["ok"]
		b.tooltip_text = chk["text"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var say: Dictionary = A.can_trip(player, a, false)
	_text(v, say["text"], 11, DIM)

# ------------------------------------------------------------------ the country

func _country_page(list: Control) -> void:
	var H = campaign.sim.home
	var h: Dictionary = H.of(player)
	var o = campaign.sim.outcome
	var a: Dictionary = o.aim(player)
	var row := _h(list, 12)
	var left := _v(row, 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right := _v(row, 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(_panel(left, CARD, EDGE, 10), 5)
	_text(v, Tx.t("War weariness"), 16, GOLD)
	var tired := float(h["weary"])
	_bar(v, Say.pick("Страна", "The country"), tired / 100.0, Say.weary(tired), BAD if tired >= 55.0 else (GOLD if tired >= H.TIRED else GOOD))
	_text(v, Say.pick("Потери на фронте и долгая служба усиливают усталость от войны. Освобождение городов и возвращение солдат домой её уменьшают.", "Losses at the front and long service add to war weariness. The liberation of cities and the return of soldiers home reduce it."), 13, DIM)
	var fx: Dictionary = H.effects(player)
	for k in fx:
		_fx(v, k, float(fx[k]))
	_why(v, h.get("week", []), false, func(k): return H.why_text(k))
	_step(v, Tx.t("Send the longest serving home"), H.can_rest(player), func(): return H.rest(player))
	v = _v(_panel(left, CARD, EDGE, 10), 5)
	_text(v, Tx.t("Parliament"), 16, GOLD)
	var m := float(h["majority"])
	_bar(v, Tx.t("Votes for the government"), m / 100.0, Say.house(m), GOOD if m >= H.VOTES else BAD)
	_text(v, Say.pick("Парламент голосует за продление военного положения, призыв и ограничения для прессы. Без большинства правительству остаётся действовать указом.", "Parliament votes on extending martial law, on conscription and on restrictions for the press. Without a majority the government can only act by decree."), 12, DIM)
	_text(v, Say.pick("Прогноз на ближайшие недели: %s.", "Forecast for the coming weeks: %s.") % Say.house(H.majority_target(player)), 13, PALE)
	if not H.voting(player):
		_text(v, Say.pick("Военное положение голосуют через %s.", "Martial law is voted on in %s.") % Say.over(maxi(0, int(h["next"]) - campaign.world.turn)) + (Say.pick(" Его уже продлевали несколько раз, и противников решения становится больше.", " It has already been extended several times, and opposition to it is growing.") if int(h["delays"]) >= 2 else ""), 13, PALE)
	_step(v, Tx.t("Make a bargain with the factions"), H.can_talk(player), func(): return H.talk(player))
	v = _v(_panel(right, CARD, EDGE, 10), 5)
	_text(v, Tx.t("Stand"), 16, GOLD)
	if a.has("need"):
		_bar(v, Say.pick("Ключевые города", "Key towns"), float(o.have(player)) / maxf(1.0, float(a["need"])), Say.pick("у нас %d из %d", "ours %d of %d") % [o.have(player), int(a["need"])], GOLD)
	var s := float(campaign.world.factions[player]["stability"])
	var hold := int(a.get("hold", 0))
	_bar(v, Say.pick("Страна", "The country"), s / 100.0, Say.steady(s), GOOD if s >= hold else BAD)
	_text(v, Say.pick("Победы, которые вы одержали сами, и освобождение городов укрепляют доверие к правительству.", "Victories you win yourself and the liberation of cities strengthen trust in the government."), 13, GOOD)
	_text(v, Say.pick("Страна продолжает обороняться. Правительство, парламент и железные дороги работают.%s", "The country goes on defending itself. The government, parliament and railways are working.%s") % (Say.pick(" Одно правительство уже ушло в отставку. Новый кризис может оставить страну без руководства.", " One government has already resigned. Another crisis could leave the country without leadership.") if o.falls_left(player) <= 1 else ""), 13, DIM)
	v = _v(_panel(right, CARD, EDGE, 10), 5)
	_text(v, Tx.t("Elections"), 16, GOLD)
	var f: float = H.forecast(player)
	_bar(v, Tx.t("The polls today"), f / 100.0, Say.polls(f), GOOD if f >= 50.0 + H.SURPRISE else (GOLD if f >= 50.0 - H.SURPRISE else BAD))
	_text(v, Say.pick("Победа на выборах укрепит правительство и улучшит отношения с союзниками. При поражении к власти придёт новое правительство и изменит нынешний курс.", "Winning the election will strengthen the government and improve relations with the allies. If you lose, a new government will come to power and change the present policy."), 13, DIM)
	_step(v, Tx.t("Call elections"), H.can_call(player), func(): return H.call_election(player))
	_speak(_v(_panel(right, CARD, EDGE, 10), 6))

func _step(v: Control, name: String, chk: Dictionary, act: Callable) -> void:
	var b := _button(v, name, func(): _do(act.call()))
	b.disabled = not chk["ok"]
	_text(v, chk["text"], 12, DIM)
