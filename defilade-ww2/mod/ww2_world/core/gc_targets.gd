extends RefCounted
## Side targets on the Defilade battlefield: what a commander can take out besides the main objective.
##   outpost  mg  tank  at     strongpoints around the enemy's trench
##   battery  depot  hq  airfield     what lies behind it
##   armour  post     when we defend: burn their tanks, keep our forward post
##   park             tanks at rest, their crews beside them: only in a raid (gc_raids.gd)
## facts()  what the map knows about this battle (into order["field"]["aims"], gc_showdown.dress)
## lay()    puts the targets into a mission (gc_mission.gd). Every target is a group of the enemy's own force, drawn out of his trench:
##          the count of men and machines stays what the map sent. Only fields of a mission that are in use already.
## list()   the targets of a finished mission, for the battle card, the panel in the battle (ui/gc_targets_panel.gd) and the referee (gc_target_watch.gd)
## The plan is written for an attack from the north, like everything in gc_battlefield.gd; gc_layout.gd turns it.

const Words := preload("gc_staff_words.gd")

## Where a target lies: metres from the middle line and the mission's y. r: the size of its zone.
const KINDS := {
	"outpost": {"zone": "OUTPOST", "group": "THEIR OUTPOST", "off": 135, "y": 1500, "r": 30},
	"mg": {"zone": "MG NEST", "group": "THEIR MG NEST", "off": 150, "y": 1588, "r": 20},
	"at": {"zone": "AT GUN", "group": "THEIR AT GUN", "off": 150, "y": 1588, "r": 20},
	"tank": {"zone": "DUG IN TANK", "group": "THEIR DUG IN TANK", "off": 128, "y": 1672, "r": 20},
	"hq": {"zone": "COMMAND POST", "group": "THEIR STAFF", "off": 100, "y": 1722, "r": 30},
	"depot": {"zone": "SUPPLY DUMP", "group": "THEIR SUPPLY GUARD", "off": 150, "y": 1745, "r": 35},
	"airfield": {"zone": "AIRFIELD", "group": "THEIR AIRFIELD GUARD", "off": 190, "y": 1715, "r": 60},
	"battery": {}, "park": {}, "armour": {},
	"post": {"zone": "FORWARD POST", "group": "OUR FORWARD POST", "off": 95, "y": 1575, "r": 25}}
const NEAR := ["outpost", "mg", "at", "tank"]       # a team can go for them at once
const DEEP := ["battery", "hq", "depot", "airfield"]    # ... and for these once the main position is ours
const MIDDLE := 1417
const TEAM := "OUR TEAM"
const SHARE := 0.34             # the most of their trench garrison that sits in the side targets
const MOST := 4                 # ... and never more squads than this
const LEFT := 2                 # so many squads stay in the trench in any case
const TEAM_FROM := 4            # squads on foot from which one of them is told off as a team
const TEAM_OF_TWO := 8          # ... and from which two are
const POST_FROM := 8            # squads in our trench from which one of them holds a forward post
const LONG_HOLD := "3:00"       # time for the team to get at what lies behind the position
const HULLS := ["tanks", "ifv", "apc"]
const GUNS := ["mortar", "artillery", "grad"]
const TANK_KILLERS := ["at", "atgm"]
const MAPPED := "Our airmen have photographed it: "       # gc_battlefield.gd
const HIDES := ["fog", "snow", "storm"]     # gc_sky.gd: the attackers start nearer
const CLOSER := 35

# ------------------------------------------------------------------ words

static func name_of(kind: String, airfield := "") -> String:
	match kind:
		"outpost": return Words.pick("Передовой пост врага", "Enemy outpost")
		"mg": return Words.pick("Пулемётное гнездо", "Machine-gun nest")
		"at": return Words.pick("Противотанковое орудие", "Anti-tank position")
		"tank": return Words.pick("Окопанный танк", "Dug-in tank")
		"hq": return Words.pick("Командный пункт", "Command post")
		"depot": return Words.pick("Склад", "Supply dump")
		"airfield": return Words.pick("Аэродром " + airfield, airfield + " airfield") if airfield != "" else Words.pick("Аэродром", "Airfield")
		"battery": return Words.pick("Батарея", "Gun battery")
		"armour": return Words.pick("Танки", "Enemy tanks")
		"park": return Words.pick("Стоянка танков", "Tank park")
		"post": return Words.pick("Наш передовой пост", "Our forward post")
	return kind

