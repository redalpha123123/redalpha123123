extends "res://tests/play_battles.gd"
## Leaves battles in the middle and takes them up again, through main.gd and the stand-in for the game (tests/fake): Defilade's save keeps the
## field, core/gc_hold.gd the rest. godot --headless --path . --script res://tests/play_saves.gd
## In parts, side by side: -- player | officers | other
## The odd turns, one by one: tests/play_odd_turns.gd.
## What it cannot show: whether Defilade itself offers SAVE GAME in one of our missions, and what exactly its save brings back.

const Hold := preload("res://core/gc_hold.gd")
const Saves := preload("res://core/gc_saves.gd")
const HELD := "user://ww2_world/held"

var main = null
var api = null

func _run() -> void:
	await process_frame
	var parts := OS.get_cmdline_user_args()
	for mine in [true, false]:
		if not parts.is_empty() and not ("player" if mine else "officers") in parts:
			continue
		var straight: Dictionary = await _story("no break", mine, "")
		for how in ["menu", "restart", "reload"]:
			var broken: Dictionary = await _story(how, mine, how)
			check(JSON.stringify(broken) == JSON.stringify(straight), "%s: the same result as without a break\n  %s\n  %s" % [how, straight, broken])
	if parts.is_empty() or "other" in parts:
		await _new_numbers()
		await _left_for_good()
	for e in errors.seen.slice(0, 12):
		check(false, "script error: " + e)
	print("%d checks, %d failed" % [n, failures])
	quit(1 if failures > 0 else 0)

