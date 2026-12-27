extends "res://ui/gc_standalone.gd"
## Screenshots of the windows for the world war (the options of ui/gc_standalone.gd work too):
##   --navy          the navy desk;  --sure KEY  with the question of a step that waits for a second click
##   --blocs [ID]    blocs and diplomacy, with this country on the right side
##   --goal          the card with the aim of the campaign;  --final VERDICT  the card at its end
##   --from PATH     a saved world (tests/war_report.gd --save) instead of a new campaign; --player says whose it is
##   --last          play the last week of the campaign: the card comes by itself
##   --voyage ID:TO,ID:TO      put these armies on ships now (ID may be a region: its first army), --weeks N weeks of it already gone
##   --hand ID,ID --over TO    take these armies in hand and hold the pointer over a region: the order that is being considered
##   --send TO       the armies in hand get the order to go there
##   --assault TO    the card of an attack on this region by the armies in hand
##   --fronts        the window of armies and fronts
##   --look ID       with --navy: the button that shows this army at sea on the map
##   --time          print how long the windows and the map take

func _army(x: String) -> String:
	if screen.campaign.world.armies.has(x):
		return x
	var here: Array = screen.campaign.world.armies_in(x).filter(func(a): return a["faction"] == screen.player)
	return here[0]["id"] if not here.is_empty() else ""

func _setup() -> void:
	if _opts.has("from"):
		screen.campaign.load_game(str(_opts["from"]), screen.player, "res://data")
		screen.campaign.sim.outcome.check(screen.player)
		screen.campaign.sim.outcome.aim(screen.player)["told"] = true
	super()
	var c = screen.campaign
	var sim = c.sim
	for x in str(_opts.get("voyage", "")).split(",", false):
		var p: PackedStringArray = x.split(":")
		var id := _army(p[0])
		if id == "":
			print("no army of ours in %s; they stand in %s" % [p[0], ", ".join(c.world.armies_of(screen.player).map(func(a): return a["region"]))])
			continue
		var way: Dictionary = sim.command.way_to(c.world.armies[id], p[1])
		print("voyage %s: %s" % [id, way])
		if way["kind"] not in ["sail", "land"]:
			continue
		c.world.armies[id]["voyage"] = {"to": p[1], "left": maxi(1, int(way["weeks"]) - int(_opts.get("weeks", 0))), "danger": way["danger"], "weeks": way["weeks"], "zones": way["zones"]}
	screen.refresh()
	if _opts.has("hand"):
		var ids := []
		for x in str(_opts["hand"]).split(","):
			ids.append(_army(x))
		screen._on_army(ids[0], false)
		for id in ids.slice(1):
			screen._on_army(id, true)
	_look()
	_look.call_deferred()              # some windows move the map when they open
	if _opts.has("send"):
		screen.order_to(str(_opts["send"]))
	if _opts.has("over"):
		(func():
			screen._on_hover(str(_opts["over"]))
			screen._map.queue_redraw()).call_deferred()
	if _opts.has("fronts"):
		screen.open_fronts()
	if _opts.has("navy"):
		screen.open_navy()
	if _opts.has("blocs"):
		screen._blocs_window().start("" if str(_opts["blocs"]) in ["1", "true"] else str(_opts["blocs"]))
	if _opts.has("look"):                  # what the button "On the map" of the navy desk does
		var desk = screen._event_dlg
		desk._close()
		desk.show_asked.emit("", _army(str(_opts["look"])))
	if _opts.has("sure") and screen._event_dlg != null:
		screen._event_dlg._sure = str(_opts["sure"])
		screen._event_dlg._build()
	if _opts.has("goal"):
		screen._blocs_window().open_aim()
	if _opts.has("final"):
		var a: Dictionary = sim.outcome.aim(screen.player)
		a["verdict"] = str(_opts["final"])
		var d: Dictionary = sim.outcome.card(screen.player) if sim.outcome.has_method("card") else {}
		if d.is_empty():
			var p: Dictionary = sim.outcome.powers(screen.player)
			d = {"verdict": a["verdict"], "turn": c.world.turn, "ours": {"infantry": 184000.0}, "theirs": {"infantry": 392000.0}, "home": sim.outcome.home_share(screen.player), "standing": p["standing"], "beaten": p["beaten"], "left": p["left"]}
		screen._blocs_window().open_verdict(d, screen.choose_country)
		screen.refresh()
	if _opts.has("last"):                  # the last week of the campaign, played from here
		c.world.turn = 400
		sim.outcome.aim(screen.player)["told"] = true
		screen.end_turn()
	if _opts.has("assault"):
		screen._command_window().open_attack(screen.hand.duplicate(), str(_opts["assault"]))
	if _opts.has("time"):
		_timing()

func _look() -> void:
	if _opts.has("zoom"):
		screen._map.zoom = float(_opts["zoom"])
	if _opts.has("center"):
		var cc: PackedStringArray = str(_opts["center"]).split(",")
		screen._map.center = screen._map.place(float(cc[0]), float(cc[1]))
	screen._map.queue_redraw()

func _timing() -> void:
	for what in [["refresh", func(): screen.refresh()], ["navy desk", func(): screen._event_dlg._build() if screen._event_dlg != null else null]]:
		var t := Time.get_ticks_usec()
		for i in 5:
			what[1].call()
		print("%s: %.1f ms" % [what[0], float(Time.get_ticks_usec() - t) / 5000.0])
