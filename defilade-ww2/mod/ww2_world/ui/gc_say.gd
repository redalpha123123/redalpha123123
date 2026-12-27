extends RefCounted
## What the player reads instead of percents and parameters. The rules keep their numbers in core/*; every window asks here.
## Men, vehicles, money, weeks and regions are things of this world and are counted as they are.

const Tx := preload("../core/gc_text.gd")
const Staff := preload("../core/gc_staff_words.gd")
const Politics := preload("../core/gc_politics.gd")

static func pick(ru: String, en: String) -> String:
	return ru if Tx.lang == "ru" else Tx.EN.get(en, en)

static func num(n: float) -> String:
	## 12,480: thousands apart.
	var s := str(absi(roundi(n)))
	var out := ""
	while s.length() > 3:
		out = ("," if Tx.lang == "en" else " ") + s.right(3) + out
		s = s.left(-3)
	return ("−" if n <= -0.5 else "") + s + out

static func men(n: float) -> String:
	## Men of the rules as the player reads them on the map: thousands (core/gc_staff_words.gd).
	return Staff.men(n)

## What is counted by heads -> [one, many].
const KINDS := {"people": ["man", "men"], "tank": ["tank", "tanks"], "ifv": ["carrier", "carriers"], "artillery": ["gun", "guns"]}

static func many(k: String, n: float) -> String:
	## "9,000 men", "1 tank", "36 guns".
	return "%s %s" % [men(n) if k == "people" else num(n), KINDS[k][0 if roundi(n) == 1 and k != "people" else 1]]

static func _of(x: float, steps: Array) -> String:
	for s in steps:
		if x < float(s[0]):
			return pick(s[1], s[2])
	return pick(steps[-1][1], steps[-1][2])

# ------------------------------------------------------------------ states: a share or a mark out of a hundred

static func odds(x: float) -> String:
	return Staff.chance(x)

static func stores(x: float) -> String:
	return _of(x, [[0.12, "пусто", "empty"], [0.35, "на исходе", "running out"], [0.6, "едва хватает", "barely enough"], [0.9, "хватает", "enough"], [9, "полны", "full"]])

static func ready(x: float) -> String:
	## of 120
	return _of(x, [[20, "подготовка только началась", "preparations have only begun"], [40, "войска в пути", "the troops are on the way"], [65, "войска сосредоточиваются", "the troops are assembling"], [90, "почти готовы", "almost ready"], [999, "полностью готовы", "fully ready"]])

static func force(x: float) -> String:
	return _of(x, [[0.35, "почти уничтожены", "almost destroyed"], [0.55, "потеряна половина состава", "half strength"], [0.75, "ослаблены", "weakened"], [0.93, "боеспособны", "fit for battle"], [9, "почти без потерь", "almost without losses"]])

static func seen_label() -> String:
	## Read together with seen() on one narrow line: "The enemy … is unlikely to learn of the plans".
	return pick("Что увидит враг", "The enemy")

static func seen(x: float) -> String:
	return _of(x, [[30, "вряд ли узнает о планах", "is unlikely to learn of the plans"], [60, "заметит передвижения войск", "will notice troop movements"], [90, "узнает направление удара", "will learn the direction of attack"], [999, "узнает весь план", "will learn the whole plan"]])

static func known(x: float) -> String:
	return _of(x, [[30, "отдельные сведения", "scattered information"], [60, "основные данные", "the main facts"], [90, "почти весь план", "most of the plan"], [999, "весь план", "the whole plan"]])

static func order(x: float) -> String:
	## An army's organisation.
	return _of(x, [[0.35, "истощены", "exhausted"], [0.65, "устали", "tired"], [0.88, "в порядке", "in good order"], [9, "свежие", "fresh"]])

static func steady(x: float) -> String:
	return Staff.steady(x)

static func will(x: float) -> String:
	return Staff.morale(x)

static func weary(x: float) -> String:
	return _of(x, [[15, "готова продолжать войну", "ready to continue the war"], [30, "начинает уставать от войны", "beginning to tire of the war"], [55, "устала от войны", "tired of the war"], [75, "сильно устала от войны", "very tired of the war"], [101, "больше не может продолжать войну", "unable to continue the war"]])

