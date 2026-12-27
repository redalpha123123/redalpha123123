extends RefCounted
## One strategic turn: supply -> economy -> orders -> movement -> battles -> capture -> attrition -> victory.
## Orders come from gc_ai.gd (AI factions) or from the player, in the same shape:
##   {"kind": "move", "army": id, "to": region}
##   {"kind": "recruit", "faction": f, "region": r, "units": {type: n}}
##   {"kind": "merge", "army": id, "into": id}
##   {"kind": "offensive", "faction": f, "target": region, "armies": [...], "plan": ..., "turns": n}  (gc_offensive.plan)
## Battles are auto-resolved unless `tactical` returns true for them; those wait in
## world.pending_battles for a BattleResult (gc_bridge.gd) before the turn can finish.

const Tx := preload("gc_text.gd")
const TERRAIN_DEFENCE := {"plains": 1.0, "desert": 1.0, "forest": 1.25, "jungle": 1.4, "marsh": 1.3, "hills": 1.3, "urban": 1.45, "mountains": 1.6}
const WINTER_ATTACK := 0.85
const LOSS_RATE := 0.18          # share of power lost per battle round at even odds
const OUT_OF_SUPPLY_LOSS := 0.08 # strength lost per turn without supply
const ORG_RECOVERY := 0.15
const STRENGTH_RECOVERY := 0.05  # strength an army abroad can buy back per turn
const MANPOWER_PER_POP := 10.0
const SUPPLY_PER_INDUSTRY := 22.0
const STORE_WEEKS := 8.0          # the player's depots hold the supplies of so many weeks; the rest of a week's convoys has nowhere to go
const STORE_LEAST := 4000.0
const CITY_FORT := 1
const FORT_STEP := 0.15          # what one level of fort, city or trench adds to the defence
const GUARD_EDGE := 1.2          # an army takes a region only with this much more than its home guard
const MILITIA_PER_POP := 0.7     # home guard power per population point in every owned region: police and reservists do not stop an army
const CORE_MILITIA := 1.0        # extra home guard factor in a faction's homeland (1.0 = off; tilts toward the bigger bloc)
const MIN_ATTACK_ORG := 0.5      # armies below this organisation cannot advance into foreign land
const MARCH_ORG := 0.05          # organisation lost on the road
const MOBILISATION_CAP := 3.0    # a faction losing its land raises income up to this factor
const MAX_BATTLE_LOSS := 0.45     # share of strength one battle can cost a side
const REPLENISH := 0.15          # strength an army at home can buy back per turn
const UNREST_TURNS := 4          # freshly taken land yields little for this many turns
# Positional war: a front that stands digs in (trenches, mines, drones over every road), so it crawls.
const DUG_EVERY := 5             # turns on the front per level of digging in
const DUG_MAX := 3
const DUG_SIEGE := 2             # so many levels of trenches cost the attacker one more week
const DUG_DEPTH := 2             # the rear of a country at war digs too (second lines), up to this level
const POCKET_WEEKS := 3           # a district cut off this long gives up when nobody inside can hold it
const POCKET_LAND := 1.0          # a bigger piece of land lives on its own stores and does not count as a pocket
const POCKET_HOLD := 0.35         # share of the besiegers' power inside that still holds out
const POCKET_WEAK := 0.2          # what the home guard loses every week without supply
const FLANKS := 0.12             # share of the power of the armies next door that stands behind the home guard of a district

var w = null                     # gc_world
var tactical: Callable = Callable()   # func(battle: Dictionary) -> bool
var strikes = null               # gc_strikes: middle and deep strikes behind the front
var weather = null               # gc_weather: by district and week
var offensives = null            # gc_offensive: military operations prepared for weeks
var field = null                 # gc_field: the player's orders inside an operation
var showdown = null              # gc_showdown: what a battle fought in Defilade decides
var sortie = null                # gc_sortie: raids and ambushes the player fights between turns
var allies = null                # gc_allies: the player's allies, trips and deals
var home = null                  # gc_home: weariness, parliament and elections behind the front
var giant = null                 # gc_giant: Russia cracks in the campaign for Ukraine, and how it ends
var staff = null                 # gc_staff: the campaign of the Russian General Staff
var outcome = null               # gc_outcome: the player's aim and the end of the campaign
var politics = null              # gc_politics: courses, promises, dilemmas of the player
var logistics = null             # gc_logistics: supply routes, depots, the armies' own stores
var command = null              # gc_command: the orders of the player's armies, their fronts
var machines = null              # gc_machines: tanks, IFVs and guns one by one, what comes and what is lost every week
var ops = null                   # gc_ops: special operations, hybrid war, riots
var events = null                # gc_events: events, flags, movements, landings
var focus = null                 # gc_focus: national focuses
var diplomacy = null             # gc_diplomacy: AI war declarations and pacts
var sea = null                   # gc_sea: fleets, straits, the way of the convoys
var total = null                 # gc_total: blocs, exile, how great powers fall
var nation = null                # gc_nation: country economy, politics, generals (active for factions with data)

const Nation := preload("gc_nation.gd")
const Diplomacy := preload("gc_diplomacy.gd")
const Focus := preload("gc_focus.gd")
const Events := preload("gc_events.gd")
const Ops := preload("gc_ops.gd")
const Strikes := preload("gc_strikes.gd")
const Weather := preload("gc_weather.gd")
const Offensive := preload("gc_offensive.gd")
const Logistics := preload("gc_logistics.gd")
const Politics := preload("gc_politics.gd")
const BattleState := preload("gc_battle_state.gd")
const Field := preload("gc_field.gd")
const Showdown := preload("gc_showdown.gd")
const Sortie := preload("gc_sortie.gd")
const Outcome := preload("gc_outcome.gd")
const Giant := preload("gc_giant.gd")
const Allies := preload("gc_allies.gd")
const Home := preload("gc_home.gd")
const Staff := preload("gc_staff.gd")
const Machines := preload("gc_machines.gd")
const Command := preload("gc_command.gd")
const Words := preload("gc_staff_words.gd")
const Sea := preload("gc_sea.gd")
const Total := preload("gc_total.gd")

func _init(world) -> void:
	w = world
	sea = Sea.new(world, self)
	total = Total.new(world, self)
	w.drawn = Callable(total, "drawn_in")
	nation = Nation.new(world)
	diplomacy = Diplomacy.new(world)
	focus = Focus.new(world, self)
	events = Events.new(world, self)
	ops = Ops.new(world, self)
	strikes = Strikes.new(world, self)
	weather = Weather.new(world)
	logistics = Logistics.new(world, self)
	machines = Machines.new(world, self)
	politics = Politics.new(world, self)
	offensives = Offensive.new(world, self)
	command = Command.new(world, self)
	field = Field.new(world, self)
	showdown = Showdown.new(world, self)
	sortie = Sortie.new(world, self)
	allies = Allies.new(world, self)
	home = Home.new(world, self)
	outcome = Outcome.new(world, self)
	staff = Staff.new(world, self)
	giant = Giant.new(world, self)

# ------------------------------------------------------------------ turn

