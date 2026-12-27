extends SceneTree
## Standalone campaign in stock Godot 4.7, no Defilade: develop and play the global map fast.
## Every battle is auto-resolved by the core.
##
##   godot --path mod/ww2_world --script res://ui/gc_standalone.gd [-- options]
## Options (after "--"):
##   --seed N        new campaign with this seed (default: load the save of the standalone game or seed 1)
##   --turns N       play N turns with AI-advisor orders for the player, then stay open
##   --scenario F    scenario under res://data (default world1939/scenario.json)
##   --player F      country id (default DEU), or none (all AI)
##   --free          a new campaign whose war does not lean toward the real one
##   --zoom Z --center LON,LAT   initial view;  --links  draw the adjacency graph;  --land  the view a new campaign starts with
##   --select ID     select a region (shows its panel)
##   --shot PATH     save a PNG of the window after the turns, then quit
##   --size WxH      window size (default 1600x900)
##   --intro         show the story so far (it opens by itself for a new campaign outside --shot runs)
##   --start [others] the first screen (its second page);  --guide N  the notes of the first weeks from note N
##   --strikes       open the strike window
##   --strike WEAPON launch the best strike of this weapon and play its clip (with --shot: the frame SEC seconds in, --at SEC)
##   --offensive TAB open the operations window (ours, new, intel, done; cards: decision, report, assault, week, incident, debrief, battle, defence, result, aim, end)
##   --answer N      with --event: answer it with option N and show what came of it
##   --armies WHAT   armies of the --select region: bar, march (--id where), front, fronts, split, attack
##   --forces PAGE   open the men and machines desk (forces, week)
##   --politics PAGE open the politics desk (allies, country, courses)
##   --cabinet PAGE  a small window: focus, countries, papers, or a country id for its embassy
##   --supply PAGE   open the supply desk (troops, enemy)
##   --targets       open the desk of the targets along the front
##   --sortie KIND   the card of a raid with one task (outpost, battery, tanks, airfield)
##   --event ID      put this scenario event before the player (for screenshots of the decision window)

const Campaign := preload("res://core/gc_campaign.gd")
const Screen := preload("res://ui/gc_screen.gd")
const SAVE := "user://ww2_world/standalone.json"
const Tx := preload("res://core/gc_text.gd")
const Difficulty := preload("res://core/gc_difficulty.gd")

var screen = null
var _opts := {}
var _frames := 0
var _fresh := false

func _init() -> void:
	_opts = _parse(OS.get_cmdline_user_args())
	Tx.start_lang()
	DirAccess.make_dir_recursive_absolute(SAVE.get_base_dir())
	var sz: PackedStringArray = str(_opts.get("size", "1600x900")).split("x")
	root.size = Vector2i(int(sz[0]), int(sz[1]))
	DisplayServer.window_set_size(root.size)
	var player: String = str(_opts.get("player", "auto"))   # auto: the country of the save, Germany for a new game
	if player == "none":
		player = ""
	var c = Campaign.new()
	if _opts.has("seed") or _opts.has("shot") or not FileAccess.file_exists(SAVE) or not c.load_game(SAVE, player):
		if player == "auto":
			player = "DEU"
		c = Campaign.new()
		Difficulty.free_war = _opts.has("free")
		c.new_game("res://data", str(_opts.get("scenario", "world1939/scenario.json")), int(_opts.get("seed", 1)), player)
		_fresh = true
	player = c.player
	if _opts.has("shot") and str(_opts.get("offensive", "")) != "aim" and not c.sim.outcome.aim(player).is_empty():
		c.sim.outcome.aim(player)["told"] = true
	screen = Screen.new()
	screen.data_dir = "res://data"
	screen.player = player
	screen.tactical = false
	screen.show_close = false
	screen.campaign = c
	if not _opts.has("shot"):   # screenshot runs never touch the player's save
		screen.changed.connect(func(): screen.campaign.world.save_json(SAVE))
	root.add_child(screen)
	DisplayServer.window_set_title("World War II: Global Campaign")
	process_frame.connect(_on_frame)