static func house(x: float) -> String:
	return _of(x, [[35, "правительство почти никто не поддерживает", "hardly anyone supports the government"], [50, "у правительства нет большинства", "the government has no majority"], [60, "у правительства небольшое большинство", "the government has a small majority"], [75, "у правительства прочное большинство", "the government has a firm majority"], [101, "правительство поддерживают почти все депутаты", "almost all the deputies support the government"]])

static func polls(x: float) -> String:
	return _of(x, [[35, "вы сильно отстаёте", "you are far behind"], [46, "скорее проиграете", "you would probably lose"], [54, "шансы примерно равны", "the chances are about even"], [65, "скорее выиграете", "you would probably win"], [101, "вы намного впереди", "you are far ahead"]])

static func ally(x: float) -> String:
	return _of(x, [[15, "почти не поддерживают связь", "hardly keep in contact"], [30, "напряжённые", "strained"], [45, "сдержанные", "reserved"], [60, "рабочие отношения", "businesslike"], [80, "дружеские", "friendly"], [101, "очень близкие", "very close"]])

static func losses(x: float) -> String:
	return _of(x, [[0.05, "небольшие", "light"], [0.18, "умеренные", "moderate"], [0.4, "тяжёлые", "heavy"], [0.75, "очень тяжёлые", "very heavy"], [9, "катастрофические", "catastrophic"]])

static func trenches(n: int) -> String:
	return [pick("окопов нет", "no trenches"), pick("наспех отрытые окопы", "hasty trenches"), pick("настоящие окопы", "proper trenches"), pick("две линии с блиндажами", "two lines with dugouts"), pick("бетон и ряды окопов", "concrete and rows of trenches")][clampi(n, 0, 4)]

static func strength(theirs: float, ours: float) -> String:
	var r := theirs / maxf(1.0, ours)
	return _of(r, [[0.05, "войск почти нет", "hardly any troops"], [0.5, "намного слабее наших", "much weaker than ours"], [0.85, "слабее наших", "weaker than ours"], [1.2, "равны нашим", "equal to ours"], [2.0, "сильнее наших", "stronger than ours"], [999, "намного сильнее наших", "much stronger than ours"]])

static func balance(b: Dictionary) -> String:
	## gc_offensive.balance: the men of both sides, and what else decides when it is not their number.
	var t := pick("Солдат противника в районе нет, у нас %s.", "The enemy has no soldiers in the district, we have %s.") % men(b["ours"]) if int(b["theirs"]) == 0 \
		else pick("Солдат у противника около %s, у нас %s.", "The enemy has about %s soldiers, we have %s.") % [men(about(int(b["theirs"]))), men(b["ours"])]
	if str(b["why"]) != "":
		t += " " + {"guard": pick("Но район обороняет сильное ополчение.", "But a strong home guard defends the district."),
			"near": pick("Но району помогают вражеские войска из соседних районов.", "But enemy troops in the neighbouring districts support the defence."),
			"ground": pick("Но обороне помогают местность и укрепления.", "But the terrain and the fortifications help the defence."),
			"armour": pick("Но у него больше техники и орудий.", "But the enemy has more vehicles and guns."),
			"tired": pick("Но наши войска устали.", "But our troops are tired."),
			"hungry": pick("Но нашим войскам не хватает припасов.", "But our troops are short of supplies."),
			"strong": pick("Но его войска сильнее вооружены и опытнее.", "But the enemy's troops are better armed and more experienced."),
			"ours": pick("Но наши войска сильнее.", "But our troops are stronger.")}[b["why"]]
	return t

static func about(men: int) -> int:
	## Foreign troops are known to the nearest hundred of the rules (5,000 men for the player), here and on the map.
	return maxi(100, roundi(men / 100.0) * 100)

static func debt(x: float) -> String:
	return _of(x, [[40, "в порядке", "is in order"], [75, "увеличивает долг", "is running up debt"], [120, "сильно перегружена долгами", "is heavily burdened with debt"], [9999, "на грани банкротства", "is on the edge of bankruptcy"]])

