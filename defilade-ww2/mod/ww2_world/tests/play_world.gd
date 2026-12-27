extends SceneTree
## Plays the campaign like a player: every week through the functions behind the buttons of ui/gc_screen.gd, sensibly in one week and
## recklessly in another, and looks after every week whether the world still makes sense.
##   godot --headless --path mod/ww2_world --script res://tests/play_world.gd -- --players DEU,GBR --weeks 60 --seed 1
##       [--mood mixed | sensible | reckless] [--from war_96.json] [--saves 20] [--fight 0.4] [--each 10] [--out world.json]
## Every `saves` weeks the world is saved and loaded, before the first order of the week or in the middle of them, and both play three weeks
## with the same orders: they must stay the same to the last digit.
## In the running world the windows are opened as well (_look): looking must not change anything.
## fight: share of the weeks in which battles are fought by hand, with a mission built and a result made up. Leaves with code 1 when anything is wrong.
const Campaign := preload("res://core/gc_campaign.gd")
const Mission := preload("res://core/gc_mission.gd")
const Purse := preload("res://core/gc_purse.gd")
const Kit := preload("res://core/gc_kit.gd")
const Ground := preload("res://core/gc_ground.gd")
const Targets := preload("res://core/gc_targets.gd")
const Offensive := preload("res://core/gc_offensive.gd")
const Politics := preload("res://core/gc_politics.gd")
const Logistics := preload("res://core/gc_logistics.gd")
const Raids := preload("res://core/gc_raids.gd")

class Errors extends Logger:
	var seen := []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			seen.append("%s:%d %s: %s" % [file, line, function, rationale if rationale != "" else code])

const KEEP := 3                  # weeks the running and the loaded world are played side by side

var errors := Errors.new()
var told := {}                   # each fault once, with the number of times it came
var dice := RandomNumberGenerator.new()
var o := {}
var tally := {}                  # what was ordered how often, and how often it went through
var battles := 0

func _init() -> void:
	OS.add_logger(errors)
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		o[args[i].trim_prefix("--")] = args[i + 1]
	for player in str(o.get("players", "DEU")).split(","):
		for s in str(o.get("seed", "1")).split(","):
			_campaign(player, int(s))
	print("\n%d kinds of faults, %d battles fought by hand" % [told.size(), battles])
	for k in told:
		print("  %4d x %s" % [told[k][0], told[k][1]])
	quit(1 if not told.is_empty() else 0)

func fault(kind: String, text: String) -> void:
	if not told.has(kind):
		told[kind] = [0, text]
		print("FAULT ", text)
	told[kind][0] += 1

# ------------------------------------------------------------------ the campaign

func _campaign(player: String, s: int) -> void:
	var c = Campaign.new()
	if o.has("from"):
		if not c.load_game(o["from"], player, "res://data"):
			fault("from", "cannot read " + str(o["from"]))
			return
	else:
		c.new_game("res://data", "world1939/scenario.json", s, player)
	tally = {}
	var saves := int(o.get("saves", 20))
	var copy = null
	var ends := -1
	var fallen := 0
	var spent := 0
	var weeks := int(o.get("weeks", 60))
	print("--- %s, seed %d, from week %d" % [player, s, c.world.turn])
	for i in weeks:
		if c.phase == c.Phase.OVER or not c.world.factions[player]["alive"]:
			if fallen == 0:
				print("    %s: over in week %d: %s, alive %s (%s), %s" % [player, c.world.turn, c.world.winner, c.world.factions[player]["alive"], c.sim.total.state(player), c.sim.outcome.aim(player).get("verdict", "")])
			fallen += 1
			if c.phase == c.Phase.OVER or fallen > KEEP * 2:      # the war goes on without him, and he may watch it
				break
		var at := "%s seed %d week %d" % [player, s, c.world.turn]
		var now: bool = saves > 0 and i % saves == saves / 2
		var amid: bool = now and (i / saves + s) % 2 == 1      # in the middle of the week's orders
		if now and not amid:
			copy = _again(c, player, at)
		var t0 := Time.get_ticks_msec()
		var mood := _mood(s, c.world.turn)
		_look(c, player)
		var week := "%d|%d|%s" % [s, c.world.turn, player]
		_first(c, player, mood, week)
		if now:
			if amid:
				copy = _again(c, player, at + " after half of the orders")
			ends = i + KEEP
		_rest(c, player, mood, week)
		spent += Time.get_ticks_msec() - t0
		_errors(at + ", " + mood)
		check(c, player, at + ", " + mood)
		if copy != null:
			if not amid:
				_first(copy, player, mood, week)
			_rest(copy, player, mood, week)
			_errors(at + ", " + mood + ", in the loaded world")
			var a = plain(c.world)
			var b = plain(copy.world)
			var d := differs(a, b)
			if d != "":
				fault("save " + d.get_slice(":", 0).left(40), "%s: the loaded world goes another way: %s" % [at, d])
				for k in ["armies", "factions", "regions", "log"]:
					var n := 0
					for i2 in (a[k].size() if a[k] is Array else a[k].keys()):
						var x := differs(a[k][i2], b[k][i2], "%s/%s" % [k, i2]) if b[k] is Array and i2 < b[k].size() or b[k] is Dictionary and b[k].has(i2) else "%s/%s is missing" % [k, i2]
						if x != "" and n < 6:
							n += 1
							print("      ", x.left(300))
			if d != "" or i + 1 >= ends:
				copy = null
		if o.has("each") and (i + 1) % int(o["each"]) == 0:
			var w = c.world
			print("    week %d, %s: %d regions, %d armies, supplies %d, at war with %s, %d ms a week" % [w.turn, w.alliance_of(player), w.regions_of(player).size(),
				w.armies_of(player).size(), int(w.factions[player]["stock"]["supply"]), w.enemies_of(player), spent / (i + 1)])
	if o.has("out"):                      # the last world, to compare two versions of the program
		c.world.save_json(o["out"])
	print("    %s seed %d ends in week %d (%s), %s, %d regions; ordered %s" % [player, s, c.world.turn, c.world.date_key(), c.phase_name(), c.world.regions_of(player).size(), tally])

