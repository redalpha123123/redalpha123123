extends "gc_offensive_menu.gd"
## The navy desk: the player's side of core/gc_sea.gd.
##   left    the four waters: our ships there, the enemy's, who rules them, and orders to move the fleet
##   middle  the navies of the world next to ours, and the shipyards
##   right   our armies at sea, and the last battles between fleets
## Whatever a fleet is made of stays the business of gc_sea: this desk reads strengths only through its functions.

signal show_asked(region: String, army: String)

const MOVES := [[0.1, "Send a tenth of the fleet here"], [0.25, "A quarter"], [1.0, "The whole fleet"]]
const CONVOYS := [[0.3, "Our convoys sail there in safety."], [0.5, "Our convoys meet some danger there."], [0.7, "The way there is dangerous for our convoys."], [1.1, "Most of our convoys would not get through there."]]
const RULE := {"we": "Our side rules these waters", "both": "Both sides fight for these waters", "foe": "The enemy rules these waters", "calm": "No enemy ships here"}

const WATERS_ORDER := ["ATL", "MED", "IND", "PAC"]

func _sea():
	return campaign.sim.sea

func start() -> void:
	resized.connect(_build)
	_build()

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_plate = _panel(self, PLATE, EDGE, 16)
	var s := (size - Vector2(40, 40)).min(Vector2(1480, 960)).max(Vector2(640, 420))
	_plate.size = s
	_plate.custom_minimum_size = s
	_plate.position = ((size - s) * 0.5).floor()
	var box := _v(_plate, 8)
	var head := _h(box, 8)
	_text(head, "NAVY", 22, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	_text(box, _says if _says != "" else _summary(), 15, BLUE if _says != "" else PALE)
	var cols := _h(box, 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in 3:
		_body = VBoxContainer.new()
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.size_flags_stretch_ratio = [1.25, 1.0, 1.0][side]
		cols.add_child(_body)
		tab = "navy%d" % side
		var list := _list()
		match side:
			0:
				var all: Array = _sea().waters(player)
				all.sort_custom(func(a, b): return float(a["share"]) > float(b["share"]) if a["share"] != b["share"] else WATERS_ORDER.find(a["id"]) < WATERS_ORDER.find(b["id"]))
				for x in all:            # where most of our ships are comes first
					_water(list, x)
			1:
				_navies(list)
				_yards(list)
			2:
				_crossing(list)
				_battles(list)

func _n(x: float) -> String:
	return ("%.0f" % x) if x >= 10.0 else ("%.1f" % x).trim_suffix(".0")

func _summary() -> String:
	var sea = _sea()
	if not campaign.world.factions[player]["alive"]:
		if campaign.sim.total.state(player) != "exile":
			return "Our state has no ships and no ports now."
		return "Our government is in exile without land of its own. The ships that got away lie in the ports of our allies and sail under our flag again when the homeland is free."
	if not sea.has_coast(player) and sea.fleet(player) <= 0.0:
		return "Our country has no coast and no fleet."
	var mine: float = sea.fleet(player)
	var friends := 0.0
	var foes := 0.0
	for x in sea.navies(player):
		friends += float(x["strength"]) if x["side"] == "friend" else 0.0
		foes += float(x["strength"]) if x["side"] == "foe" else 0.0
	return "The strength of our fleet is %s. Our allies have %s, our enemies %s. Convoys and landings are safe where our side has more ships than the enemy, and a fleet counts for more off its own coasts." % [_n(mine), _n(friends), _n(foes)]

# ------------------------------------------------------------------ the waters

func _water(list: Control, x: Dictionary) -> void:
	var sea = _sea()
	var v := _v(_panel(list, CARD, EDGE, 10), 5)
	var ink: Color = {"we": GOOD, "both": GOLD, "foe": BAD, "calm": DIM}[x["rule"]]
	var top := _h(v, 8)
	_text(top, x["name"], 17, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(top, RULE[x["rule"]], 14, ink)
	var side: float = float(x["ours"]) + float(x["friends"])
	if side + float(x["foes"]) > 0.0:
		_bar(v, "Our side and the enemy", side / (side + float(x["foes"])), "%s to %s" % [_n(side), _n(float(x["foes"]))], ink if x["rule"] != "calm" else BLUE)
	var here: float = sea.fleet(player) * float(x["share"])
	_text(v, ("%s here, a strength of %s." % ["Our whole fleet is" if float(x["share"]) >= 0.995 else "%d%% of our fleet is" % roundi(100.0 * float(x["share"])), _n(here)] if float(x["ours"]) > 0.0 and here >= 0.05 else "We have no ships here.")
		+ (" " + CONVOYS.filter(func(c): return float(x["danger"]) < c[0])[0][1] if x["rule"] in ["both", "foe"] else ""), 14, PALE)
	var w = campaign.world
	for f in w.factions:             # a surprise at sea that still tells (gc_sea.tide)
		for e in w.factions[f].get("tides", []):
			if w.turn < int(e["until"]) and str(e["water"]) == str(x["id"]) and (f == player or float(x["by"].get(f, 0.0)) > 0.0):
				var much := float(e["mult"])
				_text(v, "%s. %s here for %s until %s." % [str(e["why"]).trim_suffix("."), "Our ships count" if f == player else "The ships of %s count" % campaign.sim.diplomacy.the(f),
					"%s times their strength" % _n(much) if much >= 1.0 else "only %d%% of their strength" % roundi(100.0 * much), campaign.sim.diplomacy.date_of(int(e["until"]))], 13, GOOD if w.allied(player, f) else (BAD if w.at_war(player, f) else DIM))
	for group in [["Allies", func(g): return not w.at_war(player, g) and w.allied(player, g), GOOD], ["Enemies", func(g): return w.at_war(player, g), BAD], ["Neutral", func(g): return not w.at_war(player, g) and not w.allied(player, g), DIM]]:
		var who: Array = x["by"].keys().filter(group[1])
		if who.is_empty():
			continue
		who.sort_custom(func(a, b): return float(x["by"][a]) > float(x["by"][b]))
		var most := 5 if group[0] != "Neutral" else 3
		_text(v, "%s: %s%s" % [group[0], ", ".join(who.slice(0, most).map(func(g): return "%s\u00a0%s" % [_country(g), _n(float(x["by"][g]))])), " and %d more" % (who.size() - most) if who.size() > most else ""], 13, group[2])
	if sea.fleet(player) <= 0.0 or not w.factions[player]["alive"]:
		return
	var row := _flow(v)
	for m in MOVES:
		var b := _button(row, m[1], func():
			sea.move_station(player, x["id"], m[0])
			_do({"text": "The ships have their orders: %d%% of the fleet is now in these waters: %s." % [roundi(100.0 * float(campaign.world.factions[player]["stations"][x["id"]])), x["name"]]}))
		b.custom_minimum_size.y = 26
		b.add_theme_font_size_override("font_size", 13)
		b.disabled = float(x["share"]) >= 0.999
		b.tooltip_text = "The ships are taken from the other waters in proportion."

# ------------------------------------------------------------------ the navies and the yards

func _navies(list: Control) -> void:
	var v := _v(_panel(list, CARD, EDGE, 10), 4)
	_text(v, "The navies of the world", 17, GOLD)
	var all: Array = _sea().navies(player)
	var top := 1.0
	for x in all:
		top = maxf(top, float(x["strength"]))
	var shown: Array = all.slice(0, 8)
	for x in all:                      # our own and every enemy, however small
		if not x in shown and x["side"] in ["own", "foe"] and shown.size() < 14:
			shown.append(x)
	for x in shown:
		_bar(v, _country(x["country"]) + {"own": " (we)", "friend": ", ally", "foe": ", enemy", "other": ""}[x["side"]], float(x["strength"]) / top, _n(float(x["strength"])),
			{"own": BLUE, "friend": GOOD, "foe": BAD, "other": DIM}[x["side"]])

func _yards(list: Control) -> void:
	var sea = _sea()
	var v := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(v, "The shipyards", 17, GOLD)
	if not sea.has_coast(player):
		_text(v, "Our country has no coast and builds no warships." if campaign.world.factions[player]["alive"] else "The shipyards are in the hands of the enemy.", 14, DIM)
		return
	var stock := float(campaign.world.factions[player]["stock"]["supply"])
	var free: float = sea.slips(player)
	_text(v, ("Every week the yards launch a strength of %.2f by themselves." % sea.launches(player) if sea.launches(player) >= 0.005 else "The yards launch nothing by themselves.")
		+ " For supplies they build more: there is room for %.1f now, and room for %.1f comes free every week." % [free, sea.slips_a_week(player)], 14, PALE)
	for x in sea.yard_list(player):
		_text(v, x["name"], 15, GOLD)
		_text(v, "%s Strength %s for %d supplies." % [x["text"], _n(float(x["points"])), int(x["cost"])], 13, DIM)
		var row := _flow(v)
		var most := minf(free, stock / maxf(1.0, float(x["cost"]))) / float(x["points"])
		var sizes := [1.0, 5.0].filter(func(n): return n <= most + 0.001)
		most = floorf(most * 10.0) / 10.0
		if most >= 0.1 and not most in sizes:
			sizes.append(most)
		for n in sizes:
			_button(row, "Build %s for %d supplies" % [("%.1f" % n).trim_suffix(".0"), roundi(n * float(x["cost"]))], func(): _do(sea.order_ships(player, x["id"], n)), GOOD)
		if sizes.is_empty():
			_text(v, "The slips are full." if free < 0.1 else "The depots hold only %d supplies." % int(stock), 13, BAD)

# ------------------------------------------------------------------ at sea

func _crossing(list: Control) -> void:
	var K = campaign.sim.command
	var v := _v(_panel(list, CARD, EDGE, 10), 6)
	_text(v, "Our armies at sea", 17, GOLD)
	var all: Array = _sea().crossing(player)
	if all.is_empty() and not campaign.world.factions[player]["alive"]:
		_text(v, "None. Our soldiers who got away fight under the flags of our allies." if campaign.sim.total.state(player) == "exile" else "None.", 14, DIM)
	elif all.is_empty() and not _sea().has_coast(player):
		_text(v, "None. An army of ours can only sail from a port of our side.", 14, DIM)
	elif all.is_empty():
		_text(v, "None. To ship an army, choose one on a coast and right-click a port of our side on the map. A right click on an enemy coast is a landing.", 14, DIM)
	for a in all:
		var h := _h(v, 8)
		var t := _v(h, 0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(t, "%s, from %s" % [K.title(a), _name(a["region"])], 15, PALE)
		_text(t, K.duty(a)["text"], 13, BLUE)
		var bad := float(a["voyage"]["danger"])
		_text(t, Say.up(_sea().danger_word(bad)) + (". About %s men may be lost" % Say.men(campaign.sim.machines.men_of(a) * _sea().losses(bad)) if _sea().losses(bad) > 0.0 else "") + ".", 13, BAD if bad >= 0.5 else DIM)
		_button(h, "On the map", func():
			_close()
			show_asked.emit(a["region"], a["id"]))
	var soon: Array = campaign.world.armies_of(player).filter(func(a): return str(a.get("goal", {}).get("by", "")) == "sail")
	if not soon.is_empty():
		_text(v, "They embark at the end of this week", 15, GOLD)
		for a in soon:
			_text(v, "%s, from %s to %s, %s" % [K.title(a), _name(a["region"]), _name(a["goal"]["to"]), Say.weeks(int(K.duty(a)["weeks"]))], 14, PALE)

func _battles(list: Control) -> void:
	var v := _v(_panel(list, CARD, EDGE, 10), 6)
	_text(v, "The last battles at sea", 17, GOLD)
	var all: Array = _sea().battles()
	if all.is_empty():
		_text(v, "The fleets have not met yet.", 14, DIM)
	for e in all:
		var won: bool = str(e["faction"]) == player or campaign.world.allied(player, str(e["faction"]))
		var ours: bool = player in [str(e["faction"]), str(e["with"])]
		_text(v, "%s. %s." % [campaign.sim.diplomacy.date_of(int(e["turn"])), str(e["text"])], 14 if ours else 13, (GOOD if won else BAD) if ours else PALE)
