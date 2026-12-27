extends "gc_offensive_menu.gd"
## The first screen of the campaign: 1 September 1939, whose war to lead, how hard it will be.
## Nine countries stand on the front page with a word on where they are; every other country that is alive on that day is one page further.
## The levels come from core/gc_difficulty.gd.

signal chosen(id: String)

const Difficulty := preload("../core/gc_difficulty.gd")
## country -> [the words on its button, where it stands on the first day]
const FRONT_PAGE := {
	"DEU": ["Lead Germany", "The army has crossed the Polish border. The frontier with France is thinly held meanwhile, and the stocks of oil and steel are enough for a short war only."],
	"GBR": ["Lead the United Kingdom", "Britain is at war for Poland's sake. The Royal Navy commands the sea, but the army is small, and the Empire has to be defended on every continent."],
	"SOV": ["Lead the Soviet Union", "The pact with Berlin buys time and half of Poland. The Red Army is the largest in the world, but many of its officers are new to their posts."],
	"USA": ["Lead the United States", "Two oceans and the neutrality laws keep the war away. The factories are the largest in the world, the army is smaller than that of many European countries."],
	"JPN": ["Lead Japan", "The third year of the war in China brings victories, but no end. Oil and rubber have to come across the sea, from colonies whose owners are busy in Europe."],
	"FRA": ["Lead France", "A large army stands behind the Maginot Line. While the Germans are fighting in Poland the western front is quiet, and that will not last."],
	"ITA": ["Lead Italy", "Rome is allied with Berlin but has not entered the war. The army is tired from Ethiopia and Spain, and the colonies in Africa can only be reached by sea."],
	"POL": ["Lead Poland", "German tanks are coming from three sides, and the allies are far away. No other country has a harder start: every week that Warsaw holds is a success."],
	"CHI": ["Lead China", "The coast and the great cities are lost, the government works from Chungking. The army is large but short of guns, and has to hold out until Japan has other enemies."]}
## The other countries by the part of the world they lie in; whoever is not named here comes under the last heading.
const PARTS := [
	["Europe", ["ALB", "BEL", "BGR", "CHE", "CZE", "DNK", "ESP", "EST", "FIN", "GRC", "HUN", "IRL", "ISL", "LTU", "LUX", "LVA", "NLD", "NOR", "PRT", "ROU", "SVK", "SWE", "VIC", "YUG"]],
	["Asia and the Pacific", ["AFG", "AUS", "BTN", "CCP", "IND", "KOR", "MAN", "MEN", "MNG", "NPL", "NZL", "SIK", "THA", "TIB"]],
	["The Middle East and Africa", ["EGY", "ETH", "IRN", "IRQ", "LBR", "SAU", "TUR", "YEM", "ZAF"]],
	["The Americas", []]]

var choices := []                # [[id, name, colour], ...]
var running := false             # a campaign is under way: it can be continued, and a new one replaces it
var _sure := ""                  # the country whose start waits for a second click
var _others := false             # the page with the other countries

func begin(countries: Array, under_way: bool) -> void:
	choices = countries
	running = under_way
	resized.connect(_build)
	_build()

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if _others:
		_countries()
	else:
		_front_page()

func _go(id: String) -> void:
	## A new campaign erases the one under way: that takes a second click.
	if running and _sure != id:
		_sure = id
		_build()
		return
	_close()          # first: the screen forgets this window, then opens the story of the new campaign
	chosen.emit(id)

func _front_page() -> void:
	var low := size.y < 860.0
	var box := _card()
	_plate.custom_minimum_size.x = minf(1280.0, size.x - 32.0)
	var head := _h(box, 8)
	_text(head, "1 September 1939", 24 if low else 30, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if running:
		_button(head, "✕", _close)
	_text(box, "German troops have crossed the Polish border at dawn, and Britain and France are going to war with Germany. In China the war with Japan is in its third year. The Soviet Union, the United States and most other countries still stand aside. You lead one country through the war, week by week, and command its most important battles yourself on the battlefield of Defilade.",
		13 if low else 15, PALE)
	if running:
		var go := _wide(box, "Continue the campaign: %s, week %d" % [_country(player), int(campaign.world.turn)], _close, GOLD)
		go.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if low:                          # a small window: both switches on one line, both sentences under it
		var both := _h(box, 24)
		for v in [_v(both, 2), _v(both, 2)]:
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_levels(both.get_child(0), low)
		_course(both.get_child(1), low)
	else:
		_levels(box)
		_course(box)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8 if low else 12)
	grid.add_theme_constant_override("v_separation", 6 if low else 10)
	box.add_child(grid)
	for id in FRONT_PAGE:
		var here: Array = choices.filter(func(c): return c[0] == id)
		if not here.is_empty():
			_featured(grid, here[0], low)
	_wide(_foot, "Lead another country", func():
		_others = true
		_sure = ""
		_build()).alignment = HORIZONTAL_ALIGNMENT_CENTER