func _mood(s: int, turn: int) -> String:
	## Whole months of good sense and whole months of folly.
	var m := str(o.get("mood", "mixed"))
	if m != "mixed":
		return m
	dice.seed = hash("%d|%d|mood" % [s, turn / 6])
	return "reckless" if dice.randf() < 0.4 else "sensible"

func _again(c, player: String, at: String):
	var path := "user://play_world.json"
	if o.has("keep"):                     # --keep /tmp/x.json : the save stays for a look at it
		path = o["keep"]
	c.world.save_json(path)
	var x = Campaign.new()
	if not x.load_game(path, player, "res://data"):
		fault("load", at + ": the save cannot be read")
		return null
	var d := differs(plain(c.world), plain(x.world))
	if d != "":
		fault("load " + d.get_slice(":", 0).left(40), "%s: the save has something else: %s" % [at, d])
	return x

func _errors(at: String) -> void:
	for e in errors.seen:
		fault(e.left(160), "%s: script error %s" % [at, e])
	errors.seen.clear()

func plain(world):
	return JSON.parse_string(JSON.stringify(world.to_dict(), "", false, true))

func differs(a, b, at := "") -> String:
	## Where two states part, "" when they are the same.
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s/%s is missing: %s" % [at, k, str(a[k]).left(120)]
		for k in b:
			if not a.has(k):
				return "%s/%s is new: %s" % [at, k, str(b[k]).left(120)]
		for k in a:
			var d := differs(a[k], b[k], at + "/" + str(k))
			if d != "":
				return d
		return ""
	if a is Array and b is Array:
		for i in mini(a.size(), b.size()):
			var d := differs(a[i], b[i], "%s/%d" % [at, i])
			if d != "":
				return d
		return "" if a.size() == b.size() else "%s: %d and %d entries" % [at, a.size(), b.size()]
	if a is float and b is float:
		return "" if a == b or is_nan(a) and is_nan(b) else "%s: %s and %s" % [at, var_to_str(a), var_to_str(b)]
	return "" if a == b else "%s: %s and %s" % [at, str(a).left(200), str(b).left(200)]

# ------------------------------------------------------------------ one week of the player

func some(list: Array):
	return list[dice.randi() % list.size()] if not list.is_empty() else null

func done(what: String, r) -> void:
	var t: Array = tally.get_or_add(what, [0, 0])
	t[0] += 1
	if r is Dictionary and r.get("ok", false) or r is bool and r:
		t[1] += 1

func _first(c, player: String, mood: String, seed_text: String) -> void:
	if c.phase != c.Phase.ORDERS or not c.world.factions[player]["alive"]:
		return
	dice.seed = hash(seed_text)
	var wild := mood == "reckless"
	_cards(c, player)
	_politics(c, player, wild)
	_diplomacy(c, player, wild)
	_works(c, player, wild)

