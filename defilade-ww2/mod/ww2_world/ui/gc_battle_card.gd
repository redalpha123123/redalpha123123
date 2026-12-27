extends "gc_offensive_menu.gd"
## The cards around a battle played in Defilade: the forces, the odds and the stakes before it, what it decided after it.

signal fight(region: String)


func open_battle(b: Dictionary, waiting: int) -> void:
	if b.has("sortie"):
		_open_sortie(b)
		return
	var sd = campaign.sim.showdown
	var v: Dictionary = sd.view(b, player)
	var region: String = b["region"]
	var box := _card()
	_plate.custom_minimum_size.x = 820
	_text(box, (Tx.t("Battle for %s: we attack") if v["attack"] else Tx.t("Battle for %s: we hold")) % _name(region), 24, GOLD, true)
	var under: Array = []
	if not v["op"].is_empty() and v["attack"]:
		under.append(Tx.t("Operation “%s”") % Tx.t(v["op"]["name"]))
	under.append(Tx.t(str(campaign.world.regions[region]["terrain"])))
	under.append(Tx.t(str(campaign.sim.weather.KINDS.get(v["weather"], {}).get("name", v["weather"]))))
	if waiting > 1:
		under.append(Tx.t("battles this week: %d") % waiting)
	_text(box, Say.up(" · ".join(under)), 14, DIM, true)
	var row := _h(box, 16)
	_side(row, player, v["ours"], v["have"][0], GOOD)
	_side(row, v["enemy"], v["theirs"], v["have"][1], BAD, v["battle"].get("enemy", {}))
	var aims := VBoxContainer.new()         # the other targets: who is sent decides whether there is a forward post among them
	aims.add_theme_constant_override("separation", 2)
	var write_aims := func():
		for c in aims.get_children():
			aims.remove_child(c)
			c.queue_free()
		var list: Array = b["order"].get("field", {}).get("targets", [])
		if not list.is_empty():
			_text(aims, Say.pick("Другие цели на поле", "Other targets on the field"), 14, GOLD)
		for x in list:
			_text(aims, "◎  " + str(x["name"]) + ": " + Targets.task(str(x["kind"]), bool(v["attack"])), 13, PALE)
	_pick(box, b, v, write_aims)
	_bar(box, Tx.t("Chances of success"), v["odds"], Say.odds(float(v["odds"])), GOOD if float(v["odds"]) >= 0.55 else (GOLD if float(v["odds"]) >= 0.4 else BAD))
	var st: Dictionary = campaign.world.factions[player]["stock"]
	_text(box, Say.pick("Припасы на месте: %s. В тылу в запасе людей %s, припасов %s.", "Supplies on the spot: %s. In reserve: %s men and %s supplies.") % [Say.stores(float(v["have"][0]["sup"])), Say.men(st["manpower"]), Say.num(st["supply"])], 13, BLUE, true)
	var cols := _h(box, 16)
	var a := _v(cols, 2)
	a.custom_minimum_size.x = 392
	_text(a, Tx.t("What waits on the field"), 14, GOLD)
	for x in sd.field_lines(b, player):
		_text(a, ("+  " if x[0] > 0 else ("−  " if x[0] < 0 else "·  ")) + str(x[1]), 13, GOOD if x[0] > 0 else (BAD if x[0] < 0 else DIM))
	var s := _v(cols, 2)
	s.custom_minimum_size.x = 376
	_text(s, Tx.t("What is at stake"), 14, GOLD)
	for x in v["stakes"]:
		_text(s, "·  " + str(x), 13, PALE)
	s.add_child(aims)
	write_aims.call()
	_wide(_foot, Say.pick("Командовать боем самому. Решительную победу можно одержать только так.", "Command the battle yourself. A decisive victory is possible only this way."), func():
		fight.emit(region)
		_close(), GOLD)
	if not v["attack"]:
		_wide(_foot, Say.pick("Прикрыть отход: задержать противника на четыре минуты, пока армия отступает", "Cover the withdrawal: hold the enemy for four minutes while the army pulls back"), func():
			campaign.order_delay(region)
			fight.emit(region)
			_close())
	_wide(_foot, Say.pick("Поручить бой командиру на месте.", "Leave the battle to the commander on the spot."), func(): _settle(region, "commander"))
	_wide(_foot, (Say.pick("Отменить атаку. Небольшие потери всё равно будут, позиция останется у противника.", "Call off the attack. There will still be some losses, and the enemy will keep the position.") if v["attack"] else Say.pick("Отойти на вторую линию. Почти все солдаты уцелеют, противник займёт передовые траншеи.", "Fall back to the second line. Almost all the soldiers will survive, and the enemy will take the forward trenches.") if b.get("local", false) else Say.pick("Отступить. Почти все солдаты уцелеют, регион займёт противник.", "Withdraw. Almost all the soldiers will survive, and the enemy will occupy the region.")),
		func(): _settle(region, "withdraw"))
	_wide(_foot, Tx.t("Look at the map first"), _close, DIM)

