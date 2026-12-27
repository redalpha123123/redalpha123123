extends RefCounted
## Strikes beyond the line of contact: a country at war spends a charge and supply to hit enemy forces.
##   mid  (near the front):       the enemy's near rear, one or two regions from our land: heavy artillery and dive bombers.
##   deep (far behind the front): up to the aircraft's range: heavy bombers and long-range raids.
## The ids of the weapons (rockets, bomb, missile, shahed) are those of the clips and of the saves; only their names belong to 1939.
## Charges (guns with shells, squadrons with crews) come back with the country's industry. The enemy's guns, fighters and flak may stop a strike.
## Enemy armies in the region take losses; without armies the strike burns supplies and may cut the roads.
## Every strike writes a log entry of kind "strike" with what the map needs to pick its clip (clip_ids()).
## Own random generator, so strikes do not shift the dice of the rest of the simulation.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Airfields := preload("gc_airfields.gd")
const WEAPONS := {
	"rockets": {"tier": "mid", "name": "Heavy artillery fire", "supply": 35, "loss": 0.07, "stores": 50, "roads": 0.0, "stopped": 0.10, "guns": true},
	"bomb": {"tier": "mid", "name": "Dive-bombing raid", "supply": 50, "loss": 0.09, "stores": 60, "roads": 0.1, "stopped": 0.15},
	"missile": {"tier": "deep", "name": "Heavy bomber raid", "supply": 90, "loss": 0.11, "stores": 120, "roads": 0.35, "stopped": 0.25, "range": 9.0},
	"shahed": {"tier": "deep", "name": "Long-range raid", "supply": 40, "loss": 0.05, "stores": 60, "roads": 0.1, "stopped": 0.45, "range": 18.0},
}
const TIERS := {"mid": "Near the front", "deep": "Far behind the front"}
const MAX_CHARGES := {"mid": 4.0, "deep": 3.0}
const START_CHARGES := {"mid": 2.0, "deep": 1.0}
const INDUSTRY_PER_CHARGE := {"mid": 75.0, "deep": 130.0}   # industry that makes one charge a turn
const MAX_REFILL := {"mid": 1.5, "deep": 1.0}
const MIN_REFILL := 0.08
const CITY_DEFENCE := 0.12       # added chance to stop a strike over a city or the capital
const MID_REACH := 2             # regions from our land
const SCENES := ["column", "village"]
const EASTERN := ["SOV", "MNG", "CHI", "CCP", "SIK", "TIB"]   # shown with Eastern vehicles in the clips
# AI
const AI_CHANCE := {"mid": 0.5, "deep": 0.4}
const AI_RESERVE := 500.0        # supply the AI keeps for its armies

var w = null
var sim = null
var ai_enabled := true           # reports switch the AI's strikes off to compare
var rng := RandomNumberGenerator.new()
var _steps := {}                 # country -> [w.changes, _hops()]: the same until a region changes hands
var _round := {}                 # region -> [regions, their distances]: everything in the longest range, nearest first; the map does not move

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func _roll_seed(f: String, region: String) -> void:
	## Same campaign seed, turn and strike -> same result; the count tells repeated strikes apart.
	rng.seed = hash("%d|%d|%s|%s|%d" % [w.seed, w.turn, f, region, int(w.factions[f].get("strikes_done", 0))])

func armed(f: String) -> bool:
	## Countries have strike weapons, movements do not.
	return w.factions.has(f) and w.factions[f]["alive"] and str(w.factions[f].get("movement", "")) == ""

func charges(f: String) -> Dictionary:
	var fd: Dictionary = w.factions[f]
	if not fd.has("strikes"):
		fd["strikes"] = START_CHARGES.duplicate()
	return fd["strikes"]

func refill(f: String, tier: String) -> float:
	var ind := 0.0
	for id in w.regions_of(f):
		if w.regions[id].get("supplied", true):
			ind += float(w.regions[id].get("industry", 0))
	return clampf(ind / float(INDUSTRY_PER_CHARGE[tier]), MIN_REFILL, float(MAX_REFILL[tier])) * Airfields.factor(w, f)

