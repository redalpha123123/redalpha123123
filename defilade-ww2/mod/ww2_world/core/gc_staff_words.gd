extends RefCounted
## How the General Staff speaks to the player: numbers stay in gc_staff.gd, the player reads people and rumours.
## Money, weeks and names of places are part of the story and may be named; points, percents and chances never are.

const Tx := preload("gc_text.gd")

static func pick(ru: String, en: String) -> String:
	return ru if Tx.lang == "ru" else en

static func weeks(n: int) -> String:
	if Tx.lang != "ru":
		return "%d week%s" % [n, "" if n == 1 else "s"]
	var m := n % 100
	return "%d %s" % [n, "недель" if m in range(11, 15) or n % 10 == 0 or n % 10 > 4 else ("неделя" if n % 10 == 1 else "недели")]

static func over(n: int) -> String:
	## The same after "through", "ago", "lasted": «через 1 неделю».
	return weeks(n).replace("неделя", "неделю")

## The rules count small: an army has a few hundred men. The player reads the men of a world war, so every number of men on the map goes through
## men(). Battles fought in Defilade show single soldiers and do not ask here.
const MEN_EACH := 50

static func real(n: float) -> int:
	## Men of the rules as men of the world, in round numbers: 412 -> 20,600 and 4,231 -> 212,000.
	var x := absf(n) * MEN_EACH
	var step := 50 if x < 10000.0 else (100 if x < 100000.0 else (1000 if x < 1000000.0 else 10000))
	return int(signf(n)) * roundi(x / step) * step

static func men(n: float) -> String:
	var s := str(absi(real(n)))
	var out := ""
	while s.length() > 3:
		out = ("," if Tx.lang == "en" else " ") + s.right(3) + out
		s = s.left(-3)
	return ("−" if real(n) < 0 else "") + s + out

