extends "res://tests/play_saves.gd"
## What players do that nobody plans for: an older save, a save in the wrong second, another match in between. Each turn by its name:
## godot --headless --path . --script res://tests/play_odd_turns.gd [-- runs withdrawal ...]; without a name all of them.

const Odd := ["runs", "quiet", "withdrawal", "rear", "captives", "right_after", "paused", "marks", "after_the_end", "on_the_way_out", "before_the_look",
	"no_mission", "old_field", "late_panels", "warning", "no_interface"]

class Eco extends RefCounted:
	var name := "economy"
	var stock := [{"supply": 9000.0, "manpower": 0.0}, {"supply": 600.0, "manpower": 0.0}]
	var queue := [[], []]
	var _offered := [{"supply": 0.0}, {"supply": 0.0}]

class Res extends RefCounted:
	var name := "frontreserve"
	var held := [[], []]
	var n := 0
	func add(side, def, _a, _b):
		n += 1
		held[side].append({"n": n, "def": def})

class Net extends RefCounted:
	var supply := [9000.0, 600.0]
	var r := {"strike": 0, "jet": 0, "jdam": 0, "mines": 0, "napalm": 0}
	func strikes_ready(_s): return r["strike"]
	func jets_ready(_s): return r["jet"]
	func jdams_ready(_s): return r["jdam"]
	func mines_ready(_s): return r["mines"]
	func napalms_ready(_s): return r["napalm"]
	func stock_strike(_s, k): r["strike"] += k
	func stock_jet(_s, k): r["jet"] += k
	func stock_jdam(_s, k): r["jdam"] += k
	func stock_mines(_s, k): r["mines"] += k
	func stock_napalm(_s, k): r["napalm"] += k

class Body extends Node:
	var team := 0
	var surrendered := false
	var dead := false
	var downed := false
	var down_count := 0

const BOOK := """extends RefCounted
static var _it = null
var units := []
static func i():
	if _it == null:
		_it = new()
		for u in [["rifles", 100], ["mg", 80], ["at", 90], ["mortar", 120], ["recon", 60], ["tanks", 400], ["ifv", 250], ["artillery", 300]]:
			_it.units.append({"id": u[0], "cost": {"supply": float(u[1]), "manpower": 10}})
	return _it
"""

var _second := 0.0               # until the mod looks again (_flow)

func _run() -> void:
	await process_frame
	var names := OS.get_cmdline_user_args()
	for p in Odd:
		if names.is_empty() or p in names:
			var before := failures
			_wipe()
			await call("_odd_" + p)
			print("%-16s %s" % [p, "ok" if failures == before else "FAILED"])
	for e in errors.seen.slice(0, 12):
		check(false, "script error: " + e)
	print("%d checks, %d failed" % [n, failures])
	quit(1 if failures > 0 else 0)

func _begin(seconds: int, mine := true) -> void:
	await _start(true)
	_first_battle()
	main._phase = "menu"
	main._fight_next()
	_play(5)
	main._take_command(mine)
	_play(seconds - 5)

func _ticks(count: int, step := 1.0) -> void:
	## Seconds that pass in the match that runs, whoever watches it.
	for i in count:
		if step > 0.0 and api.game.sys() != null:
			api.game.sys().step(step)
		main._tick()
		await process_frame

func _flow(seconds: float, runs := true) -> void:
	## Time as it passes in the game: frames of a tenth, and the mod's own second beside them. runs: the clock of the battle does.
	for i in int(round(seconds * 10.0)):
		if runs and api.game.sys() != null:
			api.game.sys().step(0.1)
		_second -= 0.1
		main._process(0.1)
		if main._battle.get("rear") != null:
			main._battle["rear"].pulse()
		if _second <= 0.0001:
			_second += 1.0
			main._tick()
	await process_frame

