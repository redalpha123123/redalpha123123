extends RefCounted
## The referee of the side targets in a running battle (gc_targets.gd puts them there). Once a second main.gd tells it who is alive and where;
## it says which target has just fallen, and which of our groups can be sent at one.
## A target is done when its garrison is dead or has surrendered, when its machines are burnt, or when our men have held its place for CLEAR
## seconds with nobody of theirs in it. A forward post of ours is lost the same way round.

const Targets := preload("gc_targets.gd")
const Finish := preload("gc_finish.gd")
const CLEAR := 8.0
const AROUND := 45.0            # metres around the zone in which its garrison stands at the first second
const KIND := {"rifles": 0, "mg": 1, "at": 2, "atgm": 2, "mortar": 3, "tanks": 5, "ifv": 6, "artillery": 8, "grad": 9, "apc": 14}      # campaign_unit.gd Kind
const TANK := 5
const GUN_GROUPS := ["OUR GUNS", "OUR MORTARS", "OUR MORTAR"]

var mission := {}
var all := []                   # the entries of Targets.list with "state": open | done | lost, "sent": our groups on their way, "shelled": our guns on it
var _most := {}                 # unit id -> [most men, most machines] seen of it
var _looked := false

func _init(m: Dictionary, airfield := "") -> void:
	mission = m
	all = Targets.list(m, airfield)
	for x in all:
		x.merge({"state": "open", "sent": [], "shelled": [], "ids": [], "seen": false, "since": -1.0})

func keep() -> Dictionary:
	## For a battle that waits (gc_hold.gd).
	return {"all": all, "most": _most, "looked": _looked}

func go_on(was: Dictionary) -> void:
	all = was["all"]
	_most = was["most"]
	_looked = was["looked"]

func open() -> Array:
	return all.filter(func(x): return x["state"] == "open")

func gone(name: String) -> bool:
	## Is this group of theirs a target that has fallen? Some of its men may have run away alive; for the officers' plan it is dead.
	return all.any(func(x): return x["group"] == name and x["state"] == "done")

func sent(name: String, place: String) -> void:
	## This group of ours goes to this place now, and to no other.
	for x in all:
		x["sent"].erase(name)
		if x["place"] == place and x["state"] == "open":
			x["sent"].append(name)

func tick(units: Array, t: float, alive: Callable) -> Array:
	## units: [{id, side, kind, men, hulls, pos: Vector2 | null}]; alive(group) -> how many of a group still fight. Returns the entries that changed now.
	var now := {}
	for u in units:
		now[int(u["id"])] = u
		var m: Array = _most.get_or_add(int(u["id"]), [0, 0])
		m[0] = maxi(m[0], int(u["men"]))
		m[1] = maxi(m[1], int(u["hulls"]))
	if not _looked and units.any(func(u): return int(u["side"]) == 1 and u.get("pos") is Vector2):
		_looked = true
		_find(units)
	var out := []
	for x in open():
		if _over(x, now, units, t, alive):
			x["state"] = "lost" if x["kind"] == "post" else "done"
			out.append(x)
	return out

func _find(units: Array) -> void:
	## Which units are the garrison of which target: the nearest ones of the right kind.
	var taken := {}
	for x in all:
		if x["at"].is_empty():
			continue
		var side := 0 if x["kind"] == "post" else 1
		var at := Vector2(x["at"][0], x["at"][1])
		for id in x["units"]:
			var best := -1
			var far := float(x["r"]) + AROUND
			for u in units:
				if int(u["side"]) != side or taken.has(int(u["id"])) or not u.get("pos") is Vector2 or (KIND.has(id) and int(u["kind"]) != KIND[id]):
					continue
				if at.distance_to(u["pos"]) < far:
					far = at.distance_to(u["pos"])
					best = int(u["id"])
			if best >= 0:
				taken[best] = true
				x["ids"].append(best)

func _gone(id: int, now: Dictionary) -> bool:
	## A foot unit is gone with its men; a machine or a gun when it burns or nobody is left to serve it.
	var most: Array = _most.get(id, [0, 0])
	var u: Dictionary = now.get(id, {"men": 0, "hulls": 0})
	return (most[0] > 0 and int(u["men"]) == 0) or (most[1] > 0 and int(u["hulls"]) == 0)