func _rest(c, player: String, mood: String, seed_text: String) -> void:
	if c.phase != c.Phase.ORDERS:
		return
	if not c.world.factions[player]["alive"]:
		c.advise()
		c.step(c.queue().duplicate())
		c.auto_resolve_pending()
		return
	dice.seed = hash(seed_text + "|rest")
	var wild := mood == "reckless"
	c.tactical_battles = dice.randf() < float(o.get("fight", 0.4))
	if not wild or dice.randf() < 0.4:
		c.advise()
	_armies(c, player, wild)
	_operations(c, player, wild)
	_strikes(c, player, wild)
	if dice.randf() < (0.5 if wild else 0.2):
		_sortie(c, player)
	if c.phase != c.Phase.ORDERS:
		return
	var q: Array = c.queue()
	var week := q.duplicate()
	q.clear()
	c.step(week)
	_battles(c, player)

func _cards(c, f: String) -> void:
	## The windows that open by themselves: events, the operation that asks, the debriefing.
	var ev = c.sim.events
	for p in c.world.player_events.duplicate():
		if dice.randf() < 0.1:
			continue                  # left lying: the week answers for him
		var opts: Array = ev.events.get(str(p["id"]), {}).get("options", [])
		if opts.is_empty():
			continue
		ev.choose(str(p["id"]), dice.randi() % opts.size())
		done("event", true)
	c.sim.nation.assign_generals(f)
	var fi = c.sim.field
	var ops = c.sim.offensives
	for op in ops.ops_of(f):
		var id: String = op["id"]
		if not fi.incident_of(op).is_empty():
			done("incident", fi.answer(id, dice.randi() % maxi(1, fi.incident_of(op).get("options", []).size())))
		if str(op["ask"]) == "":
			continue
		match dice.randi() % 6:
			0: ops.launch(id)
			1: ops.postpone(id)
			2: ops.launch(id, true)
			3: ops.cancel(id)
			4: fi.delegate(id)
			_: ops.resume(id)
		done("asked", true)
	var d: Dictionary = fi.debriefing(f)
	if not d.is_empty():
		var to = some(fi.next_targets(d))
		done("debriefing", fi.conclude(d["id"], some(["exploit", "fortify", "rest", "lessons"]) if to != null else some(["fortify", "rest", "lessons"]), str(to) if to != null else ""))

func _politics(c, f: String, wild: bool) -> void:
	var S = c.sim
	var w = c.world
	if dice.randf() < 0.3:
		var line = some(Politics.COURSES.keys())
		done("course", S.politics.set_course(f, line, dice.randi() % Politics.COURSES[line]["options"].size()))
	if dice.randf() < 0.1:
		var r = some(w.regions.keys() if wild else S.offensives.targets(f))
		if r != null:
			done("promise", S.politics.promise(f, r, some(Politics.PROMISE_WEEKS)))
	if S.focus.current(f).is_empty():
		var id = some(S.focus.available(f))
		if id != null:
			done("focus", S.focus.start(f, id))
	elif wild and dice.randf() < 0.1:
		S.focus.cancel(f)
	if dice.randf() < 0.1:
		done("posture", c.set_posture(f, some(S.nation.POSTURE.keys())))
	if dice.randf() < 0.15 and not S.nation.aid_targets(f).is_empty():
		S.nation.cycle_aid(f)
	if dice.randf() < (0.3 if wild else 0.1):
		done("propaganda", S.diplomacy.propaganda(f))
	if dice.randf() < (0.3 if wild else 0.1):
		done("reforms", S.diplomacy.reforms(f))
	if not S.home.of(f).is_empty():
		for what in ["rest", "talk", "call_election"]:
			if dice.randf() < 0.1:
				done(what, S.home.call(what, f))
	if not S.allies.of(f).is_empty() and dice.randf() < 0.3:
		var a = some(w.factions.keys())
		if S.allies.can_trip(f, a, wild)["ok"]:
			done("trip", S.allies.trip(f, a, wild))