# ------------------------------------------------------------------ targets

func _hops(f: String) -> Dictionary:
	## Regions around our land -> steps from it, up to MID_REACH. Several districts make one step. Asked for every weapon and region: kept.
	if _steps.has(f) and _steps[f][0] == w.changes:
		return _steps[f][1]
	var out := {}
	var far := {}
	var ring: Array = w.regions_of(f)
	for id in ring:
		out[id] = 0
		far[id] = 0.0
	while not ring.is_empty():
		var next := []
		for id in ring:
			for n in w.regions[id]["neighbors"]:
				if not w.regions.has(n) or int(out.get(n, 1)) == 0:
					continue
				var d: float = float(far[id]) + w.span(n)
				if ceili(d - 0.001) <= MID_REACH and d < float(far.get(n, INF)) - 0.0001:
					far[n] = d
					out[n] = ceili(d - 0.001)
					next.append(n)
		ring = next
	_steps[f] = [w.changes, out]
	return out

static func _degrees(a: Array, b: Array) -> float:
	## Map distance in degrees of latitude (1 = about 111 km).
	var k := cos(deg_to_rad((float(a[1]) + float(b[1])) * 0.5))
	var dx := absf(float(a[0]) - float(b[0]))
	return Vector2(minf(dx, 360.0 - dx) * k, float(a[1]) - float(b[1])).length()   # the short way round, also across the date line

func _in_range(f: String, region: String, reach: float) -> bool:
	return _nearest(f, region) <= reach

var _cells := {}                  # region -> the squares of the map within the longest range of it
var _lands := {}                  # country -> [w.changes, the squares where it has land, its regions]

static func _cell(p: Array) -> int:
	return floori(float(p[0]) / 8.0) * 1000 + floori(float(p[1]) / 5.0)

func _near(f: String, region: String) -> bool:
	## A quick no for the many targets nobody of f could ever fly to.
	if not _lands.has(f) or _lands[f][0] != w.changes:
		var mine := {}
		var ids := {}
		for id in w.regions_of(f):
			ids[id] = true
			var p = w.regions[id].get("lonlat")
			if p is Array:
				mine[_cell(p)] = true
		_lands[f] = [w.changes, mine, ids]
	var own: Dictionary = _lands[f][1]
	for x in _cells[region]:
		if own.has(x):
			return true
	return false

func _nearest(f: String, region: String) -> float:
	## How far our nearest land is, INF when nothing flies so far. Looks outwards from the target, so it finds our nearest field first.
	if not _round.has(region):
		var far := 0.0
		for k in WEAPONS:
			far = maxf(far, float(WEAPONS[k].get("range", 0.0)))
		var near := []
		var here = w.regions[region].get("lonlat")
		if here is Array:
			for id in w.regions:
				var p = w.regions[id].get("lonlat")
				if p is Array and absf(float(p[1]) - float(here[1])) <= far:
					var d := _degrees(p, here)
					if d <= far:
						near.append([d, id])
		near.sort()
		var squares := {}
		for x in near:
			squares[_cell(w.regions[x[1]]["lonlat"])] = true
		_cells[region] = squares.keys()
		_round[region] = [near.map(func(x): return x[1]), near.map(func(x): return x[0])]
	if not _near(f, region):
		return INF
	var own: Dictionary = _lands[f][2]
	var i := 0
	for id in _round[region][0]:
		if own.has(id):
			return _round[region][1][i]
		i += 1
	return INF

func enemy_armies(f: String, region: String) -> Array:
	return w.armies_in(region).filter(func(a): return a["faction"] != "" and w.at_war(f, a["faction"]))

func victim_of(f: String, region: String) -> String:
	## Whom a strike on the region hurts: its owner at war with us, else the enemy army standing there.
	var o: String = w.regions[region]["owner"]
	if o != "" and w.at_war(f, o):
		return o
	var here := enemy_armies(f, region)
	return str(here[0]["faction"]) if not here.is_empty() else ""

