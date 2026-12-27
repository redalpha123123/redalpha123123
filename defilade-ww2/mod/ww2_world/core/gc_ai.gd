extends RefCounted
## Strategic AI without an LLM: scores threats and targets on the region graph and turns them into
## the same orders a player gives (see gc_sim.gd). Deterministic for a given world and seed.

const ATTACK_RATIO := 1.3       # attack only with this much more power than the defence
const HOLD_RATIO := 0.8         # stay put when local power is under this share of the threat
const NEUTRAL_WEIGHT := 0.6     # neutral land is worth less than enemy land
const PEACE_UPKEEP := 0.3
const CROWD := 25.0              # troops the roads cannot feed: go to another part of the front
const DEFENDER_DEPTH := 1        # a defender pushes at most this many regions past its own homeland
const ADVISER_KEEPS := 2000.0
const WAR_UPKEEP := 0.7
const SPEND_SHARE := 0.7        # share of supply stock spent per turn on recruits

## Doctrine: unit mix bought per "package", by faction id (others use DEFAULT).
const DOCTRINE := {
	"WEST": {"rifles": 3, "mg": 1, "at": 1, "ifv": 1, "tank": 1},
	"EAST": {"rifles": 4, "mg": 1, "mortar": 1, "artillery": 1, "tank": 1},
}
const DEFAULT := {"rifles": 3, "mg": 1, "at": 1}
## When men are short and supply is plenty, armour and guns buy more power per man.
const HEAVY := {"rifles": 2, "ifv": 1, "tank": 1, "artillery": 1}
const HEAVY_FROM := 2500.0     # ... only out of a large unspent stock

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func orders_for(faction: String) -> Array:
	if not w.factions.has(faction) or not w.factions[faction]["alive"]:
		return []
	var out := []
	choose_posture(faction)
	sim.nation.ai_build(faction)
	out.append_array(recruit_orders(faction))
	out.append_array(move_orders(faction))
	# A movement only advances into the regions it claims (crisis2027/FORMAT.md, rule 1).
	if w.factions[faction].has("claims"):
		var claims: Array = w.factions[faction]["claims"]
		out = out.filter(func(o): return o["kind"] != "move" or w.regions[o["to"]]["owner"] == faction or o["to"] in claims)
	return out

# ------------------------------------------------------------------ evaluation

func threat_at(region: String, faction: String) -> float:
	return w.threat_at(region, faction)

func defence_at(region: String, faction: String) -> float:
	## The ground and the works count as in the battle itself, all but the trenches: the AI does not reckon with them, and the
	## balance is measured on that (docs/design/18-one-truth.md).
	return w.hostile_power_in(region, faction) * sim.cover(w.regions[region]["terrain"], sim.fort(region) - sim.dug(region)) + (0.0 if w.regions[region]["owner"] == faction else sim.militia_power(region))

var _depth_cache := {}

func _depth(faction: String) -> Dictionary:
	## Steps from the faction's homeland (core regions) to every region, cached per turn.
	var key := "%s@%d" % [faction, w.turn]
	if _depth_cache.has(key):
		return _depth_cache[key]
	if _depth_cache.size() > 200:
		_depth_cache.clear()
	var d := {}
	var q := []
	for id in w.regions:
		if w.regions[id].get("core", "") == faction:
			d[id] = 0
			q.append(id)
	var i := 0
	while i < q.size():
		var cur: String = q[i]
		i += 1
		for n in w.regions[cur]["neighbors"]:
			if not d.has(n):
				d[n] = int(d[cur]) + 1
				q.append(n)
	_depth_cache[key] = d
	return d

