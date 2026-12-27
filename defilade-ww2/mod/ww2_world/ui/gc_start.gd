extends "gc_offensive_menu.gd"
## The first screen of the campaign: the language, whose war to lead, how hard it will be.
## Ukraine and Russia have a story and an end of their own; every other country is a sandbox.
## The levels come from core/gc_difficulty.gd.

signal chosen(id: String)
signal language(lang: String)

const ASLEEP := ["IRN", "IRQ", "KAZ", "KWT", "SAU", "ISL"]     # no data for an economy, or no army: nothing to play with
const Difficulty := preload("../core/gc_difficulty.gd")

var choices := []                # [[id, name, colour], ...]
var running := false             # a campaign is under way: it can be continued, and a new one replaces it
var _sure := ""                  # the country whose start waits for a second click
var _sandbox := false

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
	if _sandbox:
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

func _go_text(id: String, label: String) -> String:
	return Say.pick("Текущая кампания будет удалена. Начать новую?", "The current campaign will be deleted. Start a new one?") if _sure == id else label

func _front_page() -> void:
	var low := size.y < 860.0
	var box := _card()
	_plate.custom_minimum_size.x = minf(1040.0, size.x - 40.0)
	var head := _h(box, 8)
	_text(head, Say.pick("Европа, июль 2027", "Europe, July 2027"), 28, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l in [["ru", "Русский"], ["en", "English"]]:
		var b := _button(head, l[1], func():
			language.emit(l[0])
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(Tx.lang == l[0])
	if running:
		_button(head, "✕", _close)
	_text(box, Say.pick("Идёт шестой год войны. Главный союзник Украины прекратил помощь, старые договоры в Европе больше не действуют, и соседние страны готовятся к худшему. Вы управляете страной и её армиями на карте Европы, а важнейшими боями командуете сами на поле боя Defilade.",
		"The war is in its sixth year. Ukraine's main ally has stopped its aid, the old treaties of Europe no longer hold, and the neighbouring countries are preparing for the worst. You run a country and its armies on the map of Europe, and command the most important battles yourself on the battlefield of Defilade."), 15, PALE)
	if running:
		var go := _wide(box, Say.pick("Продолжить кампанию: %s, неделя %d", "Continue the campaign: %s, week %d") % [_country(player), int(campaign.world.turn)], _close, GOLD)
		go.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_levels(box)
	var row := _h(box, 14)
	for x in [["UKR", _leader("UKR"), Say.pick("Украина", "Ukraine"), Say.pick("Оборона страны", "The Defence of the Country"),
				Say.pick("Российские войска занимают часть страны и продолжают наступать. Помощи от главного союзника больше нет, снаряды приходится искать у соседей и делать самим. В парламенте у правительства перевес всего в три голоса.",
					"Russian troops hold part of the country and are still attacking. There is no more aid from the main ally; shells have to be found among the neighbours or made at home. In parliament the government has a majority of only three votes."),
				Say.pick("Вы возглавляете страну. Нужно удержать фронт, сохранить поддержку людей и найти новых союзников.", "You lead the country. You must hold the front, keep the support of the people and find new allies."),
				Say.pick("Возглавить Украину", "Lead Ukraine")],
			["RUS", "valery_gerasimov.jpg", Say.pick("Россия", "Russia"), Say.pick("Генеральный штаб", "The General Staff"),
				Say.pick("Война, которую обещали закончить за несколько дней, продолжается шестой год. Кремль требует новых успехов, командующие фронтами просят людей и снаряды, а деньги на снабжение пропадают по дороге к войскам.",
					"The war that was promised to end within days is in its sixth year. The Kremlin demands new successes, the front commanders ask for men and shells, and the money for supplies disappears on its way to the troops."),
				Say.pick("Вы возглавляете Генеральный штаб: подбираете генералов, распределяете деньги и отвечаете перед Кремлём. Это политическая сатира, все события вымышлены.", "You head the General Staff: you choose the generals, share out the money and answer to the Kremlin. This is a political satire; all events are fictional."),
				Say.pick("Возглавить Генштаб", "Head the General Staff")]]:
		var v := _v(_panel(row, CARD, EDGE, 12), 6)
		v.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := _h(v, 12)
		Look.photo(h, _picture(x[1]), 104.0 if low else 140.0, -2.0).clip = true
		var hv := _v(h, 2)
		hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hv.alignment = BoxContainer.ALIGNMENT_CENTER
		_text(hv, x[2], 24, GOLD)
		_text(hv, x[3], 16, PALE)
		_text(v, x[4], 14, PALE)
		_text(v, x[5], 14, GOOD).size_flags_vertical = Control.SIZE_EXPAND_FILL
		var b := _wide(v, _go_text(x[0], x[6]), _go.bind(x[0]), BAD if _sure == x[0] else GOLD)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size.y = 40
	_wide(_foot, Say.pick("Другая страна", "Another country"), func():
		_sandbox = true
		_sure = ""
		_build()).alignment = HORIZONTAL_ALIGNMENT_CENTER

func _levels(box: Control) -> void:
	var row := _h(box, 6)
	for id in Difficulty.LEVELS:
		var b := _button(row, Difficulty.name_of(id), func():
			Difficulty.chosen = id
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(Difficulty.chosen == id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(box, Difficulty.about(Difficulty.chosen), 14, DIM, true)

func _countries() -> void:
	var box := _card()
	_plate.custom_minimum_size.x = minf(1000.0, size.x - 40.0)
	var head := _h(box, 8)
	_text(head, Say.pick("Выберите страну", "Choose a Country"), 24, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, Say.pick("Назад", "Back"), func():
		_sandbox = false
		_sure = ""
		_build())
	_text(box, Say.pick("За эти страны можно играть свободно, без отдельного сюжета. Вы управляете армией, хозяйством и отношениями с соседями, а события в Европе развиваются своим чередом. Большинство этих стран в начале кампании ни с кем не воюет.",
		"These countries can be played freely, without a story of their own. You run the army, the economy and relations with the neighbours, while events in Europe take their course. Most of these countries begin the campaign at peace."), 14, PALE)
	var grid := GridContainer.new()
	grid.columns = 5 if size.x >= 1100.0 else 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for c in choices:
		if c[0] in ["UKR", "RUS"] or c[0] in ASLEEP:
			continue
		var b := _button(grid, Say.pick("Начать новую?", "Start a new one?") if _sure == c[0] else str(c[1]), _go.bind(c[0]), BAD if _sure == c[0] else PALE)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(150, 30)
		b.clip_text = true
		b.tooltip_text = str(c[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
		img.fill(c[2])
		b.icon = ImageTexture.create_from_image(img)
	if running:
		_text(box, Say.pick("Текущая кампания при этом будет удалена.", "The current campaign will be deleted."), 13, BAD)

func _leader(f: String) -> String:
	var l = campaign.world.factions.get(f, {}).get("leader")
	return Faces.leader(l, f) if l is Dictionary else ""

func _picture(file: String) -> Texture2D:
	var path: String = campaign.photo_path(file)
	return texture.call(path) if texture.is_valid() and path != "" else null

func _unhandled_key_input(event: InputEvent) -> void:
	## Escape leaves only when there is a campaign to go back to.
	if running:
		super(event)