func _diplomacy(c, f: String, wild: bool) -> void:
	var D = c.sim.diplomacy
	var w = c.world
	var all: Array = w.factions.keys().filter(func(x): return x != f and w.factions[x]["alive"])
	if dice.randf() < 0.2:
		var ops = c.sim.ops
		var kind = some(ops.OPS.keys())
		done("agents", ops.run(f, kind, f if ops.OPS[kind].get("own", false) else some(all if wild or w.enemies_of(f).is_empty() else w.enemies_of(f))))
		for op in ops.data_ops():
			var at = some(ops.data_targets(op, f))
			if at != null:
				done("scenario operation", ops.run_data(op["id"], f, at))
	if not w.enemies_of(f).is_empty() and dice.randf() < (0.1 if wild else 0.05):
		done("peace", D.offer_peace(f, some(w.enemies_of(f))))
	if wild and dice.randf() < 0.25:
		done("war", D.declare(f, some(all)))
	if wild and dice.randf() < 0.1:
		done("leave", D.leave(f))
	if w.alliance_of(f) == "" and dice.randf() < 0.1 or wild and dice.randf() < 0.1:
		var b = some(D.blocs())
		if b != null:
			var id: String = b["id"] if b is Dictionary else str(b)
			done("join", D.join(f, id))
			done("side", D.side_with(f, id))

func _works(c, f: String, wild: bool) -> void:
	## Recruits, roads, supply, ships.
	var S = c.sim
	var w = c.world
	var own: Array = w.regions_of(f)
	if own.is_empty():
		return
	for i in 8 if wild else 2:
		var r = some(own)
		var units: Dictionary = c.recruit_package(r)
		if S.can_recruit(f, r, units):
			var into: String = "new"
			var here: Array = w.armies_in(r, f)
			if not here.is_empty() and dice.randf() < 0.7:
				into = here[0]["id"]
			c.queue().append({"kind": "recruit", "faction": f, "region": r, "units": units, "into": into})
			done("recruits", true)
	if dice.randf() < (0.6 if wild else 0.2):
		done("roads", c.build_infra(f, some(own)))
	for i in 4 if wild else 1:
		var kind = some(Logistics.ACTIONS.keys())
		var r = some(own if dice.randf() < 0.5 else w.armies_of(f).map(func(a): return a["region"]))
		if r != null:
			done("supply:" + kind, S.logistics.act(f, kind, r))
	var sea = S.sea
	if sea.has_coast(f) and dice.randf() < 0.4:
		var y = some(sea.yard_list(f))
		if y != null:
			done("ships", sea.order_ships(f, y["id"], some([0.5, 1.0, 5.0, 20.0])))
		var at = some(sea.waters(f))
		if at != null:
			sea.move_station(f, at["id"], some([0.1, -0.1, 0.25]))
	var mine: Array = w.armies_of(f)
	if not mine.is_empty() and dice.randf() < 0.3:
		var a: Dictionary = some(mine)
		var ways := [a["id"], str(some(mine.filter(func(x): return x["region"] == a["region"] or w.in_march(a["region"], x["region"], f)).map(func(x): return x["id"]) + [""]))]
		if dice.randf() < 0.5:
			ways.reverse()
		done("machines", S.machines.transfer(f, ways[0], ways[1], some(S.machines.KINDS + ["people"]), dice.randi_range(1, 3000)))

func _armies(c, f: String, wild: bool) -> void:
	var K = c.sim.command
	var w = c.world
	var mine: Array = w.armies_of(f).map(func(a): return a["id"])
	if mine.is_empty():
		return
	if wild and dice.randf() < 0.1:
		K.clear(f)
	var every: Array = w.regions.keys()
	for i in dice.randi_range(2, 12) if wild else dice.randi_range(0, 3):
		var id: String = some(mine)
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		var near: Array = w.regions[a["region"]]["neighbors"]
		var hand: Array = w.armies_in(a["region"], f).map(func(x): return x["id"])
		match dice.randi() % 8:
			0: done("march", K.march(id, some(w.regions_of(f) if dice.randf() < 0.6 or not wild else every)))
			1 when not near.is_empty(): done("march", K.march(id, some(near)))
			2 when not near.is_empty():
				var theirs: Array = near.filter(func(n): return w.at_war(f, w.regions[n]["owner"]))
				done("attack", K.attack(hand, some(theirs if not theirs.is_empty() else near)))
			3:
				var t = some(every.filter(func(r): return w.at_war(f, w.regions[r]["owner"]) and not c.sim.sea.coasts(r).is_empty()))
				if t != null and wild:
					done("landing", K.attack(hand, t))
			4: done("halt", K.halt(id))
			5: done("split", K.split(id, {"people": roundi(dice.randf_range(0.1, 0.9) * float(a.get("people", 0))), "tank": dice.randi_range(0, 100), "ifv": dice.randi_range(0, 100), "artillery": dice.randi_range(0, 100)}))
			6: done("one army", K.join(hand))
			7:
				var front = some(K.fronts(f))
				if front != null:
					done("front", K.assign(hand, front["key"]))