func target_value(region: String, faction: String) -> float:
	var r: Dictionary = w.regions[region]
	var v: float = (float(r.get("vp", 1)) * 3.0 + float(r["industry"])) / w.span(region) * (1.0 if w.hub(region) else 0.7)
	for f in w.factions:
		if w.at_war(f, faction) and w.factions[f]["capital"] == region:
			v += 15.0
	if r["owner"] == "":
		v *= NEUTRAL_WEIGHT
	# A country that was attacked fights for its own land: deep into the attacker's homeland it does not go.
	var o: String = r["owner"]
	if o != "" and o != faction and r.get("core", "") != faction and not w.aggressor(faction, o):
		var d: int = _depth(faction).get(region, 99)
		if d > DEFENDER_DEPTH:
			return 0.0
	# Cutting enemy supply: regions whose loss would split the enemy are worth more.
	if r["owner"] != "" and r["owner"] != faction:
		var links := 0
		for n in r["neighbors"]:
			if w.regions[n]["owner"] == r["owner"]:
				links += 1
		if not r.has("area"):
			v += 1.5 * links
		else:
			# A district next door that would keep one road, or none, is about to be surrounded.
			for n in r["neighbors"]:
				if w.regions[n]["owner"] == r["owner"] and w.regions[n].has("area"):
					var left: int = w.regions[n]["neighbors"].filter(func(x): return x != region and w.regions[x]["owner"] == r["owner"]).size()
					v += 4.0 if left == 0 else (1.5 if left == 1 else 0.0)
	return v

# ------------------------------------------------------------------ recruiting

func choose_posture(faction: String) -> void:
	## Economy switch: war economy while the people back the war, mobilised when they waver, peace otherwise.
	var nat = sim.nation
	if not nat.active(faction) or not nat.can_change_posture(faction):
		return
	var fd: Dictionary = w.factions[faction]
	var want := "peace"
	if not w.enemies_of(faction).is_empty():
		want = "war" if float(fd["war_support"]) >= 40.0 else "mobilised"
	elif float(fd["war_support"]) >= 50.0 and sim.diplomacy != null and sim.diplomacy.has_target(faction):
		want = "mobilised"   # getting ready for a war of choice (gc_diplomacy)
	if want != fd["posture"]:
		nat.set_posture(faction, want)

func recruit_orders(faction: String) -> Array:
	var st: Dictionary = w.factions[faction]["stock"]
	# Peacetime: a country without enemies keeps its army's upkeep within PEACE_UPKEEP of its income.
	if sim.nation.active(faction) and w.enemies_of(faction).is_empty():
		if sim.upkeep(faction) > PEACE_UPKEEP * float(sim.income(faction)["supply"]):
			return []
	# The player's staff leaves supplies for battles, operations and strikes, and raises no army the country cannot feed.
	var kept := 0.0
	if not w.factions[faction].get("ai", true) and not w.enemies_of(faction).is_empty():
		kept = ADVISER_KEEPS
		if sim.upkeep(faction) > WAR_UPKEEP * (sim.week_supply(faction) + float(w.factions[faction].get("aid_last", 0.0))):
			return []
	var budget := maxf(0.0, float(st["supply"]) - kept) * SPEND_SHARE
	var manpower := float(st["manpower"])
	# The package that buys the most power with this supply and these men.
	var pack: Dictionary = {}
	var n := 0
	var best_power := 0.0
	var packs := [DOCTRINE.get(faction, DEFAULT)]
	if float(st["supply"]) > HEAVY_FROM and not sim.nation.active(faction):      # countries get their machines every week (gc_machines)
		packs.append(HEAVY)
	for p in packs:
		var c: Dictionary = sim.cost_of(p)
		if c["supply"] <= 0.0:
			continue
		var k := int(minf(floor(budget / c["supply"]), floor(manpower / maxf(1.0, c["manpower"]))))
		var pw := 0.0
		for u in p:
			pw += float(w.units[u]["power"]) * int(p[u]) * k
		if pw > best_power:
			best_power = pw
			pack = p
			n = k
	if n <= 0:
		return []
	# Where: the supplied own region with the worst threat-to-power balance, else the capital.
	var best := ""
	var worst := -INF
	for id in w.regions_of(faction):
		if not w.regions[id]["supplied"]:
			continue
		var gap: float = threat_at(id, faction) - w.power_in(id, faction)
		if w.is_frontier(id, faction):
			gap += 1.0
		if gap > worst:
			worst = gap
			best = id
	if best == "":
		best = w.factions[faction]["capital"]
	var counts := {}
	for k in pack:
		counts[k] = int(pack[k]) * n
	return [{"kind": "recruit", "faction": faction, "region": best, "units": counts}]

# ------------------------------------------------------------------ moving

