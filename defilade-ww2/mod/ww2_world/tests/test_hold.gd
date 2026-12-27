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
	# The player loads 20 s and fights on: from now on his new past counts, and the old save of 30 s still finds the old one.
	Hold.note(DIR, n, 20.6, {"t": 20.6, "again": true})
	check(Hold.read(DIR, n, 21.0)["state"].get("again", false), "the later line of the same second")
	check(not Hold.read(DIR, n, 31.0)["state"].has("again"), "the later moment")
	eq(Hold.waits_for(w, h), w.pending_battles[0], "the battle, not the raid")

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

class Net extends RefCounted:
	var supply := [300.0, 500.0]
	var ready := 2
	func _get(_p): return null
	func strikes_ready(_s): return ready
	func jets_ready(_s): return ready
	func jdams_ready(_s): return ready
	func mines_ready(_s): return ready
	func napalms_ready(_s): return ready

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
	r._net.supply = [9000.0, 9000.0]
	r._eco.stock[0]["supply"] = 9000.0
	r._go_on({"called": {}, "money": 420.0, "theirs": 600.0, "strikes": 2, "flown": 3})
	eq(r._money, 420.0, "a game that fills the purse anew")