func _operations(c, f: String, wild: bool) -> void:
	var ops = c.sim.offensives
	var w = c.world
	var fi = c.sim.field
	if dice.randf() < (0.6 if wild else 0.15):
		var t = some(ops.targets(f))
		if t != null:
			var free: Array = ops.free_armies(f, t).map(func(x): return x[0])
			free = free.filter(func(_x): return wild or dice.randf() < 0.6)
			var decoys: Array = Array(w.regions[t]["neighbors"]).filter(func(n): return w.at_war(f, w.regions[n]["owner"]))
			var pick := {"faction": f, "target": t, "armies": free, "plan": some(["breakthrough", "fires", "infiltration", "waves"]), "turns": dice.randi_range(1, 6),
				"decoy": str(some(decoys)) if not decoys.is_empty() and dice.randf() < 0.4 else "", "camouflage": dice.randf() < 0.5, "auto": dice.randf() < 0.3}
			ops.preview(pick)
			done("operation", ops.plan(pick) if ops.check(pick)["ok"] else {"ok": false})
	for op in ops.ops_of(f):
		if dice.randf() < 0.3:
			done("measure", ops.act(op["id"], some(Offensive.ACTIONS.keys())))
		if dice.randf() < 0.2:
			done("order", fi.set_order(op["id"], some(fi.ORDERS.keys())))
		if dice.randf() < 0.1:
			var more = some(fi.reserves(op))
			if more != null:
				done("reserves", fi.reinforce(op["id"], more[0]))
		if wild and dice.randf() < 0.15:
			match dice.randi() % 4:
				0: ops.launch(op["id"])
				1: ops.postpone(op["id"])
				2: ops.launch(op["id"], true)
				3: ops.cancel(op["id"])
	for v in ops.known(f):
		if dice.randf() < 0.3:
			done("counter", ops.act(v["id"], some(Offensive.COUNTER.keys()), f))
		if dice.randf() < 0.2:
			done("stand", fi.set_stand(v["id"], some(fi.STANDS.keys()), f))
		if dice.randf() < 0.2:
			done("spoil", fi.spoil(v["id"], f))

func _strikes(c, f: String, wild: bool) -> void:
	var st = c.sim.strikes
	if not st.armed(f) or c.world.enemies_of(f).is_empty():
		return
	for i in 3 if wild else 1:
		var goals: Array = st.options(f, some(["mid", "deep"]))
		var x = some(goals.slice(0, 12))
		if x != null and dice.randf() < 0.7:
			done("strike", st.strike(f, x[0], x[1]))
		if wild:
			done("wild strike", st.strike(f, some(st.WEAPONS.keys()), some(c.world.regions.keys())))

func _sortie(c, f: String) -> void:
	var spots: Array = c.sim.sortie.board(f)
	var x = some(spots)
	var kind = some(x["kinds"]) if x != null and dice.randf() < 0.7 else some(["raid", "ambush"])
	var near: Array = c.sim.offensives.targets(f)
	var at = x["region"] if x != null and Raids.has(kind) else some(near)
	if at == null:
		return
	var r: Dictionary = c.start_sortie(kind, at)
	done("sortie", r)
	if r["ok"]:
		_battles(c, f)

# ------------------------------------------------------------------ battles

func _battles(c, f: String) -> void:
	var guard := 0
	while c.phase == c.Phase.BATTLES and guard < 40:
		guard += 1
		var b: Dictionary = c.world.pending_battles[0]
		var at: String = b["region"]
		if not b.has("sortie") and dice.randf() < 0.2:
			c.order_delay(at)
		if not b.has("sortie") and dice.randf() < 0.3:
			var room: Dictionary = c.bridge.room(b, "attacker" if b["attacker"] == f else "defender") if c.bridge.has_method("room") else {}
			var pick := {}
			for k in room:
				if room[k] is int or room[k] is float:
					pick[k] = dice.randi_range(0, int(room[k]))
			c.set_force(at, pick)
		match dice.randi() % 5:
			0: c.settle(at, "commander")
			1: c.settle(at, "withdraw")
			2:
				if dice.randf() < 0.3:
					c.auto_resolve_pending()
				else:
					c.settle(at, "commander")
			_:
				battles += 1
				var m := mission_of(c, b)
				_valid(m, b, "%s week %d: battle at %s" % [f, c.world.turn, at])
				if not c.submit_result(at, made_up(m, b)):
					fault("submit", "%s: the result at %s is not taken" % [f, at])
					c.settle(at, "commander")
	if c.phase == c.Phase.BATTLES:
		fault("battles", "%s week %d: the battles do not come to an end" % [f, c.world.turn])
		c.auto_resolve_pending()

