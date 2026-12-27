extends RefCounted
## Facade of the strategic core: builds the world from data, runs turns with AI factions,
## hands chosen battles to the tactical layer and takes their results back.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Lang := preload("gc_lang.gd")
const World := preload("gc_world.gd")
const Sim := preload("gc_sim.gd")
const AI := preload("gc_ai.gd")
const Bridge := preload("gc_bridge.gd")
const Nation := preload("gc_nation.gd")
const Difficulty := preload("gc_difficulty.gd")

var world = null
var sim = null
var ai = null
var bridge = null
var player := ""                # human faction id; "" = all factions are AI
var every_skirmish := false     # also the small and one-sided clashes go to Defilade (gc_showdown.worth_fighting)
var tactical_battles := false   # send the player's battles to Defilade instead of auto-resolving

## Campaign flow as an explicit state machine (enum + guarded transitions):
##   ORDERS  --step()-->  ORDERS (turn done) | BATTLES (player battles wait for the tactical layer) | OVER
##   BATTLES --submit_result()/auto_resolve_pending()-->  BATTLES (more left) | ORDERS | OVER
##   OVER    terminal; new_game()/load_game() start again.
## Calls that are not allowed in the current phase do nothing and return false/{}.
enum Phase { ORDERS, BATTLES, OVER }
signal phase_changed(from: int, to: int)
var phase: int = Phase.ORDERS

func phase_name() -> String:
	return Phase.keys()[phase]

func _sync_phase() -> void:
	## The phase follows from the world: a winner ends it, waiting battles hold the turn open.
	var next: int = Phase.ORDERS
	if world.winner != "":
		next = Phase.OVER
	elif not world.pending_battles.is_empty():
		next = Phase.BATTLES
	if next != phase:
		var from := phase
		phase = next
		phase_changed.emit(from, next)

func new_game(data_dir: String, scenario_file: String, world_seed: int, player_faction := "", regions_file := "") -> void:
	## scenario_file and regions_file are relative to data_dir; regions default to the scenario's folder.
	world = World.new()
	var units = World.read_json(data_dir.path_join("units.json"))
	if regions_file == "":
		regions_file = scenario_file.get_base_dir().path_join("regions.json") if scenario_file.get_base_dir() != "" else "regions.json"
	var regions = World.read_json(data_dir.path_join(regions_file))
	var scenario = read_scenario(data_dir, scenario_file)
	world.setup(units, regions, scenario, world_seed)
	world.difficulty = Difficulty.chosen
	if Difficulty.free_war:
		world.flags["free_history"] = true
	merge_country_info(data_dir.path_join(scenario_file.get_base_dir()))
	world.events_dir = str(scenario.get("events_dir", ""))
	_wire(player_faction)
	sim.total.start()
	sim.events.apply_setup()
	sim.outcome.begin(player)
	for f in world.factions:
		sim.command.count(f)
	sim.total.read_course()
	sim.update_supply()

static func read_scenario(data_dir: String, scenario_file: String) -> Dictionary:
	## A scenario may build on another: {"base": "scenario.json", ...overrides}, base relative to its folder.
	var sc = World.read_json(data_dir.path_join(scenario_file))
	if not (sc is Dictionary):
		return {}
	if sc.has("base"):
		var base := read_scenario(data_dir, scenario_file.get_base_dir().path_join(str(sc["base"])))
		for k in sc:
			if k != "base":
				base[k] = sc[k]
		return base
	return sc

func merge_country_info(dir: String) -> int:
	## Country data (leaders, economy, politics, commanders) from world1939.json in the scenario folder,
	## when present. A newer file drops in without code changes: unknown fields are kept in factions[id].info.
	var path := dir.path_join("world1939.json")
	if not FileAccess.file_exists(path):
		return 0
	var data = World.read_json(path)
	if not (data is Dictionary):
		return 0
	if not data.has("countries"):
		data = {"countries": data}
	var n: int = Nation.new(world).load_data(data)
	# Wars listed in the data between countries on the map (e.g. Israel and Hamas/Palestine).
	for war in data.get("wars", []):
		var sides: Array = war.get("sides", [])
		if sides.size() == 2:
			for a in sides[0]:
				for b in sides[1]:
					if world.factions.has(a) and world.factions.has(b):
						world.open_war(a, b)
	world.data_dir = dir
	return n