static func up(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

static func _scale(x: float, steps: Array) -> String:
	## steps: [[below, ru, en], ...], the last one catches the rest.
	for s in steps:
		if x < float(s[0]):
			return pick(s[1], s[2])
	return pick(steps[-1][1], steps[-1][2])

static func trust(t: float) -> String:
	return _scale(t, [[10, "ищет вам замену", "is looking for your successor"], [25, "не отвечает на ваши звонки", "does not answer your calls"], [40, "сомневается в вас", "has doubts about you"],
		[60, "присматривается", "is watching you"], [80, "доверяет вам", "trusts you"], [101, "полностью вам доверяет", "trusts you completely"]])

static func knows(k: float) -> String:
	return _scale(k, [[12, "почти ничего", "next to nothing"], [30, "отдельные слухи", "some rumours"], [50, "подробности некоторых сделок", "details of some of the deals"],
		[70, "имена участников", "the names of those involved"], [88, "номера счетов", "the account numbers"], [101, "почти всё", "nearly everything"]])

static func suspicion(k: float) -> String:
	return _scale(k, [[12, "ничего не подозревает", "suspects nothing"], [30, "слышал о вас разговоры", "has heard talk about you"], [50, "спрашивает о вас", "asks about you"],
		[70, "велел следить", "has you followed"], [88, "усилил охрану", "has strengthened his guard"], [101, "готовит приказ о вашем аресте", "is preparing an order for your arrest"]])

static func army(a: float) -> String:
	return _scale(a, [[15, "вам не доверяет", "does not trust you"], [35, "почти не знает вас", "hardly knows you"], [50, "присматривается", "is watching"],
		[70, "всё чаще говорит о вас", "talks about you more and more"], [85, "готова вас поддержать", "is ready to support you"], [101, "ждёт вашего приказа", "is waiting for your order"]])

static func hydra(d: float) -> String:
	return _scale(d, [[0.02, "прекратились", "have stopped"], [0.25, "почти прекратились", "have almost stopped"], [0.51, "сократились", "have decreased"], [0.8, "продолжаются", "continue"], [2, "не уменьшаются", "are not decreasing"]])

static func loyal(l: float) -> String:
	return _scale(l, [[20, "настроен против вас", "is against you"], [35, "обижен на вас", "bears you a grudge"], [50, "вежлив и осторожен", "is polite and cautious"],
		[70, "поддерживает вас", "supports you"], [101, "предан", "devoted"]])

static func file(d: float) -> String:
	return _scale(d, [[1, "улик пока нет", "no evidence yet"], [40, "найдены первые улики", "the first evidence has been found"], [60, "улик хватит для серьёзного разговора", "enough evidence for a serious talk"],
		[100, "улик достаточно для суда", "enough evidence for a trial"], [101, "расследование закончено", "the investigation is complete"]])

static func steals(g: float) -> String:
	return _scale(g, [[0.01, "Краж нет", "No thefts"], [0.35, "Кражи стали редкостью", "Thefts have become rare"], [0.7, "Краж стало меньше", "There are fewer thefts"], [2, "Кражи в каждом отделе", "Thefts in every department"]])

static func chance(c: float) -> String:
	return _scale(c, [[0.12, "почти нет надежды", "almost no hope"], [0.3, "надежды мало", "little hope"], [0.45, "при удаче получится", "possible with some luck"], [0.6, "шансы равны", "the chances are even"],
		[0.8, "скорее да, чем нет", "more likely than not"], [0.93, "почти наверняка", "almost certain"], [2, "успех очень вероятен", "success is very likely"]])

static func danger(r: float) -> String:
	## How thin a lie has worn.
	return _scale(r, [[0.03, "никто не сомневается", "nobody doubts it"], [0.07, "кто-то задаёт вопросы", "somebody asks questions"], [0.14, "в Кремле начали сомневаться", "the Kremlin has begun to doubt it"], [2, "обман вот-вот раскроется", "the deception is about to come to light"]])

static func terms(t: float) -> String:
	return _scale(t, [[1, "переговоры не начались", "the talks have not begun"], [25, "найден посредник", "a go-between has been found"], [50, "обсуждают первые условия", "the first terms are being discussed"],
		[75, "согласовывают линию перемирия", "the armistice line is being agreed"], [100, "осталось уточнить текст", "only the wording is left"], [101, "документ готов к подписанию", "the document is ready to sign"]])

static func fear(f: float) -> String:
	return _scale(f, [[3, "пока не считают угрозой", "we are not yet seen as a threat"], [12, "следят с тревогой", "they watch us with alarm"], [25, "готовятся к войне", "they are preparing for war"], [101, "жители покидают города", "people are leaving the cities"]])

static func steady(x: float) -> String:
	return _scale(x, [[25, "на грани бунта", "on the edge of a riot"], [40, "недовольна", "discontented"], [60, "напряжена", "tense"], [101, "спокойна", "calm"]])

static func morale(x: float) -> String:
	return _scale(x, [[25, "никто не хочет воевать", "nobody wants to fight"], [45, "устали", "tired"], [70, "готовы продолжать", "ready to go on"], [101, "уверены в победе", "confident of victory"]])

static func share(e: float) -> String:
	return _scale(e, [[0.05, "занята только приграничная полоса", "only the border strip is held"], [0.2, "заняты первые страны", "the first countries are held"], [0.35, "занята треть Европы", "a third of Europe is held"], [0.5, "занята почти половина Европы", "nearly half of Europe is held"],
		[0.6, "занято больше половины Европы", "more than half of Europe is held"], [2, "войска вышли к океану", "the troops have reached the ocean"]])

static func talk(risk: float) -> String:
	return _scale(risk, [[0.15, "Скорее всего, на допросе он вас не назовёт.", "He will probably not name you under questioning."],
		[0.35, "На допросе он может назвать вашу фамилию.", "He may give your name under questioning."], [2, "На допросе он почти наверняка расскажет о вас.", "He will almost certainly talk about you under questioning."]])

static func wait(weeks: int) -> String:
	if weeks <= 1:
		return pick("Вернуться к этому можно на следующей неделе.", "You can return to this next week.")
	if weeks <= 3:
		return pick("Вернуться к этому можно через две-три недели.", "You can return to this in two or three weeks.")
	return pick("Вернуться к этому можно через месяц.", "You can return to this in a month.")

static func time(weeks: int) -> String:
	## How much is left, in words.
	if weeks <= 0:
		return pick("срок вышел", "the time is up")
	if weeks == 1:
		return pick("осталась неделя", "a week is left")
	if weeks <= 4:
		return pick("осталось недель: %d" % weeks, "%d weeks are left" % weeks)
	if weeks <= 8:
		return pick("около двух месяцев", "about two months")
	if weeks <= 30:
		return pick("до полугода", "up to half a year")
	if weeks <= 60:
		return pick("около года", "about a year")
	return pick("больше года", "more than a year")

const HARM := {
	"b_armour": ["Часть техники не прибыла на фронт.", "На фронте исправна только треть танков.", "Танки прибывают вовремя и готовы к бою."],
	"b_guns": ["Артиллерия экономит снаряды.", "Батареям почти нечем стрелять.", "Артиллерия получает достаточно снарядов."],
	"b_squads": ["В отделениях не хватает солдат.", "В ротах осталась примерно треть солдат.", "Подразделения укомплектованы полностью."],
	"works": ["Часть припасов пропадает по пути на склады.", "На складах не хватает припасов, хотя по документам они есть.", "Припасы доставляют полностью."],
	"stability": ["В городах растёт недовольство войной.", "В городах проходят протесты.", "В стране стало спокойнее."],
	"repair": ["Ремонт дорог задерживается.", "Разрушенные мосты месяцами не ремонтируют.", "Повреждённые дороги быстро восстанавливают."],
	"capacity": ["Колонны задерживаются из-за плохих дорог.", "По дорогам у фронта почти невозможно проехать.", "Дороги выдерживают движение тяжёлых колонн."],
	"losses": ["Укрепления построены хуже, чем было указано в проекте.", "Укрепления не выдерживают обстрела.", "Раненых успевают вовремя эвакуировать."],
	"men": ["Пополнение прибывает с опозданием.", "Обещанное пополнение не прибыло.", "Добровольцев стало больше."],
	"grief": ["Часть семей погибших не получила извещений.", "Семьи погибших неделями ждут ответа от военных.", "Семьям погибших отвечают без задержек."],
	"prep": ["Штабы готовят операции с опозданием.", "Приказы приходят в войска слишком поздно.", "Штабы готовят операции быстрее."],
}
const HARM_EN := {
	"b_armour": ["Some of the vehicles have not reached the front.", "Only a third of the tanks at the front are in working order.", "Tanks arrive on time and ready for battle."],
	"b_guns": ["The artillery is saving shells.", "The batteries have almost nothing to fire.", "The artillery receives enough shells."],
	"b_squads": ["The squads are short of soldiers.", "The companies are down to about a third of their soldiers.", "The units are at full strength."],
	"works": ["Some supplies disappear on the way to the depots.", "The depots are short of supplies, though the documents say they are there.", "Supplies are delivered in full."],
	"stability": ["Discontent with the war is growing in the cities.", "There are protests in the cities.", "The country has become calmer."],
	"repair": ["Road repairs are being delayed.", "Destroyed bridges go unrepaired for months.", "Damaged roads are quickly restored."],
	"capacity": ["Columns are held up by bad roads.", "The roads near the front are almost impassable.", "The roads can carry heavy columns."],
	"losses": ["The fortifications are worse than the plans specified.", "The fortifications do not withstand shelling.", "The wounded are evacuated in time."],
	"men": ["Replacements arrive late.", "The promised replacements have not arrived.", "There are more volunteers."],
	"grief": ["Some families of the dead have received no notice.", "Families of the dead wait weeks for an answer from the military.", "Families of the dead are answered without delay."],
	"prep": ["The staffs prepare operations late.", "Orders reach the troops too late.", "The staffs prepare operations faster."],
}
const LESS_IS_WORSE := ["b_armour", "b_guns", "b_squads", "works", "stability", "repair", "capacity", "men", "prep"]

static func harm(key: String, add: float) -> String:
	## What a politics key feels like at the front.
	var d: Dictionary = HARM if Tx.lang == "ru" else HARM_EN
	if not d.has(key):
		return ""
	var bad: bool = add < 0.0 if key in LESS_IS_WORSE else add > 0.0
	if not bad:
		return d[key][2]
	return d[key][1 if absf(add) >= 0.15 else 0]