func can_strike(f: String, weapon: String, region: String, hops := {}) -> Dictionary:
	if not WEAPONS.has(weapon) or not w.regions.has(region) or not armed(f):
		return {"ok": false, "text": Tx.t("Unknown")}
	var d: Dictionary = WEAPONS[weapon]
	if victim_of(f, region) == "":
		return {"ok": false, "text": Tx.t("No enemy there")}
	if hops.is_empty():
		hops = _hops(f)
	var near: int = int(hops.get(region, 99))
	if d["tier"] == "mid" and near > MID_REACH:
		return {"ok": false, "text": Tx.t("Too far behind the front for guns and dive bombers")}
	if d["tier"] == "deep":
		if near <= 1:
			return {"ok": false, "text": Tx.t("Too close to the front for heavy bombers: use artillery or dive bombers")}
		if not _in_range(f, region, float(d["range"])):
			return {"ok": false, "text": Tx.t("Out of range")}
	if float(charges(f)[d["tier"]]) < 1.0:
		var wait := int(ceil((1.0 - float(charges(f)[d["tier"]])) / refill(f, d["tier"])))
		return {"ok": false, "text": Tx.one(Tx.t("The guns and dive bombers are ready again in %d weeks" if d["tier"] == "mid" else "The bombers are ready again in %d weeks") % wait)}
	if float(w.factions[f]["stock"]["supply"]) < float(d["supply"]):
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % float(d["supply"])}
	return {"ok": true, "text": Tx.t("supplies %d, %s") % [int(d["supply"]), Tx.t(outlook(weapon, region))]}

func outlook(weapon: String, region: String) -> String:
	## What the staff expects of the enemy's defence, in words.
	var x := stop_chance(weapon, region)
	if WEAPONS[weapon].get("guns", false):
		return "the enemy's guns hardly answer" if x < 0.2 else ("the enemy's guns may silence ours" if x < 0.45 else "the enemy's guns will probably silence ours")
	return "the sky is almost open" if x < 0.2 else ("may be driven off" if x < 0.45 else "will probably be driven off")

func stop_chance(weapon: String, region: String, prepared := true) -> float:
	## prepared: false when it is known that no operation gathers there.
	var r: Dictionary = w.regions[region]
	var guarded: bool = r.get("city", false) or (w.factions.has(r["owner"]) and w.factions[r["owner"]].get("capital", "") == region)
	return float(WEAPONS[weapon]["stopped"]) + (CITY_DEFENCE if guarded else 0.0) + (sim.offensives.cover_at(region) if prepared else 0.0) + sim.logistics.stop_bonus(region)

# ------------------------------------------------------------------ strike