func photo_path(file) -> String:
	## Portrait path for a leader or general, or "" when there is none yet (photos/ arrives later).
	if file == null or str(file) == "" or world.data_dir == "":
		return ""
	var p: String = world.data_dir.path_join(str(file) if str(file).contains("/") else "photos/" + str(file))
	return p if FileAccess.file_exists(p) else ""

func build_infra(f: String, region: String) -> Dictionary:
	return sim.nation.build_infra(f, region)

func set_posture(f: String, p: String) -> bool:
	return sim.nation.set_posture(f, p)

func save_game(path: String) -> bool:
	var ok: bool = world.save_json(path)
	if world.rounded:             # everything that was worked out before is worked out anew with the numbers of the save, as after loading
		sim.sea.look_anew()
		sim.update_supply()
	return ok

func load_game(path: String, player_faction := "", data_root := "") -> bool:
	## data_root: the data folder of the mod as it is installed now; the save remembers the one it was made with.
	world = World.new()
	if not world.load_json(path):
		return false
	if data_root != "" and world.data_dir != "":
		world.data_dir = data_root.path_join(str(world.data_dir).get_file())
	if player_faction == "auto":
		player_faction = saved_player(world)
	var same: bool = player_faction == saved_player(world) and not world.leans.is_empty()
	_wire(player_faction)
	sim.outcome.begin(player)
	for f in world.factions:
		sim.command.count(f)
	if not same:                  # an old save, or somebody else plays: the fronts lean another way
		sim.total.read_course()
	sim.update_supply()           # as the windows had it when the game was saved, before anything else is ordered
	return true

static func saved_player(w) -> String:
	## The faction the player ran in a save: the one the AI does not control.
	var ids: Array = w.factions.keys()
	ids.sort()
	for f in ids:
		if not w.factions[f].get("ai", true):
			return f
	return ""

func localise() -> void:
	## Russian names (names_ru.json next to the scenario) where the data has none, then the interface language.
	var path: String = str(world.data_dir).path_join("names_ru.json")
	if world.data_dir != "" and FileAccess.file_exists(path):
		var d = World.read_json(path)
		if d is Dictionary:
			for group in [["regions", world.regions], ["factions", world.factions]]:
				var names: Dictionary = d.get(group[0], {})
				for id in names:
					if group[1].has(id) and str(group[1][id].get("name_ru", "")) in ["", "<null>"]:
						group[1][id]["name_ru"] = names[id]
	Lang.folder = str(world.data_dir).path_join("lang") if world.data_dir != "" else ""
	for f in world.factions:     # invented generals of older saves
		for g in world.factions[f].get("generals", []):
			if g.get("fictional", false) and str(g.get("name_ru", "")) == "":
				g["name"] = str(g["name"]).trim_prefix("Gen. ")
				g["name_ru"] = Sim.Nation.FICTIONAL.get(g["name"], g["name"])
	for f in world.factions:     # movements of older saves, which knew one name
		var fd: Dictionary = world.factions[f]
		if str(fd.get("movement", "")) != "" and str(fd.get("name_ru", "")) != "" and str(fd.get("name_en", fd["name_ru"])) == str(fd["name_ru"]):
			Lang.names(fd, str(fd["name_ru"]))
	world.apply_lang(Tx.lang)

func _wire(player_faction: String) -> void:
	player = player_faction
	localise()
	sim = Sim.new(world)
	ai = AI.new(world, sim)
	bridge = Bridge.new(world)
	sim.tactical = Callable(self, "_is_tactical")
	if player != "" and world.factions.has(player):
		world.factions[player]["ai"] = false
	phase = Phase.ORDERS
	_sync_phase()

const BATTLES := 2               # the most battles a week the player is asked to lead
var _main := {}                  # {turn, regions}