func mission_of(c, b: Dictionary) -> Dictionary:
	## As main.gd _fight_next makes it.
	var order: Dictionary = b["order"]
	var ours := str(b.get("player", c.player))
	order["kits"] = Kit.factions(ours, str(b["defender"] if b["attacker"] == ours else b["attacker"]))
	order["purse"] = Purse.of(c.world, b, ours, c.sim.logistics.army_level)
	var m: Dictionary = Mission.from_order(order)
	Ground.holes(m, order)
	return m

func _valid(m: Dictionary, b: Dictionary, at: String) -> void:
	if m.is_empty():
		fault("mission empty", at + ": no mission")
		return
	var again = JSON.parse_string(JSON.stringify(m))
	if not again is Dictionary:
		fault("mission json", at + ": the mission is not JSON")
	var bad := _not_a_number(m, "")
	if bad != "":
		fault("mission nan", "%s: no number at %s" % [at, bad])
	var sides := {}
	for g in m.get("groups", []):
		sides[g.get("side", "?")] = int(sides.get(g.get("side", "?"), 0)) + g.get("units", []).size()
	if int(sides.get("PLAYER", 0)) <= 0 or int(sides.get("ENEMY", 0)) <= 0:
		fault("mission sides", "%s (%s): units %s" % [at, b["order"].get("type", "?"), sides])
	if str(m.get("name", "")) == "" or m.get("objectives", []).is_empty():
		fault("mission name", at + ": the mission has no name or nothing to do")
	var groups: Array = m["groups"].map(func(g): return g["name"])
	for g in m["groups"]:
		if g.get("units", []).is_empty():
			fault("mission group", "%s (%s): nobody in the group %s" % [at, b["order"].get("type", "?"), g["name"]])
		for x in [g.get("at"), g.get("order", {}).get("place"), g.get("auto", {}).get("place"), g.get("arrive", {}).get("from")]:
			if x is String and not m["names"].has(x) and not x in groups:
				fault("mission place", "%s (%s): %s goes to %s, which is not on the map" % [at, b["order"].get("type", "?"), g["name"], x])
	for x in m["objectives"]:
		for k in ["place", "to"]:
			if x.has(k) and not m["names"].has(str(x[k])):
				fault("mission objective", "%s: %s has the place %s, which is not on the map" % [at, x["name"], x[k]])
		if x.has("after") and not m["objectives"].any(func(y): return y["name"] == x["after"]):
			fault("mission after", "%s: %s waits for %s" % [at, x["name"], x["after"]])

func _not_a_number(x, at: String) -> String:
	if x is float and (is_nan(x) or is_inf(x)):
		return at
	if x is Dictionary:
		for k in x:
			var s := _not_a_number(x[k], at + "/" + str(k))
			if s != "":
				return s
	elif x is Array:
		for i in x.size():
			var s := _not_a_number(x[i], "%s/%d" % [at, i])
			if s != "":
				return s
	return ""

func made_up(m: Dictionary, b: Dictionary) -> Dictionary:
	## What gc_mission.battle_result would hand over, from nothing to a massacre.
	var men: Dictionary = b["order"].get("men", {})
	var start := {"BLUE": maxi(1, int(men.get("player", 40))), "RED": maxi(1, int(men.get("enemy", 40)))}
	if dice.randf() < 0.05:
		return {"outcome": "lost", "why": "broken off"}
	var left := {}
	var hurt := {}
	var caught := {}
	var gear := {}
	for s in start:
		left[s] = dice.randi_range(0, start[s])
		hurt[s] = dice.randi_range(0, left[s])
		caught[s] = dice.randi_range(0, left[s] - hurt[s])
		gear[s] = {}
		for k in ["tank", "ifv", "artillery"]:
			var came: int = int(b["order"].get("force", {}).get("player" if s == "BLUE" else "enemy", {}).get(k, 0))
			if came > 0:
				gear[s][k] = [came, dice.randi_range(0, came)]
	var out := {"kind": "mission", "mission": str(m.get("name", "")), "outcome": some(["won", "lost"]), "why": "made up", "seconds": 900.0, "objectives": [],
		"required_done": dice.randf() < 0.5, "groups_alive": {}, "men_left": left, "wounded": hurt, "prisoners": caught, "gear": gear, "units_left": {"BLUE": 1, "RED": 1}, "men_start": start,
		"ground": {}}
	var aims: Array = Targets.list(m)
	if not aims.is_empty():
		out["targets"] = aims.map(func(x): return {"kind": x["kind"], "state": some(["done", "open", "lost"]), "name": x.get("name", "")})
	return out

