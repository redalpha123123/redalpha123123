extends RefCounted
## The rules of a world war, on top of the campaign's: sides that countries are drawn into, governments in exile, how great powers fall.
##   enter(f, bloc)     f joins a bloc and everyone the bloc's leader is at war with
##   fall(f)            the homeland is lost. What comes of it depends on who it is (see way_out)
##   revive(f, by)      a country whose land is freed by its friends is back on the map
## factions[f].state: "" | "exile" (the government sits abroad or in the colonies; its wars go on) | "dormant" (only an event brings it to life) | "beaten"
## world.pacts: {"A|B": true} blocs that fight together (they open their land to each other)
## world.quiet: {"A|B": turn} two countries at war whose AI lets the front sleep until that turn

const LEADERS := {"AXIS": "DEU", "SPHERE": "JPN", "ALLIES": "GBR", "COMINTERN": "SOV", "CHINA": "CHI", "AMERICA": "USA"}
const BLOCS := {"AXIS": "the Axis", "SPHERE": "the Japanese sphere", "ALLIES": "the Allies", "COMINTERN": "the Comintern", "CHINA": "the Chinese United Front", "AMERICA": "the United States"}
const GREAT := ["DEU", "ITA", "JPN", "GBR", "FRA", "SOV", "USA", "CHI"]
## Share of the homeland (by its key points) under which a country that has lost its capital gives up.
const LIMIT := {"FRA": 0.58, "NLD": 0.6, "BEL": 0.5, "LUX": 0.9, "DNK": 0.9, "NOR": 0.5, "POL": 0.4, "SOV": 0.2, "CHI": 0.2, "GBR": 0.3, "DEU": 0.3, "JPN": 0.45,
	"ITA": 0.55, "USA": 0.3, "YUG": 0.45, "GRC": 0.4, "ROU": 0.55, "HUN": 0.45, "BGR": 0.5, "FIN": 0.4, "IND": 0.3}
const LIMIT_ANY := 0.4
const PUPPETS := {"DEU": ["SVK"], "JPN": ["MAN", "MEN"]}
## How much harder than others a people defends its own land: guerrillas, depth, home guards.
const GUARD := {"CHI": 2.2, "CCP": 3.0, "YUG": 1.6, "SOV": 1.3, "GBR": 2.0, "JPN": 2.0, "DEU": 1.3, "FIN": 2.4, "CHE": 3.0, "USA": 2.0, "TUR": 1.5}
const Machines := preload("gc_machines.gd")
const RESTORE_FROM := 60        # before this week nobody brings a fallen country back
const RETURN_AFTER := 16        # weeks a government that had to flee stays away at least
const GRACE := 12               # weeks a government that is back holds out even without its capital
const HEIRS := {"SVK": "CZE", "MAN": "CHI", "MEN": "CHI"}       # whose land a puppet's is when it is gone

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	w.leaning = course

func start() -> void:
	## Once, for a new campaign: what a homeland is worth at the beginning.
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		fd["capital0"] = fd["capital"]
		var n := 0.0
		for id in w.regions:
			if str(w.regions[id].get("country", "")) == f and w.regions[id]["owner"] == f:
				n += float(w.regions[id].get("vp", 1))
		fd["home_vp"] = n
		if str(fd.get("state", "")) in ["exile", "dormant"]:
			fd["alive"] = false

func name_of(bloc: String) -> String:
	return str(BLOCS.get(bloc, bloc))

func state(f: String) -> String:
	return str(w.factions.get(f, {}).get("state", ""))

func calm(f: String, foes := []) -> void:
	## Peace with everybody (or with those named), told in one line. The governments in exile sign as well, or they would come home to a war.
	if foes.is_empty():
		_reconcile(f, func(g): return not w.factions[g]["alive"])
	var all: Array = foes if not foes.is_empty() else w.enemies_of(f)
	if all.is_empty():
		return
	w.hush = all.size() > 1
	for e in all:
		w.make_peace(f, e)
	w.hush = false
	if all.size() > 1:
		w.note("peace", "%s is at peace: the war with %s and %s is over" % [w._fname(f), w._fname(_biggest(all)), "one other country" if all.size() == 2 else "%d other countries" % (all.size() - 1)], {"a": f, "b": _biggest(all)})

func _reconcile(f: String, who: Callable) -> void:
	## Quiet peace with those of its enemies.
	var hush: bool = w.hush
	w.hush = true
	for g in w.factions:
		if g != f and w.at_war(f, g) and who.call(g):
			w.make_peace(f, g)
	w.hush = hush

func _biggest(list: Array) -> String:
	var best: String = list[0]
	for f in list:
		if float(w.factions[f].get("base_supply", 0.0)) > float(w.factions[best].get("base_supply", 0.0)):
			best = f
	return best

func living(f: String) -> bool:
	## Still somebody: on the map or in exile.
	return w.factions.has(f) and (w.factions[f]["alive"] or state(f) == "exile")

func home_share_by(f: String, g: String) -> float:
	## How much of the homeland of f is in the hands of g and its friends.
	var n := 0.0
	var all := 0.0
	for id in w.regions:
		if str(w.regions[id].get("country", "")) == f:
			all += float(w.regions[id].get("vp", 1))
			if w.allied(g, w.regions[id]["owner"]):
				n += float(w.regions[id].get("vp", 1))
	return n / all if all > 0.0 else 0.0

func home_share(f: String) -> float:
	## How much of the homeland it began with is in the hands of its own side.
	var fd: Dictionary = w.factions[f]
	if float(fd.get("home_vp", 0.0)) <= 0.0:
		return 1.0 if not w.regions_of(f).is_empty() else 0.0
	var n := 0.0
	for id in w.regions:
		if str(w.regions[id].get("country", "")) == f and w.allied(f, w.regions[id]["owner"]):
			n += float(w.regions[id].get("vp", 1))
	return n / float(fd["home_vp"])

# ------------------------------------------------------------------ the course of the real war

