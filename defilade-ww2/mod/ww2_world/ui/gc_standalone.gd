extends SceneTree
## Standalone campaign in stock Godot 4.7, no Defilade: develop and play the global map fast.
## Every battle is auto-resolved by the core.
##
##   godot --path mod/gc_campaign --script res://ui/gc_standalone.gd [-- options]
## Options (after "--"):
##   --seed N        new campaign with this seed (default: load user://gc_standalone.json or seed 1)
##   --turns N       play N turns with AI-advisor orders for the player, then stay open
##   --scenario F    scenario under res://data (default world1939/scenario.json)
##   --player F      country id (default UKR), or none (all AI)
##   --zoom Z --center LON,LAT   initial view;  --links  draw the adjacency graph;  --land  the view a new campaign starts with
##   --select ID     select a region (shows its panel)
##   --shot PATH     save a PNG of the window after the turns, then quit
##   --size WxH      window size (default 1600x900)
##   --intro         show the story so far (it opens by itself for a new campaign outside --shot runs)
##   --lang ru|en    the interface language of this run;  --start  the first screen;  --guide N  the notes of the first weeks from note N
##   --strikes       open the strike window
##   --strike WEAPON launch the best strike of this weapon and play its clip (with --shot: the frame SEC seconds in, --at SEC)
##   --offensive TAB open the operations window (ours, new, intel, done; cards: decision, report, assault, week, incident, debrief, battle, defence, result, aim, end)
##   --answer N      with --event: answer it with option N and show what came of it
##   --fate ID       with --offensive end: how Russia falls (treaty, civil_war, palace, abdication, accident, retirement, strike, kyiv)
##   --deal ALLY     the card of an ally's offer
##   --armies WHAT   armies of the --select region: bar, march (--id where), front, fronts, split, attack
##   --forces PAGE   open the men and machines desk (forces, week)
##   --politics PAGE open the politics desk (allies, country, courses)
##   --staff PAGE    the Russian General Staff, with --player RUS (choice, tree, money, kremlin, army, europe, peace, fork, card, order, report, blame, end; --path reform)
##   --cabinet PAGE  a small window: focus, countries, papers, or a country id for its embassy
##   --supply PAGE   open the supply desk (troops, enemy)
##   --targets       open the desk of the targets along the front
##   --sortie KIND   the card of a raid with one task (outpost, battery, tanks, airfield)
##   --event ID      put this scenario event before the player (for screenshots of the decision window)

const Campaign := preload("res://core/gc_campaign.gd")
const Screen := preload("res://ui/gc_screen.gd")
const SAVE := "user://gc_standalone.json"

var screen = null
var _opts := {}
var _frames := 0
var _fresh := false

func _init() -> void:
	_opts = _parse(OS.get_cmdline_user_args())
	_language()
	var sz: PackedStringArray = str(_opts.get("size", "1600x900")).split("x")
	root.size = Vector2i(int(sz[0]), int(sz[1]))
	DisplayServer.window_set_size(root.size)
	var player: String = str(_opts.get("player", "auto"))   # auto: the country of the save, Ukraine for a new game
	if player == "none":
		player = ""
	var c = Campaign.new()
	if _opts.has("seed") or _opts.has("shot") or not FileAccess.file_exists(SAVE) or not c.load_game(SAVE, player):
		if player == "auto":
			player = "DEU"
		c = Campaign.new()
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
	DisplayServer.window_set_title("Defilade — Global Campaign")
	process_frame.connect(_on_frame)

func _language() -> void:
	var Tx = load("res://core/gc_text.gd")
	Tx.start_lang()
	if _opts.has("lang"):
		Tx.lang = str(_opts["lang"])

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
	if _opts.has("staff"):
		_staff(str(_opts["staff"]))
	if _opts.has("deal") and not c.sim.allies.of(player).is_empty():      # for screenshots: this ally's offer on the table
		screen.news_queue.clear()
		c.world.player_events.clear()
		var o: Dictionary = c.sim.allies.book[str(_opts["deal"])]["deals"][0].duplicate(true)
		o["ally"] = str(_opts["deal"])
		o["region"] = o.get("region", "ukr_donetsk")
		c.world.factions[player]["ally_offer"] = o
		c.sim.allies.cards(player)
		c.sim.events.fire(c.sim.events.events["ally_deal"], player, "")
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
	var a: Dictionary = c.world.armies_in(str(_opts.get("select", "ukr_kharkiv")), screen.player)[0]
	K.split(a["id"], {"people": K.Machines.men_of(a) / 3, "tank": 4, "artillery": 3})
	screen._on_army(a["id"], false)
	match what:
		"march":
			screen.order_to(str(_opts.get("id", "ukr_kyiv")))
			screen._on_hover(str(_opts.get("over", "ukr_poltava")))
		"front":
			screen._on_front(K.front_at(a["region"], screen.player))
		"fronts":
			K.assign([a["id"]], K.fronts(screen.player)[0]["key"])
			screen.open_fronts.call_deferred()
		"split":
			screen._on_bar.call_deferred("split")
		"attack":
			screen.order_to.call_deferred(str(c.world.regions[a["region"]]["neighbors"].filter(func(n): return c.world.at_war(screen.player, c.world.regions[n]["owner"]))[0]))