func run_turn(orders: Array) -> Dictionary:
	## Plays one turn. Returns {"battles": [...], "pending": n, "captured": [...]}.
	var report := {"turn": w.turn, "battles": [], "captured": [], "recruited": []}
	if w.winner != "":
		return report
	_busy = true
	events.resolve_waiting()
	update_supply()
	machines.arrive()        # before the economy: with the numbers the player saw in the forecast
	economy()
	machines.issue_all()
	for o in orders:
		if o.get("kind") == "recruit":
			var id := recruit(o["faction"], o["region"], o["units"], str(o.get("into", "")))
			if id != "":
				report["recruited"].append(id)
	for o in orders:
		match o.get("kind"):
			"move":
				order_move(o["army"], o["to"])
			"sail":
				order_sail(o["army"], o["to"])
			"land":
				order_land(o["army"], o["to"])
			"op":
				ops.run(o["faction"], o["op"], o["target"])
			"strike":
				strikes.strike(o["faction"], o["weapon"], o["region"])
			"merge":
				merge(o["army"], o["into"])
			"offensive":
				offensives.plan(o)
	strikes.ai_turn()
	command.before_moves()
	offensives.before_moves()
	movement()
	for region in contested_regions():
		var b := make_battle(region)
		if tactical.is_valid() and tactical.call(b):
			b["status"] = "pending"
			w.pending_battles.append(b)
		else:
			resolve_auto(b)
			apply_battle(b)
		report["battles"].append(b)
	if w.pending_battles.is_empty() and tactical.is_valid():
		var b := local_attack()
		if not b.is_empty() and tactical.call(b):
			b["status"] = "pending"
			w.pending_battles.append(b)
			report["battles"].append(b)
	if w.pending_battles.is_empty():
		report["captured"] = finish_turn()
	return report

const LOCAL := 0.95               # how often a week without a battle brings a local attack on the player's line
const LOCAL_ORG := 0.4            # an army more worn out than this stays in its trenches
const LOCAL_RATIO := 2.5          # neither side goes for a hopeless fight
const LOCAL_SHAKEN := 0.1         # order lost by the side that is beaten in one

func local_attack() -> Dictionary:
	## The front is never quite quiet: in a week without a battle a neighbour tries the player's line. Nobody marches: the attackers go
	## home afterwards and the district stays with its owner, a lost fight costs a trench line and men.
	var f := ""
	for x in w.factions:
		if not w.factions[x].get("ai", true):
			f = x
	if f == "" or not w.factions[f]["alive"] or int(w.factions[f].get("sortie_t", -1)) == w.turn or w.rng.randf() >= LOCAL:
		return {}
	var last: String = str(w.factions[f].get("local", ""))
	var pool := []
	var ids: Array = w.armies.keys()
	ids.sort()
	for id in ids:
		var a: Dictionary = w.armies[id]
		if not w.at_war(a["faction"], f) or not nation.active(a["faction"]) or float(a["org"]) < LOCAL_ORG or w.regions[a["region"]]["owner"] != a["faction"]:
			continue
		for n in w.regions[a["region"]]["neighbors"]:
			if n == last or w.regions[n]["owner"] != f or w.armies_in(n, f).is_empty() or w.hostile_power_in(n, f) > 0.0:
				continue
			var b := _local(a, n, f)
			var k: float = showdown.ratio(b, f)
			if showdown.worth_fighting(b, f) and k < LOCAL_RATIO and k > 1.0 / LOCAL_RATIO:
				pool.append(b)
	if pool.is_empty():
		return {}
	var b: Dictionary = pool[w.rng.randi() % pool.size()]
	w.factions[f]["local"] = b["region"]
	return b

func _local(a: Dictionary, region: String, f: String) -> Dictionary:
	var r: Dictionary = w.regions[region]
	var b := {"region": region, "turn": w.turn, "attacker": a["faction"], "defender": f, "attackers": [a["id"]],
		"defenders": w.armies_in(region, f).map(func(x): return x["id"]), "status": "new", "local": true, "terrain": r["terrain"], "season": w.season_at(region),
		"dug": dug(region), "fort": fort(region), "loss_mult": 0.5, "def_loss": 0.5}
	b["weather"] = weather.at(region)
	b["factor"] = offensives._weather_factor(b["attackers"], b["weather"])
	return b

func finish_turn() -> Array:
	## Second half of a turn, once every battle has a result.
	_busy = true
	var captured := capture()
	command.end_turn()
	entrench()
	attrition()
	captured.append_array(pockets())
	partisans()
	nation.end_turn()
	diplomacy.end_turn()
	focus.end_turn()
	events.end_turn()
	ops.end_turn()
	strikes.end_turn()
	logistics.end_turn()
	sea.end_turn()
	total.strays()
	offensives.end_turn()
	field.end_turn()
	home.end_turn()          # before politics: the parliament and the allies speak before the dilemmas do
	politics.end_turn()
	giant.end_turn()
	staff.end_turn()
	check_victory()
	w.offensives = w.offensives.filter(func(op): return w.factions[op["faction"]]["alive"])       # what a fallen country was preparing
	machines.close_week()
	w.next_week()
	total.read_course()
	machines.open_week()
	for f in w.factions:
		nation.assign_generals(f)     # the armies that an event has brought or that a fallen friend has left get theirs before the next battle
		command.count(f)
	update_supply()          # the player sees the roads as they are after the week, and the AI plans with them
	_busy = false
	return captured

# ------------------------------------------------------------------ supply & economy

var _busy := false                # a week is being played: the supply is counted at its own moments

func roads_changed() -> void:
	## A decision between two weeks has touched regions or roads: the windows show the supply as it is now.
	if not _busy:
		update_supply()

func update_supply() -> void:
	## A region is supplied when it connects to its owner's capital through own regions or by sea;
	## how well, and why not better: gc_logistics.
	logistics.update()

func income(faction: String) -> Dictionary:
	if nation.active(faction):
		return nation.income(faction)
	var s := 0.0
	var m := 0.0
	for id in w.regions_of(faction):
		var r: Dictionary = w.regions[id]
		var k := 1.0 if r["supplied"] else 0.3
		if int(r.get("unrest", 0)) > 0:
			k *= 0.2
		s += float(r["industry"]) * SUPPLY_PER_INDUSTRY * k
		m += float(r["population"]) * MANPOWER_PER_POP * k
	# Conscription policy: share of the people the state actually calls up (Ukraine's general
	# mobilisation vs Russia's contract recruitment). Scenario/country data "manpower_rate", default 1.
	m *= float(w.factions[faction].get("manpower_rate", 1.0))
	return {"supply": s, "manpower": m}

func upkeep(faction: String) -> float:
	var u := 0.0
	for a in w.armies_of(faction):
		u += logistics.army_need(a)
	return u + OCCUPATION_UPKEEP * w.land_in(occupied_hostile(faction))

func mobilisation(faction: String) -> float:
	## Total war: income grows as a faction loses the victory points it started with.
	var fd: Dictionary = w.factions[faction]
	if not fd.has("vp0"):
		fd["vp0"] = vp_share(faction)
	var now := vp_share(faction)
	return clampf(float(fd["vp0"]) / maxf(now, 0.01), 1.0, MOBILISATION_CAP)

