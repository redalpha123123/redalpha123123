extends Node
## World War II: Global Campaign. DefiladeSE mod entry.
## An unofficial derivative of "Global Campaign - Europe" by Chensimeh, MPL 2.0. Both mods can be installed side by side: this one has a
## folder, saves, missions and a menu button of its own, and it touches nothing of the game outside its own screen and its own battles.
## Runs the strategic core (core/*.gd) inside Defilade, draws the map over the main menu,
## sends the player's battles to the game as generated missions and takes their results back.
##
## Files in user://ww2_world/:
##   campaign.json  the campaign save (core gc_world.gd format)
##   status.json    what the mod is doing now (phase, summary, last battle), for tools and tests
##   auto.json      optional automation: {"open": true, "turns": n, "fight": true, "shots": false, "speed": 1}
##   journal/*.txt  one text file for every session (core/gc_journal.gd), the last 30 stay
##   packs/*.zip    generated missions, mounted with api.mount_pack()
##   held/*.held    battles that have begun and are not decided (core/gc_hold.gd): the player saved in the middle and comes back
##   strikes/*.reel clips of the strikes filmed on this computer (ui/gc_film.gd)

var MOD_DIR := "user://mods/ww2_world/"   # the real folder comes from DefiladeSE in _mod_init
const OUT := "user://ww2_world"
const SAVE := OUT + "/campaign.json"
const LOG := "[ww2_world] "
const FRONTS := ["user://campaigns/mission.json", "user://campaigns/front.json"]      # Defilade's own file of the match: missions have had their own since 0.1.274
const HELD := OUT + "/held"
const AWAY := 3                    # seconds without our field before the battle counts as left
const PATIENCE := 120              # seconds without any mission before a battle that does not begin is set aside
var PLAYER := "DEU"                       # settings.json "player"
var SCENARIO := "world1939/scenario.json"  # settings.json "scenario"
const BUTTON := "WORLD WAR II"
const BATTLE_TIMEOUT := 1200.0      # game seconds; then the match is scored from its objectives
# A match config left by the menu's backdrop scene (see _fight_next): the values of an ordinary match.
const MATCH_CFG := {"backdrop": false, "spectator": false, "layout": 0, "scale_index": 0, "squads_per_team": 1, "units_per_squad": 5}

var _api = null
var _journal = null            # core/gc_journal.gd: what happened in this session, for whoever looks for a fault
var Campaign = null
var Mission = null
var Ground = null
var FieldSky = null
var Veil = null
var _veil: CanvasLayer = null
var Screen = null
var campaign = null

var _layer: CanvasLayer = null
var _root: Control = null
var _toggle: Button = null
var _lead: Button = null       # who leads our squads in an attack: Defilade's own AI or the player
var _hint: Label = null        # why an order of the player does not go through
var _hint_until := 0
var _news: Label = null        # how the battle stands: reinforcements on their way, they surrender
var _task: Button = null       # shows and hides the task card
var _quit: Button = null       # leaves a battle the player gives up: Defilade itself has no such button in a mission
var _aims = null               # ui/gc_aims.gd: the list of the side targets in the running battle, null when it has none
var _tactical := true                # the player's battles wait: AUTO-RESOLVE (default) or FIGHT in Defilade; settings.json {"tactical": false} auto-resolves them silently
var _phase := "menu"                # menu | battle | leaving | film
var _film = null                     # ui/gc_film.gd while it films the strikes
var _film_looks := []                # seasons still to film after this one
var _battle := {}                   # {region, order, men_start, ended_at, result}
var _last := {}
var _auto := {}
var _shot_n := 0
var _silent := false                 # this mod has muted the game (auto.json)
var _in_match := false
var _looked := false
var _look_override := {}
var _standing := [0, 0]            # men on their feet, ours and theirs (the war file of the game keeps the dead until the battle is over)
var _met := ""                      # the mission of the match that runs without us and that we have looked at already (_pick_up)
var _seen := {"system": 0}          # the match on the screen when it was first seen: its system, its clock then and now, its units (_first_sight)
var _wait_note := ""                # what _tell_it_waits() has left for the map
var _bodies := []                   # men and machines on the field, found once a second (_wounded_men)

func _mod_init(api) -> void:
	_api = api
	if "mod_dir" in api and str(api.mod_dir) != "":
		MOD_DIR = str(api.mod_dir).trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(OUT + "/packs")
	Campaign = load(MOD_DIR + "core/gc_campaign.gd")
	Mission = load(MOD_DIR + "core/gc_mission.gd")
	Ground = load(MOD_DIR + "core/gc_ground.gd")
	FieldSky = load(MOD_DIR + "core/gc_sky.gd")
	Veil = load(MOD_DIR + "ui/gc_veil.gd")
	Screen = load(MOD_DIR + "ui/gc_screen.gd")
	var tx = load(MOD_DIR + "core/gc_text.gd")
	if tx != null:
		tx.start_lang()
	var Journal = load(MOD_DIR + "core/gc_journal.gd")
	if Journal != null:
		_journal = Journal.new()
		_journal.open(OUT + "/journal", "build of %s" % Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(MOD_DIR + "main.gd")))
	if Campaign == null or Mission == null or Screen == null:
		_api.log_warn(LOG + "core scripts missing under " + ProjectSettings.globalize_path(MOD_DIR))
		return
	_load_or_new()
	_keep_packs()
	_api.on("match_started", func(_g): _in_match = true)
	_api.on("match_ended", func(_g): _in_match = false)
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)
	_later(4.0, _build_ui)
	_api.log_info(LOG + "ready, turn %d" % campaign.world.turn)

func _exit_tree() -> void:
	if _journal != null:
		_journal.close()
		_journal = null

func _mod_unload() -> void:
	if _layer:
		_layer.queue_free()

func _later(sec: float, cb: Callable) -> void:
	get_tree().create_timer(sec).timeout.connect(cb)

# ------------------------------------------------------------------ campaign

func _load_or_new() -> void:
	var st_path := OUT + "/settings.json"
	if FileAccess.file_exists(st_path):
		var st = JSON.parse_string(FileAccess.get_file_as_string(st_path))
		if st is Dictionary:
			_tactical = bool(st.get("tactical", true))
			PLAYER = str(st.get("player", PLAYER))
			SCENARIO = str(st.get("scenario", SCENARIO))
			if st.get("look") is Dictionary:
				_look_override = st["look"]
	campaign = Campaign.new()
	# The save remembers which country the player chose (NEW CAMPAIGN picker); settings.json gives the default.
	if FileAccess.file_exists(SAVE) and campaign.load_game(SAVE, "auto", MOD_DIR + "data") and campaign.player != "":
		PLAYER = campaign.player
		_api.log_info(LOG + "loaded " + SAVE)
	else:
		_new_campaign(int(Time.get_unix_time_from_system()) % 100000)
	campaign.tactical_battles = _tactical

func _new_campaign(seed: int) -> void:
	campaign = Campaign.new()
	campaign.new_game(MOD_DIR + "data", SCENARIO, seed, PLAYER)
	campaign.tactical_battles = _tactical
	_save()
	_api.log_info(LOG + "new campaign, seed %d" % seed)