static func task(kind: String, attack := false) -> String:
	## What is to be done, for the card before the battle. attack: we are the ones who attack here.
	return {
		"outpost": Words.pick("взять его, и их траншея останется без прикрытия", "take it out, and the trench behind it lies open"),
		"mg": Words.pick("подавить его, чтобы пехота прошла по флангу", "take it out, and our infantry can use that flank"),
		"at": Words.pick("уничтожить его, пока не подошли наши танки", "take it out before our tanks come up"),
		"tank": Words.pick("сжечь его, он стоит у самой траншеи", "destroy it, it sits right beside their trench"),
		"hq": Words.pick("захватить его, и их войска потеряют управление", "take it, and the troops here lose their orders"),
		"depot": Words.pick("сжечь его, и армиям рядом не хватит припасов", "burn it, and the armies around it go short"),
		"airfield": Words.pick("вывести его из строя, и авиаударов у них станет меньше", "wreck it, and they can fly fewer air strikes"),
		"battery": Words.pick("заставить её замолчать, и она не накроет нас на занятой позиции", "silence it, and it no longer fires on the position we take") if attack
			else Words.pick("заставить её замолчать, и их наступлению не хватит снарядов", "silence it, and their offensive runs short of shells"),
		"armour": Words.pick("сжечь не меньше половины танков", "destroy at least half of their tanks"),
		"park": Words.pick("сжечь танки на стоянке", "burn the tanks where they stand"),
		"post": Words.pick("не отдать его до конца боя", "hold it until the battle is over")}.get(kind, "")

const NOTES := {"outpost": "Their outpost.", "mg": "Machine gun here.", "at": "Anti-tank position.", "tank": "A tank is dug in here.", "hq": "Their command post.",
	"depot": "Their supply dump.", "airfield": "Their airfield.", "battery": "Their guns.", "post": "Our forward post. Keep it."}

# ------------------------------------------------------------------ what the map knows

static func facts(seed: int, attack: bool, airfield := "", flies := false, depot := false, staff := false) -> Dictionary:
	## airfield: its real name, flies: there is one and it works; depot: their stores lie here; staff: a general commands here.
	return {"seed": seed, "attack": attack, "airfield": airfield, "flies": flies, "depot": depot, "staff": staff}

# ------------------------------------------------------------------ into the mission

static func lay(m: Dictionary, order: Dictionary) -> Dictionary:
	var aims: Dictionary = order.get("field", {}).get("aims", {})
	if aims.is_empty():
		return m
	var rng := RandomNumberGenerator.new()
	rng.seed = int(aims.get("seed", 0))
	if str(order.get("type", "hold")) == "take":
		_attack(m, aims, rng, str(order["field"].get("weather", "clear")) in HIDES)
	else:
		_defence(m, order, rng)
	return m

static func group(m: Dictionary, name: String) -> Dictionary:
	for g in m.get("groups", []):
		if g["name"] == name:
			return g
	return {}