func week_income(f: String) -> Dictionary:
	## What a week brings a country of its own, before the convoys of the allies: the turn, the windows and the staff's plans ask here.
	var inc := income(f)
	var mob := 1.0 if nation.active(f) else mobilisation(f)   # countries use their economy posture instead
	inc["supply"] *= mob
	inc["manpower"] *= mob
	# Movements live on sympathisers as much as on land: a trickle of men and money while they fight.
	if str(w.factions[f].get("movement", "")) != "" and not w.enemies_of(f).is_empty():
		var held: float = w.land(f)
		inc["supply"] += MOVEMENT_SUPPLY * held
		inc["manpower"] += MOVEMENT_MANPOWER + MOVEMENT_MANPOWER_REGION * held
	# Fixed outside help from the scenario (old scenarios): faction "aid" while at war.
	var aid: Dictionary = w.factions[f].get("aid", {})
	if not aid.is_empty() and not w.enemies_of(f).is_empty():
		inc["supply"] += float(aid.get("supply", 0.0))      # its men: machines.recruits
	return inc

func week_supply(f: String) -> float:
	return float(week_income(f)["supply"])

func store_cap(f: String) -> float:
	## What the depots of a country hold. Only the player's are counted: the others spend what they have.
	if w.factions[f].get("ai", true):
		return INF
	return maxf(STORE_LEAST, STORE_WEEKS * (week_supply(f) + float(w.factions[f].get("aid_last", 0.0))))

func economy() -> void:
	var incs := {}
	var supply := {}
	for f in w.factions:
		if not w.factions[f]["alive"]:
			continue
		var inc := week_income(f)
		incs[f] = inc
		supply[f] = inc["supply"]
	# Allied aid: backers at peace give a share of their supply to the countries at war they back.
	var flows: Dictionary = nation.aid_flows(supply)
	for f in incs:
		machines.park(f)
		var men: Dictionary = machines.recruits(f, incs[f]["manpower"])      # whole men; volunteers follow last week's convoys
		incs[f]["manpower"] = float(men["call"] + men["aid"])
		machines.enter(f, "men_call", men["call"])
		machines.enter(f, "men_aid", men["aid"])
		var d := float(flows.get(f, 0.0))
		if d > 0.0:
			d *= logistics.aid_share(f) * Politics.mult(w.factions[f], "aid")     # broken ports and border crossings hold the convoys up
		incs[f]["supply"] += d
		w.factions[f]["aid_last"] = d
	for f in incs:
		var inc: Dictionary = incs[f]
		var st: Dictionary = w.factions[f]["stock"]
		var had := float(st["supply"])
		var net: float = float(inc["supply"]) - upkeep(f)
		st["supply"] = had + net if net <= 0.0 else maxf(had, minf(had + net, store_cap(f)))      # what is there already is never taken away
		st["manpower"] = roundf(float(st["manpower"]) + inc["manpower"])
		if st["supply"] < 0.0:
			# Unpaid upkeep: every army of the faction wears down.
			for a in w.armies_of(f):
				var left := maxi(ceili(0.2 * Machines.establishment(a)), Machines.men_of(a) - ceili(0.05 * Machines.establishment(a)))
				machines.write_off_people([a["id"]], Machines.men_of(a) - left)      # unpaid, they go home
				a["org"] = maxf(0.1, float(a["org"]) - 0.1)
			st["supply"] = 0.0

func cost_of(unit_counts: Dictionary) -> Dictionary:
	var s := 0.0
	var m := 0.0
	for k in unit_counts:
		var c: Dictionary = w.units[k]["cost"]
		s += float(c["supply"]) * int(unit_counts[k])
		m += float(c["manpower"]) * int(unit_counts[k])
	return {"supply": s, "manpower": m}

func can_recruit(faction: String, region: String, unit_counts: Dictionary) -> bool:
	if not w.regions.has(region):
		return false
	var r: Dictionary = w.regions[region]
	if r["owner"] != faction or not r["supplied"]:
		return false
	for k in unit_counts:
		if not w.units.has(k) or int(unit_counts[k]) <= 0:
			return false
	var c := cost_of(unit_counts)
	var st: Dictionary = w.factions[faction]["stock"]
	return float(st["supply"]) >= c["supply"] and float(st["manpower"]) >= c["manpower"] and machines.can_equip(faction, unit_counts)

func recruit(faction: String, region: String, unit_counts: Dictionary, into := "") -> String:
	## New units join an army of the faction in the region, or form a new one. into: the army the player chose, "new" = an army of their own.
	if not can_recruit(faction, region, unit_counts):
		return ""
	var c := cost_of(unit_counts)
	var st: Dictionary = w.factions[faction]["stock"]
	st["supply"] = float(st["supply"]) - c["supply"]
	st["manpower"] = float(st["manpower"]) - c["manpower"]
	machines.equip(faction, unit_counts)
	machines.enter(faction, "men_new", c["manpower"])
	var here: Array = w.armies_in(region, faction)
	if w.armies.has(into):
		here = here.filter(func(x): return x["id"] == into)
	if here.is_empty() or into == "new":
		var id: String = w.add_army(faction, region, unit_counts)
		w.armies[id]["org"] = 0.6
		w.note("recruit", Tx.t("%s raises a new army in %s") % [w._fname(faction), w.regions[region]["name"]], {"army": id})
		return id
	var a: Dictionary = here[0]
	var old := float(w.army_size(a))
	var people: int = Machines.men_of(a)
	for k in unit_counts:
		if Machines.PER.has(k):
			Machines.add(a, k, int(unit_counts[k]) * int(Machines.PER[k]))
		else:
			a["units"][k] = int(a["units"].get(k, 0)) + int(unit_counts[k])
	var added := float(w.army_size(a)) - old
	Machines.set_men(a, people + Machines.establishment({"units": unit_counts}))
	# New men dilute organisation toward the recruits' values.
	a["org"] = (float(a["org"]) * old + 0.6 * added) / maxf(1.0, old + added)
	w.note("recruit", Tx.t("%s reinforces %s in %s") % [w._fname(faction), command.title(a), w.regions[region]["name"]], {"army": a["id"]})
	return a["id"]

# ------------------------------------------------------------------ orders & movement

func order_move(army_id: String, to: String) -> bool:
	if not w.armies.has(army_id) or not w.regions.has(to):
		return false
	var a: Dictionary = w.armies[army_id]
	if a["faction"] == "" or a.has("voyage"):
		return false
	if not w.in_march(a["region"], to, a["faction"]):
		return false
	if not w.may_enter(a["faction"], to):
		return false    # no access: neither ours, an ally's, nor an enemy's at war
	a["move_to"] = to
	return true

const SAIL_COST := 4.0           # supply per unit
const SAIL_ORG := 0.15           # organisation lost at sea

func _aboard(army_id: String, to: String, landing: bool) -> Dictionary:
	## What sea transport and a landing have in common: {ok, text, weeks, danger}.
	var no := {"ok": false, "text": Tx.t("No such army or region"), "weeks": 0, "danger": 0.0}
	if not w.armies.has(army_id) or not w.regions.has(to):
		return no
	var a: Dictionary = w.armies[army_id]
	if a.has("voyage"):
		no["text"] = command.afloat(a)
		return no
	if not w.allied(a["faction"], w.regions[a["region"]]["owner"]):
		no["text"] = Tx.t("Embark in our own port")
		return no
	var way: Dictionary = sea.way(a["faction"], a["region"], to)
	if not way["ok"]:
		no["text"] = way["text"]
		return no
	var cost: float = SAIL_COST * (2.0 if landing else 1.0) * w.army_size(a)
	if float(way["danger"]) > (sea.LAND_LIMIT if landing else sea.SAIL_LIMIT):
		no["text"] = "The enemy rules the sea on the way"
	elif landing and sea.too_far(way["zones"].size(), way["miles"]):
		no["text"] = "Too far for a landing: bring the troops to a nearer port first"
	elif float(w.factions[a["faction"]]["stock"]["supply"]) < cost:
		no["text"] = Tx.t("Needs %.0f supply") % cost
	else:
		return {"ok": true, "text": (Tx.t("Landing: %.0f supply") if landing else Tx.t("Ship by sea: %.0f supply")) % cost + ", " + sea.danger_word(way["danger"]), "weeks": way["weeks"], "danger": way["danger"], "cost": cost}
	return no