func _setup() -> void:
	## Runs on the first frame: in a SceneTree script the screen's _ready only fires once the loop runs.
	var c = screen.campaign
	var player: String = screen.player
	for i in int(_opts.get("turns", 0)):
		if c.world.winner != "":
			break
		if player != "":
			c.advise()
		screen.end_turn()
	if _opts.has("fill"):
		screen._map.fill_alpha = float(_opts["fill"])
	if _opts.has("pick"):
		screen.choose_country.call_deferred()
	if _opts.has("land"):
		screen._map.show_land(player)
	if _opts.has("legend"):
		screen._map.legend_open = true
	if _opts.has("links"):
		screen._map.show_links = true
	if _opts.has("zoom"):
		screen._map.zoom = float(_opts["zoom"])
	if _opts.has("center"):
		var cc: PackedStringArray = str(_opts["center"]).split(",")
		screen._map.center = screen._map.place(float(cc[0]), float(cc[1]))
	if _opts.has("select"):
		screen.select(str(_opts["select"]))
	if _opts.has("intro"):
		screen.open_intro()
	elif _opts.has("start") or (_fresh and not _opts.has("shot")):
		screen.start_due = true
		screen.choose_country()
		if str(_opts.get("start", "")) == "others":
			screen._event_dlg._others = true
			screen._event_dlg._build()
	if _opts.has("shot"):
		c.world.factions.get(player, {})["guide"] = int(_opts["guide"]) if _opts.has("guide") else 99
		screen.refresh()
	if _opts.has("cabinet"):
		var pg := str(_opts["cabinet"])
		match pg:
			"focus": screen.open_focus()
			"countries": screen.choose_country()
			"papers": screen.show_credits()
			_: screen._cabinet().open_embassy(pg, screen.diplomacy_actions)
	if _opts.has("strikes"):
		screen.open_strikes()
	if _opts.has("offensive"):
		_offensive(str(_opts["offensive"]))
	if _opts.has("armies"):
		_armies(str(_opts["armies"]))
	if _opts.has("forces"):
		screen.news_queue.clear()
		screen.strike_queue.clear()
		screen.report_queue.clear()
		c.world.player_events.clear()
		(func(): screen.open_forces(str(_opts["forces"]))).call_deferred()
	if _opts.has("politics"):
		screen.news_queue.clear()
		screen.strike_queue.clear()
		screen.report_queue.clear()
		c.world.player_events.clear()
		(func():
			screen.open_politics()
			if "page" in screen._event_dlg and str(_opts["politics"]) in ["allies", "country", "courses"]:
				screen._event_dlg.page = str(_opts["politics"])
				screen._event_dlg._build()).call_deferred()
	if _opts.has("supply"):
		screen.news_queue.clear()
		screen.strike_queue.clear()
		screen.report_queue.clear()
		c.world.player_events.clear()
		screen.campaign.tactical_battles = true     # the ambush button is there only when battles are played
		screen.open_supply.call_deferred(str(_opts["supply"]))
	if _opts.has("targets") or _opts.has("sortie"):
		screen.news_queue.clear()
		screen.strike_queue.clear()
		screen.report_queue.clear()
		c.world.player_events.clear()
		screen.tactical = true
		if _opts.has("targets"):
			screen.open_targets.call_deferred()
		else:
			for x in c.sim.sortie.board(player):
				if str(_opts["sortie"]) in x["kinds"] and c.start_sortie(str(_opts["sortie"]), x["region"])["ok"]:
					break
			screen.open_battle.call_deferred()
	if _opts.has("strike"):
		_strike(str(_opts["strike"]))
	if _opts.has("event"):
		var ev = c.sim.events
		var e: Dictionary = ev.events.get(str(_opts["event"]), {})
		if e.get("radiant", false):
			ev.radiant.call_up(str(e["id"]), player)
		elif not e.is_empty() and e.get("country", null) == null:
			screen.news_queue.append(str(e["id"]))
		elif not e.is_empty():
			var who: String = player if str(e.get("country", "")) in ["ANY", "", "<null>"] else str(e["country"])
			var reg := str(e.get("region", "")) if e.get("region", null) != null else ""
			if reg in ["RANDOM", "RANDOM_PORT", "CAPITAL"]:
				reg = str(c.world.factions[who]["capital"])
			c.world.factions[who]["ai"] = false
			ev.fire(e, who, reg)
	screen.refresh()
	if _opts.has("answer"):
		(func(): screen._event_dlg._choose(int(_opts["answer"]), player, str(c.world.factions[player]["capital"]))).call_deferred()
	print("gc_standalone: turn %d, selected '%s'" % [c.world.turn, screen._map.selected])

