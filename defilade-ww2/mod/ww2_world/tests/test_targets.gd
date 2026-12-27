extends "res://tests/gc_test.gd"

const Mission := preload("res://core/gc_mission.gd")
const Targets := preload("res://core/gc_targets.gd")
const Watch := preload("res://core/gc_target_watch.gd")
const Lead := preload("res://core/gc_lead.gd")
const Tx := preload("res://core/gc_text.gd")

const OURS := ["rifles", "rifles", "rifles", "rifles", "rifles", "rifles", "mg", "mg", "at", "at", "tanks", "tanks", "ifv", "mortar"]
const THEIRS := ["rifles", "rifles", "rifles", "rifles", "mg", "mg", "at", "at", "tanks", "tanks", "mortar", "mortar"]

func _take(seed: int, more := {}) -> Dictionary:
	var o := {"name": "gc_t1_x", "type": "take", "place": "Caen", "player": OURS.duplicate(), "enemy": THEIRS.duplicate(), "dug": 1,
		"field": {"dug": 1, "recon": 0.6, "weather": "clear", "aims": Targets.facts(seed, true, "Carpiquet", true, true, true)}}
	o.merge(more, true)
	return o

func _count(units: Array) -> Dictionary:
	var out := {}
	for u in units:
		var k: String = "at" if u == "atgm" else u
		out[k] = int(out.get(k, 0)) + 1
	out.erase("ammo_truck")
	return out

func _of(m: Dictionary, side: String) -> Array:
	var out := []
	for g in m["groups"]:
		if g["side"] == side:
			out.append_array(g["units"])
	return out

func test_nobody_is_added_and_nobody_is_lost() -> void:
	for n in [1, 2, 3, 5, 8, 12]:
		for seed in 60:
			for weather in ["clear", "fog", "mud"]:
				var o := _take(seed, {"side": seed % 4, "enemy": THEIRS.slice(0, n), "player": OURS.slice(0, n + 2)})
				o["field"]["weather"] = weather
				var m := Mission.from_order(o)
				eq(_count(_of(m, "ENEMY")), _count(o["enemy"]), "take %d %d %s" % [n, seed, weather])
				eq(_count(_of(m, "PLAYER")), _count(o["player"]), "take, ours")
				check(m["groups"].all(func(g): return not g["units"].is_empty()), "a group without anybody")
				check(m["groups"].any(func(g): return g["name"] == "ENEMY HOLDING FORCE" and g["units"].size() >= mini(2, n) - (1 if n == 2 else 0)), "somebody holds the place")
				if failed():
					return

func test_the_same_battle_has_the_same_targets() -> void:
	for seed in 30:
		eq(JSON.stringify(Mission.from_order(_take(seed))), JSON.stringify(Mission.from_order(JSON.parse_string(JSON.stringify(_take(seed))))), "after a save")
		if failed():
			return

func test_every_kind_turns_up() -> void:
	var seen := {}
	for seed in 400:
		var all := Targets.list(Mission.from_order(_take(seed)), "Carpiquet")
		check(all.size() in [2, 3], "targets: %d" % all.size())
		for x in all:
			seen[x["kind"]] = int(seen.get(x["kind"], 0)) + 1
		if failed():
			return
	for k in ["outpost", "mg", "at", "tank", "hq", "depot", "airfield", "battery"]:
		check(int(seen.get(k, 0)) >= 20, "%s turned up %d times of 400" % [k, int(seen.get(k, 0))])
	var names := Targets.card(Mission.from_order(_take(0)), "Carpiquet").map(func(x): return x["kind"])
	check(names.size() == names.reduce(func(d, k): d[k] = 1; return d, {}).size(), "every kind once on the card")
	var none := _take(1)
	none["field"]["aims"]["flies"] = false
	for seed in 100:
		none["field"]["aims"]["seed"] = seed
		check(not Targets.list(Mission.from_order(none)).any(func(x): return x["kind"] == "airfield"), "no airfield where there is none")

