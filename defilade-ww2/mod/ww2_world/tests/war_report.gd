extends SceneTree
## Plays the war with every country run by the computer and prints how it goes.
##   godot --headless --path mod/ww2_world --script res://tests/war_report.gd -- --turns 60 --seed 1 [--every 4] [--log war,capitulation]
##       [--save /tmp/war --save_every 24] [--from /tmp/war_96.json] [--front DEU:SOV]
const Campaign := preload("res://core/gc_campaign.gd")
const SHOW := ["DEU", "ITA", "JPN", "GBR", "FRA", "POL", "SOV", "USA", "CHI", "FIN", "VIC"]

func _init() -> void:
	var o := {}
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		o[args[i].trim_prefix("--")] = args[i + 1]
	var c = Campaign.new()
	var t0 := Time.get_ticks_msec()
	if o.has("from"):                    # go on from a world saved with --save
		c.load_game(o["from"], "", "res://data")
	else:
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
			var T = c.sim.total
			var held := "      held: SOV %d%% FIN %d%% ROU %d%% | West FRA %d%% ITA %d%% | DEU %d%% | JPN in CHI %d%% South Seas %d%% home %d%%" % ([T.held(["SOV"], "SOV"), T.held(["FIN"], "FIN"),
				T.held(["ROU"], "ROU"), T.held(["FRA"], "GBR"), T.held(["ITA"], "GBR"), T.held(["DEU"], "DEU"), T.held(["CHI"], "JPN"), T.held(T.SOUTH_SEAS, "JPN"), T.held(["JPN"], "JPN")].map(
				func(x): return roundi(100.0 * x)))
			print(held)
			for pair in str(o.get("front", "")).split(",", false):      # --front DEU:SOV : what stands opposite each other there
				print("      ", _front(w, pair.split(":")[0], pair.split(":")[1]))
		if o.has("save") and w.turn % int(o.get("save_every", 24)) == 0:
			w.save_json("%s_%d.json" % [o["save"], w.turn])
		if w.winner != "":
			print("winner ", w.winner)
			break
	quit()

func _front(w, a: String, b: String) -> String:
	## Strength of the two sides on the regions where they touch and everywhere on the land of either, their organisation and supplies.
	var out := "%s:%s" % [a, b]
	for side in [[a, b], [b, a]]:
		var near := 0.0
		var land := 0.0
		var org := 0.0
		var sup := 0.0
		var n := 0
		for x in w.armies.values():
			if not (x["faction"] == side[0] or w.allied(side[0], x["faction"])) or not w.at_war(x["faction"], side[1]):
				continue
			var touches := false
			for r in w.regions[x["region"]]["neighbors"]:
				var o: String = w.regions[r]["owner"]
				touches = touches or o == side[1] or w.allied(o, side[1]) and w.at_war(o, x["faction"])
			if touches:
				near += w.army_power(x)
				org += float(x["org"])
				sup += float(x.get("sup", 1.0))
				n += 1
			if str(w.regions[x["region"]].get("country", "")) in [a, b]:
				land += w.army_power(x)
		out += "  %s front %d (%d armies, org %.2f, supply %.2f) on the land %d" % [side[0], near, n, org / maxi(1, n), sup / maxi(1, n), land]
	return out