func _open_sortie(b: Dictionary) -> void:
	var k: Dictionary = campaign.sim.sortie.KINDS[b["sortie"]]
	var region: String = b["region"]
	var box := _card()
	_text(box, Tx.t(k["title"]) % _name(region), 24, GOLD, true)
	_text(box, Tx.t(k["text"]), 14, DIM, true)
	for x in [["Our party", b["order"]["player"], GOOD], ["What we expect there", b["order"]["enemy"] + b["order"].get("prize", []), BAD]]:
		_text(box, Tx.t(x[0]), 15, x[2])
		_text(box, _squads(x[1]), 14, PALE)
	_text(box, Tx.t("What is at stake"), 15, GOLD)
	_text(box, "·  " + Tx.t(k["stake"]), 14, PALE)
	_text(box, "·  " + Say.pick("При неудаче не вернётся только сама группа", "If it fails, only the party will not come back"), 14, PALE)
	_wide(_foot, Say.pick("Повести группу самому", "Lead the party yourself"), func():
		fight.emit(region)
		_close(), GOLD)
	_wide(_foot, Say.pick("Поручить командиру: шансы равны, результат будет вдвое меньше", "Leave it to the commander: the chances are even, and the effect will be half as great"), func(): _settle(region, "commander"))
	_wide(_foot, Say.pick("Отменить: припасы вернутся, но другой вылазки на этой неделе не будет", "Call it off: the supply comes back, but there is no other raid this week"), func(): _settle(region, "withdraw"), DIM)

static func _squads(list: Array) -> String:
	## "riflemen (5), anti-tank squads": the same squads are named once.
	var n := {}
	for u in list:
		n[u] = int(n.get(u, 0)) + 1
	return ", ".join(n.keys().map(func(u): return Tx.t(u) + (" (%d)" % n[u] if n[u] > 1 else "")))

func _settle(region: String, how: String) -> void:
	campaign.settle(region, how)
	changed.emit()
	_close()

func _bill(box: Control, x: Dictionary, counted := {}, raid := false) -> void:
	## Every man and vehicle lost on the field is missing on the map; what it takes to make the losses good.
	## raid: a party of single soldiers, counted one by one; everything else is counted in the size of the map (gc_say.men).
	_text(box, Tx.t("The bill"), 15, GOLD)
	for s in [["ours", "Lost: %s", BAD], ["theirs", "The enemy lost: %s", GOOD]]:
		if not counted.is_empty():
			break        # the lines above have told it already
		var parts := [Tx.t("%s men") % Say.men(float(x[s[0]]["men"]))]
		for k in ["tank", "ifv", "artillery"]:
			if float(x[s[0]][k]) >= 1.0:
				parts.append(Say.many(k, x[s[0]][k]))
		_text(box, "·  " + Tx.t(s[1]) % ", ".join(parts), 14, s[2])
	if int(counted.get("wounded", 0)) > 0:
		_text(box, "·  " + Tx.one(Say.pick("Раненые вернутся в запас через %d недель: %s", "Wounded men who return to the reserve in %d weeks: %s") % [Machines.HEAL_WEEKS, str(int(counted["wounded"])) if raid else Say.men(counted["wounded"])]), 14, PALE)
	var left := [Say.pick("людей %s", "%s men") % Say.men(x["left"]["men"])]
	for k in ["tank", "ifv", "artillery"]:
		if float(x["ours"][k]) + float(x["left"][k]) >= 1.0:
			left.append(Say.many(k, x["left"][k]))
	_text(box, "·  " + Say.pick("В армии осталось: %s", "The army has left: %s") % ", ".join(left), 14, PALE)
	_text(box, "·  " + Say.pick("Припасы армии: было %s, стало %s", "The army's supplies: %s before, %s now") % [Say.stores(float(x["sup"][0])), Say.stores(float(x["sup"][1]))], 14, PALE)
	var spent: Dictionary = x.get("spent", {})
	if not spent.is_empty():
		_text(box, "·  " + Say.pick("На подкрепления, укрепления и удары ушло припасов %s", "Reinforcements, field works and strikes took %s supplies") % Say.num(spent["supply"])
			+ (Say.pick(", ударов с воздуха: %d", ", air strikes: %d") % int(spent["strikes"]) if int(spent["strikes"]) > 0 else ""), 14, PALE)
	if raid:
		return
	_text(box, "·  " + Say.pick("Чтобы восполнить потери, нужно людей %s и припасов %s. В тылу есть %s и %s.", "%s men and %s supplies would make the losses good. The rear has %s men and %s supplies.") % [Say.men(ceilf(float(x["need"]["manpower"]))), Say.num(ceilf(float(x["need"]["supply"]))),
		Say.men(x["pool"]["manpower"]), Say.num(x["pool"]["supply"])], 14, PALE if float(x["pool"]["manpower"]) >= float(x["need"]["manpower"]) else BAD)