func can_sail(army_id: String, to: String) -> Dictionary:
	## Sea transport from coast to coast of our side.
	if w.regions.has(to) and w.armies.has(army_id) and not w.allied(w.armies[army_id]["faction"], w.regions[to]["owner"]):
		return {"ok": false, "text": Tx.t("Only between our or allied ports"), "weeks": 0}
	return _aboard(army_id, to, false)

func order_sail(army_id: String, to: String) -> bool:
	## Weeks at sea: the army is out of the war until it arrives (army.voyage). What the enemy sinks, he sinks on the way.
	var c := can_sail(army_id, to)
	if not c["ok"]:
		return false
	var a: Dictionary = w.armies[army_id]
	var st: Dictionary = w.factions[a["faction"]]["stock"]
	st["supply"] = float(st["supply"]) - float(c["cost"])
	a["voyage"] = {"to": to, "left": int(c["weeks"]), "danger": c["danger"]}
	a["move_to"] = ""
	a["org"] = maxf(0.1, float(a["org"]) - SAIL_ORG)
	w.note("sail", Tx.t("%s: the %s ships from %s to %s") % [w._fname(a["faction"]), command.title(a), w.regions[a["region"]]["name"], w.regions[to]["name"]],
		{"army": army_id, "to": to, "faction": a["faction"]})
	return true

const LAND_ORG := 0.3            # organisation lost in a landing from the sea

func can_land(army_id: String, to: String) -> Dictionary:
	## Landing from the sea: from our own side's coast onto an enemy coast within a week's sail.
	if w.regions.has(to) and w.armies.has(army_id) and not w.at_war(w.armies[army_id]["faction"], w.regions[to]["owner"]):
		return {"ok": false, "text": Tx.t("Only on an enemy coast"), "weeks": 0}
	return _aboard(army_id, to, true)

func order_land(army_id: String, to: String) -> bool:
	var c := can_land(army_id, to)
	if not c["ok"]:
		return false
	var a: Dictionary = w.armies[army_id]
	var st: Dictionary = w.factions[a["faction"]]["stock"]
	st["supply"] = float(st["supply"]) - float(c["cost"])
	var name: String = command.title(a)
	var gone: int = sea.convoy(a, float(c["danger"]), true)
	if not w.armies.has(army_id):
		w.note("landing", "%s: the convoy of the %s bound for %s has been sunk" % [w._fname(a["faction"]), name, w.regions[to]["name"]], {"faction": a["faction"], "to": to, "region": to})
		return true
	a["org"] = maxf(MIN_ATTACK_ORG, float(a["org"]) - LAND_ORG)
	a["move_to"] = to
	a["landing"] = true
	for i in range(w.log.size() - 1, -1, -1):      # one line for all who go ashore there this week
		var e: Dictionary = w.log[i]
		if int(e["turn"]) != w.turn:
			break
		if e["kind"] == "landing" and str(e.get("faction", "")) == a["faction"] and str(e.get("region", "")) == to and e.has("armies"):
			e["armies"] = int(e["armies"]) + 1
			e["gone"] = int(e["gone"]) + gone
			e["text"] = "%s lands %d armies in %s" % [w._fname(a["faction"]), e["armies"], w.regions[to]["name"]] + (", %s men lost at sea" % Words.men(e["gone"]) if e["gone"] > 0 else "")
			return true
	w.note("landing", Tx.t("%s lands troops in %s") % [w._fname(a["faction"]), w.regions[to]["name"]] + (", %s men lost at sea" % Words.men(gone) if gone > 0 else ""),
		{"army": army_id, "to": to, "region": to, "faction": a["faction"], "armies": 1, "gone": gone})
	return true

func _voyages() -> void:
	## Convoys under way: a week less to go; those who arrive go ashore.
	for a in w.armies.values():
		if not a.has("voyage"):
			continue
		var v: Dictionary = a["voyage"]
		if not w.allied(a["faction"], w.regions[v["to"]]["owner"]):
			_turn_back(a)
			continue
		v["left"] = int(v["left"]) - 1
		a["move_to"] = ""
		if int(v["left"]) > 0:
			continue
		var name: String = command.title(a)
		var gone: int = sea.convoy(a, float(v["danger"]))
		if not w.armies.has(a["id"]):
			w.note("sail", "%s: the convoy of the %s has been sunk on the way to %s" % [w._fname(a["faction"]), name, w.regions[v["to"]]["name"]], {"faction": a["faction"], "to": v["to"]})
			continue
		if gone > 0:
			w.note("sail", "%s: the %s lost %s men at sea" % [w._fname(a["faction"]), name, Words.men(gone)], {"faction": a["faction"], "to": v["to"], "army": a["id"]})
		w.move_army(a, v["to"])

func _turn_back(a: Dictionary) -> void:
	## The port it is bound for is no longer open: back to the port it has left, and when that is lost too, on to the nearest coast of our side.
	var f: String = a["faction"]
	var lost: String = a["voyage"]["to"]
	a.erase("voyage")
	if not w.allied(f, w.regions[a["region"]]["owner"]):
		var reach: Dictionary = sea.reach(f, a["region"])
		var best := ""
		var near := INF
		for z in reach:
			for id in sea.zones[z]["coast"]:
				if float(reach[z][0]) < near and w.allied(f, w.regions[id]["owner"]) and w.hostile_power_in(id, f) == 0.0:
					near = float(reach[z][0])
					best = id
		if best == "":
			total.send_home(a)
		else:
			var x: Dictionary = sea.way(f, a["region"], best)
			a["voyage"] = {"to": best, "left": int(x["weeks"]), "danger": x["danger"], "weeks": int(x["weeks"]), "zones": x["zones"].duplicate()}
	if not w.factions[f].get("ai", true):
		command.turned_back(a, lost)

func merge(army_id: String, into: String) -> bool:
	if not (w.armies.has(army_id) and w.armies.has(into)) or army_id == into:
		return false
	var a: Dictionary = w.armies[army_id]
	var b: Dictionary = w.armies[into]
	if a["faction"] != b["faction"] or a["region"] != b["region"] or a.has("voyage") or b.has("voyage"):
		return false
	var na := float(w.army_size(a))
	var nb := float(w.army_size(b))
	var people: int = Machines.men_of(a) + Machines.men_of(b)
	for k in a["units"]:
		if Machines.PER.has(k):
			Machines.add(b, k, int(Machines.of(a)[k]))
		else:
			b["units"][k] = int(b["units"].get(k, 0)) + int(a["units"][k])
	var t := maxf(1.0, na + nb)
	Machines.set_men(b, people)
	for key in ["org", "xp", "sup"]:
		if a.has(key) or b.has(key):
			b[key] = (float(a.get(key, 1.0)) * na + float(b.get(key, 1.0)) * nb) / t
	if int(a.get("glory", 0)) + int(b.get("glory", 0)) > 0:
		b["glory"] = int(a.get("glory", 0)) + int(b.get("glory", 0))
	var ga = nation.general_of(a)
	var gb = nation.general_of(b)
	if ga != null and (gb == null or int(ga["level"]) > int(gb["level"])):      # the better general leads them all
		if gb != null:
			gb["army"] = ""
		ga["army"] = into
		b["general"] = ga["id"]
	elif ga != null:
		ga["army"] = ""
	w.remove_army(army_id)
	return true