func test_targets_lie_apart_and_on_the_field_from_every_side() -> void:
	var field := Rect2(967, 1190, 900, 900)
	for seed in 120:
		for side in 4:
			var m := Mission.from_order(_take(seed, {"side": side}))
			var all := Targets.list(m)
			for x in all:
				eq(x["at"].size(), 2, "the place of " + x["kind"])
				check(field.has_point(Vector2(x["at"][0], x["at"][1])), "off the field: " + x["kind"])
				for y in all:
					if x != y:
						check(Vector2(x["at"][0], x["at"][1]).distance_to(Vector2(y["at"][0], y["at"][1])) > float(x["r"] + y["r"]), "%s and %s lie in one place" % [x["kind"], y["kind"]])
				var goal: Array = m["names"]["CAEN"]["zone"]
				check(Vector2(x["at"][0], x["at"][1]).distance_to(Vector2(goal[0], goal[1])) > 55.0 + 15.0, "inside the main objective: " + x["kind"])
			for g in m["groups"]:
				for o in [g.get("order", {}), g.get("auto", {})]:
					if o.get("place") is String:
						check(m["names"].has(o["place"]), "%s goes to nowhere: %s" % [g["name"], o["place"]])
				if g["at"] is String:
					check(m["names"].has(g["at"]), "%s stands nowhere: %s" % [g["name"], g["at"]])
			for b in m["briefing"]:
				for k in ["on", "from", "to"]:
					check(not b.has(k) or m["names"].has(b[k]), "the briefing speaks of %s" % str(b.get(k)))
			if failed():
				return

func test_only_words_of_missions_known_to_work() -> void:
	## Nothing in a mission that the original mod has not sent to Defilade before.
	var orders := ["ATTACK", "HOLD", "DEFEND AN AREA", "COUNTERATTACK", "FIRE MISSION", "MOVE", "PURSUE", "SUPPORT BY FIRE", "WITHDRAW"]
	var fields := ["name", "side", "units", "at", "dug", "order", "auto", "arrive", "post", "pit", "target"]
	for seed in 60:
		var hold := {"name": "h", "type": "hold", "place": "Caen", "defenders": OURS + ["rifles", "rifles"], "attackers": [["rifles", "rifles", "mg", "mortar"], ["rifles", "tanks", "tanks", "artillery"]],
			"field": {"dug": 2, "barrage": true, "heavy": true, "weather": "clear", "aims": Targets.facts(seed, false)}}
		for m in [Mission.from_order(_take(seed)), Mission.from_order(hold)]:
			for g in m["groups"]:
				for k in g:
					check(k in fields, "a new field: " + k)
				for o in [g.get("order", {}), g.get("auto", {})]:
					check(o.is_empty() or o["do"] in orders, "a new order")
			for t in m["triggers"]:
				for x in t["then"]:
					check(x.keys().all(func(k): return k in ["send", "radio", "do", "order", "reinforce", "fail"]), "a new trigger")
			for o in m["objectives"]:
				check(o["do"] in ["TAKE", "HOLD", "DEFEND", "DELAY", "REACH", "RAID"], "a new objective")
		if failed():
			return

func test_defence_has_its_targets() -> void:
	var hold := {"name": "h", "type": "hold", "place": "Caen", "side": 1, "defenders": OURS + ["rifles", "rifles"], "attackers": [["rifles", "rifles", "mg", "mortar"], ["rifles", "tanks", "tanks", "tanks"]],
		"field": {"dug": 2, "barrage": true, "weather": "clear", "aims": Targets.facts(3, false)}}
	var m := Mission.from_order(hold)
	eq(Targets.list(m).map(func(x): return x["kind"]), ["battery", "armour", "post"])
	eq(_count(_of(m, "PLAYER")), _count(hold["defenders"]), "ours")
	var post := Targets.group(m, "OUR FORWARD POST")
	eq(post["units"], ["rifles"])
	check(m["names"].has("FORWARD POST") and Lead.plan(m).any(func(s): return s["group"] == "OUR FORWARD POST" and s["order"] == {"do": "HOLD", "place": "FORWARD POST"}), "the officers keep it manned")
	hold["type"] = "delay"
	check(not Targets.list(Mission.from_order(hold)).any(func(x): return x["kind"] == "post"), "nobody goes forward when everybody is to fall back")
	hold["type"] = "hold"
	hold["defenders"] = ["rifles", "rifles", "mg", "at"]
	check(not Targets.list(Mission.from_order(hold)).any(func(x): return x["kind"] == "post"), "too few for a forward post")

