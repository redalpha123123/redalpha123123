extends RefCounted
## What the player has behind him in a battle: Defilade's own panel of men, machines and strikes, filled from the map and paid back to it.
##   of(world, battle, player)     {supply, strikes, behind {rifles: squads ..., tank: machines ...}} before the battle
##   left(behind, used)            what is still to be called; used: the ids of Defilade's units (Assets/Campaign/book/units.json) called or in training
##   spend(world, battle, player, result)   the battle is over: supplies and strikes leave the stores, the called ones join those who fought
## Nobody comes from nowhere: the called ones are squads and machines of the armies that fight here, then men of the country's reserve ("fresh")
## and machines of its depot and of the armies next door. A battle with a purse has the economy and the
## reserve of Defilade on (gc_mission.gd); raids and ambushes have none, they are a party far from everybody.

const State := preload("gc_battle_state.gd")
const Machines := preload("gc_machines.gd")
const POINTS := 30.0          # points of Defilade for one supply of the map: 9000 points are 300 supplies
const MOST := 9000.0          # the purse of Defilade's own front battles
const STRIKE_SUPPLY := 50     # what a strike costs on the map (gc_strikes.gd, the guided bomb)
const MOST_STRIKES := 5
const FRESH := 40             # men of the field the country's reserve can send into one battle, at most half of the reserve
const ROOM := 200            # an army of this size is the largest choice in Defilade's own lobby ...
const FIELD := 450           # ... and this is the most it lets both sides together put on one map (army_cap.gd, MAP_MOST)
const SPARE := 60            # there is always room for this much more than what stood there at the start
const LENT := 4               # machines of a kind (on the field) from the depot and the armies next door

## Defilade's unit -> what it takes from the army, in squads and machines of the field. Riders of an IFV are a rifle squad of ours.
const TAKES := {
	"rifles": {"rifles": 1}, "engineers": {"rifles": 1}, "support": {"rifles": 1}, "mg": {"mg": 1}, "at": {"at": 1}, "atgm": {"at": 1}, "manpads": {"at": 1},
	"recon": {"recon": 1}, "snipers": {"recon": 1}, "mortar": {"mortar": 1}, "tanks": {"tank": 1}, "ifv": {"ifv": 1, "rifles": 1},
	"artillery": {"artillery": 2}, "grad": {"artillery": 2},
	"ammo_truck": {}, "digger": {}}         # no arm of the map: they cost supplies only
static func of(w, b: Dictionary, player: String, road := Callable()) -> Dictionary:
	## road(army) -> 0 when it is cut off (gc_logistics.army_level): then nobody comes from outside.
	if b.has("sortie") or not b.has("order") or not w.factions.has(player):
		return {}
	var ids := _ours(b, player)
	var have := State.available(w, ids)
	var sent: Dictionary = b["order"].get("force", {}).get("player", {})
	var behind := {}
	for k in have:
		if int(have[k]) > int(sent.get(k, 0)):
			behind[k] = int(have[k]) - int(sent.get(k, 0))
	var here: Array = ids.filter(func(id): return w.armies.has(id))
	if not here.is_empty() and (not road.is_valid() or here.any(func(id): return float(road.call(w.armies[id])) > 0.0)):
		var fresh := mini(FRESH, int(float(w.factions[player]["stock"].get("manpower", 0.0)) * 0.5) / int(Machines.SCALE["people"]))
		if fresh > 0:
			behind["fresh"] = fresh
		for k in Machines.KINDS:
			var more := 0
			for x in _lenders(w, b, player, k):
				more += int(x[1]) / int(Machines.SCALE[k])
			if more > 0:
				behind[k] = int(behind.get(k, 0)) + mini(more, LENT)
	var stock := maxf(0.0, float(w.factions[player]["stock"]["supply"]))
	var n := 0
	if str(w.factions[player].get("movement", "")) == "":
		var has: Dictionary = w.factions[player].get("strikes", {"mid": 2.0, "deep": 1.0})
		n = clampi(mini(int(float(has.get("mid", 0.0))) + int(float(has.get("deep", 0.0))), int(stock / STRIKE_SUPPLY)), 0, MOST_STRIKES)
	var points := floorf(minf(MOST, (stock - n * STRIKE_SUPPLY) * POINTS))
	return {"supply": points, "strikes": n, "behind": behind}

static func _lenders(w, b: Dictionary, player: String, kind: String) -> Array:
	## [[army id or "" for the depot, machines of the map it can send]]: the depot, then half of what the free armies next door have.
	var out := []
	var depot := int(w.factions[player].get("park", {}).get("depot", {}).get(kind, 0))
	if depot > 0:
		out.append(["", depot])
	var busy := {}
	for x in w.pending_battles:
		for id in x["attackers"] + x["defenders"]:
			busy[id] = true
	var near := {}
	for id in _ours(b, player):
		if w.armies.has(id) and w.regions.has(w.armies[id]["region"]):
			near[w.armies[id]["region"]] = true
			for r in w.regions[w.armies[id]["region"]]["neighbors"]:
				near[r] = true
	for id in w.armies:
		var a: Dictionary = w.armies[id]
		if a["faction"] == player and near.has(a["region"]) and not busy.has(id) and int(Machines.of(a).get(kind, 0)) / 2 >= int(Machines.SCALE[kind]):
			out.append([id, int(Machines.of(a)[kind]) / 2])
	return out