func _again(saved, seconds := 5) -> void:
	api.game.quit_to_menu()
	await _wait(5)
	check(api.game.load_game(saved), "the save opens")
	await _wait(seconds)
	check(main._phase == "battle", "and the battle goes on")

func _fight_anew() -> void:
	await create_timer(1.1).timeout             # the names of the attempts go by the second
	main._fight_next()

func _another_match() -> void:
	## Something else than ours is started from the main menu: no mission, no front.
	api.game.tester_menu.visible = false
	api.game.tester_menu = null

func _nothing_of_ours(what: String) -> void:
	check(main._phase == "menu" and main._battle.is_empty(), what + ": no battle is watched")
	check(not main._lead.visible and not main._quit.visible and main._aims == null, what + ": nothing of ours on the screen")

func _ours() -> Array:
	return [main._battle["men_start"], _targets()]

# ------------------------------------------------------------------ whose save is it?

func _odd_runs() -> void:
	## He loads an earlier save, fights the same minutes differently, and saves again.
	for sec in [3, 8, 13]:
		_wipe()
		await _begin(47)
		var first = api.game.save_game()
		_play(2)
		for u in api.game.sys().units:
			if u.group == main._aims.watch.all[0]["group"]:
				u.men.clear()                       # the nest falls in the first run only
		_play(13)
		var fell := _ours()
		var second = api.game.save_game()
		check(api.game.load_game(first), "the save opens")
		await _wait(5)
		_play(sec)
		var live := _ours()
		check(live[1] != fell[1], "the nest stands in the second run")
		var third = api.game.save_game()
		await _again(third)
		check(_ours() == live, "%d s on: the second run was %s, loaded %s" % [sec, live, _ours()])
		await _again(second)
		check(_ours() == fell, "%d s on: the first run was %s, loaded %s" % [sec, fell, _ours()])
		await _stop()

func _odd_withdrawal() -> void:
	## Between the save and the loading he presses "Cover the withdrawal" on the map.
	await _start(true)
	for week in 20:
		var p: Array = main.campaign.world.pending_battles
		if not p.is_empty() and p[0]["defender"] == "POL" and not p[0].has("sortie") and not p[0].get("local", false):
			break
		while not main.campaign.world.pending_battles.is_empty():
			main.campaign.settle(main.campaign.world.pending_battles[0]["region"], "commander")
		main.campaign.advise()
		main._root.end_turn()
	var b: Dictionary = main.campaign.world.pending_battles[0]
	main._phase = "menu"
	main._fight_next()
	_play(60)
	check(main._battle["order"]["type"] == "hold", "he holds")
	var saved = api.game.save_game()
	api.game.quit_to_menu()
	await _wait(5)
	main.campaign.order_delay(b["region"])
	check(b.get("delay", false) and b["order"]["type"] == "delay", "now he would withdraw")
	check(api.game.load_game(saved), "the save opens")
	await _wait(5)
	for u in api.game.sys().units:
		if u.side == 1:
			u.men.clear()
			for h in u.hulls:
				h["hp"] = 0.0
	api.game.sys().ended = "won"
	_play(3)
	check(main._battle["result"]["outcome"] == "won" and b["winner"] == "POL", "he held and he won: %s" % b["winner"])
	await _back_on_the_map()
	await _stop()

# ------------------------------------------------------------------ between two notes

func _odd_rear() -> void:
	## A strike flies, a squad is called and marches off, and he saves at once.
	var book := _book()
	var k: Array = await _begin_with_rear()
	var rear = main._battle["rear"]
	check(rear != null and rear.strikes_left == 3, "there is a rear with three strikes")
	_play(2)
	k[2].r["strike"] -= 1
	rear.pulse()
	check(rear.send_for("rifles"), "a squad is called")
	rear.pulse()
	k[1].held[0].clear()
	rear.pulse()
	_play(1)
	var live := _bill()
	check(live[1] == 1 and live[3] == ["rifles"], "both are on their way: %s" % [live])
	var saved := _save_with_rear(k)
	api.game.quit_to_menu()
	await _wait(5)
	var net := _load_with_rear(saved)
	await _wait(5)
	check(_bill() == live, "before %s, loaded %s" % [live, _bill()])
	check(net.r.values().all(func(x): return x == 2), "two strikes in every store: %s" % net.r)
	await _stop()
	book.take_over_path("")