func test_the_officers_send_the_team() -> void:
	var some := false
	for seed in 60:
		var m := Mission.from_order(_take(seed))
		var team := Targets.group(m, Targets.TEAM)
		check(team["units"].size() in [1, 2], "the team")
		var near := Targets.first_steps(Targets.list(m))
		if near.is_empty():
			continue
		var dead := {}
		var here := func(g): return 0 if dead.has(g) else 9
		var plan := Lead.plan(m)
		var mine := func(list: Array) -> Array: return list.filter(func(s): return s["group"] == Targets.TEAM).map(func(s): return s["order"]["place"])
		eq(mine.call(Lead.due(plan, 6.0, here)), [near[0]["place"]], "first the strongpoint")
		dead[near[0]["group"]] = true
		eq(mine.call(Lead.due(plan, 60.0, here)), [near[1]["place"] if near.size() > 1 else "CAEN"], "then the next one")
		if near.size() > 1:
			dead[near[1]["group"]] = true
			eq(mine.call(Lead.due(plan, 90.0, here)), ["CAEN"], "then with everybody")
		var deep := Targets.list(m).filter(func(x): return x["kind"] in Targets.DEEP)
		eq(mine.call(Lead.due(plan, 120.0, here)), [], "not behind their lines while the position is theirs")
		for i in deep.size():
			some = true
			eq(mine.call(Lead.due(plan, 130.0 + i, here, INF, true)), [deep[i]["place"]], "what lies behind it")
			dead[deep[i]["group"]] = true
		check(plan.any(func(s): return s["group"] == "OUR ASSAULT" and s["order"] == {"do": "ATTACK", "place": "CAEN"}), "the others have their orders")
		check(not Lead.player_leads_first(m))
		if failed():
			return
	check(some)

# ------------------------------------------------------------------ the referee

func _units(m: Dictionary) -> Array:
	## The field at the first second: a unit for every squad, at the place of its group.
	var out := []
	for g in m["groups"]:
		if g.has("arrive"):
			continue
		var p = m["names"][g["at"]].get("zone", m["names"][g["at"]].get("point")) if g["at"] is String else g["at"]
		for i in g["units"].size():
			var u: String = g["units"][i]
			var hull: bool = u in ["tanks", "ifv", "artillery", "ammo_truck"]
			out.append({"id": out.size() + 1, "side": 0 if g["side"] == "PLAYER" else 1, "kind": Watch.KIND.get(u, 12), "men": 3, "hulls": 1 if hull else 0,
				"pos": Vector2(p[0] + i * 4.0, p[1]), "group": g["name"]})
	return out

func _alive(units: Array) -> Callable:
	return func(g): return units.filter(func(u): return u["group"] == g and (u["men"] > 0 or u["hulls"] > 0)).reduce(func(n, u): return n + maxi(1, u["men"]), 0)

func test_a_target_falls_with_its_garrison() -> void:
	for seed in 80:
		var m := Mission.from_order(_take(seed))
		var w = Watch.new(m, "Carpiquet")
		var units := _units(m)
		eq(w.tick(units, 1.0, _alive(units)), [], "nothing has happened yet")
		for x in w.all.duplicate():
			var deaf := func(_g): return 5          # Defilade still counts somebody: the referee sees for himself
			for u in units:
				if u["group"] == x["group"]:
					u["men"] = 0
					u["hulls"] = 0
			eq(w.tick(units, 5.0, deaf).map(func(y): return y["kind"]), [x["kind"]], "its men are dead")
		eq(w.open(), [])
		check(w.close(false, units).all(func(x): return x["state"] == "done"), "it counts in a lost battle too")
		if failed():
			return

func test_a_burnt_tank_counts_although_the_crew_lives() -> void:
	for seed in 200:
		var m := Mission.from_order(_take(seed))
		if Targets.group(m, "THEIR DUG IN TANK").is_empty():
			continue
		var w = Watch.new(m)
		var units := _units(m)
		w.tick(units, 1.0, _alive(units))
		for u in units:
			if u["group"] == "THEIR DUG IN TANK":
				u["hulls"] = 0
		eq(w.tick(units, 2.0, _alive(units)).map(func(x): return x["kind"]), ["tank"])
		return
	check(false, "no dug-in tank in 200 battles")