static func _ours(b: Dictionary, player: String) -> Array:
	return b["attackers"] if b["attacker"] == player else b["defenders"]

static func room(ours: int, theirs: int) -> int:
	## How big our army may grow in this battle. Defilade counts 75 and closes the purchase; our attacks begin with 120.
	return maxi(ours, mini(maxi(ROOM, ours + SPARE), FIELD - theirs))

static func left(behind: Dictionary, used: Array) -> Dictionary:
	var out := behind.duplicate()
	for id in used:
		for k in TAKES.get(id, {}):
			out[k] = int(out.get(k, 0)) - int(TAKES[id][k])
	# Squads the armies here do not have come from the men in reserve.
	for k in State.SQUAD:
		if int(out.get(k, 0)) < 0:
			out["fresh"] = int(out.get("fresh", 0)) + int(out[k]) * int(State.SQUAD[k])
			out[k] = 0
	return out

static func can(rest: Dictionary, id: String) -> bool:
	return TAKES.has(id) and not left(rest, [id]).values().any(func(n): return int(n) < 0)

static func force_of(ids: Array) -> Dictionary:
	## {rifles: 2, ifv: 2 ...} of the units called.
	var out := {}
	for id in ids:
		for k in TAKES.get(id, {}):
			out[k] = int(out.get(k, 0)) + int(TAKES[id][k])
	return out

static func men_of(rest: Dictionary, crews: Dictionary) -> int:
	## The number Defilade shows as MEN: the foot still behind us and the crews of the machines.
	var n := State.men_in(rest) + int(rest.get("fresh", 0))
	for k in crews:
		n += maxi(0, int(rest.get(k, 0))) * int(crews[k])
	return maxi(0, n)

static func spend(w, b: Dictionary, player: String, result: Dictionary) -> void:
	## result["called"]: ids of the units that came on the field; result["points"]: points spent; result["strikes"]: strikes flown.
	var points := maxf(0.0, float(result.get("points", 0.0)))
	var flown := maxi(0, int(result.get("strikes", 0)))
	if w.factions.has(player) and (points > 0.0 or flown > 0):
		var fd: Dictionary = w.factions[player]
		var cost := ceili(points / POINTS) + flown * STRIKE_SUPPLY
		fd["stock"]["supply"] = maxf(0.0, float(fd["stock"]["supply"]) - cost)
		b["spent"] = {"supply": cost, "strikes": flown}
		if flown > 0:
			var has: Dictionary = fd.get_or_add("strikes", {"mid": 2.0, "deep": 1.0})
			var near := mini(flown, int(float(has.get("mid", 0.0))))
			has["mid"] = float(has.get("mid", 0.0)) - near
			has["deep"] = maxf(0.0, float(has.get("deep", 0.0)) - (flown - near))
	var more := force_of(result.get("called", []))
	if more.is_empty() or not b.has("order") or not b["order"].has("force"):
		return
	var order: Dictionary = b["order"]
	var who: Dictionary = order["force"]["player"].duplicate()
	for k in more:
		who[k] = int(who.get(k, 0)) + int(more[k])
	_bring(w, b, player, more, order["force"]["player"])
	order["force"]["player"] = who
	order["men"]["player"] = State.men_in(who)
	order["battle"]["player"] = State.in_battle(w, _ours(b, player), who)

static func _bring(w, b: Dictionary, player: String, more: Dictionary, sent: Dictionary) -> void:
	## Whoever was called and is not of the armies here joins one of them: men out of the reserve, machines out of the depot or from next door.
	var here: Array = _ours(b, player).filter(func(id): return w.armies.has(id))
	if here.is_empty():
		return
	var to: Dictionary = w.armies[here[0]]
	var have := State.available(w, here)
	var fd: Dictionary = w.factions[player]
	for k in more:
		var short := int(more[k]) - maxi(0, int(have.get(k, 0)) - int(sent.get(k, 0)))
		if short <= 0:
			continue
		if State.SQUAD.has(k):
			var n := mini(short * Machines.men_in(k), int(float(fd["stock"].get("manpower", 0.0))))
			fd["stock"]["manpower"] = float(fd["stock"]["manpower"]) - n
			if fd.has("park") and fd["park"].has("now"):
				fd["park"]["now"]["men_new"] = float(fd["park"]["now"].get("men_new", 0.0)) + n
			Machines._join(to, n)
			continue
		var need := short * int(Machines.SCALE[k])
		for x in _lenders(w, b, player, k):
			var n := mini(need, int(x[1]))
			if x[0] == "":
				fd["park"]["depot"][k] = int(fd["park"]["depot"][k]) - n
				fd["park"]["now"][k + "_issued"] = float(fd["park"]["now"].get(k + "_issued", 0.0)) + n
			else:
				Machines.add(w.armies[x[0]], k, -n)
			Machines.add(to, k, n)
			need -= n