func _book() -> GDScript:
	var book := GDScript.new()
	book.source_code = BOOK
	book.reload()
	book.take_over_path("res://scripts/modes/campaign_book.gd")
	return book

func _begin_with_rear() -> Array:
	## A battle of 102 s with an economy, a reserve and three strikes: [economy, reserve, supply net].
	await _start(true)
	_first_battle()
	main._phase = "menu"
	main._fight_next()
	var k := [Eco.new(), Res.new(), Net.new()]
	_supply(k[0], k[1], k[2])
	main._battle["order"]["purse"]["strikes"] = 3
	Hold.begin(HELD, main.campaign.world, main.campaign.world.pending_battles[0], main._battle["order"], main._battle["mission"])
	_play(5)
	main._take_command(true)
	_play(97)
	_second = 0.5
	return k

func _bill() -> Array:
	var rear = main._battle["rear"]
	return [rear.strikes_left, rear.flown, rear.called, rear.on_field(), rear._money]

func _save_with_rear(k: Array) -> Array:
	## Defilade's save of the field and of the rear.
	return _copy_of_rear(k) + [api.game.save_game()]

func _load_with_rear(saved: Array) -> Net:
	check(api.game.load_game(saved[3]), "the save opens")
	var k := _copy_of_rear(saved)
	_supply(k[0], k[1], k[2])
	return k[2]

func _copy_of_rear(k: Array) -> Array:
	var eco := Eco.new()
	eco.stock = k[0].stock.duplicate(true)
	eco.queue = k[0].queue.duplicate(true)
	var res := Res.new()
	res.n = k[1].n
	res.held = k[1].held.duplicate(true)
	var net := Net.new()
	net.supply = k[2].supply.duplicate()
	net.r = k[2].r.duplicate()
	return [eco, res, net]

func _supply(eco: Eco, res: Res, net: Net) -> void:
	api.game.campaign.war.systems.append(eco)
	api.game.campaign.war.systems.append(res)
	api.game.supply = net

func _odd_captives() -> void:
	## Men raise their hands, and he saves two seconds later.
	for side in [0, 1]:
		_wipe()
		await _begin(50)
		while api.game.sys().t - float(main._battle["noted"]) != 1.0:
			_play(1)                                # the next note by the clock is nine seconds away
		var up := {}
		for u in api.game.sys().units:
			if u.side == side and u.kind == 0 and up.size() < 10:
				for m in u.men:
					up[m["id"]] = true
		_men(up)
		_play(2)
		var live: Dictionary = main._battle["captives"].duplicate(true)
		check(live[["BLUE", "RED"][side]].size() == up.size() and not up.is_empty(), "%d gave themselves up" % up.size())
		var saved = api.game.save_game()
		api.game.quit_to_menu()
		await _wait(5)
		api.game.load_game(saved)
		_men(up)
		await _wait(5)
		check(main._battle["captives"] == live, "captives before %s, loaded %s" % [live, main._battle["captives"]])
		await _stop()

func _men(up: Dictionary) -> void:
	for u in api.game.sys().units:
		for m in u.men:
			var b := Body.new()
			b.team = u.side
			b.set_meta("campaign_man", m["id"])
			b.surrendered = up.has(m["id"])
			api.game.campaign.add_child(b)