## Between countries the computer leads, the great fronts lean toward what really happened: "by" and its friends held this share of the
## homelands in "home" (key points) in these weeks. Whoever is ahead of that fights a little worse on the land named in "on", whoever is
## behind a little better. A front the player's country fights for itself is left alone, one it only takes part in leans half as much.
## Flag "free_history": nothing leans.
const SOUTH_SEAS := ["PHL", "MYS", "IDN", "MMR", "PNG", "SLB", "GUM", "FSM", "MNP", "MHL", "PLW", "HKG", "BOR", "KIR"]
const COURSE := [
	{"home": ["SOV"], "by": "SOV", "foe": "DEU", "on": ["SOV", "POL", "EST", "LVA", "LTU", "ROU", "FIN", "HUN"], "points": [[88, 1.0], [92, 0.95], [97, 0.87],
		[101, 0.83], [109, 0.765], [116, 0.77], [137, 0.76], [141, 0.72], [148, 0.695], [153, 0.695], [160, 0.73], [166, 0.76], [172, 0.78], [186, 0.78], [194, 0.83],
		[204, 0.89], [216, 0.93], [224, 0.965], [234, 0.985], [242, 1.0]]},
	{"home": ["FIN"], "by": "FIN", "foe": "SOV", "on": ["FIN"], "points": [[89, 1.0], [240, 1.0]]},
	{"home": ["ROU"], "by": "ROU", "foe": "SOV", "on": ["ROU"], "points": [[89, 1.0], [226, 1.0]]},
	{"home": ["FRA"], "by": "GBR", "foe": "DEU", "on": ["FRA", "BEL", "NLD", "LUX"], "points": [[48, 0.0], [228, 0.0], [233, 0.12], [237, 0.35], [241, 0.8], [245, 0.92], [262, 1.0]]},
	{"home": ["ITA"], "by": "GBR", "foe": "DEU", "on": ["ITA"], "points": [[88, 0.0], [184, 0.0], [189, 0.1], [196, 0.3], [204, 0.38], [228, 0.42], [232, 0.55], [242, 0.68], [268, 0.72], [274, 1.0]]},
	{"home": ["GRC", "YUG", "ALB", "BGR"], "by": "DEU", "foe": "GBR", "on": ["GRC", "YUG", "ALB", "BGR"], "points": [[77, 0.5], [82, 0.95], [85, 1.0], [240, 1.0], [246, 0.6], [252, 0.3], [264, 0.1]]},
	{"home": ["DEU"], "by": "DEU", "foe": "SOV", "on": ["DEU", "CZE", "HUN"], "points": [[89, 1.0], [250, 1.0], [258, 0.96], [264, 0.8], [270, 0.5], [274, 0.2]]},
	{"home": ["CHI"], "by": "JPN", "foe": "CHI", "on": ["CHI"], "points": [[1, 0.445], [220, 0.445], [232, 0.5], [256, 0.52], [285, 0.49]]},
	{"home": SOUTH_SEAS, "by": "JPN", "foe": "USA", "on": SOUTH_SEAS + ["THA", "IDC"], "points": [[109, 0.1], [112, 0.25], [116, 0.5], [122, 0.75], [128, 0.9], [154, 0.89], [172, 0.87], [196, 0.84],
		[206, 0.82], [212, 0.8], [228, 0.75], [232, 0.72], [246, 0.69], [252, 0.66], [258, 0.6], [264, 0.54], [270, 0.47], [285, 0.44]]},
]
const LEAN := 4.0                # how hard: 10 points off the course are worth half as much power again
const LEAN_MAX := 0.45

var _lean := {}                  # country -> {homeland: factor}, out of world.leans
var _lean_of := {}               # the world.leans they were worked out of

func course(f: String, region: String) -> float:
	if int(w.leans.get("turn", -1)) != w.turn:
		read_course()
	if not is_same(_lean_of, w.leans):
		_lean_of = w.leans
		_lean = {}
	if w.leans["course"].is_empty():
		return 1.0
	if not _lean.has(f):
		var mine := {}
		var sides: Array = w.leans["sides"].get(f, [])
		for i in sides.size():
			var c: Array = w.leans["course"][i]
			for land in COURSE[int(c[0])]["on"]:
				mine[land] = float(mine.get(land, 1.0)) * exp(-float(c[1]) * float(sides[i]))
		_lean[f] = mine
	return float(_lean[f].get(str(w.regions[region].get("country", "")), 1.0))

func read_course() -> void:
	## Read once, when the week begins, and saved with the world: what the player does during the week leaves this week's lean alone.
	## world.leans: {"turn", "course": [[number in COURSE, x]], "sides": {country: [1 with "by", -1 at war with it, 0 neither, for each]}},
	## x > 0 when "by" is ahead of its history.
	var course := []
	if not w.flags.has("free_history"):
		for i in COURSE.size():
			var x := _ahead(COURSE[i])
			if x != 0.0:
				course.append([i, w.as_read(x)])
	var sides := {}
	for f in (w.factions if not course.is_empty() else {}):
		var mine := course.map(func(c):
			var by: String = COURSE[c[0]]["by"]
			return 1 if f == by or w.allied(f, by) else -1 if w.at_war(f, by) else 0)
		if mine.max() != 0 or mine.min() != 0:
			sides[f] = mine
	w.leans = {"turn": w.turn, "course": course, "sides": sides}

func held(lands: Array, by: String) -> float:
	## The share of the key points of these homelands in the hands of a country and its friends.
	var n := 0.0
	var all := 0.0
	var friend := {}
	for id in w.regions:
		if str(w.regions[id].get("country", "")) in lands:
			var o: String = w.regions[id]["owner"]
			if not friend.has(o):
				friend[o] = o == by or w.allied(by, o)
			all += float(w.regions[id].get("vp", 1))
			if friend[o]:
				n += float(w.regions[id].get("vp", 1))
	return n / all if all > 0.0 else 0.0

