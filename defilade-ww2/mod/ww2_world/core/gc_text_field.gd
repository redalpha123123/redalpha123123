extends RefCounted
## The words of a battle in the language of the campaign: the radio, the notes on the briefing map and the task card.
## gc_mission.gd writes them in English, as Defilade's own missions are; mission() turns a finished mission into the player's language.
## Defilade builds the sentences of its task card itself, only in English: ui/gc_task_card.gd writes ours in the same place.

const Tx := preload("gc_text.gd")
const FLANKS := {"the east": "востока", "the south": "юга", "the west": "запада", "the north": "севера"}

const RU := {
	"The enemy is coming. Wave %d on the approach.": "Противник идёт. На подходе волна %d.",
	"Enough! Everybody back to the rear, now.": "Хватит! Всем отходить в тыл, немедленно.",
	"Hit the camp, then straight back. Their reserve is minutes away.": "Бейте по лагерю и сразу назад. Их резерв в нескольких минутах отсюда.",
	"The mortar waits for your order: put its fire on the camp, go in while they keep their heads down.": "Миномёт ждёт вашего приказа. Накройте лагерь и входите, пока они не подняли головы.",
	"Their reserve is coming from the east. Get out!": "Их резерв идёт с востока. Уходите!",
	"The convoy is on the road. It will halt next to you. Let them in, then hit them.": "Колонна вышла на дорогу. Она остановится рядом с вами. Подпустите ближе и бейте.",
	"They are starting their engines!": "Они заводят моторы!",
	"The armour is out of the mud and with you.": "Техника выбралась из грязи и подошла к вам.",
	"Their armour is out of the mud. Here it comes.": "Их техника выбралась из грязи и идёт сюда.",
	"The second echelon is with you. The preparation pays off.": "Подошёл второй эшелон. Готовились не зря.",
	"The second line is coming up to you.": "К вам подходит вторая линия.",
	"Their reserve is awake and coming from the east.": "Их резерв поднят по тревоге и идёт с востока.",
	"Counterattack! They come from the east.": "Контратака! Они идут с востока.",
	"Our guns are working on their trenches. Go in behind the shells.": "Наша артиллерия бьёт по их окопам. Идите следом за разрывами.",
	"Incoming! Their mortars have the place.": "Обстрел! Их миномёты пристрелялись по этому месту.",
	"Incoming! They shell the position before the attack.": "Обстрел! Перед атакой они бьют по позиции.",
	"A second battery has opened up.": "Открыла огонь вторая батарея.",
	"Armour first, infantry behind it. Do not stop in the open.": "Впереди техника, за ней пехота. На открытом месте не останавливаться.",
	"Wait for the guns, then go.": "Дождитесь артиллерии и вперёд.",
	"Small groups, no noise, find the gaps.": "Малыми группами, без шума, ищите разрывы в их линии.",
	"Forward. There will be no armour.": "Вперёд. Техники не будет.",
	"Take the position and hold it.": "Возьмите позицию и удержите её.",
	" They do not know we are here.": " Они не знают, что мы здесь.",
	"Their camp. Destroy it and come home.": "Их лагерь. Уничтожить и вернуться.",
	"They halt here. Wait, then hit them.": "Здесь они остановятся. Ждать, потом бить.",
	"Drones have mapped it: %d squads, %d trench lines.": "Данные с дронов: отрядов %d, линий окопов %d.",
	"Their mortars.": "Их миномёты.",
	"Nobody has seen what is in there.": "Что там внутри, никто не видел.",
	"Reconnaissance: the second wave comes from the east.": "Разведка: вторая волна придёт с востока.",
	"Hold them up here, then everybody back.": "Задержать их здесь, потом всем отходить.",
	"Ours. Hold it.": "Наша позиция. Удержать.",
	"Other targets are marked on your map. A team can go for them.": "На карте отмечены другие цели. К ним можно послать группу.",
	"Other targets are marked on your map. You can send men at them.": "На карте отмечены другие цели. К ним можно послать людей.",
	"Their outpost.": "Их передовой пост.",
	"Take out the outpost, then straight back. Their reserve is minutes away.": "Возьмите передовой пост и сразу назад. Их резерв в нескольких минутах отсюда.",
	"Get in among the guns and silence them, then straight back. Their reserve is minutes away.": "Прорвитесь к орудиям, заставьте их замолчать и сразу назад. Их резерв в нескольких минутах отсюда.",
	"Burn the tanks where they stand, then straight back. Their reserve is minutes away.": "Сожгите танки на стоянке и сразу назад. Их резерв в нескольких минутах отсюда.",
	"Get onto the airfield and wreck it, then straight back. Their reserve is minutes away.": "Ворвитесь на аэродром, выведите его из строя и сразу назад. Их резерв в нескольких минутах отсюда.",
	"The mortar waits for your order: put its fire on them, go in while they keep their heads down.": "Миномёт ждёт вашего приказа. Накройте их и входите, пока они не подняли головы.",
	"Their outpost. Take it out and come home.": "Их передовой пост. Взять и вернуться.",
	"Their guns. Silence them and come home.": "Их орудия. Подавить и вернуться.",
	"Their tanks. Burn them and come home.": "Их танки. Сжечь и вернуться.",
	"Their airfield. Wreck it and come home.": "Их аэродром. Вывести из строя и вернуться.",
	"Machine gun here.": "Здесь пулемёт.",
	"Anti-tank position.": "Противотанковая позиция.",
	"A tank is dug in here.": "Здесь окопан танк.",
	"Their command post.": "Их командный пункт.",
	"Their supply dump.": "Их склад.",
	"Their airfield.": "Их аэродром.",
	"Their guns.": "Их орудия.",
	"Our forward post. Keep it.": "Наш передовой пост. Удержать.",
}
const PLACES := {"OBJECTIVE": "ПОЗИЦИЯ", "THE REAR": "ТЫЛ", "CAMP": "ЛАГЕРЬ", "HOME": "ТОЧКА СБОРА", "EXIT": "ВЫЕЗД",
	"OUTPOST": "ПЕРЕДОВОЙ ПОСТ", "GUN POSITIONS": "ОГНЕВАЯ ПОЗИЦИЯ", "TANK PARK": "СТОЯНКА ТАНКОВ", "AIRFIELD": "АЭРОДРОМ"}