func _odd_right_after() -> void:
	## He saves in a pause, and what he does in the second after it is not in the save.
	var book := _book()
	for how in ["main menu", "pause menu"]:
		for x in [[0.2, 0.9], [0.5, 0.1], [0.9, 0.5]]:          # until the mod looks again: after the save, after the loading
			_wipe()
			var k: Array = await _begin_with_rear()
			await _flow(2.0, false)
			var live := _bill()
			var targets := _targets()
			var saved := _save_with_rear(k)
			k[2].r["strike"] -= 1
			for u in api.game.sys().units:
				if u.group == main._aims.watch.all[0]["group"]:
					u.men.clear()
			_second = x[0]
			await _flow(12.0)
			check(_bill()[1] == 1 and _targets() != targets, "a strike flies and the nest falls")
			if how == "main menu":
				api.game.quit_to_menu()
				await _flow(5.0, false)
			var net := _load_with_rear(saved)
			_second = x[1]
			await _flow(6.0)
			check(main._phase == "battle", "the battle goes on")
			check(_bill() == live and net.r["strike"] == 3, "%s, %s: strikes before %s, loaded %s" % [how, x, live, _bill()])
			check(_targets() == targets, "%s, %s: targets before %s, loaded %s" % [how, x, targets, _targets()])
			await _stop()
	book.take_over_path("")

func _odd_paused() -> void:
	## He stops the clock, orders a strike, takes over the command, and saves.
	var book := _book()
	for goes_on in [false, true]:
		_wipe()
		var k: Array = await _begin_with_rear()
		main._take_command(false)
		await _flow(3.0)
		await _flow(3.0, false)
		k[2].r["strike"] -= 1
		main._take_command(true)
		await _flow(3.0, false)
		var live := _bill()
		check(live[1] == 1, "it flies")
		var saved := _save_with_rear(k)
		if goes_on:
			await _flow(15.0)
		else:
			api.game.quit_to_menu()
			await _flow(5.0, false)
		_load_with_rear(saved)
		await _flow(6.0)
		check(_bill() == live and main._battle["mine"], "before %s, loaded %s, under %s" % [live, _bill(), "him" if main._battle["mine"] else "the officers"])
		await _stop()
	book.take_over_path("")

func _odd_quiet() -> void:
	## The same minutes twice, and nobody falls in either: the save still belongs to the run it was made in.
	var book := _book()
	for first in [true, false]:
		_wipe()
		var k: Array = await _begin_with_rear()
		_apart()
		await _flow(12.0)
		await _flow(2.0, false)
		var a := _save_with_rear(k)
		await _flow(3.0)
		if first:
			k[2].r["strike"] -= 1
			main._take_command(false)
		await _flow(12.0)
		await _flow(2.0, false)
		var live := _bill()
		var mine: bool = main._battle["mine"]
		var b := _save_with_rear(k)
		await _flow(3.0)
		var net := _load_with_rear(a)
		await _flow(5.0)
		_apart()
		if not first:
			net.r["strike"] -= 1
			main._take_command(false)
		await _flow(25.0)
		check(_bill()[1] != live[1], "the second run went another way")
		_load_with_rear(b)
		await _flow(6.0)
		check(_bill() == live and main._battle["mine"] == mine, "the first run was %s, loaded %s" % [live, _bill()])
		await _stop()
	book.take_over_path("")

func _apart() -> void:
	for u in api.game.sys().units:
		u.pos = Vector2(1000, (100 if u.side == 0 else 9000) + 5 * u.id)
		u.order = {}

func _odd_marks() -> void:
	## A battery nobody had scouted has been found before the save: its mark is on the field afterwards too.
	await _begin(45)
	var sy = api.game.sys()
	check(main._aims.watch.all.any(func(x): return x["hidden"]), "a target nobody has scouted")
	sy._states[sy.m["objectives"][0]["name"]] = "done"
	_play(12)
	var seen := func(): return main._aims._marks.values().map(func(l): return l.visible)
	var live: Array = seen.call()
	check(not live.has(false), "all are found")
	await _again(api.game.save_game())
	check(seen.call() == live, "marks before %s, loaded %s" % [live, seen.call()])
	await _stop()