func _ahead(c: Dictionary) -> float:
	## How far "by" is ahead of its history, 0 for a front that does not lean.
	var points: Array = c["points"]
	if w.turn < int(points[0][0]) or w.turn > int(points[-1][0]) or not w.at_war(c["by"], c["foe"]):
		return 0.0
	var human := sim_player()
	if human in [c["by"], c["foe"]] or human in c["home"]:
		return 0.0
	var due := float(points[-1][1])
	for i in points.size() - 1:
		if w.turn <= int(points[i + 1][0]):
			due = remap(w.turn, points[i][0], points[i + 1][0], points[i][1], points[i + 1][1])
			break
	var x := clampf((held(c["home"], c["by"]) - due) * LEAN, -LEAN_MAX, LEAN_MAX)
	if human != "" and (w.at_war(human, c["by"]) or w.at_war(human, c["foe"])):
		x *= 0.5
	return x

# ------------------------------------------------------------------ sides

func members(bloc: String) -> Array:
	return w.factions.keys().filter(func(f): return w.factions[f]["alive"] and w.alliance_of(f) == bloc)

func leader(bloc: String) -> String:
	var l := str(LEADERS.get(bloc, ""))
	if w.factions.has(l) and w.factions[l]["alive"] and w.alliance_of(l) == bloc:
		return l
	var best := ""
	for f in members(bloc):
		if best == "" or float(w.factions[f].get("base_supply", 0.0)) > float(w.factions[best].get("base_supply", 0.0)):
			best = f
	return best

func enter(f: String, bloc: String, words := "") -> void:
	## Joins the bloc and its leader's wars.
	if not w.factions.has(f) or bloc == "":
		return
	var l := leader(bloc)
	var foes: Array = w.enemies_of(l) if l != "" else []
	for g in members(bloc):
		if w.at_war(f, g):
			w.make_peace(f, g)
	w.factions[f]["alliance"] = bloc
	_reconcile(f, func(g): return w.alliance_of(g) == bloc)
	for g in foes:
		if g != f and w.alliance_of(g) != bloc:
			w.open_war(f, g)
			w.mark_aggressor(f, g)
	w.note("alliance", words if words != "" else "%s joins %s" % [w._fname(f), name_of(bloc)], {"faction": f, "alliance": bloc})

func drawn_in(attacker: String, target: String) -> void:
	## A country without friends that is attacked by one side of the great war finds itself on the other.
	if w.alliance_of(target) != "" or w.alliance_of(attacker) == "":
		return
	var best := ""
	var most := 0.0
	for e in w.enemies_of(attacker):
		var al: String = w.alliance_of(e)
		if al != "" and al != w.alliance_of(attacker) and LEADERS.has(al):
			var p := float(w.factions[e].get("base_supply", 0.0))
			if p > most:
				most = p
				best = al
	if best == "":
		return
	_reconcile(target, func(g): return w.alliance_of(g) == best)
	w.factions[target]["alliance"] = best
	for g in members(w.alliance_of(attacker)):          # the attacker's friends who fight that bloc already
		if not w.at_war(g, target) and members(best).any(func(m): return m != target and w.at_war(g, m)):
			w.open_war(g, target)
			w.mark_aggressor(g, target)
	w.note("alliance", "%s fights on the side of %s" % [w._fname(target), name_of(best)], {"faction": target, "alliance": best})

func pact(a: String, b: String) -> void:
	w.pacts[w.war_key(a, b)] = true

func sleep(a: String, b: String, turns: int) -> void:
	w.quiet[w.war_key(a, b)] = w.turn + turns
	for op in w.offensives.duplicate():      # what the computer's staffs were preparing there stays in the drawer
		if [op["faction"], op["enemy"]] in [[a, b], [b, a]] and w.factions[op["faction"]].get("ai", true):
			sim.offensives.cancel(op["id"])

func wake(a: String, b: String) -> void:
	w.quiet.erase(w.war_key(a, b))

func rests(f: String, region: String) -> bool:
	## Nobody led by the computer attacks this region: the front sleeps between the two, or between its holder and the people whose home it is.
	var o: String = w.regions[region]["owner"]
	var c := str(w.regions[region].get("country", ""))
	return asleep(f, o) or c != o and w.factions.has(c) and w.allied(f, c) and asleep(c, o)

func asleep(a: String, b: String) -> bool:
	return int(w.quiet.get(w.war_key(a, b), -1)) > w.turn

# ------------------------------------------------------------------ how a country falls

func limit(f: String) -> float:
	## A people that does not back the war gives up earlier.
	return clampf(float(LIMIT.get(f, LIMIT_ANY)) + (50.0 - float(w.factions[f].get("war_support", 50.0))) / 250.0, 0.05, 0.95)

func check() -> void:
	## After every week.
	_homecomings()
	for f in w.factions.keys():
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or w.enemies_of(f).is_empty():
			continue
		var cap := str(fd.get("capital0", fd["capital"]))
		if state(f) == "exile" or not w.regions.has(cap):
			continue
		var holder: String = w.regions[cap]["owner"]
		if w.turn - int(fd.get("back_on", -GRACE)) < GRACE and not w.regions_of(f).is_empty():
			continue                 # just back from exile: it holds on to what it has
		if holder != f and w.at_war(f, holder) and home_share(f) < limit(f):
			fall(f, holder)

func way_out(f: String, by: String) -> String:
	## exile   its friends fight on: the government leaves, the colonies stay with it
	## switch  a partner of the Axis changes sides
	## end     the leader of a bloc is beaten: its whole war is over
	## rump    too big to occupy: peace on the line where the armies stand
	## annexed nobody is left to speak for it
	var bloc: String = w.alliance_of(f)
	if bloc in ["AXIS", "SPHERE"]:
		if f == LEADERS[bloc]:
			return "end"
		return "switch"
	if f in ["SOV", "CHI", "USA", "IND"]:
		return "rump"
	var friends: Array = members(bloc).filter(func(g): return g != f and w.at_war(g, by)) if bloc != "" else []
	if not friends.is_empty():
		return "exile"
	return "annexed" if w.regions_of(f).size() <= 40 else "rump"

