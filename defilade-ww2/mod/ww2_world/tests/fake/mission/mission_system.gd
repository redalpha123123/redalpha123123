extends RefCounted
## A stand-in for Defilade's mission system, for tests without the game: the calls main.gd makes (alive, give, objective_state, started, ended, t),
## a mission file read by the rules we know, and squads that walk to where they are told and shoot whoever is near. It says nothing about how
## well the real game fights; it shows that the mod asks for the right things and counts what happens.

const KIND := {"rifles": 0, "mg": 1, "at": 2, "atgm": 2, "mortar": 3, "recon": 0, "tanks": 5, "ifv": 6, "artillery": 8, "grad": 9, "apc": 14, "ammo_truck": 12}
const MEN := {"rifles": 5, "mg": 3, "at": 3, "atgm": 3, "mortar": 4, "recon": 4, "tanks": 3, "ifv": 3, "artillery": 4, "grad": 3, "apc": 2, "ammo_truck": 1}
const HULLS := {"tanks": 1, "ifv": 1, "apc": 1, "ammo_truck": 1, "artillery": 2, "grad": 2}      # units.json "hulls"
const RANGE := 110.0

class Squad extends RefCounted:
	var id := 0
	var side := 0
	var kind := 0
	var men := []
	var hulls := []
	var pos = null
	var group := ""
	var order := {}

class File extends RefCounted:
	var m := {}
	func mission_name() -> String:
		return str(m.get("name", ""))
	func objectives() -> Array:
		return m["objectives"]

var mf = null
var m := {}
var t := 0.0
var started := false
var ended = null
var why = null
var grps := {}
var units := []
var given := []                 # [[t, group, order]]
var bad := []                   # what the mod asked for and the mission does not have
var rng := RandomNumberGenerator.new()
var edge := 1.0                 # how much better ours shoot
var _states := {}
var _since := {}
var _fired := {}
var _man := 1

func setup(name: String, mission: Dictionary) -> void:
	m = mission.duplicate(true)
	m["name"] = name
	mf = File.new()
	mf.m = m
	rng.seed = 7
	for o in m["objectives"]:
		_states[o["name"]] = "open"
	for g in m["groups"]:
		grps[g["name"]] = g
		if not g.has("arrive"):
			_spawn(g)
	started = true

func copy(new_ids := false) -> RefCounted:
	## What Defilade's own save would keep of the mission. new_ids: a save that numbers its units anew.
	var c = get_script().new()
	for k in ["m", "grps", "bad", "_states", "_since", "_fired"]:
		c.set(k, get(k).duplicate(true))
	for k in ["t", "started", "ended", "why", "edge", "_man"]:
		c.set(k, get(k))
	c.rng.seed = rng.seed
	c.rng.state = rng.state
	c.mf = File.new()
	c.mf.m = c.m
	for u in units:
		var s := Squad.new()
		for k in ["id", "side", "kind", "pos", "group"]:
			s.set(k, u.get(k))
		s.men = u.men.duplicate(true)
		s.hulls = u.hulls.duplicate(true)
		s.order = u.order.duplicate(true)
		if new_ids:
			s.id += 5000
		if not new_ids or not s.men.is_empty():
			c.units.append(s)
	return c

func _place(p) -> Vector2:
	if p is String:
		if not m["names"].has(p):
			bad.append("no place " + p)
			return Vector2(1417, 1640)
		p = m["names"][p].get("zone", m["names"][p].get("point"))
	return Vector2(p[0], p[1])

func _zone(name: String) -> Array:
	return [_place(name), float(m["names"].get(name, {}).get("r", 30))]

func _spawn(g: Dictionary) -> void:
	var from = g["at"]
	if g.has("arrive"):
		from = g["arrive"]["from"]
	for i in g["units"].size():
		var u: String = g["units"][i]
		var s := Squad.new()
		s.id = units.size() + 1
		s.side = 0 if g["side"] == "PLAYER" else 1
		s.kind = KIND.get(u, 0)
		if not KIND.has(u):
			bad.append("no unit " + u)
		for k in MEN.get(u, 5):
			s.men.append({"id": _man, "campaign_man": _man})
			_man += 1
		for k in int(HULLS.get(u, 0)):
			s.hulls.append({"hp": 1.0})
		s.pos = _place(from) + Vector2((i % 5) * 6.0 - 12.0, (i / 5) * 6.0)
		s.group = g["name"]
		s.order = g.get("order", {})
		units.append(s)