func _main_battles() -> Array:
	## The regions where the week is decided: our operations and key points first, then the biggest clashes.
	if int(_main.get("turn", -1)) == world.turn:
		return _main["regions"]
	var out := []
	for id in sim.contested_regions():
		var ours: float = world.power_in(id, player)
		var theirs: float = world.hostile_power_in(id, player)
		if ours <= 0.0 or theirs <= 0.0:
			continue
		var worth := minf(ours, theirs) * (1.5 if world.hub(id) else 1.0)
		if not sim.offensives.op_on(player, id).is_empty():
			worth *= 2.0
		if str(world.factions[player]["capital"]) == id:
			worth *= 3.0
		out.append([worth, id])
	out.sort_custom(func(x, y): return x[0] > y[0] if x[0] != y[0] else x[1] < y[1])
	_main = {"turn": world.turn, "regions": out.slice(0, BATTLES).map(func(x): return x[1])}
	return _main["regions"]

func _is_tactical(b: Dictionary) -> bool:
	if not tactical_battles or player == "":
		return false
	if b["attacker"] != player and b["defender"] != player:
		return false
	if not every_skirmish and not sim.showdown.worth_fighting(b, player):
		return false     # a skirmish: the commanders on the spot settle it
	if not every_skirmish and not b.get("local", false) and not b["region"] in _main_battles():
		return false     # the front is long: the player leads the battles that decide the week
	bridge.battle_order(b, player)
	sim.showdown.dress(b, player)
	return true

func step(player_orders := []) -> Dictionary:
	## One turn: AI orders for every AI faction plus the player's orders. Only in ORDERS.
	if phase != Phase.ORDERS:
		return {}
	var orders := []
	var ids: Array = world.factions.keys()
	ids.sort()
	ai.look_anew()
	for f in ids:
		if world.factions[f]["alive"] and world.factions[f].get("ai", true):
			orders.append_array(ai.orders_for(f))
	orders.append_array(player_orders)
	var out = sim.run_turn(orders)
	_sync_phase()
	if phase != Phase.BATTLES:
		sim.outcome.check(player)
	return out

func advisor_orders() -> Array:
	## What the AI would do for the player's faction (the "auto orders" button and automated runs).
	if player == "" or not world.factions.has(player):
		return []
	ai.look_anew()
	return ai.orders_for(player)

func queue() -> Array:
	## What the player has ordered for the end of the week besides the armies' own orders (gc_command.gd): recruits. Saved with the world.
	return world.factions[player].get_or_add("queue", []) if world.factions.has(player) else []

func advise() -> void:
	## The staff gives orders to the armies that have none; those of the player stay as they are.
	if phase == Phase.ORDERS and player != "" and world.factions.has(player):
		var q := queue()
		for o in sim.command.advise(advisor_orders()):
			if not q.any(func(x): return x["kind"] == o["kind"] and x.get("region", "") == o.get("region", "")):
				q.append(o)

func recruit_package(region: String) -> Dictionary:
	## One doctrine package of the player's faction, for the recruit button.
	return ai.DOCTRINE.get(player, ai.DEFAULT).duplicate()

func pending_orders() -> Array:
	var out := []
	for b in world.pending_battles:
		out.append(b["order"])
	return out

func auto_resolve_pending() -> void:
	## The player declined to fight: resolve every waiting battle automatically. Only in BATTLES.
	if phase != Phase.BATTLES:
		return
	for b in world.pending_battles.duplicate():
		if b.has("sortie"):
			sim.sortie.by_commander(b)
		else:
			sim.resolve_auto(b)
			sim.apply_battle(b)
			sim.giant.fought(b)
		_close_battle(b)

func _close_battle(b: Dictionary) -> void:
	## A battle has its result. The last one ends the turn; a sortie was fought between turns and does not.
	world.pending_battles.erase(b)
	if world.pending_battles.is_empty() and not b.has("sortie"):
		sim.finish_turn()
		sim.outcome.check(player)
	_sync_phase()