static func land(r: Dictionary, guard: float) -> String:
	## A region as a traveller would see it.
	var i := int(float(r.get("industry", 0)) / float(r.get("size", 1.0)))
	var out := [_of(i, [[4, "сёла и мастерские", "villages and workshops"], [6, "есть заводы", "some factories"], [9, "заводской край", "a land of factories"], [99, "сердце промышленности", "an industrial heartland"]]), roads(int(r.get("infra", 3)))]
	if r.get("city", false):
		out.push_front(pick("большой город", "a great city"))
	if str(r.get("port", "")) != "":
		out.append(pick("порт", "a port"))
	if r.has("area") and r.get("hub", false):
		out.append(pick("ключевой город", "a key town"))
	if guard > 0.5:
		out.append(pick("есть ополчение", "a home guard"))
	return up(", ".join(out)) + "."

static func skill(level: int) -> String:
	return [pick("малоопытный", "inexperienced"), pick("подготовленный", "trained"), pick("опытный", "experienced"), pick("один из лучших", "one of the best"), pick("один из лучших генералов страны", "one of the country's best generals")][clampi(level - 1, 0, 4)]

const TRAITS := {"assault": ["предпочитает наступать", "prefers to attack"], "line": ["силён в обороне", "strong in defence"], "armor": ["раньше командовал танковыми частями", "formerly commanded tank units"], "staff": ["долго служил в штабе", "served on the staff for a long time"]}

static func general(g: Dictionary) -> String:
	var t: Array = TRAITS.get(str(g.get("trait", "")), [])
	return skill(int(g.get("level", 1))) + (", " + pick(t[0], t[1]) if not t.is_empty() else "")

static func roads(n: int) -> String:
	return [pick("дорог нет", "no roads"), pick("грунтовки", "dirt tracks"), pick("разбитые дороги", "broken roads"), pick("удовлетворительные дороги", "fair roads"), pick("хорошие дороги", "good roads"), pick("шоссе и рельсы", "good roads and many railways")][clampi(n, 0, 5)]

static func weeks(n: int) -> String:
	return Staff.weeks(n)

static func over(n: int) -> String:
	return Staff.over(n)

## What the country needs for a special operation (operations.json, "target") when no district fits now.
const NEEDS := {
	"enemy_port": ["Нужны вражеский морской порт и свой выход к морю", "An enemy sea port and a coast of our own are needed"],
	"enemy_region": ["Нужен вражеский район рядом с нашими", "An enemy district next to ours is needed"],
	"weak_neighbour": ["Нужна слабая соседняя страна, которая не состоит с нами в союзе", "A weak neighbouring country outside our alliance is needed"],
	"country": ["Нужна соседняя или враждебная страна, которая не состоит с нами в союзе", "A neighbouring or hostile country outside our alliance is needed"],
	"neighbour": ["Нужна соседняя страна", "A neighbouring country is needed"],
	"movement_region": ["Рядом с нашими границами нет подходящих районов, которые держат повстанцы", "Rebels hold no suitable district near our borders"],
	"movement_region_own_core": ["Повстанцы, с которыми можно договориться, не держат наших районов", "No district of ours is held by rebels who would talk"],
	"own_unrest": ["В наших районах сейчас нет подходящих беспорядков", "There is no such unrest in our districts now"],
	"own_region": ["Сейчас в стране нет подходящего района", "No district of the country is suitable now"],
	"own_port": ["Нужен свой порт", "A port of our own is needed"],
	"own_frontier": ["Нужен свой район у границы", "A district of our own on the border is needed"],
	"country_self": ["Сейчас для этого нет условий", "The conditions for this are not met now"],
}

static func needs(target: String) -> String:
	var x: Array = NEEDS.get(target, NEEDS["country_self"])
	return pick(x[0], x[1])

