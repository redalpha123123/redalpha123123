extends "res://tests/gc_test.gd"
## Raids with one task and what targets change on the map, on the real map of 1939.

const Campaign := preload("res://core/gc_campaign.gd")
const Mission := preload("res://core/gc_mission.gd")
const Raids := preload("res://core/gc_raids.gd")
const Targets := preload("res://core/gc_targets.gd")
const Effects := preload("res://core/gc_target_effects.gd")
const Airfields := preload("res://core/gc_airfields.gd")
const Lead := preload("res://core/gc_lead.gd")
const Watch := preload("res://core/gc_target_watch.gd")
const Tx := preload("res://core/gc_text.gd")

static var _saved := ""

func _new() -> Object:
	## A new campaign takes seconds to set up: the tests start from one save.
	const PATH := "user://test_raids.json"
	var c = Campaign.new()
	if _saved == "":
		c.new_game("res://data", "world1939/scenario.json", 1, "DEU")
		c.tactical_battles = true
		c.world.save_json(PATH)
		_saved = PATH
	else:
		c.load_game(PATH, "DEU", "res://data")
		c.tactical_battles = true
	return c

func _raid(c, kind: String) -> Dictionary:
	for x in c.sim.sortie.board("DEU"):
		if kind in x["kinds"]:
			check(c.start_sortie(kind, x["region"])["ok"], kind + " starts")
			return c.world.pending_battles[0] if not c.world.pending_battles.is_empty() else {}
	check(false, "nothing for " + kind)
	return {}

func _with_tanks(c) -> void:
	for x in c.sim.sortie.board("DEU"):
		for a in c.world.armies_in(x["region"]):
			if c.world.at_war("DEU", a["faction"]):
				c.sim.machines.put(a, "tank", 30)

func test_every_raid_has_its_mission() -> void:
	for kind in Raids.SPECS:
		var c = _new()
		_with_tanks(c)
		var b := _raid(c, kind)
		if b.is_empty():
			return
		for side in 4:
			b["order"]["side"] = side
			var m := Mission.from_order(JSON.parse_string(JSON.stringify(b["order"])))
			var all := Targets.list(m, str(b["order"]["airfield"]))
			eq(all.map(func(x): return x["kind"]), [Raids.SPECS[kind]["prize"]], kind)
			eq(all[0]["at"].size(), 2)
			var goal: Dictionary = m["objectives"][0]
			check(m["names"].has(goal["place"]) and m["names"].has(goal["to"]), "the objective knows its places")
			eq(goal["do"], "RAID")
			check(not JSON.stringify(m).contains("CAMP\""), "no camp is left in the mission: " + kind)
			for t in m["triggers"]:
				for x in t["then"]:
					check(not x.has("fail") or m["objectives"].any(func(o): return o["name"] == x["fail"]), "the clock knows the objective")
			for s in Lead.plan(m):
				check(Targets.group(m, s["group"]).size() > 0 and (not s["order"].has("place") or m["names"].has(s["order"]["place"])), "the plan of " + kind)
				check(not s["order"].has("target") or Targets.group(m, s["order"]["target"]).size() > 0, "whom they hunt")
		check(b["order"]["player"].size() == Raids.SPECS[kind]["party"], "as many squads as the card says")
		if kind == "tanks":
			check(b["order"]["player"].count("at") >= 2, "somebody has to burn the tanks")
		if failed():
			return

func test_the_party_goes_home_when_guards_and_prize_are_gone() -> void:
	var c = _new()
	var b := _raid(c, "battery")
	var plan := Lead.plan(Mission.from_order(b["order"]))
	var dead := {}
	var here := func(g): return 0 if dead.has(g) else 5
	var ours := func(list: Array) -> Array: return list.filter(func(s): return s["group"] == "OUR RAIDERS").map(func(s): return s["order"]["do"])
	eq(ours.call(Lead.due(plan, 46.0, here)), ["ATTACK"])
	dead["GUARDS"] = true
	eq(ours.call(Lead.due(plan, 60.0, here)), ["PURSUE"], "the guards are dead, now the crews")
	dead["THEIR BATTERY"] = true
	eq(ours.call(Lead.due(plan, 70.0, here)), ["WITHDRAW"], "everything done: home")