static func _attack(m: Dictionary, aims: Dictionary, rng: RandomNumberGenerator, close: bool) -> void:
	var guns := group(m, "THEIR MORTARS")
	if not guns.is_empty():
		guns["target"] = "battery"
	var foe := group(m, "ENEMY HOLDING FORCE")
	var units: Array = foe["units"].duplicate()
	var quota := mini(clampi(int(units.size() * SHARE), 0, MOST), units.size() - LEFT)
	var chosen := choose(units, quota, aims, rng)
	var side := 1 if rng.randf() < 0.5 else -1
	for kind in chosen:
		var men := _draw_out(units, kind, quota)
		if men.is_empty():
			continue
		quota -= men.size()
		if kind in ["depot", "airfield"]:
			men.append("ammo_truck")            # what burns there; it is no unit of the map
		_place(m, kind, men, side, close)
		side = -side
	foe["units"] = units
	var laid := list(m)
	if laid.is_empty():
		return
	_team(m, laid, close)
	var team := not group(m, TEAM).is_empty()
	if team and laid.any(func(x): return x["kind"] in DEEP and x["kind"] != "battery"):
		for o in m["objectives"]:
			if o["do"] == "HOLD" and _seconds(str(o["for"])) < _seconds(LONG_HOLD):
				o["for"] = LONG_HOLD
	if laid.any(func(x): return not x["hidden"]):
		m["triggers"].append({"name": "SIDE TARGETS", "when": {"after": "0:25"},
			"then": [{"radio": "Other targets are marked on your map. " + ("A team can go for them." if team else "You can send men at them.")}]})
	# The note on the main position was written before some of the garrison went to the side targets.
	for b in m.get("briefing", []):
		if str(b.get("note", "")).begins_with(MAPPED):
			b["note"] = MAPPED + str(units.size()) + str(b["note"]).trim_prefix(MAPPED).lstrip("0123456789")

static func choose(units: Array, quota: int, aims: Dictionary, rng: RandomNumberGenerator) -> Array:
	## Kinds of targets for this garrison: at most one behind the position and one strongpoint, or two strongpoints.
	if quota <= 0:
		return []
	var small := []
	for k in NEAR:
		if k == "outpost" or (k == "mg" and "mg" in units) or (k == "tank" and "tanks" in units) or (k == "at" and units.any(func(u): return u in TANK_KILLERS)):
			small.append(k)
	_shuffle(small, rng)
	var big := []
	var dice := [rng.randf(), rng.randf(), rng.randf()]
	if bool(aims.get("flies", false)) and quota >= 2 and dice[0] < 0.65:
		big.append("airfield")
	if dice[1] < (0.8 if bool(aims.get("depot", false)) else 0.3):
		big.append("depot")
	if dice[2] < (0.6 if bool(aims.get("staff", false)) else 0.15):
		big.append("hq")
	_shuffle(big, rng)
	if quota == 1:
		return [big[0]] if not big.is_empty() and rng.randf() < 0.35 else small.slice(0, 1)
	var out := big.slice(0, 1)
	out.append_array(small.slice(0, 2 - out.size()))
	return out

static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	## Array.shuffle() takes the dice of the engine, and the same battle would not have the same targets twice.
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var x = list[i]
		list[i] = list[j]
		list[j] = x

static func _draw_out(units: Array, kind: String, quota: int) -> Array:
	## The squads of a target leave the trench: `units` gets shorter.
	var wish: Array = {"mg": [["mg"]], "tank": [["tanks"]], "at": [TANK_KILLERS], "hq": [["recon", "rifles", "mg"]], "depot": [["rifles", "recon", "mg"]],
		"outpost": [["rifles", "recon", "mg"], ["mg", "rifles", "recon"]], "airfield": [["rifles", "recon", "mg"], ["mg", "rifles", "recon"]]}[kind]
	if kind == "outpost" and quota < 3:
		wish = wish.slice(0, 1)        # one squad is an outpost too, the others are wanted elsewhere
	var out := []
	for kinds in wish:
		if out.size() >= quota or units.size() <= LEFT:
			break
		for k in kinds:
			if k in units:
				units.erase(k)
				out.append(k)
				break
	return out

static func _place(m: Dictionary, kind: String, units: Array, side: int, close: bool) -> void:
	var k: Dictionary = KINDS[kind]
	m["names"][k["zone"]] = {"zone": [MIDDLE + side * int(k["off"]), int(k["y"]) + (CLOSER if close and kind == "outpost" else 0)], "r": k["r"]}
	var g := {"name": k["group"], "side": "ENEMY", "units": units, "at": k["zone"], "order": {"do": "HOLD", "place": k["zone"]}, "target": kind}
	if not "ammo_truck" in units:
		g["dug"] = 1
	if kind == "tank":          # a real tank pit (gc_pits.gd), looking at the way we come
		g["post"] = k["zone"]
		g["at"] = m["names"][k["zone"]]["zone"].duplicate()
		g["pit"] = "START"
	m["groups"].append(g)
	_draw(m, kind, k["zone"], "red")