func alive(name) -> int:
	return units.filter(func(u): return u.group == str(name)).reduce(func(n, u): return n + u.men.size(), 0)

func give(name, order: Dictionary) -> void:
	given.append([t, str(name), order])
	if not grps.has(str(name)):
		bad.append("no group " + str(name))
	if order.has("place"):
		_place(order["place"])
	if order.has("target") and not grps.has(order["target"]):
		bad.append("no target " + str(order["target"]))
	for u in units:
		if u.group == str(name):
			u.order = order

func objective_state(name) -> String:
	return str(_states.get(name, "open"))

func _near(u: Squad, far: float) -> Squad:
	var best: Squad = null
	for o in units:
		if o.side != u.side and not o.men.is_empty() and o.pos.distance_to(u.pos) < far:
			far = o.pos.distance_to(u.pos)
			best = o
	return best

func step(dt: float) -> void:
	t += dt
	for u in units:
		if u.men.is_empty():
			continue
		var todo := str(u.order.get("do", "HOLD"))
		var to = u.pos
		if u.order.has("place") and todo != "FIRE MISSION":
			to = _place(u.order["place"])
		elif u.order.has("target"):
			for o in units:
				if o.group == u.order["target"] and not o.men.is_empty():
					to = o.pos
		var foe := _near(u, RANGE)
		if u.pos.distance_to(to) > 6.0 and (foe == null or todo in ["WITHDRAW", "MOVE", "PURSUE"] or u.pos.distance_to(foe.pos) > 25.0):
			u.pos = u.pos.move_toward(to, 2.2 * dt)
		if todo == "FIRE MISSION" and u.kind in [3, 8, 9]:
			var mark := _place(u.order["place"])
			for o in units:
				if o.side != u.side and not o.men.is_empty() and o.pos.distance_to(mark) < 40.0 and rng.randf() < 0.006 * dt:
					o.men.pop_back()
			continue
		if foe != null and rng.randf() < 0.05 * dt * (edge if u.side == 0 else 1.0) * sqrt(u.men.size()):
			foe.men.pop_back()
			if not foe.hulls.is_empty() and foe.men.is_empty() and not foe.kind in [8, 9]:        # a gun outlives its crew
				foe.hulls[0]["hp"] = 0.0
	_judge()
	_triggers()

func _judge() -> void:
	var open := false
	for o in m["objectives"]:
		if _states[o["name"]] != "open" or (o.has("after") and _states[o["after"]] != "done"):
			open = open or _states[o["name"]] == "open"
			continue
		var done := false
		match str(o["do"]):
			"TAKE":
				var z := _zone(o["place"])
				done = _in(0, z) > 0 and _in(1, z) == 0
			"HOLD", "DEFEND", "DELAY":
				var p := str(o.get("for", "8:00")).split(":")
				done = t - float(_since.get_or_add(o["name"], t)) >= int(p[0]) * 60 + int(p[1])
			"RAID":
				done = o["groups"].all(func(g): return alive(g) == 0) and _in(0, _zone(o["to"])) > 0
			"REACH":
				done = _in(0, _zone(o["place"])) >= int(o.get("count", 1))
		if done:
			_states[o["name"]] = "done"
		open = open or not done
	if not open and ended == null:
		ended = "won"
		why = "all done"

func _in(side: int, z: Array) -> int:
	return units.filter(func(u): return u.side == side and not u.men.is_empty() and u.pos.distance_to(z[0]) <= z[1]).size()

func _triggers() -> void:
	for tr in m.get("triggers", []):
		if _fired.has(tr["name"]):
			continue
		for w in [tr["when"]] + tr["when"].get("any", []):
			if w.has("after"):
				var p := str(w["after"]).split(":")
				if t < int(p[0]) * 60 + int(p[1]):
					continue
			else:
				continue
			_fired[tr["name"]] = true
			for x in tr["then"]:
				var g := str(x.get("send", x.get("reinforce", "")))
				if grps.has(g):
					_spawn(grps[g])
				elif g != "":
					bad.append("nobody to send: " + g)
				if x.has("order"):
					give(x["order"], x["do"])
				if x.has("fail"):
					_states[x["fail"]] = "failed"
					ended = "lost"
					why = "too late"
			break