func start_sortie(kind: String, region: String, op_id := "") -> Dictionary:
	## A raid or an ambush (gc_sortie.gd): waits as a battle for Defilade, then the turn goes on. Only in ORDERS.
	if phase != Phase.ORDERS or player == "":
		return {"ok": false, "text": Words.pick("Сначала решите сражения этой недели.", "First settle the battles of this week.")}
	var chk: Dictionary = sim.sortie.can(player, kind, region)
	if chk["ok"]:
		var b: Dictionary = sim.sortie.battle(player, kind, region, op_id)
		bridge.sortie_order(b)
		world.pending_battles.append(b)
		_sync_phase()
	return chk

func order_delay(region: String) -> void:
	## The waiting defence becomes a fighting withdrawal: hold them up, then bring the troops out.
	for b in world.pending_battles:
		if b["region"] == region and not b.has("sortie") and b["defender"] == player:
			b["delay"] = true
			bridge.battle_order(b, player)
			sim.showdown.dress(b, player)

func relabel() -> void:
	## The interface speaks another language: names on the map and the orders of the waiting battles.
	world.apply_lang(Tx.lang)
	for b in world.pending_battles:
		if b.has("sortie"):
			bridge.sortie_order(b)
		else:
			bridge.battle_order(b, player)
			sim.showdown.dress(b, player)

func set_force(region: String, pick: Dictionary) -> Dictionary:
	## The player says who goes to a waiting battle: {rifles: squads ..., tank: machines ...}. Returns who really goes (gc_battle_state.force).
	for b in world.pending_battles:
		if b["region"] == region and not b.has("sortie"):
			b["pick"] = pick
			bridge.battle_order(b, player)
			sim.showdown.dress(b, player)
			return b["order"]["force"]["player"]
	return {}

func settle(region: String, how: String) -> void:
	## One waiting battle without Defilade: "commander" (automatic) or "withdraw".
	if phase != Phase.BATTLES:
		return
	for b in world.pending_battles.duplicate():
		if b["region"] == region:
			if b.has("sortie"):
				if how == "withdraw":
					sim.sortie.call_off(b)
				else:
					sim.sortie.by_commander(b)
			else:
				if how == "withdraw":
					sim.showdown.withdraw(b, player)
				else:
					sim.resolve_auto(b)
				sim.apply_battle(b)
				sim.giant.fought(b, how == "withdraw")
			_close_battle(b)
			return

func submit_result(region: String, result: Dictionary) -> bool:
	## A tactical BattleResult for the pending battle in `region`. Finishes the turn after the last one.
	if phase != Phase.BATTLES:
		return false
	for b in world.pending_battles:
		if b["region"] == region:
			bridge.apply_result(b, result)
			var att: bool = b["attacker"] == player
			var before := [sim.showdown.count(b["attackers"] if att else b["defenders"]), sim.showdown.count(b["defenders"] if att else b["attackers"])]
			if b.has("sortie"):
				sim.showdown.after_sortie(b, sim.sortie.apply(b))
			else:
				sim.showdown.judge(b, player)
				sim.apply_battle(b)
				sim.showdown.after(b)
				sim.giant.fought(b)
			sim.showdown.bill(b, player, before)
			if player == sim.staff.F:
				sim.staff.on_battle(sim.showdown.last)
			sim.outcome.fought(player, str(sim.showdown.last.get("grade", "")))
			_close_battle(b)
			return true
	return false

func summary() -> Dictionary:
	var out := {"phase": phase_name(), "turn": world.turn, "month": world.month, "year": world.year, "season": world.season(), "winner": world.winner, "factions": {}}
	for f in world.factions:
		var power := 0.0
		for a in world.armies_of(f):
			power += world.army_power(a)
		out["factions"][f] = {"regions": world.regions_of(f).size(), "armies": world.armies_of(f).size(),
			"power": snappedf(power, 0.1), "vp_share": snappedf(sim.vp_share(f), 0.01),
			"stock": world.factions[f]["stock"], "alive": world.factions[f]["alive"], "capital": world.factions[f]["capital"]}
	return out
