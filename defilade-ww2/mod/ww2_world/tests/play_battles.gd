extends SceneTree
## Plays battles and raids with side targets through main.gd, from the order on the map to the result on the map, without Defilade:
## tests/fake/ stands in for the game. godot --headless --path . --script res://tests/play_battles.gd
## It checks that the mod gives orders the mission knows, counts targets and books them, not how the real game fights.

const Main := preload("res://main.gd")
const Game := preload("res://tests/fake/game.gd")
const Raids := preload("res://core/gc_raids.gd")
const Targets := preload("res://core/gc_targets.gd")

class Api extends RefCounted:
	var game = null
	var said := []
	func get_game():
		return game
	func log_info(s: String) -> void:
		said.append(s)
	func log_warn(s: String) -> void:
		said.append("WARN " + s)
	func on(_what: String, _f: Callable) -> void:
		pass
	func mount_pack(path: String, _over: bool) -> bool:
		var z := ZIPReader.new()
		if z.open(path) != OK:
			return false
		for f in Array(z.get_files()).filter(func(x): return x.ends_with(".json")):
			game.missions[f.get_base_dir().get_file()] = JSON.parse_string(z.read_file(f).get_string_from_utf8())
		return true

class Errors extends Logger:
	var seen := []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING and not (code + rationale).contains("res://scripts/"):       # Defilade's own files are not here
			seen.append("%s:%d %s: %s" % [file, line, function, rationale if rationale != "" else code])

var errors := Errors.new()
var failures := 0
var n := 0

func _init() -> void:
	OS.add_logger(errors)
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	n += 1
	if not ok:
		failures += 1
		print("FAIL " + what)

func _run() -> void:
	await process_frame
	var who := OS.get_cmdline_user_args()
	for player in who if not who.is_empty() else ["DEU", "POL"]:
		await _campaign(player)
	for e in errors.seen.slice(0, 12):
		check(false, "script error: " + e)
	print("%d checks, %d failed" % [n, failures])
	quit(1 if failures > 0 else 0)

func _campaign(player: String) -> void:
	print("--- " + player)
	DirAccess.make_dir_recursive_absolute("user://gc_campaign")
	for f in ["campaign.json", "settings.json", "auto.json"]:
		if FileAccess.file_exists("user://gc_campaign/" + f):
			DirAccess.remove_absolute("user://gc_campaign/" + f)
	var f := FileAccess.open("user://gc_campaign/settings.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"player": player, "tactical": true}))
	f.close()
	var api := Api.new()
	api.game = Game.new()
	root.add_child(api.game)
	var main = Main.new()
	main.MOD_DIR = "res://"
	root.add_child(main)
	main._mod_init(api)
	main._new_campaign(1)
	main._build_ui()
	for c in main.get_children():
		if c is Timer:
			c.stop()            # the seconds are counted here
	await process_frame
	var tally := {}
	# Battles as they come, week by week; between them a raid of every kind when there is one to make.
	for week in 14:
		for kind in Raids.SPECS:
			var c = main.campaign
			if c.phase != c.Phase.ORDERS:
				break
			c.world.factions[player].erase("sortie_t")
			c.world.factions[player]["stock"]["supply"] = 900.0
			var spots: Array = c.sim.sortie.board(player).filter(func(x): return kind in x["kinds"])
			if spots.is_empty() or int(tally.get(kind, 0)) >= 3:
				continue
			var r: Dictionary = c.start_sortie(kind, spots[week % spots.size()]["region"])
			check(r["ok"], "%s: %s" % [kind, r["text"]])
			if r["ok"]:
				tally[kind] = int(tally.get(kind, 0)) + 1
				await _fight(main, api, kind, week)
		main.campaign.advise()
		if main.campaign.phase != main.campaign.Phase.ORDERS or not main.campaign.sim.nation.active(player):
			print("%s stops in week %d: %s, pending %d, at war %s" % [player, week, main.campaign.phase_name(), main.campaign.world.pending_battles.size(), main.campaign.sim.nation.active(player)])
			break
		main._root.end_turn()
		await process_frame
		while not main.campaign.world.pending_battles.is_empty():
			var b: Dictionary = main.campaign.world.pending_battles[0]
			var type := str(b["order"]["type"])
			tally[type] = int(tally.get(type, 0)) + 1
			await _fight(main, api, type, week)
		if errors.seen.size() > 0:
			break
	print("%s, after week %d: %s" % [tally, main.campaign.world.turn, main.campaign.phase_name()])
	main.queue_free()
	api.game.queue_free()
	await process_frame

func _fight(main, api, what: String, week: int) -> void:
	var c = main.campaign
	var b: Dictionary = c.world.pending_battles[0]
	var name := "%s at %s (week %d)" % [what, b["region"], week]
	main._phase = "menu"
	main._fight_next()
	check(main._phase == "battle", name + " starts")
	if main._phase != "battle":
		c.settle(b["region"], "commander")
		return
	var sy = api.game.sys()
	sy.edge = [1.6, 3.0, 0.4][week % 3]
	var aims_seen := false
	var sent := false
	var i := 0
	while float(main._battle.get("ended_at", 0.0)) < 0.0 and i < 1500:
		sy.step(1.0)
		main._watch_battle()
		i += 1
		if main._aims != null:
			aims_seen = true
			if week % 2 == 0 and i == 40 and not main._battle.get("mine", false):
				main._take_command(true)        # the player takes over and uses the list
			if week % 2 == 0 and i in [45, 160, 300, 420]:
				for x in main._aims.watch.open():
					sent = main._aims.send(x) or sent
					if not main._aims.watch.guns(x, main._aims.alive).is_empty() and i == 45:
						main._aims.shell(x)
				if main._aims.watch.all[0]["at"].size() == 2:
					main._aims.look.call(Vector2(main._aims.watch.all[0]["at"][0], main._aims.watch.all[0]["at"][1]))
		if i % 200 == 0:
			await process_frame
	check(i < 1500, name + " comes to an end")
	check(sy.bad.is_empty(), "%s: %s" % [name, str(sy.bad.slice(0, 3))])
	var res: Dictionary = main._battle.get("result", {})
	var expect: bool = b.has("order") and not Targets.list(main._battle["mission"]).is_empty()
	check(not Raids.has(b.get("sortie", "")) or expect, name + ": a raid has its target")
	check(aims_seen == expect, name + ": the list of targets is there when the battle has any")
	if aims_seen:
		check(res.get("targets", []).size() == main._aims.watch.all.size(), name + ": every target has its result")
	print("%-34s %4d s  %-5s %-26s targets %s, orders %d%s" % [name, int(sy.t), res.get("outcome", "?"), res.get("why", ""), str(res.get("targets", []).map(func(x): return x["kind"] + ":" + x["state"])), sy.given.size(), ", player sent" if sent else ""])
	for line in c.sim.showdown.last.get("news", []):
		print("      · " + str(line))
	c.sim.showdown.last = {}
	main._leave_match()
	check(main._aims == null, name + ": the list is gone after the battle")
	Engine.time_scale = 100.0
	while main._phase != "menu":
		await process_frame
	Engine.time_scale = 1.0