func movement() -> void:
	_voyages()
	var ids: Array = w.armies.keys()
	ids.sort()
	for id in ids:
		var a: Dictionary = w.armies[id]
		var to: String = a.get("move_to", "")
		a["move_to"] = ""
		if to == "" or to == a["region"]:
			continue
		if w.regions[to]["owner"] != a["faction"] and float(a["org"]) < MIN_ATTACK_ORG:
			continue    # too disorganised to attack; it stays and recovers
		a["from"] = a["region"]
		w.move_army(a, to)
		a["org"] = maxf(0.1, float(a["org"]) - MARCH_ORG)

# ------------------------------------------------------------------ battles

func contested_regions() -> Array:
	var out := []
	var by := {}
	for a in w.armies.values():
		if not a.has("voyage"):
			by.get_or_add(a["region"], {})[a["faction"]] = true
	for id in by:
		var fs: Array = by[id].keys()
		if fs.size() < 2:
			continue
		var fight := false
		for i in fs.size():
			for j in range(i + 1, fs.size()):
				if w.at_war(fs[i], fs[j]):
					fight = true
		if fight:
			out.append(id)
	out.sort()
	return out

func make_battle(region: String) -> Dictionary:
	## Defender = the side that stood in the region before this turn's moves; if none or several did,
	## the region's owner if present, else the first army found.
	var r: Dictionary = w.regions[region]
	var stayers := {}
	var present := {}
	for a in w.armies_in(region):
		present[a["faction"]] = true
		if not a.has("from"):
			stayers[a["faction"]] = true
	var defender := ""
	if stayers.size() == 1:
		defender = stayers.keys()[0]
	elif present.has(r["owner"]):
		defender = r["owner"]
	else:
		defender = w.armies_in(region)[0]["faction"]
	var attackers := []
	var defenders := []
	for a in w.armies_in(region):
		if w.allied(a["faction"], defender) and not w.at_war(a["faction"], defender):
			defenders.append(a["id"])
		elif w.at_war(a["faction"], defender):
			attackers.append(a["id"])
	var attacker: String = w.armies[attackers[0]]["faction"] if not attackers.is_empty() else ""
	var b := {"region": region, "turn": w.turn, "attacker": attacker, "defender": defender,
		"attackers": attackers, "defenders": defenders, "status": "new",
		"terrain": r["terrain"], "season": w.season_at(region), "dug": dug(region) if defender == r["owner"] else 0,
		# Forts and city blocks serve their owner only; a besieger holding out gets the ground alone.
		"fort": fort(region) if defender == r["owner"] else 0}
	offensives.tag_battle(b)     # operation, weather, attack factor
	field.tag_battle(b)          # the player's orders of the week
	return b

func side_power(ids: Array, attacking := false) -> float:
	var p := 0.0
	for id in ids:
		if w.armies.has(id):
			p += w.army_power(w.armies[id]) * nation.general_factor(w.armies[id], attacking)
	return p

func defence_factor(b: Dictionary) -> float:
	return cover(b["terrain"], int(b["fort"]))

static func cover(terrain: String, forts := 0) -> float:
	## What the ground and the works on it multiply the defence by: the battle, the staff's estimates, the AI and the home guard ask here.
	return float(TERRAIN_DEFENCE.get(terrain, 1.0)) * (1.0 + FORT_STEP * forts)

func fort(region: String) -> int:
	## Fortifications, city blocks and trenches of a region together.
	var r: Dictionary = w.regions[region]
	return int(r.get("fort", 0)) + (CITY_FORT if r.get("city", false) else 0) + dug(region)

func cover_at(region: String) -> float:
	return cover(w.regions[region]["terrain"], fort(region))

func guard_at(region: String) -> float:
	## The power an army needs against the home guard alone.
	return militia_power(region) * GUARD_EDGE

func season_factor(season: String) -> float:
	## What the season leaves of an attack.
	return WINTER_ATTACK if season == "winter" else 1.0

func resolve_auto(b: Dictionary) -> void:
	## Three rounds of Lanchester-style attrition with a little noise; sets the loss shares on the battle.
	var att := side_power(b["attackers"], true) * float(b.get("factor", 1.0)) * season_factor(b["season"])
	var def := side_power(b["defenders"]) * defence_factor(b) * float(b.get("def_mult", 1.0))
	var att0 := maxf(att, 0.001)
	var def0 := maxf(def, 0.001)
	# Against dug-in lines a turn is a grinding assault, not a decisive battle: one round, smaller losses.
	var dug_in: bool = int(b.get("dug", 0)) > 0
	for i in (1 if dug_in else 3):
		if att <= 0.0 or def <= 0.0:
			break
		var na: float = att - LOSS_RATE * def * w.rng.randf_range(0.8, 1.2)
		var nd: float = def - LOSS_RATE * att * w.rng.randf_range(0.8, 1.2)
		att = maxf(0.0, na)
		def = maxf(0.0, nd)
	# A beaten side breaks off and retreats before it is wiped out.
	var cap: float = MAX_BATTLE_LOSS * (0.5 if dug_in else 1.0)
	var waves: bool = b.get("waves", false)
	b["attacker_loss"] = clampf((1.0 - att / att0) * float(b.get("loss_mult", 1.0)), 0.0, maxf(cap, offensives.WAVE_LOSS_CAP) if waves else cap)
	b["defender_loss"] = clampf((1.0 - def / def0) * float(b.get("def_loss", 1.0)), 0.0, cap)
	# The side left with the larger share of its power holds the field.
	b["winner"] = b["attacker"] if (att / att0) > (def / def0) else b["defender"]
	b["status"] = "auto"

func apply_battle(b: Dictionary) -> void:
	## Apply loss shares (from auto-resolve or a tactical BattleResult) and retreat the loser.
	offensives.on_battle(b)
	if not w.factions.get(b["attacker"], {}).get("ai", true):     # the player has broken the silence
		total.wake(b["attacker"], b["defender"])
	for side in ["attacker", "defender"]:
		# Infantry waves (gc_offensive): the vehicles stay behind.
		machines.battle(b, side, clampf(float(b[side + "_loss"]) * Politics.mult(w.factions.get(b[side], {}), "losses", 0.5), 0.0, 1.0),
			side == "defender" or not b.get("waves", false))
		_shaken(b[side + "s"], float(b[side + "_loss"]))
	var loser_ids: Array = b["defenders"] if b["winner"] == b["attacker"] else b["attackers"]
	for id in loser_ids:
		if w.armies.has(id) and b.get("local", false):
			w.armies[id]["org"] = maxf(0.05, float(w.armies[id]["org"]) - LOCAL_SHAKEN)
		elif w.armies.has(id):
			_retreat(w.armies[id], b["region"])
	if b.get("local", false) and b["winner"] == b["attacker"]:
		w.regions[b["region"]]["dug_t"] = maxi(0, int(w.regions[b["region"]].get("dug_t", 0)) - DUG_EVERY)
	for id in b["attackers"] + b["defenders"]:
		if w.armies.has(id):
			w.armies[id]["xp"] = minf(1.0, float(w.armies[id]["xp"]) + 0.05)
	BattleState.shoot(w, b["attackers"] + b["defenders"], float(b.get("result", {}).get("seconds", -1.0)))
	BattleState.trophies(w, b)
	var r: Dictionary = w.regions[b["region"]]
	var loser: String = b["defender"] if b["winner"] == b["attacker"] else b["attacker"]
	nation.on_battle(b)
	w.note("battle", Tx.t("Battle of %s: %s beats %s") % [r["name"], _side_name(b["winner"]), _side_name(loser)],
		{"region": b["region"], "winner": b["winner"], "attacker_loss": b["attacker_loss"], "defender_loss": b["defender_loss"]})
	b["status"] = "done"