static func _draw(m: Dictionary, kind: String, zone: String, ink: String) -> void:
	var b: Array = m.get_or_add("briefing", [])
	if not b.any(func(x): return x.get("draw", "") == "circle" and x.get("on", "") == zone):
		b.append({"draw": "circle", "on": zone, "ink": ink})
	if not b.any(func(x): return x.has("note") and x.get("on", "") == zone):
		b.append({"note": NOTES[kind], "on": zone, "ink": ink})

static func _team(m: Dictionary, targets: Array, close: bool) -> void:
	## One or two of our squads for the side targets, on the side where the first of them lies.
	var ours: Array = m["groups"].filter(func(g): return g["side"] == "PLAYER" and not g.has("arrive") and g.get("auto", {}).get("do", "") == "ATTACK")
	var foot := 0
	for g in ours:
		foot += g["units"].filter(func(u): return not u in HULLS and not u in GUNS).size()
	if foot < TEAM_FROM:
		return
	var wish := [["rifles", "recon", "mg"], ["at", "atgm", "mg", "rifles", "recon"]].slice(0, 2 if foot >= TEAM_OF_TWO else 1)
	if targets.any(func(x): return x["kind"] == "tank"):
		wish[0] = ["at", "atgm", "rifles", "recon", "mg"]
		if wish.size() > 1:
			wish[1] = ["rifles", "recon", "mg", "at", "atgm"]
	var team := []
	for kinds in wish:
		ours.sort_custom(func(a, b): return a["units"].size() > b["units"].size() if a["units"].size() != b["units"].size() else str(a["name"]) < str(b["name"]))
		for k in kinds:
			var from: Array = ours.filter(func(g): return k in g["units"] and g["units"].size() > 1)
			if not from.is_empty():
				var left: Array = from[0]["units"].duplicate()
				left.erase(k)
				from[0]["units"] = left
				team.append(k)
				break
	if team.is_empty():
		return
	var near := first_steps(targets)
	var side := 1.0
	if not near.is_empty():
		side = signf(float(near[0]["at"][0]) - MIDDLE)
	var start: Array = m["names"]["START"]["point"]
	m["groups"].append({"name": TEAM, "side": "PLAYER", "units": team, "at": [MIDDLE + side * 115, start[1] - 25],
		"auto": {"do": "ATTACK", "place": near[0]["place"] if not near.is_empty() else str(m["objectives"][0]["place"])}})

static func first_steps(targets: Array) -> Array:
	return targets.filter(func(x): return x["kind"] in NEAR)

static func _defence(m: Dictionary, order: Dictionary, rng: RandomNumberGenerator) -> void:
	for n in ["THEIR GUNS", "THEIR SECOND BATTERY"]:
		var guns := group(m, n)
		if not guns.is_empty():
			guns["target"] = "battery"
			_draw(m, "battery", str(guns["at"]), "red")
	for g in m["groups"]:
		if g["side"] == "ENEMY" and not g.has("target") and "tanks" in g["units"]:
			g["target"] = "armour"
	if str(order.get("type", "hold")) != "hold":
		return
	# A squad ahead of the trench, in sight of it: whoever holds the post sees them come.
	var line: Array = m["groups"].filter(func(g): return str(g["name"]).begins_with("OUR POSITION") and g.has("post") and not g["units"][0] in HULLS)
	var some: Array = line.filter(func(g): return g["name"] != "OUR POSITION" and g["units"][0] == "rifles")
	if line.size() < POST_FROM or some.is_empty():
		return
	var g: Dictionary = some[some.size() / 2]
	var k: Dictionary = KINDS["post"]
	m["names"].erase(g["post"])
	# Not on the road of the wave that comes in from the east: all their machines are in it.
	var side := -1 if m["groups"].any(func(x): return x["side"] == "ENEMY" and str(x.get("arrive", {}).get("from", "")) == "EAST ENTRY") or rng.randf() < 0.5 else 1
	m["names"][k["zone"]] = {"zone": [MIDDLE + side * int(k["off"]), k["y"]], "r": k["r"]}
	g["name"] = k["group"]
	g["at"] = k["zone"]
	g["post"] = k["zone"]
	g["auto"] = {"do": "HOLD", "place": k["zone"]}
	g["target"] = "post"
	_draw(m, "post", k["zone"], "blue")