func _armies(what: String) -> void:
	## For screenshots: armies in hand, on the road, and their windows.
	var c = screen.campaign
	var K = c.sim.command
	screen.news_queue.clear()
	screen.strike_queue.clear()
	screen.report_queue.clear()
	c.world.player_events.clear()
	var at := str(_opts.get("select", ""))
	if c.world.armies_in(at, screen.player).is_empty():
		at = str(c.world.armies_of(screen.player)[0]["region"])
	var a: Dictionary = c.world.armies_in(at, screen.player)[0]
	var ours: Array = c.world.regions_of(screen.player).filter(func(x): return x != at)
	K.split(a["id"], {"people": K.Machines.men_of(a) / 3, "tank": 4, "artillery": 3})
	screen._on_army(a["id"], false)
	match what:
		"march":
			screen.order_to(str(_opts.get("id", ours[-1])))
			screen._on_hover(str(_opts.get("over", ours[-1])))
		"front":
			screen._on_front(K.front_at(a["region"], screen.player))
		"fronts":
			K.assign([a["id"]], K.fronts(screen.player)[0]["key"])
			screen.open_fronts.call_deferred()
		"split":
			screen._on_bar.call_deferred("split")
		"attack":
			screen.order_to.call_deferred(str(c.world.regions[a["region"]]["neighbors"].filter(func(n): return c.world.at_war(screen.player, c.world.regions[n]["owner"]))[0]))

func _offensive(tab: String) -> void:
	## For screenshots: makes sure the desk has something on it.
	var c = screen.campaign
	var ops = c.sim.offensives
	screen.news_queue.clear()
	screen.strike_queue.clear()
	screen.report_queue.clear()
	c.world.player_events.clear()
	for op in ops.ops_of(screen.player):
		op["ask"] = ""
	if tab in ["ours", "decision", "assault", "week", "incident", "debrief"] and ops.ops_of(screen.player).is_empty() and ops.targets(screen.player).is_empty():
		print("gc_standalone: %s has no land front, so there is no operation to show" % screen.player)
		screen.open_offensives.call_deferred("ours")
		return
	if tab in ["ours", "decision"] and ops.ops_of(screen.player).is_empty():
		var t: String = ops.targets(screen.player)[0]
		var near: Array = ops.free_armies(screen.player, t)
		ops.plan({"faction": screen.player, "target": t, "armies": near.slice(0, 3).map(func(x): return x[0]), "plan": "fires", "turns": 3})
	if tab == "end":
		var a: Dictionary = c.sim.outcome.aim(screen.player)
		a["fights"] = {"decisive": 6, "victory": 5, "defeat": 3}
		a["until"] = c.world.turn
		c.sim.outcome.check(screen.player)
	if tab == "decision":
		ops.ops_of(screen.player)[0]["ask"] = "damage"
		ops.ops_of(screen.player)[0]["damage"] = 34.0
		screen._next_card.call_deferred()
	elif tab in ["assault", "week", "incident", "debrief"]:
		_leading(tab)
	elif tab in ["battle", "defence", "result"]:
		_showdown(tab)
	elif tab == "report":
		if ops.known(screen.player).is_empty():       # an enemy operation, known as well as --id says
			for e in c.world.factions:
				if not c.world.at_war(screen.player, e) or ops.targets(e).is_empty():
					continue
				var aims: Array = ops.targets(e).filter(func(x): return c.world.regions[x]["owner"] == screen.player)
				if aims.is_empty():
					continue
				var made: Dictionary = ops.plan({"faction": e, "target": aims[0], "armies": ops.free_armies(e, aims[0]).slice(0, 2).map(func(x): return x[0]), "plan": "fires", "turns": 3})
				if made.has("id"):
					ops.find(made["id"])["intel"][screen.player] = float(_opts.get("id", "100"))
					break
		var known: Array = ops.known(screen.player)
		if not known.is_empty():
			screen.report_queue.append(known[0]["id"])
			screen._next_card.call_deferred()
	elif tab not in ["map", "aim", "end"]:     # "map": no window, just the arrows
		screen.campaign.tactical_battles = true
		screen.open_offensives.call_deferred(tab)