func _staff(what: String) -> void:
	## For screenshots: the General Staff after some weeks of work.
	var c = screen.campaign
	var S = c.sim.staff
	if what == "choice":
		c.sim.outcome.aim("RUS").erase("told")
		return
	if not S.on():
		S.choose(str(_opts.get("path", "hydra")))
	screen.news_queue.clear()
	screen.strike_queue.clear()
	screen.report_queue.clear()
	c.world.player_events.clear()
	var st: Dictionary = S.s()
	st["ask"] = {}
	for i in 3:
		S.end_turn()
		st["ask"] = {}
	st["cash"] = 214.0
	st["abroad"] = 1340.0
	st["quiet"] = 3
	st["army"] = 66.0
	var ts: Array = c.sim.offensives.targets("RUS").filter(func(t): return S._enemy_land(t))
	st["lies"] = [{"region": ts[0], "turn": c.world.turn - 3, "film": false}]
	st["order"] = {"kind": "take", "region": ts[-1], "due": c.world.turn, "given": 1, "far": true}
	if not S.hydra():
		for x in [["arms_1", "case", 50.0], ["rear_2", "case", 75.0]]:
			S.act(x[1], x[0])
			S.person(x[0])["dossier"] = x[2]
		for id in ["build_1", "staff_2", "money_3"]:
			S.person(id)["honest"] = true
	else:
		S.set_level("arms", 3)
		S.set_level("build", 0)
		S.person("staff_2")["loyalty"] = 14.0
	match what:
		"card":
			st["ask"] = {"kind": "card", "card": str(_opts.get("id", "deadsouls")), "who": "staff_1"}
		"order", "report":
			st["ask"] = {"kind": what}
		"blame":
			st["ask"] = {"kind": "report"}
			(func():
				for i in 3:
					await process_frame
				screen._event_dlg._wipe()
				screen._event_dlg._open_blame()).call_deferred()
		"europe", "peace", "fork":
			st["army"] = 100.0
			for p in st["people"]:
				p["honest"] = true
			S.take_power()
			if what != "fork":
				S.set_goal(what)
				screen.open_staff.call_deferred()
		"end":
			st["ending"] = str(_opts.get("id", "hero"))
			c.sim.outcome.check("RUS")
		_:
			(func():
				screen.open_staff(what)
				if _opts.has("id"):
					screen._event_dlg.chosen = str(_opts["id"])
					screen._event_dlg._build()).call_deferred()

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
	if tab in ["ours", "decision"] and ops.ops_of(screen.player).is_empty():
		var t: String = ops.targets(screen.player)[0]
		var near: Array = ops.free_armies(screen.player, t)
		ops.plan({"faction": screen.player, "target": t, "armies": near.slice(0, 3).map(func(x): return x[0]), "plan": "fires", "turns": 3})
	if tab == "end":
		var a: Dictionary = c.sim.outcome.aim(screen.player)
		a["fights"] = {"decisive": 6, "victory": 5, "defeat": 3}
		a["until"] = c.world.turn
		if _opts.has("fate"):           # how the giant falls (gc_giant), its page already read
			c.sim.giant._end(str(_opts["fate"]))
			c.sim.events.choose("gf_" + str(_opts["fate"]), 0)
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
	ops.on_battle({"op": op["id"], "weather": "clear", "attackers": op["armies"], "defenders": [], "attacker_loss": 0.08, "defender_loss": 0.1, "winner": "RUS"})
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
		for i in 12:   # until air defence lets one through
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