const Machines := preload("../core/gc_machines.gd")
const Targets := preload("../core/gc_targets.gd")

func _cars(x: Dictionary) -> String:
	var out := ""
	for k in ["tank", "ifv", "artillery"]:
		if int(x.get(k, 0)) > 0:
			out += ", " + Say.many(k, x[k])
	return out

func _burnt(x: Dictionary) -> String:
	var cars := _cars(x)
	return Say.pick("; сгорело", "; burnt") + cars.replace(",", "") if cars.count(",") == 1 else (Say.pick("; сгорело: ", "; burnt: ") + cars.substr(2) if cars != "" else "")

func _caught(x: Dictionary, big := false) -> String:
	return Say.pick(", сдались %s", ", surrendered %s") % (Say.men(x["caught"]) if big else str(int(x["caught"]))) if int(x.get("caught", 0)) > 0 else ""

func _whole(x: Dictionary, big := false) -> Array:
	## big: a battle in the size of the map; a raid is counted man for man.
	var out := [int(x["came"]), int(x["dead"]), int(x["wounded"]), int(x["came"]) - int(x["dead"]) - int(x["wounded"]) - int(x.get("caught", 0))]
	return (out.map(func(n): return Say.men(n)) if big else out) + [_caught(x, big) + _burnt(x.get("machines", {}))]

const SHORT := {"at": "Anti-tank", "ifv": "Carriers"}       # names that do not fit beside the buttons
const ARMS := ["rifles", "mg", "at", "recon", "mortar", "tank", "ifv", "artillery"]

func _pick(box: Control, b: Dictionary, v: Dictionary, then := Callable()) -> void:
	## The player says who goes: real men and machines out of those who are there. Whoever does not come back is missing from the army.
	## then: called after every change.
	var side := "attacker" if v["attack"] else "defender"
	var room: Dictionary = campaign.bridge.room(b, side)
	var have: Dictionary = room["have"]
	var most: Dictionary = room["most"]
	var State = campaign.bridge.State
	var who: Dictionary = b["order"]["force"]["player"].duplicate()
	var head := _text(box, "", 15, GOLD)
	var under := _text(box, "", 13, DIM)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	var show := {}
	var write := func():
		var all: Dictionary = b["order"]["battle"]["player"]
		head.text = Say.pick("Кого послать. В сражение идёт: людей %s%s", "Whom to send. To the battle go %s men%s") % [Say.men(all["people"]), _cars(all)]
		under.text = Say.pick("На вашем участке солдаты считаются по одному: людей %d%s. Остальные бьются рядом, доля потерь у них та же. На участок помещается до %d человек.", "On your own sector every soldier is counted one by one: %d men%s. The rest fight next to you and lose the same share. Up to %d men fit on the sector.") % [State.men_in(who), _cars(who), int(most["men"])]
		for k in show:
			var per: int = Machines.men_in(k) if State.SQUAD.has(k) else int(Machines.SCALE[k])
			var there: int = int(have.get(k, 0)) * per if State.SQUAD.has(k) else int(v["have"][0][k])
			var go := mini(there, int(who.get(k, 0)) * per)
			show[k].text = Say.pick("%s из %s", "%s of %s") % ([Say.men(go), Say.men(there)] if State.SQUAD.has(k) else [str(go), str(there)])
	var change := func(k: String, d: int):
		var wish := who.duplicate()
		wish[k] = maxi(0, int(wish.get(k, 0)) + d * int(State.PER_SQUAD.get(k, 1)))
		if State.men_in(wish) == 0:
			return        # somebody has to hold the ground
		if d > 0 and State.men_in(wish) > int(most["men"]):
			return
		who.clear()
		who.merge(campaign.set_force(str(b["region"]), wish))
		write.call()
		if then.is_valid():
			then.call()
	for k in ARMS:
		if int(have.get(k, 0)) <= 0 or (room["on_foot"] and State.PER_SQUAD.has(k)):
			continue
		var cell := _h(grid, 4)
		var name := _text(cell, SHORT.get(k, Say.up(Tx.t(k))), 13, PALE)
		name.custom_minimum_size.x = 92
		name.clip_text = true
		name.tooltip_text = Tx.t(k)
		_button(cell, "−", change.bind(k, -1)).custom_minimum_size.x = 26
		show[k] = _text(cell, "", 13, PALE)
		show[k].custom_minimum_size.x = 74
		show[k].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_button(cell, "+", change.bind(k, 1)).custom_minimum_size.x = 26
	write.call()