# ------------------------------------------------------------------ in the wrong second

func _odd_after_the_end() -> void:
	## The battle is over and booked, and in the five seconds before the map comes back he loads its save.
	await _begin(60)
	var saved = api.game.save_game()
	main._battle["given_up"] = true
	_play(2)
	check(float(main._battle["ended_at"]) >= 0.0, "it is over")
	var turn: int = main.campaign.world.turn
	var waiting: int = main.campaign.world.pending_battles.size()
	api.game.load_game(saved)
	await _ticks(4)
	_nothing_of_ours("the save of a battle just lost")
	check(main._hint.visible and main._hint.text.contains("already decided"), "he is told: " + main._hint.text)
	var until := Time.get_ticks_msec() + 5300
	while Time.get_ticks_msec() < until:
		await process_frame
	await _ticks(3)
	check(api.game.left == 0 and api.game.sys() != null, "nobody throws him out of it")
	check([main.campaign.world.turn, main.campaign.world.pending_battles.size()] == [turn, waiting], "and nothing is booked twice")
	await _stop()
	# He leaves for the main menu by himself: the map opens, and not two minutes later over something else.
	_wipe()
	await _begin(60)
	saved = api.game.save_game()
	await _again(saved)
	main._battle["given_up"] = true
	_play(2)
	api.game.quit_to_menu()
	await _ticks(4, 0.0)
	_nothing_of_ours("left after the end")
	check(main._root.visible, "the map is open")
	await _stop()
	# Or some other match begins.
	_wipe()
	await _begin(60)
	main._battle["given_up"] = true
	_play(2)
	api.game.campaign.queue_free()
	api.game.campaign = null
	await _ticks(4, 0.0)
	_nothing_of_ours("another match after the end")
	check(not main._root.visible, "the map does not open over it")
	await _stop()

func _odd_on_the_way_out() -> void:
	## The mod takes him back to the map after a battle, and in those four seconds he loads a save from the main menu.
	for asks in [true, false]:
		_wipe()
		await _start(true)
		var g = GDScript.new()
		g.source_code = QUICK
		g.reload()
		if asks:
			api.game.queue_free()
			api.game = g.new()
			root.add_child(api.game)
			api.game.open_menu()
		_first_battle()
		main._phase = "menu"
		main._fight_next()
		_play(60)
		var saved = api.game.save_game()
		main._battle["given_up"] = true
		_play(2)
		while Time.get_ticks_msec() - int(main._battle["ended_at"]) <= 5100:
			await process_frame
		main._tick()
		check(main._phase == "leaving" and api.game.left == 1, "on the way out: %s, left %s, battle %s" % [main._phase, api.game.left, main._battle.get("ended_at", "-")])
		if not asks:
			api.game.open_menu()
		await create_timer(2.0).timeout
		api.game.load_game(saved)
		for i in 6:
			await _ticks(1)
			await create_timer(0.5).timeout
		check(api.game.sys() != null and (not asks or api.game.thrown == 0), "he stays in the match he has loaded")
		_nothing_of_ours("on the way out")
		check(not main._root.visible, "the map does not open over it")
		await _stop()

const QUICK := """extends "res://tests/fake/game.gd"
var thrown := 0
func _quit_to_tester_menu():
	thrown += 1
	if campaign != null:
		campaign.queue_free()
		campaign = null
	open_menu()
func leave_match():
	super()
	open_menu()
"""

func _odd_before_the_look() -> void:
	## He begins the battle anew and loads the save of the first attempt before the field has been looked at.
	await _begin(60)
	var saved = api.game.save_game()
	var name := str(main._battle["order"]["name"])
	api.game.quit_to_menu()
	await _wait(5)
	await _fight_anew()
	api.game.sys().step(0.3)
	main._tick()
	check(not main._battle.has("looked") and main._battle["order"]["name"] != name, "the second attempt has hardly begun")
	api.game.load_game(saved)
	await _ticks(7)
	check(main._phase == "battle" and main._battle["order"]["name"] == name and main._quit.visible, "the first one goes on")
	var waiting: int = main.campaign.world.pending_battles.size()
	var turn: int = main.campaign.world.turn
	_to_the_end()
	check(main.campaign.world.pending_battles.size() < waiting or main.campaign.world.turn > turn, "and its result counts")
	await _back_on_the_map()
	await _stop()