func move_orders(faction: String) -> Array:
	## Pooled attacks first (several armies next to one target strike together), then holding and rallying.
	var out := []
	var free: Array = []
	for a in w.armies_of(faction):
		# Armies standing in land they do not own yet are taking it: they stay.
		if w.regions[a["region"]]["owner"] == faction and sim.offensives.op_of_army(a["id"]).is_empty():
			free.append(a)
	free.sort_custom(func(a, b): return w.army_power(a) > w.army_power(b))
	var idle := int(w.factions[faction].get("idle", 0))
	var ratio := maxf(1.0, ATTACK_RATIO - 0.05 * mini(idle, 6))   # stalled fronts make the AI bolder
	var cap: String = w.factions[faction]["capital"]
	var skip := {}
	var may_plan: bool = sim.nation.active(faction) and sim.offensives.can_start(faction)
	if sim.nation.active(faction):
		ratio = maxf(1.0, ratio - ATTACK_RATIO + float(sim.offensives.doctrine(faction)["ratio"]))
	while true:
		var best := ""
		var best_score := 0.0
		var best_group := []
		var targets := {}
		for a in free:
			for n in w.regions[a["region"]]["neighbors"]:
				if w.at_war(faction, w.regions[n]["owner"]) or w.hostile_power_in(n, faction) > 0.0:
					targets[n] = true
		var keys: Array = targets.keys()
		keys.sort()
		for t in keys:
			if skip.has(t):
				continue
			var need: float = defence_at(t, faction) * ratio
			var group := []
			var have := 0.0
			for a in free:
				if not (t in w.regions[a["region"]]["neighbors"]):
					continue
				if float(a["org"]) < sim.MIN_ATTACK_ORG and w.regions[t]["owner"] != faction:
					continue
				if a["region"] == cap and threat_at(cap, faction) > 0.0 and w.armies_in(cap, faction).size() <= 1:
					continue    # never strip a threatened capital bare
				group.append(a)
				have += w.army_power(a)
				if have >= maxf(need * 1.15, 0.5):
					break
			if group.is_empty() or have < need:
				continue
			var score: float = target_value(t, faction) * minf(2.0, have / maxf(need, 0.5))
			if score > best_score:
				best_score = score
				best = t
				best_group = group
		if best == "":
			break
		var strength := 0.0
		for a in best_group:
			strength += w.army_power(a)
		if sim.offensives.needs_plan(faction, best, strength, defence_at(best, faction)):
			# A state's defended land: weeks of preparation first (gc_offensive), one new operation a week.
			skip[best] = true
			if may_plan and sim.offensives.op_on(faction, best).is_empty():
				may_plan = false
				out.append(sim.offensives.ai_plan(faction, best, best_group.map(func(a): return a["id"])))
				for a in best_group:
					free.erase(a)
			continue
		for a in best_group:
			out.append({"kind": "move", "army": a["id"], "to": best})
			free.erase(a)
	for a in free:
		var here: String = a["region"]
		var threat := threat_at(here, faction)
		if w.regions[here]["owner"] == faction and threat > 0.0 and w.power_in(here, faction) - w.army_power(a) < threat * HOLD_RATIO:
			continue
		var ways: Dictionary = w.roads(here, faction)
		var goal := _rally_point(faction, here, ways)
		if goal != "" and goal != here:
			var step: String = w.week_march(here, goal, faction, ways)
			if step != here and w.regions[step]["owner"] == faction and w.hostile_power_in(step, faction) == 0.0:
				out.append({"kind": "move", "army": a["id"], "to": step})
	return out

func _rally_point(faction: String, from: String, ways: Dictionary) -> String:
	var best := ""
	var best_score := -INF
	for id in w.regions_of(faction):
		if not w.is_frontier(id, faction):
			continue
		var gap: float = threat_at(id, faction) - w.power_in(id, faction) + 0.5 * sim.offensives.alarm(faction, id)
		# Also pull toward valuable targets beyond the frontier.
		var lure := 0.0
		for n in w.regions[id]["neighbors"]:
			if w.at_war(faction, w.regions[n]["owner"]):
				lure = maxf(lure, target_value(n, faction) - defence_at(n, faction) * 0.5)
		if not ways.has(id):
			continue
		var d := float(ways[id][0])
		var score: float = gap * 2.0 + lure - 2.0 * d - CROWD * sim.logistics.crowding(id)
		if score > best_score:
			best_score = score
			best = id
	return best