func strike(f: String, weapon: String, region: String) -> Dictionary:
	## Returns {"ok", "text", "entry"}; entry is the log entry (kind "strike").
	var chk := can_strike(f, weapon, region)
	if not chk["ok"]:
		return {"ok": false, "text": chk["text"], "entry": {}}
	_roll_seed(f, region)
	var d: Dictionary = WEAPONS[weapon]
	var fd: Dictionary = w.factions[f]
	var victim := victim_of(f, region)
	charges(f)[d["tier"]] = float(charges(f)[d["tier"]]) - 1.0
	fd["stock"]["supply"] = float(fd["stock"]["supply"]) - float(d["supply"])
	fd["strikes_done"] = int(fd.get("strikes_done", 0)) + 1
	var r: Dictionary = w.regions[region]
	var scene: String = SCENES[rng.randi() % SCENES.size()]
	var e := {"faction": f, "target": victim, "region": region, "weapon": weapon, "tier": d["tier"], "scene": scene,
		"look": look_of(region), "side": "red" if victim in EASTERN else "blue", "stopped": false, "loss": 0.0}
	var head: String = Tx.t("%s %s on %s") % [_whose(f), Tx.t(str(d["name"])).to_lower(), r["name"]]
	var text := ""
	if rng.randf() < stop_chance(weapon, region):
		e["stopped"] = true
		text = Tx.t("the defenders' guns answered and silenced the battery" if d.get("guns", false) else "driven off by fighters and anti-aircraft guns")
	else:
		var power: float = rng.randf_range(0.7, 1.3) * sim.weather.effect(region, "strike")
		var here := enemy_armies(f, region)
		if not here.is_empty():
			# The strongest army of the region is the target.
			here.sort_custom(func(x, y): return w.army_power(x) > w.army_power(y))
			var a: Dictionary = here[0]
			e["target"] = a["faction"]
			e["side"] = "red" if a["faction"] in EASTERN else "blue"
			e["loss"] = float(d["loss"]) * power
			text = (Words.pick("накрыло колонну, %s: %s", "a column of %s troops is hit, %s") if scene == "column" else Words.pick("накрыло войска на постое в селе, %s: %s", "%s troops quartered in a village are hit, %s")) \
				% [_whose(a["faction"]), Words.pick("потери невелики" if float(e["loss"]) < 0.04 else ("потери тяжёлые" if float(e["loss"]) < 0.1 else "от неё мало что осталось"), "light losses" if float(e["loss"]) < 0.04 else ("heavy losses" if float(e["loss"]) < 0.1 else "very heavy losses"))]
			sim._apply_loss([a["id"]], float(e["loss"]))
		else:
			var st: Dictionary = w.factions[victim]["stock"]
			var burnt := minf(float(st["supply"]), float(d["stores"]) * power)
			st["supply"] = float(st["supply"]) - burnt
			e["burnt"] = burnt
			if d["tier"] == "deep" and sim.machines.strike_works(region):
				e["works"] = true
			text = (Tx.t("a supply column burns and %d supplies are lost") if scene == "column" else Tx.t("a depot in a village burns and %d supplies are lost")) % int(round(burnt))
		if rng.randf() < float(d["roads"]) and int(r.get("infra", 3)) > 1:
			r["infra"] = int(r.get("infra", 3)) - 1
			e["roads"] = true
			text += Tx.t(", roads and railways are cut")
		text += sim.logistics.on_strike(region, d, power, e.get("roads", false))   # traffic and front depots
		var prep: Dictionary = sim.offensives.on_strike(f, region, d, power)   # an operation prepared there
		e["set_back"] = prep["set_back"]
		text += str(prep["text"])
	if e.has("works"):
		text += Tx.one(Words.pick(". Завод встал, недель простоя: %d", ". The factory stands still for %d weeks") % sim.machines.STRUCK)
	sim.roads_changed()
	w.note("strike", "%s: %s" % [head, text], e)
	return {"ok": true, "text": text, "entry": w.log[-1]}

func _whose(f: String) -> String:
	## "French", or the bare name of a side that has no adjective.
	return str(w.factions.get(f, {}).get("adjective", w._fname(f)))

func look_of(region: String) -> String:
	if str(w.regions[region].get("terrain", "")) == "desert":
		return "desert"
	return "winter" if w.season() == "winter" else "summer"

static func clip_ids(e: Dictionary) -> Array:
	## Clip names for a strike entry, best match first: the exact one, the other side's, the other scene, other seasons.
	var sides := [str(e.get("side", "red")), "blue" if str(e.get("side", "red")) == "red" else "red"]
	var scenes := [str(e.get("scene", "column")), "village" if str(e.get("scene", "column")) == "column" else "column"]
	var looks := [str(e.get("look", "summer"))]
	for l in ["summer", "winter", "desert"]:
		if not (l in looks):
			looks.append(l)
	var out := []
	for l in looks:
		for sc in scenes:
			for sd in sides:
				out.append("%s_%s_%s_%s" % [l, str(e.get("weapon", "missile")), sc, sd])
	return out

# ------------------------------------------------------------------ AI and turn

func _held_by_foes(f: String) -> Dictionary:
	## Every region an enemy owns or stands in -> his armies there.
	var out := {}
	for e in w._foes_of(f):
		for id in w.regions_of(e):
			if not out.has(id):
				out[id] = []
		for a in w.armies_of(e):
			out.get_or_add(a["region"], []).append(a)
	return out