func _wipe() -> void:
	DirAccess.make_dir_recursive_absolute("user://ww2_world")
	for x in Hold.names(HELD):
		Hold.drop(HELD, x)
	for f in ["campaign.json", "campaign.json.bak", "auto.json"]:
		if FileAccess.file_exists("user://ww2_world/" + f):
			DirAccess.remove_absolute("user://ww2_world/" + f)
	var f := FileAccess.open("user://ww2_world/settings.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"player": "POL", "tactical": true}))
	f.close()

func _start(new: bool) -> void:
	## The game is started: with new == false the campaign comes from the disk.
	api = Api.new()
	api.game = Game.new()
	root.add_child(api.game)
	api.game.open_menu()
	main = Main.new()
	main.MOD_DIR = "res://"
	root.add_child(main)
	main._mod_init(api)
	if new:
		main._new_campaign(1)
	main._build_ui()
	for c in main.get_children():
		if c is Timer:
			c.stop()
	await process_frame

func _stop() -> void:
	main.queue_free()
	api.game.queue_free()
	await process_frame

func _first_battle() -> void:
	## Weeks go by until there is a battle with side targets.
	for week in 12:
		var p: Array = main.campaign.world.pending_battles
		if not p.is_empty() and not p[0]["order"].get("field", {}).get("targets", []).is_empty():
			break
		while not main.campaign.world.pending_battles.is_empty():
			main.campaign.settle(main.campaign.world.pending_battles[0]["region"], "commander")
		main.campaign.advise()
		main._root.end_turn()
	check(not main.campaign.world.pending_battles.is_empty(), "there is a battle")
	main._save()

func _play(seconds: int) -> void:
	for i in seconds:
		if float(main._battle.get("ended_at", 0.0)) >= 0.0:
			return
		api.game.sys().step(1.0)
		main._watch_battle()

func _wait(seconds: int) -> void:
	## A match that has just been loaded runs, or the mod does not take it up. Its clock is put back afterwards: the result is compared with a
	## battle nobody left.
	var ran := 0.0
	for i in seconds:
		var sy = api.game.sys()
		if sy != null and main._phase == "menu":
			sy.t += 0.5
			ran += 0.5
		elif sy != null and ran > 0.0:
			sy.t -= ran
			ran = 0.0
		main._tick()
		await process_frame

func _targets() -> Array:
	return main._aims.watch.all.map(func(x): return [x["kind"], x["state"], x["hidden"]]) if main._aims != null else []

func _to_the_end() -> Dictionary:
	_play(1500)
	var res: Dictionary = main._battle.get("result", {})
	check(not res.is_empty(), "the battle comes to an end")
	return res

func _back_on_the_map() -> void:
	main._leave_match()
	Engine.time_scale = 100.0
	while main._phase != "menu":
		await process_frame
	Engine.time_scale = 1.0
	api.game.open_menu()

func _story(what: String, mine: bool, how: String) -> Dictionary:
	## One battle; `how` it is broken off after 150 s. Returns its result without what differs by the clock on the wall.
	_wipe()
	await _start(true)
	_first_battle()
	var region := str(main.campaign.world.pending_battles[0]["region"])
	var turn: int = main.campaign.world.turn
	var waiting: int = main.campaign.world.pending_battles.size()
	main._phase = "menu"
	main._fight_next()
	_play(5)
	main._take_command(mine)
	_play(145)
	check(float(main._battle.get("ended_at", 0.0)) < 0.0, what + ": still undecided after 150 s")
	if how != "":
		var saved = api.game.save_game()
		_play(37)                       # the player fights on for a while before he leaves
		if how == "reload":
			check(api.game.load_game(saved), "the save opens")
		else:
			api.game.quit_to_menu()
			await _wait(5)
			check(main._phase == "menu" and main._battle.is_empty(), what + ": the battle is left")
			check(main.campaign.world.pending_battles.size() == waiting and main.campaign.world.turn == turn, what + ": and not decided")
			check(Saves.note.contains(str(main.campaign.world.regions[region]["name"])), what + ": the map tells it")
			check(not main._lead.visible and not main._quit.visible and main._aims == null, what + ": nothing of ours stays on the screen")
			if how == "restart":
				await _stop()
				await _start(false)
				check(main.campaign.world.pending_battles.size() == waiting, "the campaign on the disk still has the battle")
				check(Saves.note != "", "the map tells it after the start too")
			check(api.game.load_game(saved), what + ": the save finds its mission")
		await _wait(5)
		check(main._phase == "battle" and Saves.note == "", what + ": the battle goes on")
		check(main._lead.visible and main._quit.visible and main._aims != null, what + ": with everything on the screen")
		check(bool(main._battle.get("mine")) == mine, what + ": under the same command")
		check(main._menu_nodes().all(func(x): return not x.visible), what + ": the main menu does not lie over the battle")
	var res := _to_the_end().duplicate(true)
	check(main.campaign.world.pending_battles.size() < waiting or main.campaign.world.turn > turn, what + ": the map has its result")
	check(Hold.names(HELD).is_empty(), what + ": nothing waits any more")
	res.erase("ground")
	res["mission"] = Hold.base_name(res["mission"])
	await _back_on_the_map()
	await _stop()
	print("%-9s %-9s %s %s, start %s, left %s, targets %s" % [what, "player" if mine else "officers", res["outcome"], res["why"], res["men_start"], res["men_left"], res.get("targets", []).map(func(x): return x["state"])])
	return res

func _new_numbers() -> void:
	## A save that counts its units anew must not double the dead.
	_wipe()
	await _start(true)
	_first_battle()
	main._phase = "menu"
	main._fight_next()
	_play(5)
	main._take_command(true)
	_play(200)
	var came: Dictionary = main._battle["men_start"].duplicate()
	var held := _targets()
	var saved = api.game.save_game(true)
	api.game.quit_to_menu()
	await _wait(5)
	api.game.load_game(saved)
	await _wait(4)
	check(main._battle.get("men_start", {}) == came, "new numbers: %s came before, %s now" % [came, main._battle.get("men_start", {})])
	check(_targets() == held, "new numbers: the targets were %s, now %s" % [held, _targets()])
	await _stop()

func _left_for_good() -> void:
	## Left and decided on the map, or fought anew: the old save opens and changes nothing.
	_wipe()
	await _start(true)
	_first_battle()
	main._phase = "menu"
	main._fight_next()
	_play(60)
	var first = api.game.save_game()
	var name := str(main._battle["order"]["name"])
	api.game.quit_to_menu()
	await _wait(5)
	# He begins it again, saves that too, and goes back to the first attempt.
	await create_timer(1.1).timeout
	main._fight_next()
	_play(90)
	check(str(main._battle["order"]["name"]) != name, "another attempt, another name")
	var second = api.game.save_game()
	check(api.game.load_game(first), "the first save opens from the pause menu")
	await _wait(6)
	check(main._phase == "battle" and str(main._battle["order"]["name"]) == name, "the first attempt goes on")
	_to_the_end()
	await _back_on_the_map()
	var turn: int = main.campaign.world.turn
	var text := JSON.stringify(main.campaign.world.to_dict())
	main._open(false)
	check(api.game.load_game(second), "the save of a decided battle opens")
	await _wait(3)
	check(main._phase == "menu" and main._hint.visible and main._hint.text.contains("already decided"), "and the player is told that it is over: " + main._hint.text)
	for i in 400:
		api.game.sys().step(1.0)
		main._tick()
	check(main.campaign.world.turn == turn and JSON.stringify(main.campaign.world.to_dict()) == text, "nothing changes on the map")
	await _stop()