func _side_name(f: String) -> String:
	return str(w.factions.get(f, {}).get("name", f)) if f != "" else Words.pick("местные силы", "local forces")

func _apply_loss(ids: Array, share: float) -> void:
	## Losses outside a battle (strikes, sieges, incidents): a share of the men and of the machines.
	for id in ids:
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		var part := clampf(share * Politics.mult(w.factions.get(a["faction"], {}), "losses", 0.5), 0.0, 1.0)     # how the country spends its men
		for k in Machines.KINDS:
			if int(a["units"].get(k, 0)) > 0:
				machines.write_off([id], k, machines.wear(a["faction"], k, int(Machines.of(a)[k]) * part))
		var lost: int = machines.wear(a["faction"], "people", Machines.men_of(a) * part)
		machines.write_off_people([id], lost, roundi(lost * machines.HEALED))
	_shaken(ids, share)

func _shaken(ids: Array, share: float) -> void:
	## Order after losses; an army that has lost too many ceases to exist.
	for id in ids:
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		a["org"] = maxf(0.0, float(a["org"]) - 0.5 * clampf(share * Politics.mult(w.factions.get(a["faction"], {}), "losses", 0.5), 0.0, 1.0) - 0.1)
		if Machines.spent(a):
			w.note("destroyed", Tx.t("%s: the %s is destroyed in %s") % [w._fname(a["faction"]), command.title(a), w.regions[a["region"]]["name"]])
			dissolve(a)

func dissolve(a: Dictionary, surrendered := false) -> void:
	## The only end of an army: its general is free or lost, its men and machines are entered in the books, and it is off the map.
	nation.on_army_destroyed(a)
	machines.broken_army(a, surrendered)
	w.remove_army(a["id"])

func _retreat(a: Dictionary, region: String) -> void:
	## Back to where it came from if that is friendly, else any adjacent own region, else it surrenders.
	var options := []
	var from: String = a.get("from", "")
	if from != "" and from != region and w.regions[from]["owner"] == a["faction"]:
		options.append(from)
	for own in [true, false]:            # its own land first, then an ally's
		for n in w.regions[region]["neighbors"]:
			var o: String = w.regions[n]["owner"]
			if (o == a["faction"] if own else w.allied(a["faction"], o)) and not (n in options) and w.hostile_power_in(n, a["faction"]) == 0.0:
				options.append(n)
	if options.is_empty() and _evacuate(a, region):
		return
	if options.is_empty() and str(w.factions.get(a["faction"], {}).get("movement", "")) != "" and w.regions[region]["owner"] == a["faction"]:
		# A movement in its own last stronghold does not give up after one lost battle (FORMAT.md, rule 2).
		a["org"] = maxf(0.0, float(a["org"]) - 0.2)
		return
	if options.is_empty():
		var called: String = command.title(a)       # while it is still on the map: a new army gets its number here
		dissolve(a, true)
		w.note("surrender", Tx.t("%s: the %s surrenders in %s") % [w._fname(a["faction"]), called, w.regions[region]["name"]])
		return
	w.move_army(a, options[0])
	a["org"] = maxf(0.0, float(a["org"]) - 0.2)

const EVACUATED := 0.55           # men who get away by sea; everything heavy stays on the beach

func _evacuate(a: Dictionary, region: String) -> bool:
	## Dunkirk: an army with its back to the sea is taken off, when its side has ships there and a coast near enough.
	if sea.coasts(region).is_empty() or a["faction"] == "":
		return false
	var best := ""
	var near := INF
	for z in sea.coasts(region):
		if sea.danger(a["faction"], z) > 0.6:
			continue
		for x in [z] + sea.zones[z]["lanes"].keys():
			for id in sea.zones[x]["coast"]:
				if id != region and w.regions[id]["owner"] == a["faction"] and w.hostile_power_in(id, a["faction"]) == 0.0:
					var y: Dictionary = sea.way(a["faction"], region, id)
					if y["ok"] and float(y["danger"]) < 0.6 and y["zones"].size() + float(y["danger"]) < near:
						near = y["zones"].size() + float(y["danger"])
						best = id
	if best == "":
		return false
	for k in Machines.KINDS:
		machines.write_off([a["id"]], k, int(Machines.of(a).get(k, 0)))
	machines.write_off_people([a["id"]], roundi(Machines.men_of(a) * (1.0 - EVACUATED)))
	if not w.armies.has(a["id"]) or Machines.men_of(a) <= 0:
		return false
	a["org"] = 0.1
	w.move_army(a, best)
	w.note("sail", "%s: the %s is taken off by sea from %s to %s, without its heavy weapons" % [w._fname(a["faction"]), command.title(a), w.regions[region]["name"], w.regions[best]["name"]], {"faction": a["faction"], "army": a["id"], "to": best})
	return true

# ------------------------------------------------------------------ after battles

func dug(region: String) -> int:
	return mini(DUG_MAX, int(w.regions[region].get("dug_t", 0)) / DUG_EVERY)

func entrench() -> void:
	## Regions facing an enemy across the line dig in over the turns; quiet ones slowly fill their trenches.
	var fights := {"": false}
	for f in w.factions:
		fights[f] = not w.enemies_of(f).is_empty()
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		var o: String = r["owner"]
		var war: bool = fights.get(o, false)
		var front := false
		if war:
			for n in r["neighbors"]:
				if w.regions.has(n) and w.at_war(o, w.regions[n]["owner"]):
					front = true
					break
		var t := int(r.get("dug_t", 0))
		if front:
			r["dug_t"] = mini(t + 1, DUG_EVERY * DUG_MAX)
		elif war and t < DUG_EVERY * DUG_DEPTH:
			r["dug_t"] = t + 1
		elif t > DUG_EVERY * DUG_DEPTH or (t > 0 and not war):
			r["dug_t"] = t - 1

func militia_power(region: String) -> float:
	## Home guard of a faction-owned region (neutral land defends with garrison armies instead).
	var r: Dictionary = w.regions[region]
	if r["owner"] == "":
		return 0.0
	var home := CORE_MILITIA if r.get("core", "") == r["owner"] else 1.0
	if r.get("core", "") == r["owner"] and w.factions.has(r["owner"]) and w.factions[r["owner"]].has("war_support"):
		# A people that backs the war defends its homeland harder (up to x1.5 at full war support).
		home *= 1.0 + clampf((float(w.factions[r["owner"]]["war_support"]) - 50.0) / 100.0, 0.0, 0.5)
		home *= float(total.GUARD.get(r["owner"], 1.0))
	return (float(r["population"]) / w.span(region) * MILITIA_PER_POP * home * cover_at(region)) * (1.0 - POCKET_WEAK * mini(int(r.get("pocket_t", 0)), 4)) + _flanks(region)