func test_a_place_is_taken_when_nobody_of_theirs_is_there() -> void:
	var m := Mission.from_order(_take(7))
	var w = Watch.new(m)
	var units := _units(m)
	w.tick(units, 1.0, _alive(units))
	var x: Dictionary = w.all[0]
	for u in units:
		if u["group"] == x["group"]:
			u["pos"] += Vector2(200, 0)              # they have run
		elif u["group"] == Targets.TEAM:
			u["pos"] = Vector2(x["at"][0], x["at"][1])
	eq(w.tick(units, 10.0, _alive(units)), [], "not at once")
	eq(w.tick(units, 14.0, _alive(units)), [])
	eq(w.tick(units, 18.5, _alive(units)).map(func(y): return y["kind"]), [x["kind"]], "after some seconds it is ours")
	var left: Array = w.close(false, units).filter(func(y): return y["state"] == "missed")
	eq(left.size(), w.all.size() - 1, "the others stand")
	for u in units:
		if u["side"] == 1:
			u["men"] = 0
			u["hulls"] = 0
	check(w.close(true, units).all(func(y): return y["state"] == "done"), "an empty field is ours with everything on it")

func test_tanks_and_the_forward_post() -> void:
	var hold := {"name": "h", "type": "hold", "place": "Caen", "defenders": OURS + ["rifles", "rifles"], "attackers": [["rifles", "rifles", "tanks"], ["rifles", "tanks", "tanks", "tanks"]],
		"field": {"dug": 2, "weather": "clear", "aims": Targets.facts(3, false)}}
	var m := Mission.from_order(hold)
	var w = Watch.new(m)
	var units := _units(m)
	var none := func(_g): return 5
	eq(w.all.map(func(x): return x["kind"]), ["armour", "post"])
	w.tick(units, 1.0, none)
	for i in 4:
		units.append({"id": 900 + i, "side": 1, "kind": 5, "men": 3, "hulls": 1, "pos": Vector2(1417, 1330), "group": "ENEMY WAVE 1"})
	eq(w.tick(units, 100.0, none), [])
	units[-1]["hulls"] = 0
	eq(w.tick(units, 101.0, none), [], "one of four")
	units.pop_back()              # Defilade takes the wreck out of the list
	units[-1]["hulls"] = 0
	eq(w.tick(units, 102.0, none).map(func(x): return x["kind"]), ["armour"], "half of them burn")
	var post: Dictionary = w.all[1]
	for u in units:
		if u["group"] == "OUR FORWARD POST":
			u["men"] = 0
	units.append({"id": 990, "side": 1, "kind": 0, "men": 5, "hulls": 0, "pos": Vector2(post["at"][0], post["at"][1]), "group": "ENEMY WAVE 1"})
	eq(w.tick(units, 200.0, none), [])
	eq(w.tick(units, 209.0, none).map(func(x): return [x["kind"], x["state"]]), [["post", "lost"]])
	eq(w.close(true, units).map(func(x): return x["state"]), ["done", "lost"])
	eq(Watch.new(m).close(true, units).map(func(x): return x["state"]), ["missed", "kept"])

func test_whom_to_send() -> void:
	for seed in 60:
		var m := Mission.from_order(_take(seed))
		var w = Watch.new(m)
		var units := _units(m)
		var here := _alive(units)
		var x: Dictionary = w.all[0]
		eq(w.who(x, here), Targets.TEAM, "the team first")
		w.sent(Targets.TEAM, x["place"])
		check(w.who(x, here) != Targets.TEAM, "they are on their way already")
		if w.all.size() > 1:
			var other: String = w.who(w.all[1], here)
			check(other != Targets.TEAM and other != "" and not other in Watch.GUN_GROUPS, "another group for the next target, not " + other)
		eq(w.order(x, here), {"do": "ATTACK", "place": x["place"]})
		check(w.who(x, func(_g): return 0) == "", "nobody is left")
		eq(w.guns(x, here), ["OUR GUNS"])
		eq(w.back(Targets.TEAM, false), {"do": "ATTACK", "place": "CAEN"})
		if failed():
			return

func test_words_in_both_languages() -> void:
	for lang in ["ru", "en"]:
		Tx.lang = lang
		for k in Targets.KINDS:
			check(Targets.name_of(k) != k and Targets.task(k) != "", k)
	Tx.lang = "ru"
	for seed in 40:
		var m := Mission.from_order(_take(seed))
		for b in m["briefing"]:
			check(not b.has("note") or _russian(b["note"]), "in English: " + str(b.get("note")))
		for t in m["triggers"]:
			for x in t["then"]:
				check(not x.has("radio") or _russian(x["radio"]), "in English: " + str(x.get("radio")))
		if failed():
			return

func _russian(s: String) -> bool:
	return RegEx.create_from_string("[А-Яа-я]").search(s) != null
