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
const RESTORE_FROM := 60        # before this week nobody brings a fallen country back
const HEIRS := {"SVK": "CZE", "MAN": "CHI", "MEN": "CHI"}       # whose land a puppet's is when it is gone

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation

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

func living(f: String) -> bool:
	## Still somebody: on the map or in exile.
	return w.factions.has(f) and (w.factions[f]["alive"] or state(f) == "exile")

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

func wake(a: String, b: String) -> void:
	w.quiet.erase(w.war_key(a, b))

func asleep(a: String, b: String) -> bool:
	return int(w.quiet.get(w.war_key(a, b), -1)) > w.turn

# ------------------------------------------------------------------ how a country falls

func limit(f: String) -> float:
	## A people that does not back the war gives up earlier.
	return clampf(float(LIMIT.get(f, LIMIT_ANY)) + (50.0 - float(w.factions[f].get("war_support", 50.0))) / 250.0, 0.05, 0.95)

func check() -> void:
	## After every week.
	for f in w.factions.keys():
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or w.enemies_of(f).is_empty():
			continue
		var cap := str(fd.get("capital0", fd["capital"]))
		if state(f) == "exile" or not w.regions.has(cap):
			continue
		var holder: String = w.regions[cap]["owner"]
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
			for e in w.enemies_of(f):
				w.make_peace(f, e)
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
	var left: Array = w.regions_of(f).filter(func(id): return colonies or str(w.regions[id].get("country", "")) == f)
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
	## Free Poles, Czechs, Norwegians: they fight on under the flag of the leading ally.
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
	if w.regions[fd["capital"]]["owner"] == f:
		return
	var best := ""
	var score := -1.0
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
	for e in w.enemies_of(f):
		w.make_peace(f, e)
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
	for e in w.enemies_of(f):
		w.make_peace(f, e)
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
	for e in foes:
		w.make_peace(f, e)
	w.factions[f]["alive"] = false
	w.factions[f]["state"] = "beaten"
	for p in PUPPETS.get(f, []):
		if w.factions.has(p) and w.factions[p]["alive"] and p != sim_player():
			_surrender_army(p)
			for id in w.regions_of(p):
				_restore(id, str(HEIRS.get(p, by)))
			for e in w.enemies_of(p):
				w.make_peace(p, e)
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

func freed(id: String, taker: String) -> String:
	## Who gets a region that `taker` has just won: its rightful owner when that country fights on the taker's side (also from exile).
	var c := str(w.regions[id].get("core", ""))
	c = str(HEIRS.get(c, c))
	if c == "" or c == taker or not living(c) or w.at_war(c, taker):
		return taker
	if w.alliance_of(c) != "" and w.allied(c, taker) or (state(c) == "exile" and w.alliance_of(c) == ""):
		if not w.factions[c]["alive"]:
			if w.turn < RESTORE_FROM:
				return taker
			var lead := leader(w.alliance_of(taker))
			revive(c)
			if w.alliance_of(c) == "":
				w.factions[c]["alliance"] = w.alliance_of(taker)
			for e in w.enemies_of(lead if lead != "" else taker):
				w.open_war(c, e)
			w.factions[c]["capital"] = id
			w.note("exile", "%s is free again: its government returns to %s" % [w._fname(c), w.regions[id]["name"]], {"faction": c, "region": id})
		elif str(w.factions[c].get("capital0", "")) == id:
			w.factions[c]["capital"] = id
			w.factions[c]["state"] = ""
		return c
	return taker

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
	v["capital0"] = v["capital"]
	v["home_vp"] = maxf(1.0, home_vp_now("VIC"))
	v["home_vp"] = 1.0
	_new_capital("FRA") if not w.regions_of("FRA").is_empty() else null
	w.note("exile", "Marshal Pétain signs an armistice. His government in Vichy keeps the south and most of the empire; de Gaulle calls on the French to fight on", {"faction": "VIC"})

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
		elif not w.may_enter(a["faction"], a["region"]):
			send_home(a)
			a.erase("goal")
			a.erase("voyage")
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