func options(f: String, tier: String, most := 0) -> Array:
	## [[weapon, region, worth]] the country could launch now, best target first, the best `most` of them (0: all). Every AI country at war asks
	## this: what holds for all targets (a charge, the supplies) comes first, then the places where an enemy is, then the reach, and only then
	## what a target is worth.
	var out := []
	var stock := float(w.factions[f]["stock"]["supply"])
	var ready := WEAPONS.keys().filter(func(k): return WEAPONS[k]["tier"] == tier and stock >= float(WEAPONS[k]["supply"]))
	if ready.is_empty() or not armed(f) or float(charges(f)[tier]) < 1.0:
		return out
	var hops := _hops(f)
	var held := _held_by_foes(f)
	if not _choosing:
		_gates = {}
	var covered := {}                # staging areas and depots with guns against aircraft, or known to us
	for op in w.offensives:
		covered[op["staging"]] = true
		covered[op["depot"]] = true
	for id in (hops if tier == "mid" else held):
		if not held.has(id) or (tier == "deep" and int(hops.get(id, 99)) <= 1):
			continue
		var near := -1.0                 # how far our land is: the slowest question, asked last
		var worth := 0.0
		for a in held[id]:
			worth = maxf(worth, _power(a))
		worth += 0.5 * float(w.regions[id].get("industry", 0))
		worth += sim.logistics.strike_worth(f, id, _gates)      # the troops fed through this region
		var prepared: bool = covered.has(id)
		if prepared:
			var known: float = sim.offensives.strike_worth(f, id)
			if known > 1.0:
				worth = (worth + 15.0) * known   # preparations we have uncovered come first
		for k in ready:
			var value: float = worth * float(WEAPONS[k]["loss"]) * (1.0 - stop_chance(k, id, prepared))
			var full: bool = most > 0 and out.size() >= most
			if full and value < out[-1][2]:
				continue
			var x := [k, id, value]
			if full and not _better(x, out[-1]):
				continue
			if tier == "deep":
				if near < 0.0:
					near = _nearest(f, id)
				if near > float(WEAPONS[k]["range"]):
					continue
			if full:
				out[-1] = x
			else:
				out.append(x)
			if most > 0:             # a short list stays sorted by itself
				var i := out.size() - 1
				while i > 0 and _better(x, out[i - 1]):
					out[i] = out[i - 1]
					i -= 1
				out[i] = x
	if most <= 0:
		out.sort_custom(_better)
	return out

static func _better(x: Array, y: Array) -> bool:
	return x[2] > y[2] if x[2] != y[2] else str(x[1]) + str(x[0]) < str(y[1]) + str(y[0])

# While the computer's countries choose their targets one after the other, no region changes hands: what they all ask for is kept.
var _powers := {}                 # army -> its power, forgotten when it is hit
var _gates := {}                  # country -> where the aid for it comes in
var _choosing := false

func _power(a: Dictionary) -> float:
	if not _choosing:
		return w.army_power(a)
	if not _powers.has(a["id"]):
		_powers[a["id"]] = w.army_power(a)
	return _powers[a["id"]]

func ai_turn() -> void:
	## AI countries at war strike the enemy's largest groupings.
	if not ai_enabled:
		return
	var ids: Array = w.factions.keys()
	ids.sort()
	_powers = {}
	_gates = {}
	_choosing = true
	for f in ids:
		var fd: Dictionary = w.factions[f]
		if not fd.get("ai", true) or not armed(f) or w.enemies_of(f).is_empty():
			continue
		for tier in ["mid", "deep"]:
			if float(fd["stock"]["supply"]) < AI_RESERVE or float(charges(f)[tier]) < 1.0:
				continue
			_roll_seed(f, tier)
			if rng.randf() >= maxf(float(AI_CHANCE[tier]), sim.offensives.strike_focus(f)):
				continue
			var opts := options(f, tier, 4)
			if not opts.is_empty():
				var o: Array = opts[rng.randi() % opts.size()]
				for a in w.armies_in(o[1]):
					_powers.erase(a["id"])
				strike(f, o[0], o[1])
	_choosing = false

func end_turn() -> void:
	for f in w.factions:
		if not armed(f):
			continue
		var c := charges(f)
		for tier in MAX_CHARGES:
			c[tier] = minf(float(MAX_CHARGES[tier]), float(c[tier]) + refill(f, tier))