func _flanks(region: String) -> float:
	## A district is not alone: the brigades next door cover it with fire and send a battalion. Cut off, it has nobody.
	if not w.regions[region].has("area"):
		return 0.0
	var p := 0.0
	for n in w.regions[region]["neighbors"]:
		for a in w.armies_in(n):
			if w.allied(a["faction"], w.regions[region]["owner"]):
				p += w.army_power(a)
	return p * FLANKS

const SWEEP := 4.0                # with this much more than the home guard a region falls in the week the troops march in

func capture() -> Array:
	## A region changes hands when only one faction's armies stand in it and they beat its home guard.
	var out := []
	var ids := []                    # only where somebody stands on land that is not his
	var seen := {}
	for a in w.armies.values():
		if not seen.has(a["region"]) and w.regions[a["region"]]["owner"] != a["faction"] and not a.has("voyage"):
			seen[a["region"]] = true
			ids.append(a["region"])
	ids.sort()
	for r in w.regions.values():
		if r.has("siege") and not w.armies.values().any(func(a): return w.regions[a["region"]] == r and a["faction"] == r["siege"] and not a.has("voyage")):
			r.erase("siege")
	for id in ids:
		var r: Dictionary = w.regions[id]
		var present := {}
		for a in w.armies_in(id):
			present[a["faction"]] = true
		# The owner or its allies still standing there keep it; otherwise the strongest enemy present takes it.
		var keep := false
		var f := ""
		var best := -1.0
		for pf in present:
			if w.allied(pf, r["owner"]) and r["owner"] != "":
				keep = true
			elif w.at_war(pf, r["owner"]) and pf != "":
				var pw: float = w.power_in(id, pf)
				if pw > best:
					best = pw
					f = pf
		var pfs: Array = present.keys()
		for i in pfs.size():
			for j in range(i + 1, pfs.size()):
				if w.at_war(pfs[i], pfs[j]):
					keep = true    # still contested between enemies: nobody takes it this turn
		if not keep and f != "":
			if f != r["owner"]:
				var guard := militia_power(id) if str(r.get("stormed", "")) != f else 0.0     # taken by storm in Defilade
				var att: float = w.power_in(id, f)
				if guard > 0.0:
					var share := clampf(LOSS_RATE * guard / maxf(att, 0.001), 0.0, 1.0)
					_apply_loss(w.armies_in(id, f).map(func(a): return a["id"]), share * 0.5)
					if att < guard * GUARD_EDGE:
						w.note("repelled", Tx.t("%s home guard holds %s") % [w._fname(r["owner"]), r["name"]], {"region": id})
						for a in w.armies_in(id, f):
							_retreat(a, id)
						r.erase("siege")
						continue
					# Unless the guard is swept aside, taking a region costs a siege: one turn, more where it is dug in.
					if att < guard * SWEEP:
						if r.get("siege", "") != f:
							r["siege"] = f
							r["siege_left"] = maxi(0, dug(id) / DUG_SIEGE - offensives.siege_cut(f, id))
							w.note("siege", Tx.t("%s besieges %s") % [w._fname(f), r["name"]], {"region": id})
							continue
						if int(r.get("siege_left", 0)) > 0:
							r["siege_left"] = int(r["siege_left"]) - 1
							continue
				r.erase("siege")
				r.erase("stormed")
				hand_over(id, f)
				out.append(id)
	for a in w.armies.values():
		a.erase("from")
	for r in w.regions.values():
		r.erase("stormed")
	# Turns without a capture make the AI bolder (see gc_ai.gd).
	var took := {}
	for id in out:
		took[w.regions[id]["owner"]] = true
	for f in w.factions:
		w.factions[f]["idle"] = 0 if took.has(f) else int(w.factions[f].get("idle", 0)) + 1
	return out

func hand_over(id: String, f: String) -> void:
	## The region is taken by force: its people, roads and depots suffer.
	var r: Dictionary = w.regions[id]
	var old: String = r["owner"]
	# Liberated land goes back to its own country when that country is on our side, also from exile.
	var taker: String = total.freed(id, f)
	nation.on_capture(id, old, taker)
	logistics.on_capture(id, taker)
	w.set_owner(id, taker)
	r["unrest"] = UNREST_TURNS
	w.note("capture", Tx.t("%s takes %s from %s%s") % [w._fname(f), r["name"], w._fname(old),
		(Tx.t(" and hands it back to ") + w._fname(taker)) if taker != f else ""], {"region": id, "from": old})

const WAKE := 3                   # districts an operation sweeps up around its target
const WAKE_POWER := 0.4           # ... when their home guard is weaker than this part of its force

func wake(target: String, f: String, enemy: String, power: float) -> Array:
	## A won operation carries on into the open country: undefended districts next to its target fall with it. Key towns never do,
	## they have to be taken one by one.
	var open := []
	if not w.regions[target].has("area"):
		return open
	for n in w.regions[target]["neighbors"]:
		var r: Dictionary = w.regions[n]
		if r["owner"] != enemy or not r.has("area") or w.hub(n) or w.hostile_power_in(n, f) > 0.0 or guard_at(n) > power * WAKE_POWER:
			continue
		var ours: int = r["neighbors"].filter(func(x): return w.allied(w.regions[x]["owner"], f)).size()
		open.append([-float(ours) / r["neighbors"].size(), n])
	open.sort()
	var out := []
	for x in open.slice(0, WAKE):
		hand_over(x[1], f)
		out.append(x[1])
	return out

func _pocket_of(region: String) -> Array:
	## The cut-off land the region is part of.
	var f: String = w.regions[region]["owner"]
	var out := [region]
	for id in out:
		for n in w.regions[id]["neighbors"]:
			if w.regions[n]["owner"] == f and not n in out:
				out.append(n)
	return out

func pockets() -> Array:
	## Surrounded districts: every week without supply the home guard is weaker; from POCKET_WEEKS on the place surrenders without
	## a storm when the troops inside are few and hungry. Returns the regions that changed hands.
	var out := []
	var ids: Array = w.regions.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = w.regions[id]
		if not r.has("area"):
			continue
		var f: String = r["owner"]
		if r["supplied"] or not w.factions.has(f) or str(w.factions[f].get("movement", "")) != "" or w.enemies_of(f).is_empty() \
				or w.land_in(_pocket_of(id)) > POCKET_LAND:
			r.erase("pocket_t")
			continue
		r["pocket_t"] = int(r.get("pocket_t", 0)) + 1
		if int(r["pocket_t"]) == 1:
			w.note("pocket", Words.pick("Город окружён, дороги к нему перерезаны: %s", "Surrounded, every road is cut: %s") % r["name"], {"region": id, "faction": f})
		if int(r["pocket_t"]) < POCKET_WEEKS:
			continue
		var taker := ""
		var ring := 0.0
		for e in w.enemies_of(f):
			var p := 0.0
			for n in r["neighbors"]:
				if w.regions[n]["owner"] == e or not w.armies_in(n, e).is_empty():
					p += w.power_in(n, e)
			p += w.power_in(id, e)
			if p > ring:
				ring = p
				taker = e
		var inside := 0.0
		for a in w.armies_in(id):
			if w.allied(a["faction"], f):
				inside += w.army_power(a) * (0.4 + 0.6 * float(a.get("sup", 1.0)))
		if taker == "" or inside > ring * POCKET_HOLD:
			continue
		for a in w.armies_in(id):
			if w.allied(a["faction"], f):
				dissolve(a, true)
		w.note("surrender", Words.pick("Окружённый гарнизон сложил оружие: %s", "The surrounded garrison has laid down its arms: %s") % r["name"], {"region": id, "faction": f})
		hand_over(id, taker)
		out.append(id)
	return out

