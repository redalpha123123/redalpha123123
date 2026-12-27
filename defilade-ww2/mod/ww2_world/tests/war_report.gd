extends SceneTree
## Plays the war with every country run by the computer and prints how it goes.
##   godot --headless --path mod/ww2_world --script res://tests/war_report.gd -- --turns 60 --seed 1 [--every 4] [--log war,capitulation]
const Campaign := preload("res://core/gc_campaign.gd")
const SHOW := ["DEU", "ITA", "JPN", "GBR", "FRA", "POL", "SOV", "USA", "CHI", "FIN", "VIC"]

func _init() -> void:
	var o := {}
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		o[args[i].trim_prefix("--")] = args[i + 1]
	var c = Campaign.new()
	var t0 := Time.get_ticks_msec()
	c.new_game("res://data", "world1939/scenario.json", int(o.get("seed", 1)), "")
	print("new game %d ms" % (Time.get_ticks_msec() - t0))
	var w = c.world
	var kinds: PackedStringArray = str(o.get("log", "war,peace,capitulation,capital,government,event,landing,exile,defeat")).split(",")
	var seen := 0
	for i in int(o.get("turns", 10)):
		t0 = Time.get_ticks_msec()
		var when := "%d-%02d w%d" % [w.year, w.month, w.turn]
		c.step([])
		var ms := Time.get_ticks_msec() - t0
		var took := {}
		for e in w.log.slice(seen):
			if str(e["kind"]) in kinds:
				print("  %s  [%s] %s" % [when, e["kind"], str(e["text"]).left(170)])
			if str(e["kind"]) == "capture":
				took[str(w.regions[e["region"]]["owner"])] = took.get(str(w.regions[e["region"]]["owner"]), 0) + 1
		seen = w.log.size()
		if i % int(o.get("every", 1)) == 0:
			var s := ""
			for f in SHOW:
				var fd: Dictionary = w.factions[f]
				if fd["alive"]:
					var p := 0.0
					for a in w.armies_of(f):
						p += w.army_power(a)
					s += " %s %d/%d/%d" % [f, w.regions_of(f).size(), w.armies_of(f).size(), int(p)]
			print("%s %4d ms armies %d took %s |%s" % [when, ms, w.armies.size(), took, s])
		if w.winner != "":
			print("winner ", w.winner)
			break
	quit()