static func short_of(cost: Dictionary, have: Callable) -> String:
	## Only what is really missing: "Not enough men: 400 needed, 310 available".
	var out := []
	for k in cost:
		if have.call(k) < float(cost[k]):
			out.append((pick("не хватает припасов", "not enough supplies") if k == "supply" else pick("не хватает людей", "not enough men"))
				+ pick(": нужно %s, есть %s", ": %s needed, %s available") % [(men(cost[k]) if k in ["manpower", "men"] else num(cost[k])), (men(have.call(k)) if k in ["manpower", "men"] else num(have.call(k)))])
	return up("; ".join(out))

# ------------------------------------------------------------------ consequences

## key: [less ru, more ru, less en, more en]: what a politics key feels like, short enough for a list.
const FX := {
	"b_squads": ["В бой выходит меньше отделений", "В бой выходит больше отделений", "Fewer squads go into battle", "More squads go into battle"],
	"b_armour": ["Танков на поле меньше", "Танков на поле больше", "Fewer tanks on the field", "More tanks on the field"],
	"b_guns": ["Артиллерия стреляет реже", "Артиллерия стреляет чаще", "The artillery fires less often", "The artillery fires more often"],
	"aid": ["Союзники присылают меньше помощи", "Союзники присылают больше помощи", "The allies send less aid", "The allies send more aid"],
	"men": ["Добровольцев меньше", "Добровольцев больше", "Fewer recruits", "More recruits"],
	"works": ["Заводы выпускают меньше", "Заводы выпускают больше", "The factories produce less", "The factories produce more"],
	"prep": ["Операции готовят медленнее", "Операции готовят быстрее", "Operations take longer to prepare", "Operations are prepared faster"],
	"intel": ["Разведка получает меньше сведений", "Разведка получает больше сведений", "Intelligence learns less", "Intelligence learns more"],
	"secrecy": ["Наши планы труднее скрыть", "Наши планы легче скрыть", "Our plans are harder to conceal", "Our plans are easier to conceal"],
	"losses": ["Потери в боях меньше", "Потери в боях больше", "Fewer losses in battle", "More losses in battle"],
	"grief": ["Потери вызывают меньше недовольства", "Потери вызывают больше недовольства", "Losses cause less discontent", "Losses cause more discontent"],
	"stability": ["Недовольство в стране растёт", "В стране становится спокойнее", "Discontent in the country is growing", "The country is becoming calmer"],
	"persist": ["Командиры раньше прекращают неудачные атаки", "Командиры дольше продолжают атаки", "Commanders stop failed attacks sooner", "Commanders continue attacks longer"],
	"meat": ["Лобовые атаки без брони запрещены", "Лобовые атаки без брони разрешены", "Frontal attacks without armour are forbidden", "Frontal attacks without armour are allowed"],
	"need": ["Атаку начинают раньше, до полной готовности", "Атаку начинают только после полной подготовки", "Attacks begin sooner, before full readiness", "Attacks begin only after full preparation"],
	"tries": ["После неудачи войска отходят", "После неудачи атаку повторяют", "After a failure the troops withdraw", "After a failure the attack is repeated"],
	"repair": ["Дороги ремонтируют медленнее", "Дороги ремонтируют быстрее", "Roads are repaired more slowly", "Roads are repaired faster"],
	"capacity": ["По дорогам проходит меньше грузов", "По дорогам проходит больше грузов", "The roads carry less cargo", "The roads carry more cargo"],
	"reach": ["Дальние войска снабжать легче", "Дальние войска снабжать труднее", "Distant troops are easier to supply", "Distant troops are harder to supply"]}

static func fx(key: String, add: float) -> String:
	if not FX.has(key):
		return Politics.fx_text(key, add)
	var f: Array = FX[key]
	return str(f[(1 if add > 0.0 else 0) + (0 if Tx.lang == "ru" else 2)])