func _odd_no_mission() -> void:
	## Loading takes minutes, or he gives it up and does something else: nothing is decided by that.
	await _begin(60)
	var saved = api.game.save_game()
	api.game.quit_to_menu()
	await _wait(5)
	var world: Dictionary = main.campaign.world.to_dict().duplicate(true)
	await _fight_anew()
	var c = api.game.campaign
	api.game.campaign = null
	main._battle["started_ms"] -= 600000
	main._tick()
	api.game.campaign = c
	await _ticks(3)
	check(main._phase == "battle" and main._quit.visible, "a long loading screen, and the battle begins")
	api.game.quit_to_menu()
	await _wait(5)
	await _fight_anew()
	api.game.quit_to_menu()
	await _ticks(2, 0.0)
	_another_match()
	await _ticks(130, 0.0)
	_nothing_of_ours("he left while it was loading")
	check(not main._root.visible, "the map does not open over another match")
	check([main.campaign.world.turn, main.campaign.world.pending_battles.size()] == [int(world["turn"]), world["pending_battles"].size()], "nothing has been decided")
	api.game.load_game(saved)
	await _wait(5)
	check(main._phase == "battle", "the save of the first attempt goes on")
	await _stop()

func _odd_old_field() -> void:
	## The game keeps what is left of the match before when he has gone back to the menu and started something else.
	for stay in [0, 10, 25, 45]:
		_wipe()
		await _begin(100, false)
		if stay > 0:                    # a battle that had been taken up from a save itself, so many seconds ago
			await _again(api.game.save_game())
			await _flow(stay)
		api.game.open_menu()
		await _flow(5.0, false)
		_another_match()
		await _flow(6.0, false)
		_nothing_of_ours("%d s: the field left behind stands still" % stay)
		await _stop()

func _odd_late_panels() -> void:
	## The panels of a loaded match come up a second after its mission.
	await _begin(100)
	var saved = api.game.save_game()
	api.game.quit_to_menu()
	await _wait(5)
	api.game.hud = null
	api.game.load_game(saved)
	await _ticks(1)
	api.game.hud = Game.Hud.new()
	var card := Control.new()
	card.name = "MissionCard"
	api.game.add_child(card)
	await _ticks(5)
	check(main._phase == "battle" and api.game.hud.ui_on and main._task.visible, "the panels and the button of the tasks are there")
	await _stop()

func _odd_warning() -> void:
	## The campaign on the disk is damaged: the map must still say so after he has loaded the battle first.
	await _begin(100)
	main._save()
	main._save()
	var saved = api.game.save_game()
	await _stop()
	var f := FileAccess.open("user://ww2_world/campaign.json", FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	await _start(false)
	var note: String = Saves.note
	check(note != "", "there is a warning")
	api.game.load_game(saved)
	await _wait(5)
	check(main._phase == "battle" and Saves.note == note, "it is still there: " + Saves.note)
	Saves.note = ""
	await _stop()

func _odd_no_interface() -> void:
	## The first seconds after the start, before the interface is built.
	api = Api.new()
	api.game = Game.new()
	root.add_child(api.game)
	api.game.open_menu()
	main = Main.new()
	main.MOD_DIR = "res://"
	root.add_child(main)
	main._mod_init(api)
	var seen: int = errors.seen.size()
	for i in 20:
		await process_frame
	check(main._hint == null and errors.seen.size() == seen, "no errors before the interface is there")
	await _stop()
