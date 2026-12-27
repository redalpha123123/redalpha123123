extends "gc_offensive_menu.gd"
## The targets along the front: what a raiding party can take out this week, region by region, with what each of them would change on the map
## (core/gc_sortie.gd board, core/gc_raids.gd), and the airfields that are out of action. A panel beside the living map, like the supply desk.

signal picked(region: String)

const WIDE := 440.0
const Raids := preload("../core/gc_raids.gd")
const Airfields := preload("../core/gc_airfields.gd")
const MOST := 14                # regions in the list; a selected one always comes first

const WAIT := ["Сначала решите сражения этой недели.", "First settle the battles of this week."]

var region := ""

func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	pass

func start(at: String) -> void:
	tab = "targets"
	region = at
	resized.connect(_build)
	_build()

func sync(at: String) -> void:
	region = at
	_build()

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var so = campaign.sim.sortie
	_plate = _panel(self, PLATE, EDGE, 12)
	_plate.position = Vector2(8, 34)
	_plate.custom_minimum_size = Vector2(WIDE, size.y - 74)
	_plate.size = _plate.custom_minimum_size
	var box := _v(_plate, 8)
	var head := _h(box, 8)
	_text(head, Say.pick("ЦЕЛИ", "TARGETS"), 20, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	var busy: bool = campaign.phase != campaign.Phase.ORDERS
	var used: bool = int(campaign.world.factions[player].get("sortie_t", -1)) == campaign.world.turn
	_text(box, Say.pick("Раз в неделю группа может пройти к ним в тыл и уничтожить одну цель. Вы ведёте её сами или поручаете командиру.", "Once a week a party can slip behind their line and take out one target. You lead it yourself or leave it to a commander.")
		+ (Say.pick(" Вылазка на эту неделю уже потрачена.", " This week's raid is used up.") if used else ""), 13, BLUE if used else DIM)
	if busy:
		_text(box, Say.pick(WAIT[0], WAIT[1]), 14, BLUE)
	if _says != "":
		_text(box, _says, 14, BLUE)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_body)
	var list := _list()
	var board: Array = so.board(player)
	var here: Array = board.filter(func(x): return x["region"] == region)
	for x in (here + board.filter(func(y): return y["region"] != region)).slice(0, MOST):
		_region(list, x["region"], x["kinds"])
	if board.is_empty():
		_text(list, Say.pick("Рядом с нашими войсками нет целей. Подведите армию к линии фронта.", "There is nothing to hit next to our troops. Move an army up to the front line."), 14, PALE)
	elif board.size() > MOST:
		_text(list, Say.pick("Ещё регионов с целями: %d. Выберите регион на карте, и он будет первым.", "More regions with targets: %d. Select one on the map and it comes first.") % (board.size() - MOST), 13, DIM)
	_airfields(list)

func _region(list: Control, id: String, kinds: Array) -> void:
	var w = campaign.world
	var so = campaign.sim.sortie
	var v := _v(_panel(list, CARD, GOLD if id == region else EDGE, 8), 4)
	var h := _h(v, 6)
	_text(h, "%s, %s" % [_name(id), _country(w.regions[id]["owner"])], 15, PALE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(h, Tx.t("Show"), func(): picked.emit(id)).custom_minimum_size.y = 24
	_text(v, _seen(id, kinds), 13, DIM)
	var line := _flow(v)
	for k in kinds:
		_action(line, so.KINDS[k], so.can(player, k, id) if campaign.phase == campaign.Phase.ORDERS else {"ok": false, "text": Say.pick(WAIT[0], WAIT[1])}, func(): _sortie(k, id))

func _seen(id: String, kinds: Array) -> String:
	## What is known about the targets there; numbers of machines only roughly, as reconnaissance would tell them.
	var ids: Array = campaign.world.armies_in(id).filter(func(a): return campaign.world.at_war(player, a["faction"])).map(func(a): return a["id"])
	var out := []
	if "outpost" in kinds:
		out.append(Say.pick("передовые посты перед их траншеями", "outposts in front of their trenches"))
	if "battery" in kinds:
		out.append(Say.pick("орудий около %d", "about %d guns") % _about(campaign.sim.machines.count(ids, "artillery")))
	if "tanks" in kinds:
		out.append(Say.pick("танков около %d", "about %d tanks") % _about(campaign.sim.machines.count(ids, "tank")))
	if "airfield" in kinds:
		out.append(Airfields.title(campaign.world, id))
	return Say.up(", ".join(out))

static func _about(n: int) -> int:
	return maxi(5, roundi(n / 10.0) * 10)

func _airfields(list: Control) -> void:
	var w = campaign.world
	var rows := []
	for e in [player] + w.enemies_of(player):
		for id in Airfields.lost(w, e):
			rows.append([e, id])
	if rows.is_empty():
		return
	_text(list, Say.pick("Аэродромы, которые не работают", "Airfields out of action"), 15, GOLD)
	for x in rows:
		_text(list, "·  " + Say.pick("%s (%s): недель до ремонта %d", "%s (%s): weeks until it is repaired: %d") % [Say.up(Airfields.title(w, x[1])) + ", " + _name(x[1]), _country(x[0]), Airfields.weeks_left(w, x[1])], 13, BAD if x[0] == player else GOOD)