## stat: [much less, less, more, much more] and the size from which it is much.
const STATS := {
	"stability": [8, "начнутся массовые беспорядки", "недовольство вырастет", "в стране станет спокойнее", "протесты прекратятся", "mass unrest will begin", "discontent will grow", "the country will become calmer", "the protests will end"],
	"war_support": [8, "готовность воевать резко снизится", "готовность воевать снизится", "готовность воевать вырастет", "готовность воевать сильно вырастет", "willingness to fight will fall sharply", "willingness to fight will fall", "willingness to fight will grow", "willingness to fight will grow greatly"],
	"supply": [120, "уйдёт большая часть запасов", "уйдёт часть запасов", "запасы пополнятся", "запасы сильно пополнятся", "most of the supplies will be used", "some supplies will be used", "supplies will grow", "supplies will grow greatly"],
	"manpower": [400, "понадобятся тысячи людей", "понадобятся люди", "придёт пополнение", "придёт большое пополнение", "thousands of men will be needed", "men will be needed", "replacements will arrive", "many replacements will arrive"],
	"debt": [10, "долг сильно сократится", "долг сократится", "долг вырастет", "долг сильно вырастет", "the debt will shrink greatly", "the debt will shrink", "the debt will grow", "the debt will grow greatly"],
	"majority": [8, "правительство потеряет много голосов в парламенте", "правительство потеряет часть голосов в парламенте", "правительство получит новые голоса в парламенте", "правительство получит много новых голосов в парламенте", "the government will lose many votes in parliament", "the government will lose some votes in parliament", "the government will gain votes in parliament", "the government will gain many votes in parliament"],
	"weariness": [4, "усталость от войны сильно уменьшится", "усталость от войны уменьшится", "усталость от войны вырастет", "усталость от войны сильно вырастет", "war weariness will fall sharply", "war weariness will ease", "war weariness will grow", "war weariness will grow sharply"]}

static func stat(name: String, add: float) -> String:
	if not STATS.has(name) or add == 0.0:
		return ""
	var s: Array = STATS[name]
	var i := (3 if add >= float(s[0]) else 2) if add > 0.0 else (0 if -add >= float(s[0]) else 1)
	return str(s[1 + i + (0 if Tx.lang == "ru" else 4)])

static func _one(ev, ef: Dictionary, this: String, here: String) -> String:
	var w = ev.w
	var r: String = here if str(ef.get("region", "HERE")) == "HERE" else str(ef["region"])
	var at: String = str(w.regions[r]["name"]) if w.regions.has(r) else r
	var add := float(ef.get("add", 0))
	match str(ef.get("do", "")):
		"stat":
			var f: String = ev.who(ef.get("of", "THIS"), this, here)
			var s := stat(str(ef["stat"]), add)
			return s if f == this or s == "" else "%s: %s" % [w._fname(f), s]
		"trust":
			if ev.sim.allies.of(this).is_empty():
				return ""
			var a: String = pick("все союзники", "all the allies") if str(ef["ally"]) == "ALL" else w._fname(str(ef["ally"]))
			return "%s: %s" % [a, pick("отношения заметно улучшатся" if add >= 6 else "отношения улучшатся", "relations will improve greatly" if add >= 6 else "relations will improve") if add > 0 else pick("отношения заметно ухудшатся" if add <= -6 else "отношения ухудшатся", "relations will worsen greatly" if add <= -6 else "relations will worsen")]
		"unrest":
			return pick("%s: люди выйдут на улицы", "%s: people take to the streets") % at
		"infra":
			return (pick("%s: дороги починят", "%s: the roads will be mended") if add > 0 else pick("%s: дороги разобьют", "%s: the roads will be wrecked")) % at
		"fort":
			return (pick("%s: окопаются глубже", "%s: they will dig in deeper") if add > 0 else pick("%s: укрепления пропадут", "%s: the defences will be lost")) % at
		"army", "reinforce":
			return pick("%s: придут свежие части", "%s: fresh units will arrive") % at
		"event":
			return ""
		"aid":
			return pick("%s: пойдут поставки", "%s: shipments begin") % w._fname(ev.who(ef.get("to", "THIS"), this, here))
		"politics":
			if ef.has("key"):
				return fx(str(ef["key"]), add).to_lower()
		"ally":
			match str(ef.get("act", "")):
				"sign":
					return pick("обязательство нужно выполнить в срок", "the commitment must be met on time")
				"haggle":
					return pick("посол может увеличить помощь или прервать переговоры", "the ambassador may increase the aid or break off the talks")
				"refuse":
					return pick("отношения немного ухудшатся", "relations will cool slightly")
		"home", "election":
			match str(ef.get("act", "call")):
				"prolong":
					return pick("голосов в парламенте достаточно", "there are enough votes in parliament") if float(ev.sim.home.of(this).get("majority", 0)) >= ev.sim.home.VOTES else pick("голосов в парламенте не хватает, понадобится указ", "there are not enough votes in parliament, and a decree will be needed")
				"concede":
					return pick("уступки потребуют припасов, фракции поддержат правительство", "the concessions will take supplies, and the parties will support the government")
				"call":
					return pick("опросы: %s", "the polls: %s") % polls(ev.sim.home.forecast(this))
	return ", ".join(ev.describe_effects([ef], this, here))