func _over(x: Dictionary, now: Dictionary, units: Array, t: float, alive: Callable) -> bool:
	if x["kind"] == "armour":
		return burnt(units) >= wanted(x)
	var here := int(alive.call(x["group"]))
	x["seen"] = x["seen"] or here > 0
	if x["kind"] != "post":
		if x["seen"] and here == 0:
			return true
		if not x["ids"].is_empty() and x["ids"].size() >= x["units"].size() and x["ids"].all(func(id): return _gone(id, now)):
			return true
	# Whose is the place?
	var mine := 1 if x["kind"] == "post" else 0         # the side that would take it
	var at := Vector2(x["at"][0], x["at"][1]) if not x["at"].is_empty() else Vector2.INF
	var there := [0, 0]
	for u in units:
		if u.get("pos") is Vector2 and int(u["side"]) in [0, 1] and at.distance_to(u["pos"]) <= float(x["r"]) + (10.0 if int(u["side"]) != mine else 0.0) \
				and (int(u["men"]) > 0 or int(u["hulls"]) > 0):
			there[int(u["side"])] += 1
	if there[mine] > 0 and there[1 - mine] == 0:
		if float(x["since"]) < 0.0:
			x["since"] = t
		return t - float(x["since"]) >= CLEAR
	x["since"] = -1.0
	return false

func burnt(units: Array) -> int:
	## Their tanks lost so far.
	var now := {}
	for u in units:
		now[int(u["id"])] = u
		if int(u["side"]) == 1 and int(u["kind"]) == TANK:
			_most.get_or_add(int(u["id"]), [int(u["men"]), int(u["hulls"])]).resize(3)
			_most[int(u["id"])][2] = TANK
	var n := 0
	for id in _most:
		if _most[id].size() > 2:
			n += maxi(0, int(_most[id][1]) - int(now.get(id, {"hulls": 0})["hulls"]))
	return n

static func wanted(x: Dictionary) -> int:
	return maxi(1, int(ceil(x["units"].size() * 0.5)))

func close(won: bool, units: Array) -> Array:
	## The battle is over: [{kind, state: done | missed | kept | lost, name, place}]. On a field without an enemy whatever he left is ours.
	var empty := won and Finish.strength(units, 1) == 0
	return all.map(func(x):
		var s := str(x["state"])
		if x["kind"] == "post":
			s = "kept" if s == "open" and won else "lost"
		elif s != "done":
			s = "done" if empty and x["kind"] != "armour" else "missed"
		return {"kind": x["kind"], "state": s, "name": x["name"], "place": x["place"]})

# ------------------------------------------------------------------ our men

func who(x: Dictionary, alive: Callable) -> String:
	## The group to send at a target: the team told off for it, else a small group on foot that is not busy with another one. Who is on the way there
	## already is not asked again. "" when there is nobody.
	var best := ""
	var most := -INF
	var busy := []
	for o in open():
		busy.append_array(o["sent"])
	for g in mission.get("groups", []):
		if g["side"] != "PLAYER" or g["name"] in GUN_GROUPS or g["name"] in x["sent"] or int(alive.call(g["name"])) <= 0:
			continue
		var foot: Array = g["units"].filter(func(u): return not u in Targets.HULLS and not u in Targets.GUNS)
		var p: float = -3.0 * g["units"].size()
		p += 100.0 if g["name"] == Targets.TEAM else 0.0
		p -= 200.0 if g["name"] in busy else 0.0
		p -= 50.0 if g.get("target", "") == "post" and x["kind"] != "post" else 0.0
		if x["kind"] in ["tank", "park", "armour"]:
			p += 40.0 if g["units"].any(func(u): return u in Targets.TANK_KILLERS or u == "tanks") else 0.0
		elif foot.is_empty():
			p -= 40.0
		if p > most:
			most = p
			best = g["name"]
	return best

func order(x: Dictionary, alive: Callable) -> Dictionary:
	## What the team is told: go in, hunt the tanks, or help our post.
	if x["kind"] == "park":
		return {"do": "PURSUE", "target": x["group"]}
	if x["kind"] == "armour":
		var there: Array = x["groups"].filter(func(g): return int(alive.call(g)) > 0)
		return {"do": "PURSUE", "target": there[0]} if not there.is_empty() else {}
	return {"do": "DEFEND AN AREA" if x["kind"] == "post" else "ATTACK", "place": x["place"]}

func guns(x: Dictionary, alive: Callable) -> Array:
	## Our guns and mortars that could fire at the target.
	return [] if x["place"] == "" or x["kind"] == "post" else GUN_GROUPS.filter(func(g): return int(alive.call(g)) > 0)

func back(name: String, taken: bool) -> Dictionary:
	## The next order for a group that has done its job, while the officers lead.
	var g := Targets.group(mission, name)
	if g.is_empty():
		return {}
	var goal := str(mission["objectives"][0].get("place", ""))
	if g.has("post"):
		return {"do": "HOLD", "place": g["post"]}
	if name in GUN_GROUPS:
		return {"do": "HOLD", "place": str(g["at"])} if taken or not g.get("auto", {}).is_empty() else {"do": "FIRE MISSION", "place": goal}
	if str(mission["objectives"][0]["do"]) == "RAID":
		return {"do": "WITHDRAW", "place": str(mission["objectives"][0]["to"])}
	return {"do": "DEFEND AN AREA" if taken else "ATTACK", "place": goal}