# ------------------------------------------------------------------ the windows

func _look(c, f: String) -> void:
	## What the windows ask for. Only in the running world: a question that changes the world shows when the loaded one goes another way.
	var S = c.sim
	var w = c.world
	c.summary()
	S.outcome.words(f)
	S.outcome.powers(f)
	S.upkeep(f)
	S.week_supply(f)
	S.store_cap(f)
	S.machines.forecast(f)
	S.machines.recruits_ahead(f)
	S.strikes.charges(f)
	S.sortie.board(f)
	S.command.fronts(f)
	S.diplomacy.blocs()
	S.nation.aid_targets(f)
	S.politics.facts(f)
	for a in w.armies_of(f).slice(0, 12):
		S.command.duty(a)
		S.command.title(a)
		S.logistics.army_level(a)
		S.nation.general_of(a)
		for n in w.regions[a["region"]]["neighbors"]:
			S.command.way_to(a, n)
			S.logistics.problems(n)
			S.logistics.route(n)
			S.weather.at(n)
			S.dug(n)
	for op in S.offensives.ops_of(f):
		S.offensives.estimate(op)
		S.offensives.advice(op)
		S.offensives.exposure(op)
	for x in S.offensives.targets(f).slice(0, 4):
		S.offensives.balance(f, x, S.offensives.free_armies(f, x).map(func(y): return y[0]))
	for g in w.factions.keys():
		if g != f and w.factions[g]["alive"]:
			S.diplomacy.can_declare(f, g)
			S.diplomacy.peace_mood(f, g)
	S.sea.waters(f)
	S.sea.navies(f)
	S.sea.battles()
	S.total.state(f)

# ------------------------------------------------------------------ does the world make sense