func _featured(grid: Control, c: Array, low: bool) -> void:
	## One of the nine: its colour on the map, its name, its side and where it stands.
	var v := _v(_panel(grid, CARD, EDGE, 8 if low else 12), 4 if low else 6)
	v.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := _h(v, 8)
	_chip(h, c[2], 18)
	_text(h, str(c[1]), 18 if low else 21, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := _side(c[0])
	if side != "":
		_text(h, side, 13, DIM)
	_text(v, FRONT_PAGE[c[0]][1], 13 if low else 14, PALE).size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sure: bool = _sure == c[0]
	var b := _wide(v, "The current campaign will be deleted. Start a new one?" if sure else FRONT_PAGE[c[0]][0], _go.bind(c[0]), BAD if sure else GOLD)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.clip_text = true
	b.custom_minimum_size.y = 28 if low else 38

func _side(id: String) -> String:
	## The bloc a country begins in, "" for a neutral one and for the United States, whose bloc has their own name.
	for a in campaign.world.factions.get(id, {}).get("info", {}).get("alliances", []):
		if id != "USA":
			return str(campaign.sim.total.name_of(str(a)))
	return ""

func _chip(parent: Control, col: Color, px: int) -> void:
	var t := TextureRect.new()
	t.texture = _swatch(col, px)
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	parent.add_child(t)

func _swatch(col: Color, px: int) -> Texture2D:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(col.darkened(0.45))
	img.fill_rect(Rect2i(1, 1, px - 2, px - 2), col)
	return ImageTexture.create_from_image(img)

func _levels(box: Control, low := false) -> void:
	var row := _h(box, 6)
	for id in Difficulty.LEVELS:
		var b := _button(row, Difficulty.name_of(id), func():
			Difficulty.chosen = id
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(Difficulty.chosen == id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if low:
			b.custom_minimum_size.y = 26
	_text(box, Difficulty.about(Difficulty.chosen), 13 if low else 14, DIM, true)

func _course(box: Control, low := false) -> void:
	## Whether the war of the others follows the real one (core/gc_total.gd COURSE).
	var row := _h(box, 6)
	_text(row, "Course of the war", 14 if low else 15, GOLD).custom_minimum_size.x = 150
	for x in [["Close to history", false], ["Free", true]]:
		var b := _button(row, x[0], func():
			Difficulty.free_war = x[1]
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(Difficulty.free_war == x[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if low:
			b.custom_minimum_size.y = 26
	_text(box, Difficulty.course_about(), 13 if low else 14, DIM, true)

func _countries() -> void:
	var box := _card()
	_plate.custom_minimum_size.x = minf(1260.0, size.x - 32.0)
	var head := _h(box, 8)
	_text(head, "Choose a Country", 24, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "Back", func():
		_others = false
		_sure = ""
		_build())
	_text(box, "Every country can be played with the same rules: you run its army, its economy and its relations with the neighbours, while the war takes its course around it. Most of these countries begin at peace. Some of them will not be left alone for long.", 14, PALE)
	var left: Array = choices.filter(func(c): return not FRONT_PAGE.has(c[0]))
	for part in PARTS:
		var here: Array = left.filter(func(c): return part[1].is_empty() or c[0] in part[1])
		if here.is_empty():
			continue
		left = left.filter(func(c): return not c in here)
		_text(box, part[0], 15, GOLD)
		var grid := GridContainer.new()
		grid.columns = 6 if size.x >= 1100.0 else 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 4)
		box.add_child(grid)
		for c in here:
			var b := _button(grid, "Start a new one?" if _sure == c[0] else str(c[1]), _go.bind(c[0]), BAD if _sure == c[0] else PALE)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(150, 28)
			b.clip_text = true
			b.tooltip_text = _about(c[0], str(c[1]))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.icon = _swatch(c[2], 14)
	if running:
		_text(box, "The current campaign will be deleted.", 13, BAD)

func _about(id: String, name: String) -> String:
	var info: Dictionary = campaign.world.factions.get(id, {}).get("info", {})
	var who := str(info.get("head_of_state", {}).get("name_en", ""))
	var side := _side(id)
	return "\n".join([name, "%s: %s" % [str(info.get("leader_title", "Leader")), who] if who != "" else "", "Sides with %s" % side if side != "" else "Neutral"].filter(func(x): return x != ""))

func _unhandled_key_input(event: InputEvent) -> void:
	## Escape leaves only when there is a campaign to go back to.
	if running:
		super(event)