const MOVEMENT_SUPPLY := 20.0       # a fighting movement's income per region it holds, on top of the land
const MOVEMENT_MANPOWER := 40.0
const MOVEMENT_MANPOWER_REGION := 20.0
const PARTISAN_CHANCE := 0.02      # per turn, an occupied region of a country still fighting rises against the occupier
const PARTISAN_ORG := 0.1           # ... and the occupier's armies there lose this much organisation
const OCCUPATION_UPKEEP := 2.0      # supply a turn for each such region held

func occupied_hostile(f: String) -> Array:
	## Regions f holds that belong to a living country at war with f: they cost upkeep and breed partisans.
	var out := []
	for id in w.regions_of(f):
		var c := str(w.regions[id].get("core", ""))
		if c != "" and c != f and total.living(c) and w.at_war(f, c):
			out.append(id)
	return out

func partisans() -> void:
	for f in w.factions:
		if not w.factions[f]["alive"]:
			continue
		for id in occupied_hostile(f):
			if w.rng.randf() < PARTISAN_CHANCE * w.size(id) and not logistics.guarded(id):
				logistics.break_way(id, 0.3)
				w.regions[id]["unrest"] = maxi(int(w.regions[id].get("unrest", 0)), 2)
				for a in w.armies_in(id, f):
					a["org"] = maxf(0.1, float(a["org"]) - PARTISAN_ORG)

func attrition() -> void:
	for id in w.regions:
		if int(w.regions[id].get("unrest", 0)) > 0:
			w.regions[id]["unrest"] = int(w.regions[id]["unrest"]) - 1
	update_supply()
	for a in w.armies.values():
		if a["faction"] == "" or a.has("voyage"):      # at sea it lives on what the ships carry
			continue
		var r: Dictionary = w.regions[a["region"]]
		var sup: float = logistics.feed(a)
		if logistics.army_level(a) > 0.0:
			replenish(a, REPLENISH if r["owner"] == a["faction"] else STRENGTH_RECOVERY)
			a["org"] = minf(1.0, float(a["org"]) + ORG_RECOVERY * (0.4 + 0.6 * sup) * (1.0 + nation.staff_bonus(a["faction"])) * clampf(w.edge(a["faction"], a["region"]), 0.7, 1.5))
		else:
			# In a pocket: the army lives on its own stores, then melts away. Poor roads make it
			# starve faster (infrastructure 3 = the base rate).
			var hungry: int = machines.wear(a["faction"], "hunger", Machines.establishment(a) * OUT_OF_SUPPLY_LOSS * (1.0 - sup) * (1.0 + 0.15 * (3 - int(r.get("infra", 3)))))
			machines.write_off_people([a["id"]], hungry)
			a["org"] = maxf(0.0, float(a["org"]) - 0.1 * (1.0 - sup))
	for id in w.armies.keys():
		if Machines.spent(w.armies[id]):
			w.note("destroyed", Tx.t("The %s has melted away without supply") % command.title(w.armies[id]))
			dissolve(w.armies[id])

func replenish(a: Dictionary, rate: float) -> int:
	## Replacements: up to `rate` of the establishment a turn, men and supplies out of the country's reserve. Returns the men who came.
	return machines.fill(a, ceili(rate * float(a.get("sup", 1.0)) * Machines.establishment(a) - 0.001))

func check_capitulation() -> void:
	## How a country falls and what comes after: gc_total.
	total.check()

func check_victory() -> void:
	if w.factions.size() > 2:
		_victory_world()
		return
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"]:
			continue
		if w.regions_of(f).is_empty():
			fd["alive"] = false
			w.note("defeat", Tx.t("%s has no land left") % w._fname(f))
		elif w.regions[fd["capital"]]["owner"] != f:
			# Capital lost: move it to the best remaining city, or the richest region.
			var best := ""
			var score := -1.0
			for id in w.regions_of(f):
				var s := float(w.regions[id]["industry"]) + (10.0 if w.regions[id]["city"] else 0.0)
				if s > score:
					score = s
					best = id
			w.note("capital", Tx.t("The capital of %s has fallen, and the government moves to %s") % [w._fname(f), w.regions[best]["name"]])
			fd["capital"] = best
			fd["capitals_lost"] = int(fd.get("capitals_lost", 0)) + 1
	var alive := []
	for f in w.factions:
		if w.factions[f]["alive"]:
			alive.append(f)
	if alive.size() == 1 and w.winner == "":
		w.winner = alive[0]
		w.note("victory", Tx.t("%s wins the war") % w._fname(alive[0]))
	# Surrender rule: a faction that holds under a quarter of its victory points after losing two capitals gives up.
	for f in alive:
		var fd: Dictionary = w.factions[f]
		if int(fd.get("capitals_lost", 0)) >= 2 and vp_share(f) < 0.25 and w.winner == "":
			fd["alive"] = false
			w.note("defeat", Tx.t("%s sues for peace") % w._fname(f))
			var rest := []
			for g in w.factions:
				if w.factions[g]["alive"]:
					rest.append(g)
			if rest.size() == 1:
				w.winner = rest[0]
				w.note("victory", Tx.t("%s wins the war") % w._fname(rest[0]))

func _victory_world() -> void:
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"]:
			continue
		if w.regions_of(f).is_empty():
			fd["alive"] = false
			fd["state"] = "exile" if w.alliance_of(f) != "" else "beaten"
			for a in w.armies_of(f):      # who stands on the land of friends fights on with them
				total._hand_army(a, total.leader(w.alliance_of(f)) if w.allied(f, w.regions[a["region"]]["owner"]) else "")
			w.note("defeat", Tx.t("%s is wiped off the map") % w._fname(f), {"faction": f})
		elif w.regions.has(fd["capital"]) and w.regions[fd["capital"]]["owner"] != f:
			var best := ""
			var score := -1.0
			for id in w.regions_of(f):
				var sc := float(w.regions[id]["industry"]) + (10.0 if w.regions[id].get("city", false) else 0.0)
				if sc > score:
					score = sc
					best = id
			w.note("capital", Tx.t("The capital of %s has fallen, and the government moves to %s") % [w._fname(f), w.regions[best]["name"]])
			fd["capital"] = best
			fd["capitals_lost"] = int(fd.get("capitals_lost", 0)) + 1
	check_capitulation()
	# Whoever is gone without a government in exile fights no more, not even against an exile.
	w.hush = true
	for k in w.wars.duplicate():
		var p: PackedStringArray = str(k).split("|")
		if [p[0], p[1]].any(func(f): return w.factions.has(f) and not w.factions[f]["alive"] and total.state(f) != "exile"):
			w.make_peace(p[0], p[1])
	w.hush = false

func vp_share(faction: String) -> float:
	var mine := 0.0
	var total := 0.0
	for id in w.regions:
		var v := float(w.regions[id].get("vp", 1))
		total += v
		if w.regions[id]["owner"] == faction:
			mine += v
	return mine / maxf(1.0, total)