func _leading(what: String) -> void:
	## For screenshots: an operation in its second week of assault, an incident or a finished one.
	var c = screen.campaign
	var ops = c.sim.offensives
	var fi = c.sim.field
	if ops.targets(screen.player).is_empty():
		print("gc_standalone: %s has no land front, so there is no operation to show" % screen.player)
		return
	for old in ops.ops_of(screen.player):
		c.world.offensives.erase(old)
	c.world.factions[screen.player]["stock"]["supply"] = 1500.0
	var t: String = ops.targets(screen.player)[0]
	var r: Dictionary = ops.plan({"faction": screen.player, "target": t, "armies": ops.free_armies(screen.player, t).slice(0, 2).map(func(x): return x[0]), "plan": "fires", "turns": 3})
	var op: Dictionary = ops.find(r["id"])
	op["start"] = int(op["start"]) - 4
	op["due"] = int(op["due"]) - 4
	op["prep"] = 88.0
	op["stores"] = 0.8 * float(op["stores_need"])
	if what == "incident":
		op["incident"] = "hasty_general"
		op["ask"] = "incident"
		screen._next_card.call_deferred()
		return
	c.world.turn -= 2
	fi.record(op, "bad", "%s: −14%%" % c.world.regions[op["depot"]]["name"])
	c.world.turn += 1
	ops.launch(op["id"])
	op["assault_turns"] = 1
	ops.on_battle({"op": op["id"], "weather": "clear", "attackers": op["armies"], "defenders": [], "attacker_loss": 0.08, "defender_loss": 0.1, "winner": c.world.regions[t]["owner"]})
	c.world.turn += 1
	if what == "week":
		op["ask"] = "failed"
		screen._next_card.call_deferred()
	elif what == "debrief":
		ops._close(op, "failed", "")
		screen._next_card.call_deferred()
	else:
		screen.open_offensives.call_deferred("ours")

func _showdown(what: String) -> void:
	## For screenshots: a real battle of the campaign, before or after it.
	var c = screen.campaign
	screen.tactical = true
	c.tactical_battles = true
	for i in 40:
		if c.phase == c.Phase.BATTLES:
			var b: Dictionary = c.world.pending_battles[0]
			if (b["attacker"] == screen.player) != (what == "defence"):
				break
			c.settle(b["region"], "commander")
		else:
			c.step(c.advisor_orders())
	if what == "result" and c.phase == c.Phase.BATTLES:
		c.submit_result(c.world.pending_battles[0]["region"], {"outcome": "won", "men_left": {"BLUE": 30, "RED": 3}, "men_start": {"BLUE": 40, "RED": 40}, "units_left": {}})
	screen._map.center = screen._map.center
	screen._next_card.call_deferred()

func _strike(weapon: String) -> void:
	var st = screen.campaign.sim.strikes
	screen.news_queue.clear()
	screen.campaign.world.player_events.clear()
	for o in st.options(screen.player, st.WEAPONS[weapon]["tier"]):
		if o[0] != weapon:
			continue
		for i in 12:   # until the defence lets one through
			st.charges(screen.player)[st.WEAPONS[weapon]["tier"]] = 2.0
			var r: Dictionary = st.strike(screen.player, weapon, o[1])
			if r["ok"] and not r["entry"]["stopped"]:
				screen._on_strike(r["entry"])
				return

func _on_frame() -> void:
	_frames += 1
	if _frames == 1 and _opts.has("shot"):     # Windows trims a window to the screen (1920x1080 came out as 1920x1061): the picture keeps its size
		var sz: PackedStringArray = str(_opts.get("size", "1600x900")).split("x")
		root.content_scale_size = Vector2i(int(sz[0]), int(sz[1]))
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	if _opts.has("at") and _opts.has("shot") and _frames > 1:
		# Count playing time, not frames: the clip runs in real time.
		var c = screen._event_dlg
		if c != null and "video" in c and c.video != null and c.position_now() < float(_opts["at"]) and _frames < 3000:
			_frames = 6
	if _frames == 1:
		_setup()
	if _opts.has("quit") and _frames == 2:
		quit()
	if _opts.has("shot") and _frames == 8:
		var img := root.get_texture().get_image()
		img.save_png(str(_opts["shot"]))
		print("shot saved: ", _opts["shot"])
		quit()

func _parse(args: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < args.size():
		var a := args[i]
		if a.begins_with("--") and i + 1 < args.size() and not args[i + 1].begins_with("--"):
			out[a.substr(2)] = args[i + 1]
			i += 2
		else:
			out[a.trim_prefix("--")] = true
			i += 1
	return out