## The sentences of the task card by what Defilade is told to do; %p the place, %t the time, %n how many men.
const TASKS := {"TAKE": "Взять: %p.", "HOLD": "Удержать: %p. Время: %t.", "DEFEND": "Оборонять: %p. Время: %t.", "DELAY": "Не пускать врага: %p. Время: %t.",
	"REACH": "Вывести в тыл людей: %n.", "RAID": "Уничтожить лагерь и вернуться к точке сбора.", "STOP THE CONVOY": "Не выпустить колонну."}

static func mission(m: Dictionary) -> Dictionary:
	if Tx.lang != "ru":
		return m
	for t in m.get("triggers", []):
		for x in t["then"]:
			if x.has("radio"):
				x["radio"] = say(str(x["radio"]))
	for x in m.get("briefing", []):
		if x.has("note"):
			x["note"] = say(str(x["note"]))
	return m

static func say(text: String) -> String:
	const LATE := " They do not know we are here."
	if text.ends_with(LATE):
		return say(text.trim_suffix(LATE)) + str(RU[LATE])
	var key := text
	var flank := ""
	for f in FLANKS:
		if key.contains(f):
			key = key.replace(f, "the east")
			flank = FLANKS[f]
	var numbers := []
	for x in RegEx.create_from_string("\\d+").search_all(key):
		numbers.append(int(x.get_string()))
	key = RegEx.create_from_string("\\d+").sub(key, "%d", true)
	if not RU.has(key):
		return text
	var out: String = RU[key]
	if flank != "":
		out = out.replace("с востока", "с " + flank)
	return out % numbers if not numbers.is_empty() else out

static func place(name: String) -> String:
	return str(PLACES.get(name, name)) if Tx.lang == "ru" else name

static func tasks(m: Dictionary) -> Array:
	## [{name, text}] for the card, in the order of the mission.
	return m.get("objectives", []).map(func(o): return {"name": str(o["name"]), "text": (str(TASKS.get(str(o["do"]), "")) if str(o["do"]) != "RAID" or str(o["place"]) == "CAMP" else "Цель: %p. Уничтожить и вернуться к точке сбора.").replace("%p", place(str(o.get("place", "")))).replace(
		"%t", str(o.get("for", ""))).replace("%n", str(o.get("count", "")))})