func test_the_raid_is_over_when_the_target_is_gone_and_they_are_home() -> void:
	var c = _new()
	var m := Mission.from_order(_raid(c, "airfield")["order"])
	var home := Vector2(m["names"]["HOME"]["zone"][0], m["names"]["HOME"]["zone"][1])
	var far := {"side": 0, "kind": 0, "men": 5, "pos": home + Vector2(120, 0)}
	var back := {"side": 0, "kind": 1, "men": 5, "pos": home}
	check(not Raids.over(m, [back, back, far], false), "the target stands")
	check(Raids.over(m, [back, back, far], true), "most are back")
	check(not Raids.over(m, [back, far, far], true), "most are still out")
	check(not Raids.over(m, [], true), "nobody came back")

func _result(state: String, won: bool, gear := {}) -> Dictionary:
	return {"outcome": "won" if won else "lost", "men_start": {"BLUE": 25, "RED": 12}, "men_left": {"BLUE": 20, "RED": 2}, "wounded": {}, "prisoners": {},
		"gear": {"BLUE": {}, "RED": gear}, "targets": [{"kind": "x", "state": state, "name": "x", "place": "X"}]}

func test_an_airfield_falls_on_the_field_and_on_the_map() -> void:
	var c = _new()
	var b := _raid(c, "airfield")
	var id: String = b["region"]
	var e: String = c.world.regions[id]["owner"]
	c.world.factions[e]["strikes"] = {"mid": 3.0, "deep": 1.0}
	c.submit_result(id, _result("done", true))
	check(Airfields.out(c.world, id), "out of action")
	eq(Airfields.weeks_left(c.world, id), 6)
	eq(c.sim.showdown.last["grade"], "sortie")
	if c.sim.strikes.armed(e):
		check(float(c.world.factions[e]["strikes"]["mid"]) < 3.0, "a strike burnt on the ground")
	near(Airfields.factor(c.world, e), 0.75, 0.001)
	check(not c.sim.sortie.can("DEU", "airfield", id)["ok"], "not twice")
	c.world.save_json("user://test_raids_2.json")
	var d = Campaign.new()
	d.load_game("user://test_raids_2.json", "DEU", "res://data")
	eq(Airfields.weeks_left(d.world, id), 6, "after a save")
	d.world.turn = int(d.world.turn) + 6
	check(not Airfields.out(d.world, id), "repaired after six weeks")
	near(Airfields.factor(d.world, e), 1.0, 0.001)

func test_a_won_field_without_the_target_brings_nothing() -> void:
	var c = _new()
	var b := _raid(c, "airfield")
	c.submit_result(b["region"], _result("missed", true))
	check(not Airfields.out(c.world, b["region"]))
	eq(c.sim.showdown.last["grade"], "sortie_empty")
	c = _new()
	b = _raid(c, "airfield")
	var a: Dictionary = c.world.armies[b["attackers"][0]]
	var org := float(a["org"])
	c.submit_result(b["region"], _result("done", false))
	check(Airfields.out(c.world, b["region"]), "the party is lost, but the airfield burns")
	eq(c.sim.showdown.last["grade"], "sortie_cost")
	check(float(a["org"]) < org, "the way home went wrong")
	c = _new()
	b = _raid(c, "airfield")
	c.submit_result(b["region"], _result("missed", false))
	eq(c.sim.showdown.last["grade"], "sortie_lost")
	for g in ["sortie", "sortie_cost", "sortie_empty", "sortie_lost"]:
		for k in ["name", "text"]:
			Tx.lang = "ru"
			check(Tx.t(c.sim.showdown.GRADES[g][k]) != c.sim.showdown.GRADES[g][k], "in English: " + g)

func test_the_prize_is_part_of_the_task() -> void:
	for kind in ["battery", "tanks"]:
		var c = _new()
		_with_tanks(c)
		var b := _raid(c, kind)
		var m := Mission.from_order(b["order"])
		eq(m["objectives"][0]["groups"], ["GUARDS", Raids.SPECS[kind]["group"]], "dead guards alone win nothing")
		var w = Watch.new(m)
		var units := [{"id": 1, "side": 0, "kind": 0, "men": 5, "hulls": 0, "pos": Vector2(1335, 1470)}, {"id": 2, "side": 1, "kind": 9 if kind == "battery" else 5, "men": 3, "hulls": 2, "pos": Vector2(w.all[0]["at"][0], w.all[0]["at"][1])}]
		w.tick(units, 1.0, func(_g): return 3)
		eq(w.close(true, units)[0]["state"], "missed", kind + ": nobody touched it")
		# Nobody runs in before the mortar has fired.
		var plan := Lead.plan(m)
		var here := func(g): return 3 if g == "GUARDS" else 5
		eq(Lead.due(plan, 1.0, here), [], "not at the first second")
		eq(Lead.due(plan, 6.0, here).map(func(s): return s["group"]), ["OUR MORTAR"])
		check(Lead.due(plan, 46.0, here).all(func(s): return s["group"] == "OUR RAIDERS"))
	var c = _new()
	_with_tanks(c)
	check(_raid(c, "tanks")["order"]["player"].count("at") >= 3, "rockets against living crews")

func test_nobody_is_sent_back_in_after_the_word_to_go_home() -> void:
	var c = _new()
	var plan := Lead.plan(Mission.from_order(_raid(c, "battery")["order"]))
	var ours := func(list: Array) -> Array: return list.filter(func(s): return s["group"] == "OUR RAIDERS").map(func(s): return s["order"]["do"])
	var dead := {"GUARDS": true, "THEIR BATTERY": true}
	eq(ours.call(Lead.due(plan, 40.0, func(g): return 0 if dead.has(g) else 5)), ["WITHDRAW"], "all dead before the assault")
	eq(ours.call(Lead.due(plan, 46.0, func(g): return 0 if dead.has(g) else 5)), [], "no assault on an empty place")
	plan = Lead.plan(Mission.from_order(_raid(_new(), "battery")["order"]))
	Lead.due(plan, 46.0, func(_g): return 5)
	eq(ours.call(Lead.due(plan, 286.0, func(_g): return 5)), ["WITHDRAW"], "their reserve is close")
	eq(ours.call(Lead.due(plan, 290.0, func(g): return 0 if g == "GUARDS" else 5)), [], "the last guard falls, nobody turns round")
	eq(ours.call(Lead.due(plan, 316.0, func(_g): return 5)), ["WITHDRAW"], "said again")

func test_a_battery_costs_them_its_guns() -> void:
	var c = _new()
	var b := _raid(c, "battery")
	eq(b["order"]["prize"].size(), 1, "one squad has two guns")
	var before: int = c.sim.machines.count(b["defenders"], "artillery")
	c.submit_result(b["region"], _result("done", true, {"artillery": [2, 2]}))
	eq(c.sim.machines.count(b["defenders"], "artillery"), maxi(0, before - 6), "the crews are dead: the guns are blown up")

func test_only_the_party_is_at_risk() -> void:
	var c = _new()
	for x in c.sim.sortie.board("DEU"):
		var id: String = c.sim.sortie.party("DEU", x["region"])
		if "outpost" in x["kinds"] and c.sim.machines.count([id], "tank") > 0:
			c.start_sortie("outpost", x["region"])
			var b: Dictionary = c.world.pending_battles[0]
			var had := {}
			for k in ["tank", "ifv", "artillery"]:
				had[k] = c.sim.machines.count([id], k)
			var men: int = c.sim.machines.people([id])
			c.settle(b["region"], "commander")
			for k in had:
				eq(c.sim.machines.count([id], k), had[k], "they went on foot: " + k)
			var gone: int = men - c.sim.machines.people([id])
			check(gone > 0 and gone <= 30, "men lost: %d" % gone)
			check(c.sim.showdown.last.get("grade", "") != "", "the player hears how it ended")
			return
	check(false, "no army with tanks next to an outpost")

func test_a_raid_wakes_a_quiet_front() -> void:
	var c = _new()
	var b := _raid(c, "outpost")
	var e: String = b["defender"]
	c.sim.total.sleep("DEU", e, 40)
	check(c.sim.total.asleep("DEU", e))
	c.submit_result(b["region"], _result("missed", false))
	check(not c.sim.total.asleep("DEU", e), "they answer")
	c = _new()
	b = _raid(c, "outpost")
	c.sim.total.sleep("DEU", b["defender"], 40)
	c.settle(b["region"], "withdraw")
	check(c.sim.total.asleep("DEU", b["defender"]), "nobody noticed a party that never left")

func test_our_own_trenches_are_left_alone() -> void:
	var c = _new()
	var b := _raid(c, "outpost")
	var r: Dictionary = c.world.regions[b["region"]]
	r["dug_t"] = 10
	Effects.apply(c.world, c.sim, b, "DEU", [{"kind": "outpost", "state": "done"}])
	eq(int(r["dug_t"]), 7, "their works")
	r["owner"] = "DEU"
	r["dug_t"] = 10
	Effects.apply(c.world, c.sim, b, "DEU", [{"kind": "outpost", "state": "done"}])
	eq(int(r["dug_t"]), 10, "ours, in a town they besiege")

func test_allies_on_the_spot_are_hit_together() -> void:
	var c = _new()
	var w = c.world
	var b := _raid(c, "battery")
	var id: String = b["region"]
	var owner: String = w.regions[id]["owner"]
	var other: String = w.enemies_of("DEU").filter(func(x): return x != owner)[0]
	b["defender"] = other
	w.offensives.append({"id": "t1", "faction": owner, "staging": id, "target": "x", "stores": 100.0, "armies": [], "plan": "fires"})
	Effects.apply(w, c.sim, b, "DEU", [{"kind": "battery", "state": "done"}])
	near(float(w.offensives[-1]["stores"]), 85.0, 0.01, "the guns served the owner's attack, whoever stood first on the list")

func test_an_airfield_taken_with_its_region() -> void:
	var c = _new()
	var b := _raid(c, "airfield")
	var w = c.world
	var id: String = b["region"]
	var e: String = w.regions[id]["owner"]
	w.factions[e]["strikes"] = {"mid": 3.0, "deep": 1.0}
	if not c.sim.strikes.armed(e):
		return
	w.regions[id]["stormed"] = "DEU"
	Tx.lang = "en"
	var news := Effects.apply(w, c.sim, b, "DEU", [{"kind": "airfield", "state": "done"}])
	check(news[0].contains("is ours"), news[0])
	w.regions[id]["owner"] = "DEU"
	eq(Airfields.weeks_left(w, id), 4, "wrecked for us too")
	eq(Airfields.lost(w, "DEU"), [id])
	eq(Airfields.lost(w, e), [])

func test_the_desk_waits_for_the_battles() -> void:
	var c = _new()
	_raid(c, "outpost")
	var r: Dictionary = c.start_sortie("outpost", c.world.pending_battles[0]["region"])
	check(not r["ok"] and r["text"] != "", "the player is told why")

func test_burnt_tanks_are_missing_from_the_army() -> void:
	var c = _new()
	_with_tanks(c)
	var b := _raid(c, "tanks")
	var before: int = c.sim.machines.count(b["defenders"], "tank")
	c.submit_result(b["region"], _result("done", true, {"tank": [2, 0]}))
	eq(c.sim.machines.count(b["defenders"], "tank"), before - 6, "two on the field are six of the army")
	c = _new()
	_with_tanks(c)
	b = _raid(c, "tanks")
	c.submit_result(b["region"], _result("missed", false, {"tank": [2, 1]}))
	eq(c.sim.machines.count(b["defenders"], "tank"), before - 3, "one burnt counts although the park stands")

func test_a_commander_leads_it_too() -> void:
	for kind in Raids.SPECS:
		var c = _new()
		_with_tanks(c)
		var b := _raid(c, kind)
		c.settle(b["region"], "commander")
		check(c.world.pending_battles.is_empty() and b.has("winner"), kind + " is settled")
		check(not c.sim.sortie.can("DEU", kind, b["region"])["ok"], "one party a week")
		if failed():
			return
	var c = _new()
	var b := _raid(c, "outpost")
	var stock := float(c.world.factions["DEU"]["stock"]["supply"])
	c.settle(b["region"], "withdraw")
	near(float(c.world.factions["DEU"]["stock"]["supply"]), stock + 15.0, 0.01, "called off, the supplies are back")

func test_effects_of_every_target() -> void:
	var c = _new()
	var w = c.world
	var x: Dictionary = c.sim.sortie.board("DEU").filter(func(y): return "battery" in y["kinds"])[0]
	var id: String = x["region"]
	var theirs: Array = w.armies_in(id).filter(func(a): return w.at_war("DEU", a["faction"])).map(func(a): return a["id"])
	var ours := [c.sim.sortie.party("DEU", id)]
	var b := {"region": id, "attacker": "DEU", "defender": w.armies[theirs[0]]["faction"], "attackers": ours, "defenders": theirs}
	w.regions[id]["dug_t"] = 9
	for kind in Targets.KINDS:
		if kind == "post":
			continue
		for a in theirs + ours:
			w.armies[a]["org"] = 0.8
			w.armies[a]["sup"] = 1.0
		var news := Effects.apply(w, c.sim, b, "DEU", [{"kind": kind, "state": "done"}])
		eq(news.size(), 1, "one line for " + kind)
		check(float(w.armies[theirs[0]]["org"]) < 0.8 or kind in ["depot", "airfield"], kind + " shakes them")
		if kind == "depot":
			check(float(w.armies[theirs[0]]["sup"]) < 1.0, "they go short")
		check(Effects.apply(w, c.sim, b, "DEU", [{"kind": kind, "state": "missed"}]).is_empty(), "nothing for a missed one")
	eq(int(w.regions[id]["dug_t"]), 0, "their works are open")
	# The other way round: we hold.
	b = {"region": id, "attacker": b["defender"], "defender": "DEU", "attackers": theirs, "defenders": ours}
	for a in ours:
		w.armies[a]["org"] = 0.5
	check(not Effects.apply(w, c.sim, b, "DEU", [{"kind": "post", "state": "kept"}]).is_empty())
	check(float(w.armies[ours[0]]["org"]) > 0.5, "heart for ours")
	check(Effects.apply(w, c.sim, b, "DEU", [{"kind": "post", "state": "lost"}]).is_empty())

func test_every_battle_of_the_map_names_its_targets() -> void:
	var c = _new()
	c.advise()
	c.step([])
	check(not c.world.pending_battles.is_empty(), "the first week brings a battle")
	for b in c.world.pending_battles:
		var said: Array = b["order"]["field"]["targets"].map(func(x): return x["kind"])
		var laid := {}
		for x in Targets.list(Mission.from_order(b["order"])):
			if not x["hidden"]:
				laid[x["kind"]] = true
		eq(said, laid.keys(), "the card and the field agree")
		c.relabel()
		eq(b["order"]["field"]["targets"].map(func(x): return x["kind"]), said, "the same after a change of the language")

func test_airfields_of_history() -> void:
	var w = _new().world
	check(Airfields.named(w, "london") != "", "London has a named airfield")
	var n := 0
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world1939/airfields.json"))["regions"]
	for id in all:
		check(w.regions.has(id), "no region " + id)
		check(Airfields.here(w, id) or all[id].all(func(x): return x[1] != ""), id)
		n += all[id].size()
	check(n > 300, "airfields: %d" % n)
	check(Airfields.named(w, "guadalcanal") != "Henderson Field", "Henderson Field is built in 1942")
	w.year = 1943
	if w.regions.has("guadalcanal"):
		eq(Airfields.named(w, "guadalcanal"), "Henderson Field")

func test_the_desk_and_the_cards_speak_both_languages() -> void:
	var c = _new()
	for k in c.sim.sortie.KINDS:
		for f in ["name", "title", "text", "stake"]:
			Tx.lang = "ru"
			check(Tx.t(c.sim.sortie.KINDS[k][f]) != c.sim.sortie.KINDS[k][f], "in English: " + c.sim.sortie.KINDS[k][f])