func fall(f: String, by: String) -> void:
	var fd: Dictionary = w.factions[f]
	var out := way_out(f, by)
	fd["capitulated"] = int(fd.get("capitulated", 0)) + 1
	fd["fell_on"] = w.turn
	w.flags["fallen_" + f] = true
	w.note("capitulation", "%s capitulates" % w._fname(f), {"faction": f, "with": by, "way": out})
	for e in w.enemies_of(f):
		sim.nation._support(e, 5.0)
	match out:
		"exile":
			_exile(f, by)
		"switch":
			_switch(f, by)
		"end":
			_end(f, by)
		"rump":
			_rump(f)
		_:
			_surrender_army(f)
			_give_home(f, by, true)
			calm(f)
			fd["alive"] = false
			fd["state"] = "exile"
	if not w.factions.has("VIC") or f != "FRA" or out != "exile" or w.alliance_of(by) != "AXIS":
		return
	vichy(by)

func _surrender_army(f: String, abroad_too := true) -> void:
	for a in w.armies_of(f):
		if abroad_too or str(w.regions[a["region"]].get("country", "")) == f or w.at_war(f, w.regions[a["region"]]["owner"]):
			sim.dissolve(a, true)

func _give_home(f: String, by: String, colonies := false) -> void:
	## What is left of the homeland goes to the enemies next to it, the rest to whoever took the capital.
	# What it had conquered itself is lost with it; only the colonies stay with a government in exile.
	var left: Array = w.regions_of(f).filter(func(id): return colonies or str(w.regions[id].get("country", "")) == f or str(w.regions[id].get("core", "")) != f)
	var foes: Array = w.enemies_of(f)
	var taker := {}
	var queue := []
	for id in w.regions:
		if w.regions[id]["owner"] in foes:
			taker[id] = w.regions[id]["owner"]
			queue.append(id)
	var i := 0
	while i < queue.size():
		var cur: String = queue[i]
		i += 1
		for n in w.regions[cur]["neighbors"]:
			if not taker.has(n) and n in left:
				taker[n] = taker[cur]
				queue.append(n)
	for id in left:
		w.set_owner(id, str(taker.get(id, by)))
		w.regions[id]["unrest"] = sim.UNREST_TURNS
	for a in w.armies_of(f):
		if w.at_war(f, w.regions[a["region"]]["owner"]):
			sim.dissolve(a, true)

func _exile(f: String, by: String) -> void:
	_surrender_army(f, false)
	_give_home(f, by)
	var fd: Dictionary = w.factions[f]
	fd["state"] = "exile"
	if w.regions_of(f).is_empty():
		for a in w.armies_of(f):
			_hand_army(a, leader(w.alliance_of(f)))
		fd["alive"] = false
		w.note("exile", "The government of %s goes on from exile" % w._fname(f), {"faction": f})
	else:
		_new_capital(f)
		w.note("exile", "The government of %s goes on from %s" % [w._fname(f), w.regions[fd["capital"]]["name"]], {"faction": f})

func _hand_army(a: Dictionary, to: String) -> void:
	## Free Poles, Czechs, Norwegians: they fight on under the flag of the leading ally. Those at sea sail on, if their port is open to him.
	if to == "" or to == a["faction"]:
		sim.dissolve(a, true)
		return
	a["faction"] = to
	a.erase("general")
	a.erase("no")
	a.erase("goal")
	a.erase("front")
	w._stale = true