static func effect_list(ev, list: Array, this: String, here: String) -> Array:
	var out := []
	for ef in list:
		if ef is Dictionary:
			var s := _one(ev, ef, this, here)
			if s != "" and not (s in out):
				out.append(s)
	return out

static func sentence(parts: Array) -> String:
	if parts.is_empty():
		return ""
	return up(", ".join(parts)) + "."

static func up(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

static func after(ev, this: String, here: String) -> String:
	## What came of the answer just given (events.told). Deals and votes tell it themselves.
	## One line for every consequence.
	var lines := effect_list(ev, ev.told.get("effects", []).filter(func(ef): return not str(ef.get("do", "")) in ["ally", "home"]), this, here)
	return "\n".join(lines.map(func(s): return up(Tx.the(s)) + "."))

## An incident of an operation: key of gc_field.EFFECTS -> [less, more].
static func incident(e: Dictionary) -> String:
	var out := []
	for k in ["supply", "men"]:
		if e.has(k):
			out.append(stat("supply" if k == "supply" else "manpower", float(e[k])))
	const OTHER := {"stores": ["ударная группа потеряет часть припасов", "ударная группа получит припасы", "the strike force will lose some supplies", "the strike force will receive supplies"],
		"prep": ["подготовка задержится", "подготовка ускорится", "preparations will be delayed", "preparations will speed up"], "seen": ["противник узнает меньше о наших планах", "противник узнает больше о наших планах", "the enemy will learn less of our plans", "the enemy will learn more of our plans"],
		"recon": ["сведения о цели устареют", "сведения о цели уточнят", "information about the target will go out of date", "information about the target will improve"], "hidden": ["маскировка ухудшится", "маскировка улучшится", "concealment will get worse", "concealment will improve"],
		"cover": ["прикрытие с воздуха ослабнет", "прикрытие с воздуха усилится", "air cover will weaken", "air cover will grow stronger"], "boost": ["атака будет слабее", "атака будет сильнее", "the attack will be weaker", "the attack will be stronger"],
		"org": ["войска устанут", "войска отдохнут", "the troops will tire", "the troops will rest"], "loss": ["потерь будет меньше", "группировка понесёт потери", "there will be fewer losses", "the force will suffer losses"],
		"support": ["готовность воевать снизится", "готовность воевать вырастет", "willingness to fight will fall", "willingness to fight will grow"], "due": ["атака начнётся раньше", "атака начнётся позже", "the attack will begin sooner", "the attack will begin later"],
		"dug": ["укрепления противника ослабнут", "противник усилит укрепления", "the enemy's defences will weaken", "the enemy will strengthen his defences"], "enemy_loss": ["противник избежит потерь", "противник понесёт потери", "the enemy will avoid losses", "the enemy will suffer losses"]}
	for k in e:
		if OTHER.has(k):
			out.append(OTHER[k][(1 if float(e[k]) > 0.0 else 0) + (0 if Tx.lang == "ru" else 2)])
	var t := sentence(out)
	if e.has("chance"):
		t += (" " if t != "" else "") + pick("Оценка штаба: %s.", "The staff's estimate: %s.") % up(odds(float(e["chance"])))
		for x in [["good", pick("При успехе: ", "If it succeeds: ")], ["bad", pick("При неудаче: ", "If it fails: ")]]:
			var s := incident(e.get(x[0], {}))
			if s != "":
				t += " " + x[1] + s.left(1).to_lower() + s.substr(1)
	return t
