extends "gc_offensive_menu.gd"
## The supply desk: the player's side of core/gc_logistics.gd. A panel beside the living map, not a window over it:
## click regions on the map, the desk shows their way of supply, what is wrong and what can be done.
##   troops  the selected region, armies from the hungriest on, depots, allied aid
##   enemy   the junctions the enemy lives on, with strikes
## Uses the parts (panels, bars, buttons) of the operations headquarters.

signal picked(region: String)
signal showing(country: String)      # whose supply the map shows

const WIDE := 440.0
const Overlay := preload("gc_supply_overlay.gd")

var region := ""

func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	pass

func start(at: String, page := "troops") -> void:
	tab = page
	region = at
	resized.connect(_build)
	_build()

func sync(at: String) -> void:
	region = at
	_build()

func _l():
	return campaign.sim.logistics

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_l().ready()
	_plate = _panel(self, PLATE, EDGE, 12)
	_plate.position = Vector2(8, 34)
	_plate.custom_minimum_size = Vector2(WIDE, size.y - 74)
	_plate.size = _plate.custom_minimum_size
	var box := _v(_plate, 8)
	var head := _h(box, 8)
	_text(head, Tx.t("SUPPLY"), 20, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	var st: Dictionary = campaign.world.factions[player]["stock"]
	_text(box, Say.pick("На складах %s, помещается %s. За неделю приходит %s, войска расходуют %s", "%s supplies in the depots, room for %s. A week brings %s, and the troops use %s.") % [Say.num(float(st["supply"])), Say.num(campaign.sim.store_cap(player)),
		Say.num(campaign.sim.week_supply(player) + maxf(0.0, float(campaign.world.factions[player].get("aid_last", 0.0)))), Say.num(campaign.sim.upkeep(player))], 13, DIM)
	var tabs := _h(box, 6)
	for t in [["troops", Tx.t("Our supply")], ["enemy", Tx.t("The enemy's rear")]]:
		var b := _button(tabs, t[1], func():
			tab = t[0]
			_says = ""
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(tab == t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _says != "":
		_text(box, _says, 14, BLUE)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_body)
	if tab == "enemy":
		_enemy_rear()
	else:
		showing.emit(player)
		_troops()

# ------------------------------------------------------------------ our supply

func _troops() -> void:
	var w = campaign.world
	var L = _l()
	var list := _list()
	if w.regions.has(region) and (w.regions[region]["owner"] == player or not w.armies_in(region, player).is_empty()):
		_region_card(list)
	else:
		_text(list, Tx.t("Click a region of ours on the map to see its supply and to act there."), 13, DIM)
	var aid := float(w.factions[player].get("aid_last", 0.0))
	if aid > 0.5:
		var v := _v(_panel(list, CARD, EDGE, 8), 4)
		_bar(v, Tx.t("Allied aid gets through"), L.aid_share(player), Say.pick("доходит всё", "all of it") if L.aid_share(player) > 0.95 else (Say.pick("по дороге теряется часть", "a part is lost on the way") if L.aid_share(player) > 0.6 else Say.pick("доходит малая часть", "little arrives")), BLUE)
		_text(v, Say.pick("За неделю пришло %s. Едет через: %s", "Last week brought %s supplies. They come through: %s") % [Say.num(aid), ", ".join(L.gateways(player).map(func(x): return _name(x) + (" ✕" if L.cut(x) >= 0.1 else "")))], 12, DIM)
	_text(list, Tx.t("Troops, those with the lowest stores first"), 15, GOLD)
	var armies: Array = w.armies_of(player)
	armies.sort_custom(func(a, b): return _need(a) < _need(b))
	for a in armies:
		var v := _v(_panel(list, CARD, GOLD if a["region"] == region else EDGE, 6), 3)
		var at: String = a["region"]
		var h := _h(v, 6)
		_text(h, "%s, %s" % [campaign.sim.command.title(a), _name(at)], 14, PALE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(h, Tx.t("Show"), func(): picked.emit(at)).custom_minimum_size.y = 22
		var sup := float(a.get("sup", 1.0))
		_bar(v, Tx.t("Stores"), sup, Say.stores(sup) + _trend(a), _ink(sup))
		var why: Array = L.problems(at) if L.army_level(a) < L.ENOUGH and w.regions[at]["owner"] == player else []
		if not why.is_empty():
			_text(v, why[0][2], 12, BAD)

func _ink(x: float) -> Color:
	return GOOD if x >= 0.7 else (GOLD if x >= 0.4 else BAD)

func _need(a: Dictionary) -> float:
	return float(a.get("sup", 1.0)) + _l().share(_l().army_level(a))

func _trend(a: Dictionary) -> String:
	var to: float = _l().share(_l().army_level(a))
	var sup := float(a.get("sup", 1.0))
	return ", falling" if to < sup - 0.02 else (", rising" if to > sup + 0.02 else "")

func _region_card(list: Control) -> void:
	var w = campaign.world
	var L = _l()
	var r: Dictionary = w.regions[region]
	var v := _v(_panel(list, CARD, GOLD, 10), 6)
	_text(v, str(r["name"]), 18, GOLD)
	var way: Array = L.route(region)
	if way.size() > 1:
		_text(v, Tx.t("The way: %s") % _way_words(way), 13, PALE)
		for i in range(1, way.size()):
			if not way[i - 1] in w.regions[way[i]]["neighbors"]:
				var bad: float = campaign.sim.sea.way(player, way[i - 1], way[i])["danger"]
				_text(v, "From %s to %s it goes by ship: %s.%s" % [_name(way[i - 1]), _name(way[i]), campaign.sim.sea.danger_word(bad),
					" More of our warships there would bring more supplies through." if bad >= campaign.sim.sea.SAFE else ""], 13, BLUE if bad < campaign.sim.sea.SAFE else BAD)
	var lv: float = L.level.get(region, 0.0)
	_bar(v, Tx.t("Arrives, of what the troops need"), L.share(lv), Say.stores(L.share(lv)), _ink(L.share(lv)))
	if r["owner"] == player:
		var need: float = L.demand.get(region, 0.0)
		var can: float = L.capacity(region)
		_bar(v, Tx.t("Load on the roads"), need / maxf(can, 1.0), Say.pick("перегружены", "overloaded") if need > can else (Say.pick("почти заполнены", "almost full") if need > can * 0.75 else Say.pick("свободны", "free")), BAD if need > can else GOOD)
	var d: Dictionary = L.depot(region)
	if not d.is_empty():
		_bar(v, Tx.t("Front depot"), float(d["store"]) / L.DEPOT_MAX, Say.stores(float(d["store"]) / L.DEPOT_MAX), GOLD)
	for p in L.problems(region).slice(0, 4):
		var row := _h(v, 6)
		var lab := _text(row, "• " + str(p[2]), 13, BAD)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if p[1] != region:
			_button(row, Tx.t("Show"), func(): picked.emit(p[1]))
	var acts := _flow(v)
	for k in L.ACTIONS:
		var a: Dictionary = L.ACTIONS[k].duplicate()
		a["supply"] = L.cost(k, region)
		_action(acts, a, L.can_act(player, k, region), func(): _do(L.act(player, k, region)))

func _way_words(way: Array) -> String:
	## From the source to the troops; a leg over the sea is named, a broken place is marked.
	var out := ""
	for i in way.size():
		if i > 0:
			out += " → " if way[i - 1] in campaign.world.regions[way[i]]["neighbors"] else ", by sea to "
		out += _name(way[i]) + (" ✕" if _l().cut(way[i]) >= 0.1 else "")
	return out

# ------------------------------------------------------------------ the enemy's rear

func _feeds(x: float) -> String:
	if x >= 0.6:
		return Say.pick("Через этот регион идёт почти всё снабжение их фронта", "Almost all the supplies for their front pass through this region")
	return Say.pick("Через этот узел снабжается значительная часть их фронта", "A considerable part of their front is supplied through this junction") if x >= 0.25 else Say.pick("Отсюда снабжаются несколько частей", "Several units are supplied from here")

func _enemy_rear() -> void:
	var w = campaign.world
	var L = _l()
	var foes: Array = w.enemies_of(player).filter(func(e): return campaign.sim.nation.active(e) and not w.armies_of(e).is_empty())
	foes.sort_custom(func(a, b): return campaign.sim.upkeep(a) > campaign.sim.upkeep(b))
	showing.emit(foes[0] if not foes.is_empty() else player)
	var list := _list()
	if foes.is_empty():
		_text(list, Tx.t("We are at war with no state."), 15, PALE)
		return
	_text(list, Tx.t("%s supplies the front through these regions. If the roads there are destroyed, the armies will run out of supplies in a few weeks.") % _country(foes[0]), 13, DIM)
	var st = campaign.sim.strikes
	for j in L.junctions(player, foes[0]):
		var id: String = j[0]
		var v := _v(_panel(list, CARD, EDGE, 8), 4)
		var h := _h(v, 6)
		_text(h, _name(id), 15, PALE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(h, Tx.t("Show"), func(): picked.emit(id))
		_text(v, Say.pick("%s, %s%s", "%s, %s%s") % [_feeds(float(L.traffic[id]) / maxf(1.0, campaign.sim.upkeep(foes[0]))), Say.roads(int(w.regions[id].get("infra", 3))),
			Say.pick(", движение сорвано", ", the traffic is broken") if L.cut(id) >= 0.05 else ""], 13, DIM)
		var line := _flow(v)
		if campaign.tactical_battles:
			var so = campaign.sim.sortie
			_action(line, so.KINDS["ambush"], so.can(player, "ambush", id), func(): _sortie("ambush", id))
		var why := ""
		var shown := 0
		for k in st.WEAPONS:
			var chk: Dictionary = st.can_strike(player, k, id)
			if not chk["ok"]:
				why = chk["text"]
				continue
			shown += 1
			_button(line, Tx.t(st.WEAPONS[k]["name"]), func():
				var res: Dictionary = st.strike(player, k, id)
				_says = str(res["text"])
				if res["ok"]:
					strike_launched.emit(res["entry"])
				else:
					_build(), BAD).tooltip_text = chk["text"]
		if shown == 0:
			_text(line, why, 12, DIM).autowrap_mode = TextServer.AUTOWRAP_OFF