func _keep_packs() -> void:
	## A battle that waits needs its mission when Defilade loads the save, and so may a save of a battle long decided: the latest stay and are mounted.
	var Hold = load(MOD_DIR + "core/gc_hold.gd")
	var held: Array = Hold.sweep(HELD, campaign.world)
	var keep: Array = Hold.packs_to_keep(OUT + "/packs", held)
	for f in DirAccess.get_files_at(OUT + "/packs"):
		if f in keep:
			_api.mount_pack(OUT + "/packs/" + f, true)
		elif Hold.ours(f) and f.ends_with(".zip"):
			DirAccess.remove_absolute(OUT + "/packs/" + f)
	if not held.is_empty():
		_api.log_info(LOG + "battles that wait: %s" % ", ".join(held))
		_tell_it_waits(str(campaign.world.regions[Hold.read(HELD, held[0])["region"]]["name"]))

func _save() -> void:
	campaign.world.save_json(SAVE)

func _write(name: String, data) -> void:
	var f := FileAccess.open(OUT.path_join(name), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()

func _status() -> void:
	var s: Dictionary = campaign.summary()
	s["phase"] = _phase
	s["pending"] = campaign.pending_orders()
	s["last_battle"] = _last
	s["queued_orders"] = campaign.queue()
	s["overlay"] = _root.visible if _root else false
	var events := []
	for e in campaign.world.log.slice(maxi(0, campaign.world.log.size() - 12)):
		events.append("T%d %s" % [e["turn"], e["text"]])
	s["recent"] = events
	_write("status.json", s)

# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "Ww2WorldLayer"
	_layer.layer = 91                       # the button of Global Campaign - Europe lies on 90 and must not shine through our map
	add_child(_layer)
	_toggle = Button.new()
	_toggle.text = BUTTON
	_toggle.position = Vector2(20, 62)      # below the button of Global Campaign - Europe, which lies at (20, 20)
	_toggle.pressed.connect(func(): _open(true))
	_layer.add_child(_toggle)
	_quit = Button.new()
	_quit.position = Vector2(384, 11)
	_quit.focus_mode = Control.FOCUS_NONE      # the space bar pauses the battle, it must not press this
	_quit.add_theme_font_size_override("font_size", 12)
	_quit.pressed.connect(_give_up)
	_quit.visible = false
	_layer.add_child(_quit)
	_lead = Button.new()
	_lead.position = Vector2(520, 11)
	_lead.focus_mode = Control.FOCUS_NONE
	_lead.add_theme_font_size_override("font_size", 12)
	_lead.pressed.connect(func(): _take_command(not _battle.get("mine", false)))
	_lead.visible = false
	_layer.add_child(_lead)
	_task = Button.new()
	_task.focus_mode = Control.FOCUS_NONE
	_task.add_theme_font_size_override("font_size", 12)
	_task.pressed.connect(func(): _battle["card_until"] = 0 if _card_open() else Time.get_ticks_msec() + CARD_AGAIN)
	_task.visible = false
	_layer.add_child(_task)
	_hint = _line(44)
	_news = _line(66)
	_root = Screen.new()
	_root.data_dir = MOD_DIR + "data"
	_root.player = PLAYER
	_root.scenario = SCENARIO
	_root.tactical = _tactical
	_root.campaign = campaign
	_root.visible = false
	_root.start_due = not load(MOD_DIR + "core/gc_text.gd").kept("started", false) and _auto.is_empty()
	_root.fight_requested.connect(func(_b): _fight_next())
	_root.can_film = true
	_root.film_requested.connect(func(looks): _film_strikes(looks))
	_root.close_requested.connect(func(): _open(false))
	_root.changed.connect(func(): campaign = _root.campaign; _save())
	_layer.add_child(_root)

func _menu_up() -> bool:
	## Defilade's own menu is on the screen: in an ordinary battle our button would lie over its MENU and TIPS.
	var g = _api.get_game()
	if g == null or not "tester_menu" in g:
		return true
	var t = g.get("tester_menu")       # null during a match
	return is_instance_valid(t) and bool(t.get("visible"))

func _menu_nodes() -> Array:
	var out := []
	for n in get_tree().root.find_children("*", "", true, false):
		var ns = n.get_script()
		if ns and ns.resource_path.ends_with("ui/tester_menu.gd") and "visible" in n:
			out.append(n)
	return out

func _drop_old_menus() -> void:
	## Every return from a match builds a new main menu; the one before it is freed by its own START button, which
	## our battles do not press. Keeps the newest and whatever the game still points at.
	var g = _api.get_game()
	var menus := _menu_nodes()
	if not (g is Node) or menus.size() < 2:
		return
	var tops := []
	for n in menus:
		var top: Node = n
		while top.get_parent() != null and top.get_parent() != g:
			top = top.get_parent()
		if top.get_parent() == g and not (top in tops):
			tops.append(top)
	tops.sort_custom(func(a, b): return a.get_index() < b.get_index())
	var used := []
	for p in g.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = g.get(p["name"])
			if typeof(v) == TYPE_OBJECT and is_instance_valid(v) and v is Node:
				used.append(v)
	for top in tops.slice(0, -1):
		if not used.any(func(v): return v == top or top.is_ancestor_of(v)):
			top.queue_free()

func _open(on: bool) -> void:
	if _root == null:
		return
	_root.visible = on
	if on and not _looked:                 # the first look of the session: the player's own front, not the whole world
		_looked = true
		_root.show_land()
	_toggle.visible = not on and _phase == "menu" and _menu_up()
	for n in _menu_nodes():
		n.visible = not on
	_refresh()

func _refresh() -> void:
	if _root:
		_root.campaign = campaign
		_root.last_battle = _last
		_root.refresh()

func _end_turn() -> void:
	_root.end_turn()

func _resolve_pending() -> void:
	_root.resolve_pending()

# ------------------------------------------------------------------ battles

func _fight_next() -> void:
	var pending: Array = campaign.world.pending_battles
	if pending.is_empty() or _phase != "menu":
		return
	var b: Dictionary = pending[0]
	var order: Dictionary = b["order"]
	var Hold = load(MOD_DIR + "core/gc_hold.gd")
	order["name"] = Hold.fresh_name(str(order["name"]), int(Time.get_unix_time_from_system()))
	order["kits"] = load(MOD_DIR + "core/gc_kit.gd").factions(_countries(b)[0], _countries(b)[1])
	var ours := str(b.get("player", campaign.player))
	order["purse"] = load(MOD_DIR + "core/gc_purse.gd").of(campaign.world, b, ours, campaign.sim.logistics.army_level)
	var mission: Dictionary = Mission.from_order(order)
	var zip_path: String = OUT + "/packs/%s.zip" % order["name"]
	var z := ZIPPacker.new()
	if z.open(zip_path) != OK:
		_api.log_warn(LOG + "cannot write " + zip_path)
		return
	z.start_file(Mission.zip_path_in_pack(order["name"]))
	z.write_file(JSON.stringify(mission, "\t").to_utf8_buffer())
	z.close_file()
	z.close()
	var mounted: bool = _api.mount_pack(zip_path, true)
	_api.log_info(LOG + "battle %s, pack mounted=%s" % [order["name"], mounted])
	var g = _api.get_game()
	var cfg = g.get("cfg") if g else null
	if cfg == null:
		return
	_plain_cfg(g, cfg)
	var look: Dictionary = order.get("look", {}).duplicate()
	look.merge(_look_override, true)       # settings.json "look": test the map switches by hand
	for k in look:
		if k in cfg:
			cfg.set(k, look[k])
	cfg.set("mapgen", str(order.get("map", "")))
	cfg.set("campaign_seed", int(look.get("map_seed", 0)))
	_dump_cfg(cfg)
	cfg.set("mission", order["name"])
	cfg.set("mode", 10)
	if "factions" in cfg:       # tanks, weapons and uniforms by country, not by who plays
		cfg.set("factions", order["kits"])
	cfg.set("campaign_continue", false)
	cfg.set("campaign_start", "onemap")
	_battle = _new_battle(b, mission)
	var old = _mission_system()
	_battle["before"] = old[1].get_instance_id() if old != null else 0
	if not Hold.begin(HELD, campaign.world, b, order, mission):
		_api.log_warn(LOG + "cannot write to " + HELD + ", this battle cannot be left and taken up again")
	_battle["hidden"] = load(MOD_DIR + "ui/gc_rear.gd").hide(order, mission)
	_battle["room"] = load(MOD_DIR + "ui/gc_rear.gd").room_now()
	_phase = "battle"
	_open(false)
	_toggle.visible = false
	for n in _menu_nodes():
		n.visible = false
	if float(_auto.get("speed", 1.0)) > 1.0:
		Engine.time_scale = float(_auto["speed"])
	if _journal != null:
		_journal.battle_start(order)
	g.call("_start_match", cfg)

func _new_battle(b: Dictionary, mission: Dictionary) -> Dictionary:
	var order: Dictionary = b["order"]
	return {"region": b["region"], "order": order, "men_start": {}, "roster": {}, "captives": {"BLUE": {}, "RED": {}}, "ended_at": -1.0, "started_ms": Time.get_ticks_msec(), "goals": Mission.goals(mission),
		"sides": _countries(b),
		"plan": load(MOD_DIR + "core/gc_lead.gd").plan(mission), "player_first": load(MOD_DIR + "core/gc_lead.gd").player_leads_first(mission),
		"mission": mission, "finish": {}, "holes": Ground.holes(mission, order), "sky": str(order.get("field", {}).get("weather", campaign.sim.weather.at(b["region"])))}

func _plain_cfg(g: Object, cfg: Object) -> void:
	## After a battle the game's current cfg describes the menu's backdrop scene, not a match.
	for k in MATCH_CFG:
		if k in cfg:
			cfg.set(k, MATCH_CFG[k])
	if "_menu_backdrop" in g:
		g.set("_menu_backdrop", false)     # else the menu's slow camera pan goes on during the battle

func _film_strikes(looks: Array) -> void:
	## The clips of the strikes are filmed here, on the player's computer: a match for every season, then back to the map.
	var g = _api.get_game()
	var cfg = g.get("cfg") if g else null
	if _phase != "menu" or cfg == null or looks.is_empty():
		return
	_film_looks = looks.slice(1)
	_plain_cfg(g, cfg)
	_phase = "film"
	_open(false)
	_toggle.visible = false
	for n in _menu_nodes():
		n.visible = false
	_film = load(MOD_DIR + "ui/gc_film.gd").new(_api, looks[0])
	add_child(_film)
	_film.over.connect(_film_over)
	if not _film.start(cfg, OUT + "/packs"):
		_api.log_warn(LOG + "the strikes cannot be filmed")
		_film_done()

func _film_over(_filmed: int) -> void:
	if _film.stopped():
		_film_looks = []
	_to_menu(_film_done)

func _film_done() -> void:
	_film.show_again()
	_film.queue_free()
	_film = null
	_phase = "menu"
	_drop_old_menus()
	if _film_looks.is_empty():
		_open(true)
	else:
		_film_strikes(_film_looks)

func _dump_cfg(cfg: Object) -> void:
	## Research aid: the match config's fields (names, types, values) in user://ww2_world/cfg_props.json.
	var out := {}
	for p in cfg.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[p["name"]] = var_to_str(cfg.get(p["name"])).left(200)
	var f := FileAccess.open(OUT + "/cfg_props.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "\t"))

func _mission_system() -> Variant:
	var g = _api.get_game()
	var c = g.get("campaign") if g else null
	if not (c is Object) or not is_instance_valid(c):
		return null
	var w = c.get("war")
	if not (w is Object):
		return null
	for sy in w.get("systems"):
		var ss = sy.get_script() if sy is Object else null
		if ss and ss.resource_path.ends_with("mission/mission_system.gd"):
			return [w, sy]
	return null

func _raw_state(w, sy) -> Dictionary:
	var mf = sy.get("mf")
	var objectives := []
	if mf is Object:
		for o in mf.call("objectives"):
			objectives.append({"name": o.get("name"), "optional": o.get("optional", false),
				"state": str(sy.call("objective_state", o.get("name")))})
	var groups := {}
	var grps = sy.get("grps")
	if grps is Dictionary:
		for gname in grps:
			groups[str(gname)] = {"alive": int(sy.call("alive", gname))}
	var hurt := _wounded_men()
	var caught: Dictionary = _battle["captives"]
	var units := []
	for u in w.get("units"):
		var men = u.get("men")
		if men is Array:        # a captive fights no more
			men = men.filter(func(x): return not (x is Dictionary and x.has("id") and (caught["BLUE"].has(int(x["id"])) or caught["RED"].has(int(x["id"])))))
		var hulls = u.get("hulls")
		units.append({"id": int(u.get("id")), "side": int(u.get("side")), "kind": int(u.get("kind")), "men": men.size() if men is Array else 0,
			"who": men.filter(func(x): return x is Dictionary and x.has("id")).map(func(x): return int(x["id"])) if men is Array else [],
			"hulls": hulls.filter(func(h): return not (h is Dictionary) or float(h.get("hp", 1.0)) > 0.0).size() if hulls is Array else 0, "pos": u.get("pos")})
	return {"mission": mf.call("mission_name") if mf is Object else "", "t": float(sy.get("t")),
		"started": sy.get("started"), "ended": str(sy.get("ended")) if sy.get("ended") != null else "",
		"why": str(sy.get("why")) if sy.get("why") != null else "", "objectives": objectives, "groups": groups, "units": units, "wounded": hurt,
		"captured": {"BLUE": caught["BLUE"].size(), "RED": caught["RED"].size()}}

func _wounded_men() -> Dictionary:
	## Everybody on the field, once a second: who stands, who has surrendered, who is hurt.
	_bodies = _api.get_game().find_children("*", "", true, false).filter(func(n): return "team" in n)
	_standing = [0, 0]
	for n in _bodies:
		if "down_count" in n and n.get("dead") != true and n.get("downed") != true and n.get("surrendered") != true and int(n.get("team")) in [0, 1]:
			_standing[int(n.get("team"))] += 1
	Mission.captives(_battle["captives"], _bodies)
	return Mission.wounded(_bodies)

func _watch_battle() -> void:
	var ws = _mission_system()
	if _left(ws) if float(_battle["ended_at"]) < 0.0 else _over_and_gone(ws):
		return
	if ws == null:
		# Counted, not measured by the clock on the wall: a loading screen that stands still for minutes is one second here.
		_battle["nothing"] = int(_battle.get("nothing", 0)) + 1
		if int(_battle["nothing"]) >= PATIENCE:
			_api.log_warn(LOG + "no mission system for 2 min, the battle waits")
			_set_aside()
		return
	_battle["nothing"] = 0
	var raw := _raw_state(ws[0], ws[1])
	if str(raw["mission"]) != str(_battle["order"]["name"]):
		return    # still the previous match's systems, or the menu
	if raw["started"] and float(raw["t"]) > 0.5:
		if not _battle.has("looked"):
			_battle["looked"] = true
			_battle["captives"] = {"BLUE": {}, "RED": {}}       # the captives of the match before are none of ours
			Mission.not_ours(_bodies)
			_look_at_troops()
			_dress(ws, _battle["player_first"])
			_dig_holes()
			_battle["officers"] = load(MOD_DIR + "ui/gc_officers.gd").new()
			_battle["rear"] = load(MOD_DIR + "ui/gc_rear.gd").start(_api.get_game(), ws[0], _battle["order"])
			if _battle["rear"] == null and not _battle["order"]["purse"].is_empty():
				_api.log_warn(LOG + "no economy or reserve in this version of Defilade, nobody can be called")
			var pits: Dictionary = load(MOD_DIR + "core/gc_pits.gd").dig(_api.get_game(), _battle["mission"])
			if pits["dug"] + pits["left"] > 0:
				_api.log_info(LOG + "tank pits %s" % JSON.stringify(pits))
		if not _battle.get("lines", false):
			_battle["lines"] = load(MOD_DIR + "ui/gc_rear.gd").mend_lines(_api.get_game(), MOD_DIR)
		# The targets first: what has fallen in this second lets the officers take the next step of their plan, and that is the order that stands.
		if _aims != null and float(_battle["ended_at"]) < 0.0:
			for line in _aims.tick(raw["units"], float(raw["t"]), _battle.get("mine", true), _taken(raw)):
				_say(line, 6000)
				_api.log_info(LOG + "target: " + line)
		if not _battle.get("mine", false):
			# A target that has fallen counts as dead for the plan, also when some of its men ran away.
			for s in load(MOD_DIR + "core/gc_lead.gd").due(_battle["plan"], float(raw["t"]), func(g): return 0 if _aims != null and _aims.watch.gone(str(g)) else ws[1].call("alive", g), _foot_away(ws[0]), _taken(raw)):
				ws[1].call("give", s["group"], s["order"])
				if _aims != null:
					_aims.watch.sent(str(s["group"]), s["order"])
		_officers_work(raw)
		# Everybody who ever stood on the field: the waves come one after another, a count of one moment would miss the dead of the first.
		Mission.enlist(_battle["roster"], raw["units"])
		_battle["men_start"] = Mission.fielded(_battle["roster"])
		_name_men()
		_note_battle(ws, float(raw["t"]))
		if _journal != null:
			var hud = _api.get_game().get("hud")
			_journal.battle_tick(raw, _standing, hud.get("ui_on") if hud is Object else "none")
	var ended: String = raw["ended"]
	if float(_battle["ended_at"]) >= 0.0:
		ended = str(_battle["result"]["outcome"])
	if ended == "" and float(raw["t"]) > BATTLE_TIMEOUT:
		var done := true
		for o in raw["objectives"]:
			if not o["optional"] and o["state"] != "done":
				done = false
		ended = "won" if done else "lost"
		raw["ended"] = ended
		raw["why"] = "time out"
	if (ended == "" or ended == "<null>") and _battle.get("given_up", false):
		ended = "lost"
		raw["ended"] = ended
		raw["why"] = "called off by the player"
	var rear = _battle.get("rear")
	if (ended == "" or ended == "<null>") and Mission.nobody_left(raw) and not (rear != null and rear.waiting()):
		# An empty gun of ours keeps the game waiting for its own time limit over a field where nobody of us is alive.
		_battle["empty"] = int(_battle.get("empty", 0)) + 1
		if int(_battle["empty"]) >= 15:
			ended = "lost"
			raw["ended"] = ended
			raw["why"] = "your men are gone"
	else:
		_battle["empty"] = 0
	if (ended == "" or ended == "<null>") and raw["started"] and _battle.has("looked"):
		var f: Dictionary = load(MOD_DIR + "core/gc_finish.gd").judge(_battle["finish"], _battle["mission"], raw["units"], float(raw["t"]),
			func(g): return ws[1].call("alive", g), not _battle.get("mine", true))
		if f["hands_up"] and f["end"] == "":
			_hands_up()
		_tell_the_end(f)
		if f["end"] != "":
			ended = f["end"]
			raw["ended"] = ended
			raw["why"] = f["why"]
	if (ended == "" or ended == "<null>") and _aims != null and _battle["order"].has("aim") and load(MOD_DIR + "core/gc_raids.gd").over(_battle["mission"], raw["units"], _aims.watch.open().is_empty()):
		ended = "won"
		raw["ended"] = ended
		raw["why"] = "the target is gone and the party is back"
	if ended != "" and ended != "<null>":
		if float(_battle["ended_at"]) < 0.0:
			_battle["ended_at"] = Time.get_ticks_msec()
			_battle["result"] = Mission.battle_result(raw, _battle["men_start"], _battle["roster"])
			if _aims != null:
				_battle["result"]["targets"] = _aims.close(ended == "won", raw["units"])
			if rear != null:
				rear.pulse()
				_battle["result"].merge({"called": rear.on_field(), "points": rear.points(), "strikes": rear.flown})
				_battle.erase("rear")
			_write("last_result.json", _battle["result"])
			_save_front()
			_book_battle(_battle["result"])
			_api.log_info(LOG + "battle over: %s (%s), surrendered: %s" % [ended, raw["why"], raw["captured"]])
		elif Time.get_ticks_msec() - int(_battle["ended_at"]) > 5000:
			_leave_match()

func _dress(ws: Array, mine: bool) -> void:
	## Our buttons, lists and names over the field, and its weather.
	_lead.visible = true
	_take_command(mine)
	_show_panels()
	_mark_goals()
	_side_targets(ws[1])
	_task_card()
	_quit.text = load(MOD_DIR + "core/gc_text.gd").t("End the battle")
	_quit.visible = true
	_weather(ws[0])

func _hands_up() -> void:
	## Defilade's own surrender (units/soldier.gd): they drop their weapons, raise their hands and are led off.
	var n := 0
	for s in _bodies:
		if is_instance_valid(s) and s.has_method("surrender_now") and int(s.get("team")) == 1 and s.get("dead") != true and s.get("downed") != true and s.get("surrendered") != true:
			s.call("surrender_now")
			n += 1
	_api.log_info(LOG + "%d of them raise their hands" % n)

func _tell_the_end(f: Dictionary) -> void:
	## The line under the buttons: why an empty field is no victory yet, or that they give up.
	var tx = load(MOD_DIR + "core/gc_text.gd")
	var text := ""
	if f["end"] == "won":
		text = tx.t("The enemy is beaten. The battle is over.")
	elif f["end"] == "lost":
		text = tx.t("Too few are left. The officers call off the attack.")
	elif f["hands_up"] or _battle["finish"].has("hands_up"):
		text = tx.t("The last of them surrender.")
	elif f.has("coming"):
		text = tx.t("The enemy is close." if f["first"] else "The enemy has a reserve and will counterattack.") if int(f["coming"]) < 0 \
			else tx.t("The enemy arrives in %s." if f["first"] else "Enemy reinforcements arrive in %s.") % ("%d:%02d" % [int(f["coming"]) / 60, int(f["coming"]) % 60])
	_news.text = text
	_news.visible = text != ""

func _save_front() -> void:
	## Defilade writes the shell holes and the wrecks of the match into its own front file; _ground() reads them from there.
	var g = _api.get_game()
	var c = g.get("campaign") if g else null
	if c is Object and c.has_method("save"):
		c.call("save")

func _ground() -> Dictionary:
	var out := {}
	for path in FRONTS:
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if out.is_empty() and FileAccess.file_exists(path) else null
		if d is Dictionary:
			out = Ground.read(d, str(_battle["order"]["name"]))
	_api.log_info(LOG + "the field keeps %d craters, %d wrecks" % [out.get("craters", []).size(), out.get("wrecks", []).size()])
	return out

func _dig_holes() -> void:
	## The shell holes of the battles before, in the game's own crater field (world/crater_field.gd); the scene counts metres from the middle of the map.
	var arena = _api.get_game().get("arena")
	var field = arena.get("craters") if arena is Object else null
	if not (field is Object) or not field.has_method("queue_stamp"):
		return
	for c in _battle["holes"]:
		field.call("queue_stamp", Vector3(float(c[0]) - Ground.CENTRE, 0.0, float(c[1]) - Ground.CENTRE), float(c[2]), 0.0)

func _weather(war) -> void:
	var kind := str(_battle["sky"])
	for sy in war.get("systems"):
		if sy is Object and str(sy.get_script().resource_path).ends_with("campaign_weather.gd"):
			var d = sy.call("save")
			if d is Dictionary and d.has("sky"):
				d = d.duplicate()
				d["sky"] = int(FieldSky.SKIES.get(kind, 0))
				d["left"] = 3600.0
				sy.call("restore", d)
	if FieldSky.VEIL.has(kind) and Veil != null and _veil == null:
		var v: Array = FieldSky.VEIL[kind].duplicate()
		if _api.get_game().get("snowfall") != null:
			v[4] = 0.0          # a winter field: the game lets it snow
		_veil = Veil.new(v)
		add_child(_veil)

func _look_at_troops() -> void:
	## The camera starts over the player's own men: in a mission it hangs over the middle of the map, a field away from them.
	var g = _api.get_game()
	var c = g.get("campaign") if g else null
	var ws = _mission_system()
	if ws == null or not (c is Object) or not c.has_method("camera_front") or not g.has_method("look_at_ground") or not g.has_method("camera_focus"):
		return
	var sum := Vector2.ZERO
	var n := 0
	for u in ws[0].get("units"):
		if int(u.get("side")) == 0 and u.get("pos") is Vector2:
			sum += u.get("pos")
			n += 1
	if n == 0:
		return
	# The front's metres to the scene's: both name the same spot under the camera now.
	var here: Vector2 = c.call("camera_front")
	var focus: Vector3 = g.call("camera_focus")
	var at := sum / n - here
	g.call("look_at_ground", Vector3(focus.x + at.x, focus.y, focus.z + at.y))
	if "_zoom_to" in g:
		g.set("_zoom_to", minf(float(g.get("_zoom_to")), 90.0))

const BUILD_PANEL := Vector2(310, 290)      # Defilade's panel of trenches and wire: so far from the right edge, so far from the top (below the small map)

func _line(y: float) -> Label:
	var l := Label.new()
	l.position = Vector2(520, y)
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("f3d27a"))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	_layer.add_child(l)
	return l

func _officers_lead() -> bool:
	return _phase == "battle" and _battle.has("looked") and not _battle.get("mine", true)

func _input(e: InputEvent) -> void:
	## Building needs nobody picked, so under the officers a click on that panel must not arrive at all.
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and _officers_lead() \
			and e.position.x > get_viewport().get_visible_rect().size.x - BUILD_PANEL.x and e.position.y > BUILD_PANEL.y \
			and not (is_instance_valid(_aims) and _aims.has(get_viewport().gui_get_hovered_control())):
		get_viewport().set_input_as_handled()
		if e.pressed:
			_say_who_leads()

func _taken(raw: Dictionary) -> bool:
	## The first task of the battle is done; in an attack that means their position is ours.
	return raw["objectives"].any(func(x): return not x["optional"] and x["state"] == "done")

func _say(text: String, ms: int) -> void:
	_hint.text = text
	_hint.visible = true
	_hint_until = Time.get_ticks_msec() + ms

func _side_targets(sy: Object) -> void:
	## What else can be taken out on this field (core/gc_targets.gd): the list with its orders, and the marks over the places.
	var g = _api.get_game()
	var give := func(group: String, order: Dictionary, own: bool):
		if _phase != "battle" or not is_instance_valid(sy):
			return
		# The player's word goes before the officers' plan, and whoever is sent home is not sent out again; but the word to go home always comes.
		if own or order["do"] == "WITHDRAW":
			for s in _battle["plan"]:
				if s["group"] == group and s["order"]["do"] != "WITHDRAW":
					s["given"] = true
		sy.call("give", group, order)
	_aims = load(MOD_DIR + "ui/gc_aims.gd").start(_layer, _battle["mission"], str(_battle["order"].get("airfield", _battle["order"].get("field", {}).get("aims", {}).get("airfield", ""))),
		give, func(group): return int(sy.call("alive", group)) if is_instance_valid(sy) else 0,
		func(at: Vector2): g.call("look_at_ground", _scene(at)) if g.has_method("look_at_ground") else null)
	var c = g.get("campaign")
	if _aims != null and c is Node:
		_aims.mark(c, _scene, _battle["goals"].keys())

func _scene(at: Vector2) -> Vector3:
	## Metres of a mission to the scene, which counts them from the middle of the map.
	return Vector3(at.x - Ground.CENTRE, 0.0, at.y - Ground.CENTRE)

func _drop_targets() -> void:
	if is_instance_valid(_aims):
		_aims.queue_free()
	_aims = null

func _officers_work(raw: Dictionary) -> void:
	## Trenches of both sides, and our reserve while the officers command.
	var o = _battle["officers"]
	var mine: bool = _battle.get("mine", true)
	for name in o.tick(_api.get_game(), _battle["order"], mine, _taken(raw)):
		_api.log_info(LOG + "a trench is staked: " + name)
	var rear = _battle.get("rear")
	if mine or rear == null or not _battle.has("men_start"):
		return
	var ours: Array = raw["units"].filter(func(u): return int(u["side"]) == 0 and int(u["men"]) > 0)
	var men: int = ours.reduce(func(n, u): return n + int(u["men"]), 0)
	var id: String = o.call_up(rear, float(raw["t"]), men, int(_battle["men_start"].get("BLUE", 0)), str(_battle["order"].get("type", "")))
	if id != "":
		_api.log_info(LOG + "the officers call " + id)
	if not rear.held().is_empty() and not ours.is_empty():
		# To where our men are now.
		var alive := ours.map(func(u): return u["id"])
		var places: Array = _mission_system()[0].get("units").filter(func(u): return int(u.get("id")) in alive and u.get("pos") is Vector2).map(func(u): return u.get("pos"))
		var c = _api.get_game().get("campaign")
		if not places.is_empty() and c is Object and c.has_method("deploy_reserve_at"):
			c.call("deploy_reserve_at", places.reduce(func(a, p): return a + p, Vector2.ZERO) / places.size())

func _watch_rear() -> void:
	var rear = _battle.get("rear")
	if rear == null or Time.get_ticks_msec() < int(_battle.get("rear_at", 0)):
		return
	_battle["rear_at"] = Time.get_ticks_msec() + 200
	rear.pulse()
	if rear.refused != "":
		rear.refused = ""
		_hint.text = load(MOD_DIR + "core/gc_text.gd").t("Your armies here have none of these left.")
		_hint.visible = true
		_hint_until = Time.get_ticks_msec() + 4000
	elif rear.full and not _battle.get("told_full", false) and not _officers_lead():
		_hint.text = load(MOD_DIR + "core/gc_text.gd").t("The field is full. More can be called when losses make room.")
		_hint.visible = true
		_hint_until = Time.get_ticks_msec() + 8000
	_battle["told_full"] = rear.full and not _officers_lead()

func _say_who_leads() -> void:
	_hint.text = load(MOD_DIR + "core/gc_text.gd").t("The officers are in command. To give orders, press the button above.")
	_hint.visible = true
	_hint_until = Time.get_ticks_msec() + 4000

func _process(_delta: float) -> void:
	if _phase == "battle":
		_fold_card()
		_watch_rear()
	if _hint == null:
		return                      # the interface is built a few seconds after the start
	_first_sight()
	if _hint.visible and Time.get_ticks_msec() > _hint_until:
		_hint.visible = false
	## While the officers lead, the player only watches: whatever he picks is let go at once, and without anybody picked Defilade takes
	## no order. The camera, the pause and the speed are not touched.
	if not _officers_lead():
		return
	var g = _api.get_game()
	var c = g.get("command") if g else null
	if not (c is Object) or not c.has_method("select_units"):
		return
	if c.get("selected_men").is_empty() and c.get("selected_vehicles").is_empty():
		return
	c.call("select_units", [], [], false)
	_say_who_leads()

func _countries(b: Dictionary) -> Array:
	## [the player's country, the enemy's]
	var ours: String = b.get("player", campaign.player)
	return [ours, b["defender"] if ours == b["attacker"] else b["attacker"]]

func _foot_away(war) -> float:
	for place in _battle["goals"]:
		return load(MOD_DIR + "core/gc_lead.gd").foot_away(war.get("units"), _battle["goals"][place])
	return INF

func _take_command(mine: bool) -> void:
	## Full control in every battle: without it the game's general of our side sends the squads off to points a kilometre away.
	## In an attack the officers lead until the player takes over (gc_lead.gd); given back to them, everybody gets his order anew.
	_battle["mine"] = mine
	for s in _battle["plan"]:
		s.erase("given")
	if mine and _aims != null:
		_aims.watch.forget()
	_lead.text = load(MOD_DIR + "core/gc_text.gd").t("You are in command. Hand over to the officers" if mine else "The officers are in command. Take over")
	_hint.visible = false
	var g = _api.get_game()
	var c = g.get("campaign") if g else null
	if c is Object and c.has_method("set_full_control"):
		c.call("set_full_control", true)

func _show_panels() -> void:
	## The START button of Defilade's own menu turns the panels of a battle on; a match started past it keeps them hidden.
	var g = _api.get_game()
	var hud = g.get("hud") if g else null
	if hud is Object and "ui_on" in hud:
		hud.set("ui_on", true)
	else:
		_api.log_warn(LOG + "no hud.ui_on in this version of Defilade, the panels of the battle stay hidden")

func _give_up() -> void:
	## Two presses: the first one asks, and the question goes away by itself.
	var tx = load(MOD_DIR + "core/gc_text.gd")
	if _battle.get("asked", false):
		_battle["given_up"] = true
		_quit.visible = false
		return
	_battle["asked"] = true
	var hit: bool = _aims != null and _battle["order"].has("aim") and _aims.watch.open().is_empty()
	_quit.text = tx.t("Leave the field? The battle is lost") if not hit else tx.t("Leave now? The target is destroyed, but the party is not back yet")
	_later(6.0, func():
		_battle.erase("asked")
		_quit.text = tx.t("End the battle"))

const CARD_FIRST := 8000        # milliseconds: long enough to read two lines
const CARD_AGAIN := 15000

func _task_card() -> void:
	## Defilade hangs its card with the tasks over the middle of the field for the whole battle. It shows at the start, then a button brings it back.
	var tx = load(MOD_DIR + "core/gc_text.gd")
	for n in _api.get_game().find_children("MissionCard", "", true, false):
		if n is Control:
			_battle["paper"] = n
			_battle["card_until"] = Time.get_ticks_msec() + CARD_FIRST
			_task.text = tx.t("Tasks")
			_task.visible = true
			return
	_api.log_warn(LOG + "Defilade's task card is not there")

func _card_open() -> bool:
	return Time.get_ticks_msec() < int(_battle.get("card_until", 0))

func _fold_card() -> void:
	var paper = _battle.get("paper")
	if is_instance_valid(paper):
		paper.modulate.a = 1.0 if _card_open() else 0.0
		_task.position = Vector2(_lead.position.x + _lead.size.x + 8.0, 11)

func _name_men() -> void:
	## Every man gets a name of the country he fights for, once; new ones come with every wave.
	var Names = load(MOD_DIR + "core/gc_names.gd")
	for n in _bodies:
		var team = n.get("team")
		if not team is int or team < 0 or team > 1:
			continue
		var crew = n.get("crew") if "crew" in n else null       # units/vehicle_crew.gd: the men inside a machine have no body of their own
		var records: Array = crew.get("records") if crew is Object and "records" in crew else []
		if "record" in n:
			records = records + [n.get("record")]
		for rec in records:
			if rec is Object and "first" in rec and "last" in rec and not rec.has_meta("ww2_named"):
				var name: Array = Names.of(_battle["sides"][team], int(rec.get("id")))
				rec.set("first", name[0])
				rec.set("last", name[1])
				rec.set_meta("ww2_named", true)

func _mark_goals() -> void:
	## The task card says "Take WARSAW", but the field itself does not show where that is: its name stands over the place.
	var g = _api.get_game()
	var c = g.get("campaign") if g else null
	if not (c is Object) or not c.has_method("camera_front") or not g.has_method("camera_focus"):
		return
	var here: Vector2 = c.call("camera_front")
	var focus: Vector3 = g.call("camera_focus")
	for place in _battle["goals"]:
		var p: Vector2 = _battle["goals"][place] - here
		var l := Label3D.new()
		l.text = "%s\n▼" % load(MOD_DIR + "core/gc_text_field.gd").place(place)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.font_size = 64
		l.outline_size = 16
		l.pixel_size = 0.06
		l.modulate = Color(1.0, 0.86, 0.5)
		c.add_child(l)          # goes away with the match
		l.add_to_group(load(MOD_DIR + "ui/gc_aims.gd").MARKS)
		l.global_position = Vector3(focus.x + p.x, focus.y + 1.0, focus.z + p.y)

func _undress() -> void:
	_drop_targets()
	_quit.visible = false
	_lead.visible = false
	_task.visible = false
	_news.visible = false
	if _veil != null:
		_veil.queue_free()
		_veil = null
	Engine.time_scale = 1.0

func _leave_match() -> void:
	_phase = "leaving"
	_undress()
	_to_menu(func(): _finish_battle(_battle.get("result", {})))

func _to_menu(then: Callable) -> void:
	var g = _api.get_game()
	if g and g.has_method("leave_match"):
		g.call("leave_match")
		_api.log_info(LOG + "leave_match called")
	_later(4.0, func():
		var ws = _mission_system()
		if _phase == "leaving" and ws != null and _mission_name(ws[1]) != "" and not _at_menu() and ws[1].get_instance_id() != int(_battle.get("system", 0)):
			_walked_off()           # he was quicker and has loaded a save: he stays in it
			return
		var shown := false
		for n in _menu_nodes():
			shown = shown or n.visible
		if not shown and g and g.has_method("_quit_to_tester_menu"):
			g.call("_quit_to_tester_menu")
			_api.log_info(LOG + "_quit_to_tester_menu called")
		then.call())

func _book_battle(result: Dictionary) -> void:
	## The outcome goes into the campaign and its save while the field is still on the screen: if Defilade falls on the way out, it stands.
	if _battle.get("booked", false):
		return
	_battle["booked"] = true
	if _journal != null:
		_journal.battle_end(result)
	if result.is_empty():
		campaign.auto_resolve_pending()
	else:
		result["ground"] = _ground()
		campaign.submit_result(_battle["region"], result)
	_last = result
	_save()
	load(MOD_DIR + "core/gc_hold.gd").sweep(HELD, campaign.world)

func _off_the_field() -> void:
	## What belonged to the battle is given back, whether it is decided or waits.
	load(MOD_DIR + "ui/gc_rear.gd").show_again(_battle.get("hidden", {}))
	load(MOD_DIR + "ui/gc_rear.gd").room_back(int(_battle.get("room", 0)))
	_met = str(_battle["order"]["name"])
	if int(_seen["system"]) == int(_battle.get("system", -1)) and float(_seen["now"]) >= float(_battle.get("clock", 0.0)):
		_seen = {"system": 0}       # what is left of this field must show anew that its clock runs
	_battle = {}
	_undress()
	_hint.visible = false
	_phase = "menu"

func _finish_battle(result: Dictionary) -> void:
	_book_battle(result)
	_off_the_field()
	_save()
	_drop_old_menus()
	_open(true)
	_api.log_info(LOG + "back on the map, turn %d" % campaign.world.turn)

# ------------------------------------------------------------------ battles that wait (core/gc_hold.gd)

func _mission_name(sy: Object) -> String:
	var mf = sy.get("mf")
	return str(mf.call("mission_name")) if mf is Object else ""

func _at_menu() -> bool:
	## Defilade's main menu is open for certain; false where this version keeps it elsewhere.
	var g = _api.get_game()
	var t = g.get("tester_menu") if g != null and "tester_menu" in g else null
	return is_instance_valid(t) and bool(t.get("visible"))

func _here(ws) -> bool:
	return ws != null and _mission_name(ws[1]) == str(_battle["order"]["name"]) and not _at_menu()

func _another_moment(ws: Array) -> bool:
	## The mission is ours, but not the match we watched: a save of it has been loaded.
	return ws[1].get_instance_id() != int(_battle.get("system", ws[1].get_instance_id())) or float(ws[1].get("t")) < float(_battle.get("clock", 0.0)) - 1.0

func _left(ws) -> bool:
	## The player is not on the field of this battle any more: he went to the main menu, or loaded a save from the pause menu. The battle is not
	## decided by that. Three seconds in a row, for the field may be missing for a moment. true: nothing to watch now.
	if not _here(ws):
		if not _battle.has("looked") and not _at_menu() and (ws == null or _mission_name(ws[1]) == "" or ws[1].get_instance_id() == int(_battle.get("before", 0))):
			return false            # it is still being built
		_battle["away"] = int(_battle.get("away", 0)) + 1
		if int(_battle["away"]) >= AWAY:
			_set_aside()
		return true
	_battle["away"] = 0
	if not _battle.has("looked"):
		return false
	if _another_moment(ws):
		_set_aside()                # taken up again from there in a second or two
		return true
	_battle["system"] = ws[1].get_instance_id()
	return false

func _over_and_gone(ws) -> bool:
	## The battle is over and booked, and before we take the player back to the map he leaves the field himself or loads a save. true: nothing to
	## do on this field now.
	if _here(ws) and not _another_moment(ws):
		_battle["away"] = 0
		return false
	_battle["away"] = int(_battle.get("away", 0)) + 1
	if _here(ws) or int(_battle["away"]) >= AWAY:
		_walked_off()
		if _at_menu():
			_open(true)
	return true

func _walked_off() -> void:
	_off_the_field()
	_met = ""                       # what he has loaded gets its answer from _pick_up()
	_save()
	_drop_old_menus()

func _news_of(rear) -> int:
	## What must not be lost between two notes: who leads, who came, who was called, what flew, who gave himself up, what fell.
	return hash([_battle.get("mine", true), _battle["roster"].size(), _battle["captives"]["BLUE"].size(), _battle["captives"]["RED"].size(), _battle["finish"].has("hands_up"),
		[rear.called, rear.flown] if rear != null else [], _aims.watch.all.map(func(x): return [x["state"], x["hidden"]]) if _aims != null else []])

func _note_battle(ws: Array, t: float) -> void:
	## Every few seconds of the battle, at once when something has happened that counts on the map, and once when the clock stands still: that is
	## when the player saves. He may give orders while it does: of two lines of the same moment the later one counts.
	var Hold = load(MOD_DIR + "core/gc_hold.gd")
	var stands: bool = t == float(_battle.get("clock", -1.0))
	_battle["clock"] = t
	if float(_battle["ended_at"]) >= 0.0:
		return
	var noted := float(_battle.get("noted", -INF))
	var news := _news_of(_battle.get("rear"))
	if news == int(_battle.get("news", 0)) and (t == noted or (t - noted < Hold.EVERY and not stands)):
		return
	_battle["noted"] = t
	_battle["news"] = news
	var state := {"mine": _battle.get("mine", true), "field": Hold.field(ws[0].get("units"))}
	for k in ["roster", "captives", "plan", "finish"]:
		state[k] = _battle[k]
	if _aims != null:
		state["aims"] = _aims.watch.keep()
	for k in ["rear", "officers"]:
		if _battle.get(k) != null:
			state[k] = _battle[k].keep()
	Hold.note(HELD, str(_battle["order"]["name"]), t, state, int(_battle.get("run", 1)))

func _set_aside() -> void:
	var place := str(campaign.world.regions[_battle["region"]]["name"])
	_api.log_info(LOG + "battle %s waits at %d s" % [_battle["order"]["name"], int(_battle.get("clock", 0.0))])
	if _journal != null:
		_journal.battle_waits(str(_battle["order"]["name"]), float(_battle.get("clock", 0.0)), false)
	get_tree().call_group(load(MOD_DIR + "ui/gc_aims.gd").MARKS, "queue_free")
	_off_the_field()
	_met = ""
	_drop_old_menus()
	_tell_it_waits(place)

func _tell_it_waits(place: String) -> void:
	## The map says it when it is opened the next time (gc_screen.gd shows the note once).
	var Saves = load(MOD_DIR + "core/gc_saves.gd")
	if Saves.note == "":
		Saves.note = load(MOD_DIR + "core/gc_staff_words.gd").pick(
			"Бой ещё не решён: %s. Если вы сохранили его в Defilade (Esc, SAVE GAME), загрузите его там же: SINGLE PLAYER, SAVED GAMES. Он продолжится, и его исход попадёт на карту. Бой можно также начать заново или поручить командирам.",
			"The battle for %s is not decided yet. If you saved it in Defilade (Esc, SAVE GAME), load it there: SINGLE PLAYER, SAVED GAMES. It goes on, and its result counts on this map. You can also fight it again from the start or leave it to the commander.") % place
		_wait_note = Saves.note

func _first_sight() -> void:
	## Every frame: is there a match that was not there before, or whose clock has jumped? Then a save has been loaded, and now its clock and its units
	## are those of the save; a second later they are not, and what the player did right after saving would be taken for what he did before.
	var ws = _mission_system()
	if ws == null or ws[1].get("started") != true:
		return
	var t := float(ws[1].get("t"))
	if ws[1].get_instance_id() != int(_seen["system"]) or t < float(_seen["now"]) or t > float(_seen["now"]) + 30.0:
		_seen = {"system": ws[1].get_instance_id(), "t": t, "field": load(MOD_DIR + "core/gc_hold.gd").field(ws[0].get("units"))}
	_seen["now"] = t

func _pick_up() -> void:
	## A match runs that did not start here: the player has loaded a save. Is it a battle of this campaign?
	var ws = null if _at_menu() else _mission_system()
	var name := _mission_name(ws[1]) if ws != null else ""
	if name == "":
		_met = ""
		return
	var t := float(ws[1].get("t"))
	if name == _met or ws[1].get("started") != true or t <= 0.5:
		return
	# Only a clock that runs is a match that runs: Defilade may keep what is left of the match before. And a match that has just been loaded gets a
	# moment to put its panels up.
	_first_sight()
	if t < float(_seen["t"]) + 0.5:
		return
	_met = name
	var Hold = load(MOD_DIR + "core/gc_hold.gd")
	if not Hold.ours(name):
		return
	var held: Dictionary = Hold.read(HELD, name, _seen["t"], _seen["field"])
	var b: Dictionary = Hold.waits_for(campaign.world, held)
	if b.is_empty():
		_say(load(MOD_DIR + "core/gc_staff_words.gd").pick("Этот бой на карте уже решён. Его исход больше ничего не меняет.", "This battle is already decided on the map. Its result changes nothing any more."), 12000)
		_api.log_info(LOG + "%s was loaded, but nobody waits for it" % name)
		return
	_go_on(ws, held, b)

func _go_on(ws: Array, held: Dictionary, b: Dictionary) -> void:
	## As _fight_next() and the first second of _watch_battle(), but nothing is dug, dressed or paid for a second time: that is in the game's save.
	var was: Dictionary = held["state"]
	var g = _api.get_game()
	var Rear = load(MOD_DIR + "ui/gc_rear.gd")
	b["order"] = held["order"]
	b.erase("delay")                    # the player may have chosen the withdrawal since; what counts is the battle he has loaded
	if str(b["order"].get("type", "")) == "delay":
		b["delay"] = true
	_battle = _new_battle(b, held["mission"])
	for k in ["roster", "captives", "plan", "finish"]:
		if was.has(k):
			_battle[k] = was[k]
	_battle["run"] = int(held["runs"]) + 1
	_battle["looked"] = true
	_battle["system"] = ws[1].get_instance_id()
	_battle["hidden"] = Rear.hide(b["order"], held["mission"])
	_battle["room"] = Rear.room_now()
	_phase = "battle"
	var Saves = load(MOD_DIR + "core/gc_saves.gd")
	if Saves.note == _wait_note:
		Saves.note = ""
	_toggle.visible = false             # not _open(false): that would show the main menu again, over the battle
	# Captives nobody has noted are left over from the match before.
	var caught: Dictionary = _battle["captives"].duplicate(true)
	var raw := _raw_state(ws[0], ws[1])
	Mission.not_ours(_bodies.filter(func(n): return n is Node and n.get("surrendered") == true and int(n.get("team")) in [0, 1] and not caught[Mission.SIDES[int(n.get("team"))]].has(Mission.man_id(n))))
	_battle["captives"] = caught
	var Hold = load(MOD_DIR + "core/gc_hold.gd")
	if not Hold.same_units(_battle["roster"], raw["units"]):
		_api.log_warn(LOG + "the save numbers its units anew, the dead are counted by kind")
		_battle["roster"] = Hold.recount(_battle["roster"], raw["units"])
		if was.has("aims"):
			load(MOD_DIR + "core/gc_target_watch.gd").new_numbers(was["aims"], raw["units"])
	var mine: bool = was.get("mine", _battle["player_first"])
	var given: Array = _battle["plan"].map(func(x): return x.get("given", false))
	_dress(ws, mine)
	for i in given.size():
		if given[i]:
			_battle["plan"][i]["given"] = true       # the squads have these orders: _take_command() took them for new ones
	if _aims != null and was.has("aims"):
		_aims.go_on(was["aims"])
	_battle["officers"] = load(MOD_DIR + "ui/gc_officers.gd").new()
	if was.has("officers"):
		_battle["officers"].go_on(was["officers"])
	_battle["rear"] = Rear.start(g, ws[0], b["order"], was.get("rear", {}))
	_say(load(MOD_DIR + "core/gc_staff_words.gd").pick("Бой продолжается, его исход попадёт на карту.", "The battle goes on, and its result counts on the map."), 8000)
	_api.log_info(LOG + "battle %s goes on at %d s, noted at %d s" % [b["order"]["name"], int(raw["t"]), int(held["t"])])
	if _journal != null:
		_journal.battle_waits(str(b["order"]["name"]), float(raw["t"]), true)

# ------------------------------------------------------------------ tick & automation

func _tick() -> void:
	if campaign == null:
		return
	if _journal != null:
		_journal.tick(Time.get_ticks_msec(), "loading" if _phase == "battle" and not _battle.has("looked") else _phase)
		_journal.week(campaign, load(MOD_DIR + "core/gc_text.gd").lang)
	_read_auto()
	if _phase == "battle":
		_watch_battle()
	elif _phase == "menu" and _root != null:
		_toggle.visible = not _root.visible and _menu_up()
		if not _root.visible:
			_pick_up()
		if _phase == "menu":
			_automate()
	if bool(_auto.get("shots", false)):
		_shot()
	_status()

func _read_auto() -> void:
	var p := OUT + "/auto.json"
	if not FileAccess.file_exists(p):
		_auto = {}
		_silence(false)
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	_auto = d if d is Dictionary else {}
	_silence(not _auto.is_empty())

func _silence(on: bool) -> void:
	## Automated runs are silent even if the game was started with sound. Only a silence of our own is lifted again: another mod may want one too.
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0 or on == _silent:
		return
	_silent = on
	AudioServer.set_bus_mute(bus, on)

func _automate() -> void:
	if _auto.is_empty():
		return
	if bool(_auto.get("open", false)) and not _root.visible:
		_open(true)
		return
	if not campaign.world.pending_battles.is_empty():
		if bool(_auto.get("fight", false)) and _tactical:
			_fight_next()
		else:
			_resolve_pending()
		return
	var turns := int(_auto.get("turns", 0))
	if turns > 0 and campaign.world.winner == "":
		_root.campaign = campaign
		campaign.advise()
		_end_turn()
		_auto["turns"] = turns - 1
		_write("auto.json", _auto)

func _shot() -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(OUT + "/shots")
	_shot_n += 1
	if _shot_n % 5 != 1:
		return
	img.resize(img.get_width() / 2, img.get_height() / 2)
	img.save_jpg(OUT + "/shots/shot_%03d.jpg" % (_shot_n / 5), 0.8)