func _new_capital(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	if w.regions_of(f).is_empty() or w.regions.has(fd["capital"]) and w.regions[fd["capital"]]["owner"] == f:
		return
	var best := ""
	var score := -INF
	for id in w.regions_of(f):
		var s := float(w.regions[id]["industry"]) + 2.0 * float(w.regions[id].get("vp", 1)) + (10.0 if w.regions[id].get("city", false) else 0.0) - (8.0 if w.is_frontier(id, f) else 0.0)
		if s > score:
			score = s
			best = id
	fd["capital"] = best

func _switch(f: String, by: String) -> void:
	## Armistice: the country leaves its bloc and goes over to the side that beat it. What that side took from its homeland is given back,
	## what it had conquered goes to its rightful owners; its old friends keep what they stand on.
	var old: String = w.alliance_of(f)
	var side: String = w.alliance_of(by)
	for a in w.armies_of(f):
		if str(w.regions[a["region"]].get("country", "")) != f:
			sim.dissolve(a, true)
		else:
			a["org"] = 0.3
	calm(f)
	w.factions[f]["alliance"] = side
	for id in w.regions.keys():
		var r: Dictionary = w.regions[id]
		if r["owner"] == f and str(r.get("country", "")) != f:
			var c := str(r.get("core", ""))
			_restore(id, c if c != f and living(c) else by)
		elif str(r.get("country", "")) == f and r["owner"] != f and w.alliance_of(r["owner"]) == side:
			w.set_owner(id, f)
	var lead := leader(old)
	if lead != "" and lead != f:
		# Where its old friend has troops, or borders the land, he takes it over.
		for id in w.regions_of(f):
			if not w.armies_in(id, lead).is_empty() or w.regions[id]["neighbors"].any(func(n): return w.regions[n]["owner"] == lead):
				w.set_owner(id, lead)
		for g in members(old):
			if members(side).any(func(m): return w.at_war(g, m)):
				w.open_war(f, g)
	if w.regions_of(f).is_empty():
		_surrender_army(f)
		w.factions[f]["alive"] = false
		w.factions[f]["state"] = "exile"
	else:
		_new_capital(f)
		w.factions[f]["home_vp"] = maxf(1.0, home_vp_now(f))
		w.factions[f]["capital0"] = w.factions[f]["capital"]
	w.factions[f]["war_support"] = 40.0
	w.note("alliance", "%s leaves %s and signs an armistice" % [w._fname(f), name_of(old)], {"faction": f, "alliance": side})

func home_vp_now(f: String) -> float:
	var n := 0.0
	for id in w.regions_of(f):
		if str(w.regions[id].get("country", "")) == f:
			n += float(w.regions[id].get("vp", 1))
	return n

func _rump(f: String) -> void:
	calm(f)
	w.factions[f]["regions0"] = w.land(f)
	w.factions[f]["home_vp"] = maxf(1.0, home_vp_now(f))
	w.factions[f]["state"] = "beaten"
	_new_capital(f)
	w.factions[f]["capital0"] = w.factions[f]["capital"]

func _end(f: String, by: String) -> void:
	## Unconditional surrender: the armies lay down their arms, the homeland is divided among the victors, everything else is free again.
	var foes: Array = w.enemies_of(f)
	_surrender_army(f)
	for id in w.regions_of(f):
		var c := str(w.regions[id].get("core", ""))
		if c != f and str(w.regions[id].get("country", "")) != f:
			_restore(id, c if living(c) or HEIRS.has(c) else by)
	_give_home(f, by, true)
	if not foes.is_empty():
		calm(f, foes)
	w.factions[f]["alive"] = false
	w.factions[f]["state"] = "beaten"
	for p in PUPPETS.get(f, []):
		if w.factions.has(p) and w.factions[p]["alive"] and p != sim_player():
			_surrender_army(p)
			for id in w.regions_of(p):
				_restore(id, str(HEIRS.get(p, by)))
			calm(p)
			w.factions[p]["alive"] = false
			w.factions[p]["state"] = "beaten"

func sim_player() -> String:
	return sim.events._player()

func _restore(id: String, to: String) -> void:
	## The region goes to a country, which comes back to life if need be.
	var heir := str(HEIRS.get(to, to))
	if w.factions.has(heir) and not w.factions[heir]["alive"]:
		revive(heir)
	if w.factions.has(heir):
		w.set_owner(id, heir)

func revive(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	if fd["alive"]:
		fd["state"] = ""
		return
	fd["alive"] = true
	fd["state"] = ""
	fd["war_support"] = 70.0
	fd["stability"] = maxf(50.0, float(fd.get("stability", 50.0)))
	fd["stock"]["supply"] = maxf(300.0, float(fd["stock"]["supply"]))
	fd["stock"]["manpower"] = maxf(200.0, float(fd["stock"]["manpower"]))
	if w.alliance_of(f) != "":           # who has come over to its side in the meantime is no enemy any more
		_reconcile(f, func(g): return w.alliance_of(g) == w.alliance_of(f))

func freed(id: String, taker: String) -> String:
	## Who gets a region that `taker` has just won: its rightful owner when that country fights on the taker's side (also from exile).
	var c := str(w.regions[id].get("core", ""))
	c = str(HEIRS.get(c, c))
	if c == "" or c == taker or not living(c) or w.at_war(c, taker):
		return taker
	if w.alliance_of(c) != "" and w.allied(c, taker) or (state(c) == "exile" and w.alliance_of(c) == ""):
		if not w.factions[c]["alive"]:
			# The government comes home with its capital or with half of the country; until then the liberators run the land.
			if not _may_return(c) or id != str(w.factions[c].get("capital0", "")) and home_share_by(c, taker) < 0.5:
				return taker
			_come_home(c, taker, id)
		elif str(w.factions[c].get("capital0", "")) == id:
			w.factions[c]["capital"] = id
			w.factions[c]["state"] = ""
		return c
	return taker

func _may_return(c: String) -> bool:
	## A government that had to flee does not come back the week after.
	return w.turn >= RESTORE_FROM and w.turn - int(w.factions[c].get("fell_on", -RETURN_AFTER)) >= RETURN_AFTER

func _come_home(c: String, taker: String, id: String) -> void:
	var lead := leader(w.alliance_of(taker))
	revive(c)
	w.factions[c]["back_on"] = w.turn
	if w.alliance_of(c) == "":
		w.factions[c]["alliance"] = w.alliance_of(taker)
	for e in w.enemies_of(lead if lead != "" else taker):
		w.open_war(c, e)
	for r in w.regions:
		if r != id and str(HEIRS.get(w.regions[r].get("core", ""), w.regions[r].get("core", ""))) == c and w.regions[r]["owner"] != c and w.allied(c, w.regions[r]["owner"]):
			w.set_owner(r, c)
	w.factions[c]["capital"] = id
	w.note("exile", "%s is free again: its government returns to %s" % [w._fname(c), w.regions[id]["name"]], {"faction": c, "region": id})

func _homecomings() -> void:
	## Capitals its friends hold already: the government follows once the front has moved on.
	for c in w.factions.keys():
		if w.factions[c]["alive"] or state(c) != "exile" or HEIRS.has(c) or not _may_return(c):
			continue
		var cap := str(w.factions[c].get("capital0", ""))
		if not w.regions.has(cap) or str(w.regions[cap].get("core", "")) != c:
			continue
		var holder: String = w.regions[cap]["owner"]
		if holder == c or w.alliance_of(c) == "" or not w.allied(c, holder) or w.regions[cap]["neighbors"].any(func(n): return w.at_war(holder, w.regions[n]["owner"])):
			continue
		_come_home(c, holder, cap)
		w.set_owner(cap, c)

const VICHY_HOME := ["vichy", "lyon", "marseille", "toulouse", "montpellier", "nice", "corsica", "limoges", "savoy"]
const FREE_FRENCH := ["AEF", "NCL", "PYF"]

func vichy(by: String) -> void:
	## June 1940: the south of France and most of the empire obey the new government in Vichy, which is out of the war.
	if sim_player() == "FRA" or w.factions["VIC"]["alive"]:
		return
	revive("VIC")
	var v: Dictionary = w.factions["VIC"]
	v["capital"] = "vichy" if w.regions.has("vichy") else w.factions["FRA"]["capital"]
	v["war_support"] = 25.0
	for id in w.regions.keys():
		var r: Dictionary = w.regions[id]
		if id in VICHY_HOME and w.at_war("FRA", r["owner"]) or r["owner"] == "FRA" and not str(r.get("core", "")) in FREE_FRENCH and not str(r.get("country", "")) in FREE_FRENCH:
			for a in w.armies_in(id, "FRA"):
				a["faction"] = "VIC"
				a.erase("general")
			w._stale = true
			w.set_owner(id, "VIC")
			r["unrest"] = 0
			for a in w.armies_in(id):
				if a["faction"] != "VIC":
					send_home(a)
	# The last British and Commonwealth troops leave from Brittany and the Gironde, and what they held falls to the victor.
	var friends: Array = w.factions.keys().filter(func(f): return f != "FRA" and w.alliance_of(f) == "ALLIES" and w.factions[f].get("ai", true))
	evacuate(friends, ["FRA", "BEL", "NLD", "LUX"], {"men": 0.1, "arms": 0.4})
	for id in w.regions.keys():
		if str(w.regions[id].get("country", "")) in ["FRA", "BEL", "NLD", "LUX"] and id != "corsica" and w.regions[id]["owner"] in friends + ["FRA"] and w.armies_in(id).is_empty():
			w.set_owner(id, by)
	v["capital0"] = v["capital"]
	v["home_vp"] = maxf(1.0, home_vp_now("VIC"))
	v["home_vp"] = 1.0
	_new_capital("FRA") if not w.regions_of("FRA").is_empty() else null
	w.factions["FRA"]["leader"] = {"name": "Charles de Gaulle", "name_en": "Charles de Gaulle", "title": "Leader of the Free French", "photo": ""}
	w.note("exile", "Marshal Pétain signs an armistice. His government in Vichy keeps the south and most of the empire; de Gaulle calls on the French to fight on", {"faction": "VIC"})

func evacuate(of: Array, lands: Array, lose := {"men": 0.15, "arms": 0.6}) -> int:
	## The armies of these countries leave these lands by sea for home; the heavy weapons stay on the beach. Returns how many came home.
	var n := 0
	for a in w.armies.values():
		if not a["faction"] in of or a.has("voyage") or not str(w.regions[a["region"]].get("country", "")) in lands or w.factions[a["faction"]]["capital"] == a["region"]:
			continue
		var home := harbour(a["faction"])
		if home == "":
			continue
		for op in w.offensives.duplicate():
			if a["id"] in op.get("armies", []) and w.factions[op["faction"]].get("ai", true):
				sim.offensives.cancel(op["id"])
		var had: Dictionary = Machines.of(a).duplicate()
		for k in had:
			sim.machines.write_off([a["id"]], k, int(int(had[k]) * float(lose["arms"])))
		sim.machines.write_off_people([a["id"]], int(Machines.men_of(a) * float(lose["men"])))
		if not w.armies.has(a["id"]):
			continue
		a["org"] = minf(float(a["org"]), 0.35)
		w.move_army(a, home)
		n += 1
	return n

func harbour(f: String) -> String:
	## Where the troops of a country come ashore: the capital, or for the Commonwealth and the exiles in Europe the British one.
	var c: String = w.factions[f]["capital"]
	if w.alliance_of(f) == "ALLIES" and w.factions.has("GBR") and w.factions["GBR"]["alive"] and w.regions.has(w.factions["GBR"]["capital"]) \
			and w.regions[w.factions["GBR"]["capital"]]["owner"] == "GBR":
		return w.factions["GBR"]["capital"]
	return c if w.regions.has(c) and w.regions[c]["owner"] == f else ""

func send_home(a: Dictionary) -> void:
	## An army on land that is no longer open to it goes to the nearest land of its own side; without a way there, to its capital.
	var seen := {a["region"]: true}
	var queue: Array = [a["region"]]
	var i := 0
	while i < queue.size():
		var cur: String = queue[i]
		i += 1
		if w.allied(a["faction"], w.regions[cur]["owner"]):
			w.move_army(a, cur)
			return
		for n in w.regions[cur]["neighbors"]:
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	if w.regions.has(w.factions[a["faction"]]["capital"]):
		w.move_army(a, w.factions[a["faction"]]["capital"])

func strays() -> void:
	## Troops that a peace, a new alliance or a fall has left where they may not be.
	for a in w.armies.values():
		if a["faction"] == "" or not w.factions.has(a["faction"]):
			continue
		if not w.factions[a["faction"]]["alive"]:
			sim.dissolve(a, true)
		elif not w.may_enter(a["faction"], a["region"]) and not a.has("voyage"):     # ships look for a port themselves (gc_sim._voyages)
			send_home(a)
			a.erase("goal")
			a["move_to"] = ""

func cede(ids: Array, to: String, for_good := true) -> void:
	## Land signed over without a fight.
	for id in ids:
		if not w.regions.has(id) or not w.factions.has(to):
			continue
		if not w.factions[to]["alive"]:
			revive(to)
		w.set_owner(id, to)
		w.regions[id]["unrest"] = 0
		if for_good:
			w.regions[id]["core"] = to
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if fd["alive"] and not w.regions_of(f).is_empty() and (not w.regions.has(fd["capital"]) or w.regions[fd["capital"]]["owner"] != f):
			_new_capital(f)
	strays()

# ------------------------------------------------------------------ army templates (data/world1939/templates.json: {"default": {kind: units}, country: {kind: units}})

var _kinds := {}

func template(f: String, kind: String) -> Dictionary:
	if _kinds.is_empty() and w.data_dir != "":
		var d = w.read_json(str(w.data_dir).path_join("templates.json"))
		_kinds = d if d is Dictionary else {}
	var x = _kinds.get(f, {}).get(kind, _kinds.get("default", {}).get(kind, {"rifles": 5, "mg": 1}))
	var out := {}
	for k in x:
		if w.units.has(k):
			out[k] = int(x[k])
	return out if not out.is_empty() else {"rifles": 5}

# ------------------------------------------------------------------ what events can do in a world war (called by gc_events)

const EFFECTS := ["enter", "leave", "cede", "annex", "return", "pact", "quiet", "wake", "truce", "fleet", "yard", "industry", "fall", "switch", "vichy", "torch",
	"shock", "edge", "tide", "gather", "evacuate", "head", "armies", "ashore", "wars", "bring_back"]

func _lands(ef: Dictionary) -> Array:
	## The regions an effect speaks of: "regions", or all with the core / of the country named, held by one of "from" when given.
	var ids: Array = ef.get("regions", [])
	if ef.has("core"):
		ids = w.regions.keys().filter(func(id): return str(w.regions[id].get("core", "")) == str(ef["core"]))
	elif ef.has("country"):
		var c = ef["country"]
		ids = w.regions.keys().filter(func(id): return str(w.regions[id].get("country", "")) in (c if c is Array else [c]))
	if ef.has("from"):
		ids = ids.filter(func(id): return w.regions.has(id) and w.regions[id]["owner"] in ef["from"])
	return ids.filter(func(id): return w.regions.has(id))

func effect(ef: Dictionary, this: String) -> void:
	var of: String = sim.events.who(ef.get("of", "THIS"), this)
	match str(ef["do"]):
		"enter":
			if w.factions.has(of) and w.factions[of]["alive"]:
				enter(of, str(ef["to"]), str(ef.get("words", "")))
		"leave":
			if w.factions.has(of):
				calm(of)
				w.factions[of]["alliance"] = str(ef.get("to", ""))
				strays()
		"cede":
			cede(_lands(ef), str(ef["to"]), bool(ef.get("for_good", true)))
		"annex":
			_annex(of, str(ef["by"]), str(ef.get("how", "annexed")))
		"return":                  # what `from` took of the land of `of` goes back
			for id in _lands({"core": of, "from": ef["from"]}):
				w.set_owner(id, of)
			strays()
		"pact":
			pact(str(ef["a"]), str(ef["b"]))
		"quiet":
			sleep(str(ef["a"]), str(ef["b"]), int(ef.get("turns", 24)))
		"wake":
			for b in (ef["b"] if ef["b"] is Array else [ef["b"]]):
				wake(str(ef["a"]), str(b))
		"truce":
			for p in [[ef["a"], ef["b"]], [ef["b"], ef["a"]]]:
				if w.factions.has(p[0]):
					w.factions[p[0]].get_or_add("truce", {})[p[1]] = w.turn + int(ef.get("turns", 200))
		"fleet":
			if w.factions.has(of):
				w.factions[of]["fleet"] = maxf(0.0, sim.sea.fleet(of) + float(ef["add"]))
		"yard":
			if w.factions.has(of):
				w.factions[of]["yard"] = maxf(0.0, float(w.factions[of].get("yard", 0.0)) + float(ef["add"]))
		"industry":
			if w.factions.has(of):
				w.factions[of]["bonus_supply"] = maxf(0.3, float(w.factions[of].get("bonus_supply", 1.0)) + float(ef["add"]))
		"fall":
			if w.factions.has(of) and w.factions[of]["alive"]:
				fall(of, str(ef["by"]))
		"switch":
			if w.factions.has(of) and w.factions[of]["alive"] and w.factions.has(str(ef["by"])):
				_switch(of, str(ef["by"]))
		"vichy":
			vichy(str(ef["by"]))
		"torch":
			_torch()
		"shock":                   # surprise: the armies lose their order
			for a in w.armies_of(of):
				if not ef.has("in") or str(w.regions[a["region"]].get("country", "")) in ef["in"]:
					a["org"] = clampf(float(a["org"]) + float(ef["add"]), 0.1, 1.0)
		"edge":                    # the armies fight better or worse for some weeks, everywhere or on the land of the countries in "in"
			if w.factions.has(of):
				var list: Array = w.factions[of].get("edges", []).filter(func(e): return int(e["until"]) > w.turn)
				list.append({"mult": float(ef["mult"]), "until": w.turn + int(ef["turns"]), "in": ef.get("in", []), "why": str(ef.get("why", ""))})
				w.factions[of]["edges"] = list
		"tide":                    # the ships count for more or less in one of the waters for some weeks
			if w.factions.has(of):
				var now: Array = w.factions[of].get("tides", []).filter(func(e): return int(e["until"]) > w.turn)
				now.append({"mult": float(ef["mult"]), "until": w.turn + int(ef["turns"]), "water": str(ef["water"]), "why": str(ef.get("why", ""))})
				w.factions[of]["tides"] = now
				sim.sea.refresh()
		"evacuate":                # by sea out of a lost land
			var who_goes: Array = ef["who"] if ef["who"] is Array else [ef["who"]]
			evacuate(who_goes, ef["lands"], {"men": float(ef.get("men", 0.15)), "arms": float(ef.get("arms", 0.6))})
		"gather":                  # the computer's generals move everybody they can spare to these regions; a player does it himself
			if w.factions.has(of):
				w.factions[of]["gather"] = {"regions": ef["regions"], "until": w.turn + int(ef["turns"])}
		"head":
			if w.factions.has(of):
				w.factions[of]["leader"] = {"name": str(ef["name"]), "name_en": str(ef["name"]), "title": str(ef["title"]), "photo": ""}
		"armies":
			_armies(of, ef)
		"ashore":
			for id in ef["regions"]:
				if w.regions.has(id) and w.factions.has(of) and w.factions[of]["alive"]:
					sim.events.landing(of, id, template(of, str(ef.get("kind", "inf"))))
		"wars":
			for a in (ef["a"] if ef["a"] is Array else [ef["a"]]):
				var x: String = sim.events.who(a, this)
				if w.factions.has(x) and w.factions[x]["alive"] and w.factions.has(str(ef["b"])) and w.factions[str(ef["b"])]["alive"]:
					w.declare_war(x, str(ef["b"]))
		"bring_back":
			if w.factions.has(of) and not w.factions[of]["alive"]:
				revive(of)

func _armies(of: String, ef: Dictionary) -> void:
	## New armies of a country, one after the other to the regions named that it may still use, else around its capital.
	if not w.factions.has(of) or not w.factions[of]["alive"]:
		return
	var at: Array = ef.get("regions", []).filter(func(id): return w.regions.has(id) and w.may_enter(of, id) and w.hostile_power_in(id, of) <= 0.0)
	if at.is_empty():
		at = [w.factions[of]["capital"]]
	for i in int(ef.get("n", 1)):
		if w.regions.has(at[i % at.size()]):
			sim.machines.gift(w.add_army(of, at[i % at.size()], template(of, str(ef.get("kind", "inf")))))

func _annex(f: String, by: String, how := "annexed") -> void:
	if not w.factions.has(f) or not w.factions[f]["alive"] or not w.factions.has(by):
		return
	_surrender_army(f)
	calm(f)
	cede(w.regions_of(f), by, false)
	w.factions[f]["alive"] = false
	w.factions[f]["state"] = "beaten"
	w.note("exile", "%s is %s by %s" % [w._fname(f), how, w._fname(by)], {"faction": f, "by": by})

func _torch() -> void:
	## November 1942: French Africa goes over to the Allies, the Germans march into the south of France.
	if not w.factions.has("VIC") or not w.factions["VIC"]["alive"]:
		return
	if not w.factions["FRA"]["alive"]:
		revive("FRA")
		w.factions["FRA"]["alliance"] = "ALLIES"
	w.factions["FRA"]["state"] = "exile"
	var ax := leader("AXIS")
	for e in w.enemies_of("GBR"):
		w.open_war("FRA", e)
	for id in w.regions_of("VIC"):
		var c := str(w.regions[id].get("country", ""))
		var to := "FRA"
		if (c == "FRA" or id in ["tunis", "sfax"]) and ax != "":
			to = ax
		w.set_owner(id, to)
		w.regions[id]["unrest"] = 0
	for a in w.armies_of("VIC"):
		if w.regions[a["region"]]["owner"] == "FRA":
			a["faction"] = "FRA"
			a.erase("general")
		else:
			sim.dissolve(a, true)
	w._stale = true
	w.factions["VIC"]["alive"] = false
	w.factions["VIC"]["state"] = "beaten"
	_new_capital("FRA")
	if w.regions.has("algiers") and w.regions["algiers"]["owner"] == "FRA":
		w.factions["FRA"]["capital"] = "algiers"
	w.note("exile", "French Africa joins the Allies; German troops march into the south of France", {"faction": "VIC"})
	strays()

func describe(ef: Dictionary, this: String) -> String:
	## One short line for the player, "" when the text of the event says it.
	var of: String = sim.events.who(ef.get("of", "THIS"), this)
	var name: String = w._fname(of)
	var add := float(ef.get("add", 0.0))
	match str(ef["do"]):
		"enter":
			return "%s joins %s" % [name, name_of(str(ef["to"]))]
		"leave":
			return "%s leaves its alliance and makes peace" % name
		"cede":
			var ids := _lands(ef)
			var words: Array = ids.slice(0, 4).map(func(id): return str(w.regions[id]["name"]))
			return "%s goes to %s" % [", ".join(words) + (" and %d more regions" % (ids.size() - 4) if ids.size() > 4 else ""), w._fname(str(ef["to"]))] if not ids.is_empty() else ""
		"annex":
			return "%s %s %s" % [w._fname(str(ef["by"])), "occupies" if str(ef.get("how", "")) == "occupied" else "annexes", name]
		"return":
			return "%s gets back the land it lost" % name
		"pact":
			return "%s and %s fight side by side" % [name_of(str(ef["a"])), name_of(str(ef["b"]))]
		"quiet":
			return "a quiet front between %s and %s for %d weeks" % [w._fname(str(ef["a"])), w._fname(str(ef["b"])), int(ef.get("turns", 24))]
		"truce":
			return "neither %s nor %s may attack the other for %d weeks" % [w._fname(str(ef["a"])), w._fname(str(ef["b"])), int(ef.get("turns", 200))]
		"fleet":
			return "the fleet of %s %s by %d" % [name, "grows" if add > 0.0 else "shrinks", absi(int(add))]
		"yard":
			return "the shipyards of %s work %s" % [name, "faster" if add > 0.0 else "more slowly"]
		"industry":
			return "the supply income of %s %s by %d%%" % [name, "grows" if add > 0.0 else "falls", absi(roundi(add * 100.0))]
		"fall":
			return "%s capitulates" % name
		"switch":
			return "%s changes sides" % name
		"vichy":
			return "a new French government in Vichy"
		"torch":
			return "French Africa goes over to the Allies, Germany occupies the south of France"
		"shock":
			return "the armies of %s are %s" % [name, "rested and in good order" if add > 0.0 else ("thrown into confusion" if add <= -0.3 else "tired and in some disorder")]
		"edge":
			var much := roundi(absf(float(ef["mult"]) - 1.0) * 100.0)
			return "the armies of %s fight %d%% %s%s%s" % [name, much, "better" if float(ef["mult"]) > 1.0 else "worse", " there" if ef.has("in") else "",
				" for %d weeks" % int(ef["turns"]) if int(ef["turns"]) < 200 else " from now on"] + (". " + str(ef["why"]) if str(ef.get("why", "")) != "" else "")
		"tide":
			return "the ships of %s fight with %s times their strength in the %s for %d weeks" % [name, ("%.1f" % float(ef["mult"])).trim_suffix(".0"), sim.sea.WATERS[str(ef["water"])], int(ef["turns"])]
		"evacuate":
			var lands: Array = ef["lands"].map(func(c): return w._fname(c))
			return "the armies in %s go home by sea and leave %d%% of their heavy weapons" % [", ".join(lands), roundi(100.0 * float(ef.get("arms", 0.6)))]
		"head":
			return "%s leads %s" % [ef["name"], name]
		"armies":
			var n := int(ef.get("n", 1))
			return "%d new armies for %s" % [n, name] if n > 1 else "a new army for %s" % name
		"ashore":
			var words: Array = ef["regions"].filter(func(id): return w.regions.has(id)).map(func(id): return str(w.regions[id]["name"]))
			return "%s lands in %s" % [name, ", ".join(words)]
		"wars":
			var who: Array = (ef["a"] if ef["a"] is Array else [ef["a"]]).map(func(a): return w._fname(sim.events.who(a, this)))
			return "war: %s against %s" % [", ".join(who), w._fname(str(ef["b"]))]
		"bring_back":
			return "%s is a state again" % name
	return ""