func check(c, f: String, at: String) -> void:
	var w = c.world
	for id in w.armies:
		var a: Dictionary = w.armies[id]
		if a["id"] != id:
			fault("army id", "%s: army %s calls itself %s" % [at, id, a["id"]])
		if not w.regions.has(a["region"]):
			fault("army nowhere", "%s: %s of %s stands in %s" % [at, id, a["faction"], a["region"]])
			continue
		if a["faction"] != "" and (not w.factions.has(a["faction"]) or not w.factions[a["faction"]]["alive"]):
			fault("army of the dead", "%s: %s in %s belongs to %s, which is dead" % [at, id, a["region"], a["faction"]])
		for k in [["strength", 0.0, 1.0], ["org", 0.0, 1.0], ["xp", 0.0, 1.0], ["sup", 0.0, 1.0]]:
			if a.has(k[0]) and not _within(a[k[0]], k[1], k[2]):
				fault("army " + k[0], "%s: %s of %s has %s = %s" % [at, id, a["faction"], k[0], a[k[0]]])
		if float(a.get("people", 1)) < 0.0 or is_nan(float(a.get("people", 1))):
			fault("army people", "%s: %s has %s men" % [at, id, a["people"]])
		if w.army_size(a) <= 0:
			fault("army empty", "%s: %s of %s has no units, %s men" % [at, id, a["faction"], a.get("people", "?")])
		for k in a["units"]:
			if not w.units.has(k) or int(a["units"][k]) < 0:
				fault("army units", "%s: %s has %s x %s" % [at, id, a["units"][k], k])
		for k in a.get("machines", {}):
			if int(a["machines"][k]) < 0:
				fault("army machines", "%s: %s has %s %s" % [at, id, a["machines"][k], k])
		if str(a["move_to"]) != "":
			fault("army move", "%s: %s still marches to %s after the week" % [at, id, a["move_to"]])
		if a.has("voyage") and not w.regions.has(a["voyage"]["to"]):
			fault("voyage", "%s: %s sails to %s" % [at, id, a["voyage"]])
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		if r["owner"] == "" or not w.factions.has(r["owner"]):
			fault("owner", "%s: %s belongs to '%s'" % [at, id, r["owner"]])
		elif not w.factions[r["owner"]]["alive"]:
			fault("dead owner", "%s: %s belongs to %s, which is dead" % [at, id, r["owner"]])
		for k in ["industry", "population", "infra", "unrest", "dug_t", "damage"]:
			if r.has(k) and (is_nan(float(r[k])) or float(r[k]) < 0.0):
				fault("region " + k, "%s: %s has %s = %s" % [at, id, k, r[k]])
	for x in w.factions:
		var fd: Dictionary = w.factions[x]
		for k in fd["stock"]:
			if is_nan(float(fd["stock"][k])) or is_inf(float(fd["stock"][k])) or float(fd["stock"][k]) < -0.001:
				fault("stock " + k, "%s: %s has %s = %s" % [at, x, k, fd["stock"][k]])
		for k in ["stability", "war_support"]:
			if fd.has(k) and not _within(fd[k], 0.0, 100.0):
				fault(k, "%s: %s has %s = %s" % [at, x, k, fd[k]])
		if fd["alive"]:
			if w.regions_of(x).is_empty() and w.armies_of(x).is_empty() and not c.sim.total.state(x) == "exile" and str(fd.get("movement", "")) == "":
				fault("ghost", "%s: %s is alive without land or army (%s)" % [at, x, c.sim.total.state(x)])
			if fd["capital"] != "" and not w.regions.has(fd["capital"]):
				fault("capital", "%s: the capital of %s is %s" % [at, x, fd["capital"]])
		var bloc: String = str(fd.get("alliance", ""))
		if bloc != "" and fd["alive"]:
			for y in w.factions:
				if y > x and w.factions[y]["alive"] and str(w.factions[y].get("alliance", "")) == bloc and w.at_war(x, y):
					fault("war in the bloc", "%s: %s and %s are both in %s and at war" % [at, x, y, bloc])
	var once := {}
	for k in w.wars:
		var p: PackedStringArray = str(k).split("|")
		if p.size() != 2 or p[0] >= p[1] or not w.factions.has(p[0]) or not w.factions.has(p[1]):
			fault("war key", "%s: a war called %s" % [at, k])
			continue
		if once.has(k):
			fault("war twice", "%s: %s stands twice in the list of wars" % [at, k])
		once[k] = true
		if not w.at_war(p[0], p[1]) or not w.at_war(p[1], p[0]):
			fault("war one-sided", "%s: %s is not mutual" % [at, k])
		for x in p:
			if not w.factions[x]["alive"] and c.sim.total.state(x) != "exile":       # a government in exile is at war without land
				fault("war with the dead", "%s: %s, but %s is dead" % [at, k, x])
	for p in w.player_events:
		if c.sim.events.events.get(str(p["id"]), {}).get("options", []).is_empty():
			fault("event " + str(p["id"]), "%s: the event %s has nothing to choose" % [at, p["id"]])
	for op in w.offensives:
		if not w.factions[op["faction"]]["alive"]:
			fault("operation of the dead", "%s: %s of %s goes on" % [at, op["id"], op["faction"]])
		if not w.regions.has(op["target"]):
			fault("operation target", "%s: %s against %s" % [at, op["id"], op["target"]])
		for a in op["armies"]:
			if w.armies.has(a) and w.armies[a]["faction"] != op["faction"]:
				fault("operation army", "%s: %s of %s in an operation of %s" % [at, a, w.armies[a]["faction"], op["faction"]])
	var led := {}
	for x in w.factions:
		for g in w.factions[x].get("generals", []):
			if led.has(g["id"]):
				fault("general twice", "%s: two generals are called %s" % [at, g["id"]])
			led[g["id"]] = true
	for a in w.armies_of(f):
		if a.has("goal") and not w.regions.has(str(a["goal"]["to"])):
			fault("goal", "%s: %s goes to %s" % [at, a["id"], a["goal"]])
		if not led.has(str(a.get("general", ""))):
			fault("general", "%s: %s has the general %s" % [at, a["id"], a.get("general", "")])
	for i in range(w.log.size() - 1, -1, -1):
		var e: Dictionary = w.log[i]
		if int(e["turn"]) < w.turn - 1:
			break
		var bad := _broken.search(str(e["text"]))
		if bad != null or str(e["text"]).strip_edges() == "":
			fault("words " + str(e["kind"]) + (bad.get_string() if bad != null else ""), "%s: the news say [%s] %s" % [at, e["kind"], e["text"]])
	if not w.pending_battles.is_empty():
		fault("pending", "%s: %d battles are left after the week" % [at, w.pending_battles.size()])
	_errors(at + ", at the check")

var _broken := RegEx.create_from_string("%[sd.]|<null>|\\{\\w|\\bnan\\b|\\binf\\b|\\d\\.0\\b|  |\\bA\\d+\\b|_|\\b0 (men|weeks)")      # what a sentence for the player never contains

func _within(x, a: float, b: float) -> bool:
	return not is_nan(float(x)) and float(x) >= a - 0.0001 and float(x) <= b + 0.0001