static func _seconds(t: String) -> int:
	return int(t.get_slice(":", 0)) * 60 + int(t.get_slice(":", 1))

# ------------------------------------------------------------------ out of the mission

static func list(m: Dictionary, airfield := "") -> Array:
	## [{kind, group, place, at [x, y] | [], r, units, name, hidden}], the strongpoints first. "armour" is one entry for all their tanks, place "".
	## hidden: mortars nobody has scouted; the player hears of them when they open fire on the position he has taken.
	var out := []
	var tanks := {}
	for g in m.get("groups", []):
		var kind := str(g.get("target", ""))
		if kind == "":
			continue
		if kind == "armour":
			if tanks.is_empty():
				tanks = {"kind": kind, "group": g["name"], "groups": [], "place": "", "at": [], "r": 0, "units": [], "name": name_of(kind), "hidden": false}
			tanks["groups"].append(g["name"])
			tanks["units"].append_array(g["units"].filter(func(u): return u == "tanks"))
			continue
		var zone: Dictionary = m["names"].get(str(g.get("post", g["at"])), {})
		var place := str(g.get("post", g["at"]))
		out.append({"kind": kind, "group": g["name"], "place": place, "at": zone.get("zone", []), "r": int(zone.get("r", 25)), "units": g["units"].duplicate(),
			"name": name_of(kind, airfield), "hidden": kind == "battery" and g["name"] == "THEIR MORTARS" and not _drawn(m, place)})
	if not tanks.is_empty():
		out.append(tanks)
	out.sort_custom(func(a, b): return _rank(a["kind"]) < _rank(b["kind"]))
	return out

static func _drawn(m: Dictionary, place: String) -> bool:
	return m.get("briefing", []).any(func(b): return b.get("draw", "") == "circle" and b.get("on", "") == place)

static func _rank(kind: String) -> int:
	return KINDS.keys().find(kind)

static func card(m: Dictionary, airfield := "") -> Array:
	## For the battle card and the save: [{kind, name}], every kind once, and only what somebody has seen.
	var out := []
	for x in list(m, airfield):
		if not x["hidden"] and not out.any(func(o): return o["kind"] == x["kind"]):
			out.append({"kind": x["kind"], "name": x["name"]})
	return out

# ------------------------------------------------------------------ the officers' orders for the team (gc_lead.gd)

static func steps(m: Dictionary) -> Array:
	## The strongpoints one after another, then along with everybody; when the position is ours, what lies behind it.
	if group(m, TEAM).is_empty():
		return []
	var all := list(m)
	var goal := {"do": "ATTACK", "place": str(m["objectives"][0]["place"])}
	var out := []
	var before := ""
	var near := []
	for x in first_steps(all):
		var s := {"group": TEAM, "order": {"do": "ATTACK", "place": x["place"]}, "open": true, "aim": x["group"]}
		if before == "":
			s["at"] = 5.0
		else:
			s["or_dead"] = before
		out.append(s)
		before = x["group"]
		near.append(before)
	out.append({"group": TEAM, "order": goal, "open": true, "at": 5.0} if near.is_empty() else {"group": TEAM, "order": goal, "open": true, "or_dead": near})
	before = ""
	for x in all.filter(func(x): return x["kind"] in DEEP):
		var s := {"group": TEAM, "order": {"do": "ATTACK", "place": x["place"]}, "taken": true, "aim": x["group"]}
		if before != "":
			s["or_dead"] = before
		out.append(s)
		before = x["group"]
	return out