func _side(row: Control, f: String, s: Dictionary, have: Dictionary, col: Color, sent := {}) -> void:
	var p := _panel(row, CARD, EDGE, 10)
	p.custom_minimum_size.x = 384
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(p, 3)
	_text(v, _country(f), 18, col)
	if not s["generals"].is_empty():
		_general(v, s["generals"][0], f)
	else:
		_text(v, Tx.t("No general on the spot"), 13, DIM)
	_text(v, Say.pick("Войска %s. Людей здесь: %s", "The troops are %s. There are %s men here.") % [Say.order(float(s["org"])), Say.men(have["men"])], 13, PALE)
	var cars := []
	for k in ["tank", "ifv", "artillery"]:
		if int(have.get(k, 0)) > 0:
			cars.append(Say.many(k, have[k]))
	_text(v, Say.pick("Техника: %s", "Machines: %s") % (", ".join(cars) if not cars.is_empty() else Say.pick("нет", "none")), 13, PALE)
	if not sent.is_empty():
		_text(v, Say.pick("В сражение пойдёт: людей %s%s", "They will send %s men%s") % [Say.men(sent["people"]), _cars(sent)], 13, col)

func _general(box: Control, g: Dictionary, f: String) -> void:
	var row := _h(box, 10)
	Look.photo(row, _face(g, f), 104.0, -2.0, _gname(g))
	var v := _v(row, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(v, _gname(g), 15, PALE)
	_text(v, Say.up(Say.general(g)) + (Say.pick(". Побед: %d", ". Victories: %d") % int(g["wins"]) if int(g["wins"]) > 0 else ""), 13, DIM)

func open_result(d: Dictionary) -> void:
	var sd = campaign.sim.showdown
	var g: Dictionary = sd.GRADES[d["grade"]]
	var col: Color = GOLD if d["grade"] in ["heroic", "decisive"] else (GOOD if g["good"] else BAD)
	var box := _card()
	_text(box, Tx.t(g["name"]), 30, col, true)
	_text(box, "%s · %s" % [_name(d["region"]), _country(d["enemy"])], 16, PALE, true)
	_text(box, Tx.t(g["text"]), 15, DIM, true)
	_bar(box, Tx.t("Our losses"), d["own_loss"], Say.losses(float(d["own_loss"])), BAD)
	_bar(box, Tx.t("Enemy losses"), d["enemy_loss"], Say.losses(float(d["enemy_loss"])), GOOD)
	var men: Array = d.get("men", [{}, {}])
	for i in 2:
		if men[i].is_empty():
			continue
		var x: Dictionary = men[i]
		_text(box, Say.pick("Наши", "Ours") if i == 0 else Say.pick("Враг", "The enemy"), 15, GOLD)
		var y: Dictionary = x.get("field", {})
		if not y.is_empty() and int(y["came"]) != int(x["came"]):
			_text(box, "·  " + Say.pick("на вашем участке: вошло %d, погибло %d, ранено %d%s", "on your own sector, soldier by soldier: went in %d, dead %d, wounded %d%s") % [int(y["came"]), int(y["dead"]), int(y["wounded"]), _caught(y) + _burnt(y)], 14, DIM)
			_text(box, "·  " + Say.pick("во всём сражении: вошло %s, погибло %s, ранено %s, вернулось %s%s", "in the whole battle: went in %s, dead %s, wounded %s, came back %s%s") % _whole(x, true), 14, PALE)
		else:
			_text(box, "·  " + Say.pick("вошло %d, погибло %d, ранено %d, вернулось %d%s", "went in %d, dead %d, wounded %d, came back %d%s") % _whole(x), 14, PALE)
	if d.has("bill"):
		_bill(box, d["bill"], men[0], str(d["grade"]).begins_with("sortie"))
	_text(box, Say.pick("Перед боем в штабе говорили: %s", "Before the battle the staff said: %s") % Say.odds(float(d["odds"])), 13, DIM)
	if not d["news"].is_empty():
		_text(box, Tx.t("What it changed on the map"), 15, GOLD)
		for x in d["news"]:
			_text(box, "·  " + str(x), 14, PALE)
	_wide(_foot, Tx.t("Back to the map"), _close).alignment = HORIZONTAL_ALIGNMENT_CENTER

# ------------------------------------------------------------------ the aim of the campaign and its end

const AIMS := {
	"liberate": ["Take back all your land", "Part of the country is occupied. Free every key town of your homeland and the war is won. Enemy land you hold at the end is exchanged for your own, town for town."],
	"conquer": ["Keep your own and take more", "Hold your whole homeland and take more of the enemy's key towns."],
	"stand": ["Defend the country", "The enemy attacks with everything he has. Hold the capital, wear him down and take back the occupied land. The harder the blows at the front, the sooner he will tire of this war."],
	"endure": ["Come through the war", "Your country is at peace, but half the world is at war. Do not lose a single region of your homeland before the end."]}
const VERDICTS := {
	"victory": ["Victory", "The main aim of the campaign has been achieved."],
	"stood": ["The country stood", "The country has kept its independence, its government and its army. Not all the occupied territory has been liberated; recovering it remains a task for the years ahead."],
	"hollow": ["The front held", "The army held the front, but the government lost control of the country. The ministries have stopped working, and the railways are at a standstill."],
	"peace": ["No decision", "The campaign ends here. The country has kept its territory but has not achieved its war aims."],
	"lost": ["Ground lost", "The campaign ends here. The country has lost part of its territory."],
	"defeat": ["Defeat", "The country has been defeated, and its government no longer functions. The victors will set the terms of peace."]}
const EXILE := "The homeland is occupied. The government goes on from exile with the troops that are left, and it returns if the allies set the country free."
const WAR_GOES_ON := "The world war goes on. You can play on from here."

func open_story(entries: Array) -> void:
	## How it came to this, before the first turn.
	var box := _card()
	_plate.custom_minimum_size.x = 760
	_text(box, Tx.t("1 September 1939"), 28, GOLD, true)
	_text(box, Tx.t("The road to war"), 15, DIM, true)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(720, 440)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var list := _v(sc, 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in entries:
		var ym: PackedStringArray = str(e.get("month", "")).split("-")
		var when := Lang.date({"month": int(ym[1]), "year": int(ym[0])}) if ym.size() == 2 else str(e.get("month", ""))
		_text(list, "%s · %s" % [when, str(e.get("title", ""))], 15, GOLD)
		_text(list, str(e.get("text", "")), 14, PALE)
	_wide(_foot, Tx.t("Next: the aim of the campaign"), _close, GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER

func open_aim() -> void:
	var o = campaign.sim.outcome
	var a: Dictionary = o.aim(player)
	var box := _card()
	_text(box, _country(player), 16, PALE, true)
	_text(box, Tx.t(AIMS[aim_key(a)][0]), 28, GOLD, true)
	_text(box, Tx.t(AIMS[aim_key(a)][1]), 15, PALE, true)
	_bar(box, Say.pick("Ключевые города", "Key towns"), float(o.have(player)) / maxf(1.0, float(a["need"])), Say.pick("у нас %d из %d", "ours %d of %d") % [o.have(player), int(a["need"])], GOLD)
	_hold(box, a)
	if int(a.get("hold", 0)) == 0:
		_text(box, Tx.one(Tx.t("The campaign ends in %d weeks, in %s. If the war ends earlier, the land you hold decides.") % [o.weeks_left(player), _deadline()]), 14, DIM, true)
	var row := _h(box, 14)
	var ph := Look.photo(row, _advisor(), 128.0, -2.0)
	ph.clip = true
	var says := _v(row, 5)
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(says, Say.pick("Доклад начальника штаба", "The chief of staff's report"), 15, GOLD)
	for x in [Say.pick("«Подготовка наступления занимает несколько недель. Если начнём сегодня, сможем атаковать примерно через месяц. Наши планы нужно скрыть от противника.", "“An offensive takes several weeks to prepare. If we begin today, we can attack in about a month. Our plans must be concealed from the enemy."),
			Say.pick("Без припасов техника не поедет, а артиллерии нечем будет стрелять. Перед атакой нужно проверить склады и дороги.", "Without supplies the vehicles will not move and the artillery will have nothing to fire. The depots and roads must be checked before an attack."),
			Say.pick("Местные командиры способны удержать фронт, но решительную победу принесут только бои под вашим командованием. Потери восполняются медленно, поэтому берегите людей и технику».", "The local commanders can hold the front, but only battles under your command will bring a decisive victory. Losses are replaced slowly, so spare the men and the equipment.”")]:
		_text(says, x, 14, PALE)
	_wide(_foot, Tx.t("To the map"), _close, GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER

static func aim_key(a: Dictionary) -> String:
	return "stand" if int(a.get("hold", 0)) > 0 else str(a["kind"])

func _hold(box: Control, a: Dictionary, explain := true) -> void:
	## The second half of the aim, for countries with a campaign book: a country that holds together.
	if int(a.get("hold", 0)) == 0:
		return
	var s := float(campaign.world.factions[player]["stability"])
	_bar(box, Say.pick("Страна", "The country"), s / 100.0, Say.steady(s), GOOD if campaign.sim.outcome.stable(player) else BAD)
	if explain:
		_text(box, Say.pick("Кампания продолжится, даже если правительство сменится. Поражение наступит, если падёт Киев или страна больше не сможет обороняться.", "The campaign goes on even if the government changes. Defeat comes if the capital falls or the country can no longer defend itself."), 14, BLUE, true)

func _advisor() -> Texture2D:
	return texture.call(campaign.photo_path(Faces.advisor(player))) if texture.is_valid() else null

func _deadline() -> String:
	return Lang.date(campaign.world.date_at(int(campaign.world.turn) + campaign.sim.outcome.weeks_left(player)))

func open_verdict(d: Dictionary, again: Callable) -> void:
	var a: Dictionary = campaign.sim.outcome.aim(player)
	var v: String = d["verdict"]
	var box := _card()
	_text(box, _country(player), 16, PALE, true)
	_text(box, Tx.t(VERDICTS[v][0]), 34, {"victory": GOLD, "stood": GOOD, "peace": BLUE, "hollow": BLUE}.get(v, BAD), true)
	var tale: String = campaign.sim.giant.epilogue() if player == campaign.sim.giant.hero() else ""
	if tale != "":
		_text(box, tale, 15, PALE, true)
	if tale == "" or v in ["hollow", "lost"]:
		_text(box, Tx.t(EXILE if v == "defeat" and campaign.sim.total.state(player) == "exile" else VERDICTS[v][1]), 15, PALE, true)
	if v != "defeat" and not campaign.world.enemies_of(player).is_empty():
		_text(box, Tx.t(WAR_GOES_ON), 15, PALE, true)
	_bar(box, Say.pick("Ключевые города", "Key towns"), float(d["have"]) / maxf(1.0, float(a["need"])), Tx.t("%d of %d, %d at the start") % [int(d["have"]), int(a["need"]), int(a["start"])], GOLD)
	_hold(box, a, false)
	if int(d.get("traded", 0)) > 0:
		_text(box, Tx.t("Exchanged for enemy land you held: %d more") % int(d["traded"]), 14, GOOD)
	var n := 0
	var won := 0
	for g in a["fights"]:
		n += int(a["fights"][g])
		if bool(campaign.sim.showdown.GRADES.get(g, {}).get("good", false)):
			won += int(a["fights"][g])
	_text(box, Say.pick("Боёв под вашим командованием: %d, выиграно: %d", "Battles under your command: %d, won: %d") % [n, won], 15, GOOD if won * 2 >= n else PALE)
	for s in [["ours", "Our losses in the war: %s", BAD], ["theirs", "Enemy losses in the war: %s", GOOD]]:
		var parts := [Tx.t("%s men") % Say.men(d[s[0]].get("infantry", 0.0))]
		for k in ["tank", "ifv", "artillery"]:
			if float(d[s[0]].get(k, 0.0)) >= 1.0:
				parts.append(Say.many(k, d[s[0]][k]))
		_text(box, Tx.t(s[1]) % ", ".join(parts), 14, s[2])
	_wide(_foot, Tx.t("Play on from here"), _close).alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wide(_foot, Tx.t("New campaign"), func():
		_close()
		again.call_deferred(), GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER
