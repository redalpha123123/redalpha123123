extends "res://tests/gc_test.gd"
## Battles that wait (core/gc_hold.gd): the file, the clock, the numbers of the men, the purse.

const Hold := preload("res://core/gc_hold.gd")
const Rear := preload("res://ui/gc_rear.gd")
const DIR := "user://test_held"

class World extends RefCounted:
	var seed := 7
	var pending_battles := [{"turn": 3, "region": "DE-05"}, {"turn": 3, "region": "DE-05", "sortie": "raid"}]

func _clean() -> void:
	for n in Hold.names(DIR):
		Hold.drop(DIR, n)

func _begin(name := "gc_t3_DE-05_xa1", battle := {"turn": 3, "region": "DE-05"}) -> World:
	var w := World.new()
	check(Hold.begin(DIR, w, battle, {"name": name, "kits": [0, 1]}, {"name": name, "at": Vector2(1, 2)}), "the file is written")
	return w

func test_names_of_attempts() -> void:
	var a := Hold.fresh_name("ww2_t3_DE-05_delay", 1798352625)
	check(a.begins_with("ww2_t3_DE-05_delay_x") and a.is_valid_filename(), a)
	eq(Hold.base_name(a), "ww2_t3_DE-05_delay")
	eq(Hold.base_name("gc_t3_DE-05"), "gc_t3_DE-05")
	eq(Hold.base_name("gc_t3_xx_yy"), "gc_t3_xx_yy")
	var b := Hold.fresh_name(a, 1798352700)
	check(b != a and Hold.base_name(b) == Hold.base_name(a), "the next attempt has one mark, not two: " + b)
	check(Hold.ours(a) and Hold.ours("gc_t1_x") and not Hold.ours("bakhmut"), "ours")

func test_the_state_is_found_by_the_clock() -> void:
	_clean()
	var w := _begin()
	var n := "gc_t3_DE-05_xa1"
	eq(Hold.read(DIR, n, 50.0)["state"], {}, "nothing noted yet")
	for t in [0.6, 10.6, 20.6, 30.6]:
		check(Hold.note(DIR, n, t, {"roster": {4: {"side": 0, "who": {12: true}}}, "t": t}), "noted")
	var h := Hold.read(DIR, n, 25.0)
	near(h["state"]["t"], 20.6, 0.01, "the last one before")
	eq(h["state"]["roster"], {4: {"side": 0, "who": {12: true}}}, "numbers stay numbers")
	eq(h["mission"]["at"], Vector2(1, 2), "the mission")
	near(Hold.read(DIR, n)["state"]["t"], 30.6, 0.01, "the last one of all")
	eq(Hold.waits_for(w, h), w.pending_battles[0], "the battle, not the raid")

func test_two_runs_through_the_same_minutes() -> void:
	## The player loads the save of 20 s and fights on. Whose is a save of 38 s?
	_clean()
	_begin()
	var n := "gc_t3_DE-05_xa1"
	var men := func(a: int, b: int, more := {}) -> Dictionary:
		var f := {1: [0, a, 0], 2: [100, b, 0]}
		f.merge(more)
		return f
	for x in [[1.0, 9, 9], [11.0, 9, 9], [21.0, 9, 9], [31.0, 9, 3], [36.0, 9, 0], [46.0, 9, 0]]:
		Hold.note(DIR, n, x[0], {"run": 1, "t": x[0], "field": men.call(x[1], x[2])}, 1)
	eq(Hold.read(DIR, n, 20.0)["runs"], 1, "one run so far")
	for x in [[20.4, 9, 9], [30.4, 7, 9], [40.4, 6, 9]]:
		Hold.note(DIR, n, x[0], {"run": 2, "t": x[0], "field": men.call(x[1], x[2])}, 2)
	var h := Hold.read(DIR, n, 38.0, men.call(7, 9))
	eq([h["runs"], h["state"]["run"], h["t"]], [2, 2, 30.4], "nine of them stand: the second run, though the first has a later line")
	h = Hold.read(DIR, n, 38.0, men.call(9, 0))
	eq([h["state"]["run"], h["t"]], [1, 36.0], "none of them: a save of the first run")
	h = Hold.read(DIR, n, 38.0, men.call(9, 0, {3: [0, 5, 0]}))
	eq(h["state"]["run"], 1, "a squad neither run knows changes nothing")
	h = Hold.read(DIR, n, 38.0)
	eq(h["state"]["run"], 2, "nothing to tell them apart: the latest")
	eq(Hold.read(DIR, n, 36.0)["state"]["run"], 1, "nothing but a line of that very moment")
	eq(Hold.read(DIR, n, 40.4)["state"]["run"], 2, "and here the other one has it")
	h = Hold.read(DIR, n, 38.0, {71: [0, 9, 0], 72: [100, 0, 0]})
	eq(h["state"]["run"], 2, "new numbers: the latest")
	h = Hold.read(DIR, n, 58.0, men.call(9, 0))
	eq([h["state"]["run"], h["t"]], [1, 46.0], "only the first run went that far")
	h = Hold.read(DIR, n, 15.0, men.call(9, 9))
	eq([h["state"]["run"], h["t"]], [1, 11.0], "before the second began")
	# A squad that came only in the first run is no reason to count its men in the second.
	Hold.note(DIR, n, 21.0, {"run": 3, "field": men.call(9, 9)}, 3)
	Hold.note(DIR, n, 29.0, {"run": 3, "field": men.call(9, 9, {3: [0, 5, 0]})}, 3)
	Hold.note(DIR, n, 39.0, {"run": 3, "field": men.call(9, 9, {3: [0, 5, 0]})}, 3)
	eq(Hold.read(DIR, n, 31.0, men.call(7, 9))["state"]["run"], 2, "the squad is not there")
	eq(Hold.read(DIR, n, 31.0, men.call(9, 9, {3: [0, 5, 0]}))["state"]["run"], 3, "the squad is there")

func test_a_file_cut_off() -> void:
	_clean()
	_begin()
	var n := "gc_t3_DE-05_xa1"
	Hold.note(DIR, n, 10.0, {"t": 10.0})
	Hold.note(DIR, n, 20.0, {"t": 20.0, "long": "x".repeat(500)})
	var path := DIR.path_join(n + Hold.EXT)
	var all := FileAccess.get_file_as_bytes(path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(all.slice(0, all.size() - 90))
	f.close()
	near(Hold.read(DIR, n)["state"]["t"], 10.0, 0.01, "the one before the torn one")
	Hold.note(DIR, n, 30.0, {"t": 30.0})
	Hold.note(DIR, n, 40.0, {"t": 40.0})
	near(Hold.read(DIR, n)["state"]["t"], 40.0, 0.01, "and it goes on after it")
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("nonsense\n")
	f.close()
	eq(Hold.read(DIR, n), {}, "a file nobody can read")

func test_what_stays() -> void:
	_clean()
	var w := _begin("gc_t3_DE-05_xa1")
	_begin("gc_t3_DE-05_xa2")
	_begin("gc_t3_DE-05_raid_xa3", {"turn": 3, "region": "DE-05", "sortie": "raid"})
	_begin("gc_t2_DE-05_xa4", {"turn": 2, "region": "DE-05"})
	var left := Hold.sweep(DIR, w)
	left.sort()
	eq(left, ["gc_t3_DE-05_raid_xa3", "gc_t3_DE-05_xa1", "gc_t3_DE-05_xa2"], "both attempts and the raid")
	w.pending_battles.pop_front()
	eq(Hold.sweep(DIR, w), ["gc_t3_DE-05_raid_xa3"], "the battle is decided")
	check(not Hold.note(DIR, "gc_t3_DE-05_xa1", 50.0, {}), "a late line brings nothing back")
	w.seed = 8
	eq(Hold.sweep(DIR, w), [], "another campaign")

func test_new_numbers_for_the_units() -> void:
	var roster := {1: {"side": 0, "kind": 0, "who": {}, "men": 5, "hulls": 0}, 2: {"side": 0, "kind": 5, "who": {}, "men": 3, "hulls": 1},
		3: {"side": 0, "kind": 5, "who": {}, "men": 3, "hulls": 1}, 4: {"side": 1, "kind": 0, "who": {}, "men": 5, "hulls": 0}}
	var now := [{"id": 1, "side": 0, "kind": 0, "men": 2, "hulls": 0, "who": []}, {"id": 2, "side": 0, "kind": 5, "men": 3, "hulls": 1, "who": []}, {"id": 4, "side": 1, "kind": 0, "men": 5, "hulls": 0, "who": []}]
	check(Hold.same_units(roster, now), "the same numbers")
	for u in now:
		u["id"] += 100
	check(not Hold.same_units(roster, now), "other numbers")
	var Mission = load("res://core/gc_mission.gd")
	var r := Hold.recount(roster, now)
	Mission.enlist(r, now)
	eq(Mission.fielded(r), {"BLUE": 11, "RED": 5}, "everybody who came is still counted once")
	eq(Mission.gear(r, now)["BLUE"], {"tank": [2, 1]}, "and the burnt tank")
	# One man of a crew is dead, the tank stands.
	r = Hold.recount({2: {"side": 0, "kind": 5, "who": {}, "men": 3, "hulls": 1}}, [{"id": 102, "side": 0, "kind": 5, "men": 2, "hulls": 1, "who": []}])
	Mission.enlist(r, [{"id": 102, "side": 0, "kind": 5, "men": 2, "hulls": 1, "who": []}])
	eq([Mission.fielded(r)["BLUE"], Mission.gear(r, [{"id": 102, "side": 0, "kind": 5, "men": 2, "hulls": 1, "who": []}])["BLUE"]], [3, {"tank": [1, 1]}], "a dead gunner is no lost tank")

class Net extends RefCounted:
	var supply := [300.0, 500.0]
	var ready := 2
	var one := 2                # the store of the plain strikes
	func _get(_p): return null
	func strikes_ready(_s): return one
	func jets_ready(_s): return ready
	func jdams_ready(_s): return ready
	func mines_ready(_s): return ready
	func napalms_ready(_s): return ready
	func stock_strike(_s, k): one += k
	func stock_jet(_s, k): ready += k
	func stock_jdam(_s, _k): pass
	func stock_mines(_s, _k): pass
	func stock_napalm(_s, _k): pass

class Eco extends RefCounted:
	var stock := [{"supply": 300.0, "manpower": 0.0}, {"supply": 500.0, "manpower": 0.0}]
	var queue := [[], []]

func test_loading_makes_nobody_richer() -> void:
	var r = Rear.new()
	r.purse = {"supply": 1000.0, "strikes": 5, "behind": {}}
	r._net = Net.new()
	r._eco = Eco.new()
	r._go_on({"called": {3: "rifles"}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq(r._money, 300.0, "the game's purse is the later one")
	eq(r._theirs, 500.0, "theirs too")
	eq([r.strikes_left, r.flown, r.called], [2, 3, {3: "rifles"}], "what was called stays called")
	r._net.one = 1
	r._go_on({"called": {}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq([r.strikes_left, r.flown], [1, 4], "one has flown between the note and the save")
	r._net.one = 1
	r._net.ready = 1
	r._go_on({"called": {}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq([r.strikes_left, r.flown], [1, 4], "the stores have been levelled already")
	r._net.one = 0
	r._net.ready = 0
	r._go_on({"called": {}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq([r.strikes_left, r.flown], [2, 3], "a save that does not keep the stores")
	r._net.one = 5
	r._net.ready = 5
	r._go_on({"called": {}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq([r.strikes_left, r.flown], [2, 3], "a game that fills them anew")
	r._net.supply = [9000.0, 9000.0]
	r._eco.stock[0]["supply"] = 9000.0
	r._go_on({"called": {}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq(r._money, 420.0, "a game that fills the purse anew")
