extends RefCounted
## Strikes beyond the line of contact: a country at war spends a charge and supply to hit enemy forces.
##   mid  (middle strike): the enemy's near rear, one or two regions from our land: guided bombs and rockets.
##   deep (deep strike):   far behind the front, up to the weapon's range: ballistic missiles and long-range drones.
## Charges ("magazines") refill with the country's industry. Air defence may stop a strike.
## Enemy armies in the region take losses; without armies the strike burns supplies and may cut the roads.
## Every strike writes a log entry of kind "strike" with what the map needs to pick its clip (clip_ids()).
## Own random generator, so strikes do not shift the dice of the rest of the simulation.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Airfields := preload("gc_airfields.gd")
const WEAPONS := {
	"rockets": {"tier": "mid", "name": "Rocket artillery", "supply": 35, "loss": 0.07, "stores": 50, "roads": 0.0, "stopped": 0.10},
	"bomb": {"tier": "mid", "name": "Guided bomb", "supply": 50, "loss": 0.09, "stores": 60, "roads": 0.1, "stopped": 0.15},
	"missile": {"tier": "deep", "name": "Ballistic missile", "supply": 90, "loss": 0.11, "stores": 120, "roads": 0.35, "stopped": 0.25, "range": 9.0},
	"shahed": {"tier": "deep", "name": "Long-range drone", "supply": 40, "loss": 0.05, "stores": 60, "roads": 0.1, "stopped": 0.45, "range": 18.0},
}
const TIERS := {"mid": "Middle strike", "deep": "Deep strike"}
const MAX_CHARGES := {"mid": 4.0, "deep": 3.0}
const START_CHARGES := {"mid": 2.0, "deep": 1.0}
const INDUSTRY_PER_CHARGE := {"mid": 75.0, "deep": 130.0}   # industry that makes one charge a turn
const MAX_REFILL := {"mid": 1.5, "deep": 1.0}
const MIN_REFILL := 0.08
const CITY_DEFENCE := 0.12       # added chance to stop a strike over a city or the capital
const MID_REACH := 2             # regions from our land
const SCENES := ["column", "village"]
const EASTERN := ["RUS", "BLR", "IRN", "SYR", "KAZ", "KGZ", "TJK", "ARM"]   # shown with Eastern vehicles in the clips
# AI
const AI_CHANCE := {"mid": 0.5, "deep": 0.4}
const AI_RESERVE := 500.0        # supply the AI keeps for its armies

var w = null
var sim = null
var ai_enabled := true           # reports switch the AI's strikes off to compare
var rng := RandomNumberGenerator.new()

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
	## Regions around our land -> steps from it, up to MID_REACH. Several districts make one step.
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
	return out

static func _degrees(a: Array, b: Array) -> float:
	## Map distance in degrees of latitude (1 = about 111 km).
	var k := cos(deg_to_rad((float(a[1]) + float(b[1])) * 0.5))
	return Vector2((float(a[0]) - float(b[0])) * k, float(a[1]) - float(b[1])).length()

func _nearest(f: String, region: String) -> float:
	var best := INF
	var here = w.regions[region].get("lonlat")
	if not (here is Array):
		return best
	for id in w.regions_of(f):
		var p = w.regions[id].get("lonlat")
		if p is Array:
			best = minf(best, _degrees(p, here))
	return best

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
		return {"ok": false, "text": Tx.t("Too far for a middle strike")}
	if d["tier"] == "deep":
		if near <= 1:
			return {"ok": false, "text": Tx.t("Too close: use a middle strike")}
		if _nearest(f, region) > float(d["range"]):
			return {"ok": false, "text": Tx.t("Out of range")}
	if float(charges(f)[d["tier"]]) < 1.0:
		return {"ok": false, "text": Tx.one(Tx.t("No missiles ready, next in %d turns") % int(ceil((1.0 - float(charges(f)[d["tier"]])) / refill(f, d["tier"]))))}
	if float(w.factions[f]["stock"]["supply"]) < float(d["supply"]):
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % float(d["supply"])}
	return {"ok": true, "text": Words.pick("припасов %d, %s", "supplies %d, %s") % [int(d["supply"]), Words.pick("небо почти открыто" if stop_chance(weapon, region) < 0.2 else ("могут сбить" if stop_chance(weapon, region) < 0.45 else "скорее всего собьют"), "the sky is almost open" if stop_chance(weapon, region) < 0.2 else ("may be shot down" if stop_chance(weapon, region) < 0.45 else "will probably be shot down"))]}

func stop_chance(weapon: String, region: String) -> float:
	var r: Dictionary = w.regions[region]
	var guarded: bool = r.get("city", false) or (w.factions.has(r["owner"]) and w.factions[r["owner"]].get("capital", "") == region)
	return float(WEAPONS[weapon]["stopped"]) + (CITY_DEFENCE if guarded else 0.0) + sim.offensives.cover_at(region) + sim.logistics.stop_bonus(region)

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
	var head: String = Tx.t("%s: %s on %s") % [w._fname(f), Tx.t(str(d["name"])).to_lower(), r["name"]]
	var text := ""
	if rng.randf() < stop_chance(weapon, region):
		e["stopped"] = true
		text = Tx.t("shot down by air defence")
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
			text = (Words.pick("накрыло колонну, %s: %s", "a column is hit, %s: %s") if scene == "column" else Words.pick("накрыло войска на постое в селе, %s: %s", "troops quartered in a village are hit, %s: %s")) \
				% [w._fname(a["faction"]), Words.pick("потери невелики" if float(e["loss"]) < 0.04 else ("потери тяжёлые" if float(e["loss"]) < 0.1 else "от неё мало что осталось"), "light losses" if float(e["loss"]) < 0.04 else ("heavy losses" if float(e["loss"]) < 0.1 else "little is left of it"))]
			sim._apply_loss([a["id"]], float(e["loss"]))
		else:
			var st: Dictionary = w.factions[victim]["stock"]
			var burnt := minf(float(st["supply"]), float(d["stores"]) * power)
			st["supply"] = float(st["supply"]) - burnt
			e["burnt"] = burnt
			if d["tier"] == "deep" and sim.machines.strike_works(region):
				e["works"] = true
			text = (Tx.t("a supply column burns, -%d supply") if scene == "column" else Tx.t("a depot in a village burns, -%d supply")) % int(round(burnt))
		if rng.randf() < float(d["roads"]) and int(r.get("infra", 3)) > 1:
			r["infra"] = int(r.get("infra", 3)) - 1
			e["roads"] = true
			text += Tx.t(", roads and rail cut")
		text += sim.logistics.on_strike(region, d, power, e.get("roads", false))   # traffic and front depots
		var prep: Dictionary = sim.offensives.on_strike(f, region, d, power)   # an operation prepared there
		e["set_back"] = prep["set_back"]
		text += str(prep["text"])
	if e.has("works"):
		text += Words.pick(". Завод встал, недель простоя: %d", ". The factory stands still, weeks: %d") % sim.machines.STRUCK
	sim.roads_changed()
	w.note("strike", "%s: %s" % [head, text], e)
	return {"ok": true, "text": text, "entry": w.log[-1]}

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

func options(f: String, tier: String) -> Array:
	## [[weapon, region, worth]] the country could launch now, best target first.
	var out := []
	var hops := _hops(f)
	for id in w.regions:
		if victim_of(f, id) == "":
			continue
		var worth := 0.0
		for a in enemy_armies(f, id):
			worth = maxf(worth, w.army_power(a))
		worth += 0.5 * float(w.regions[id].get("industry", 0))
		worth += sim.logistics.strike_worth(f, id)      # the troops fed through this region
		var known: float = sim.offensives.strike_worth(f, id)
		if known > 1.0:
			worth = (worth + 15.0) * known   # preparations we have uncovered come first
		for k in WEAPONS:
			if WEAPONS[k]["tier"] == tier and can_strike(f, k, id, hops)["ok"]:
				out.append([k, id, worth * float(WEAPONS[k]["loss"]) * (1.0 - stop_chance(k, id))])
	out.sort_custom(func(x, y): return x[2] > y[2] if x[2] != y[2] else str(x[1]) + str(x[0]) < str(y[1]) + str(y[0]))
	return out

func ai_turn() -> void:
	## AI countries at war strike the enemy's largest groupings.
	if not ai_enabled:
		return
	var ids: Array = w.factions.keys()
	ids.sort()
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
			var opts := options(f, tier)
			if not opts.is_empty():
				var o: Array = opts[rng.randi() % mini(4, opts.size())]
				strike(f, o[0], o[1])

func end_turn() -> void:
	for f in w.factions:
		if not armed(f):
			continue
		var c := charges(f)
		for tier in MAX_CHARGES:
			c[tier] = minf(float(MAX_CHARGES[tier]), float(c[tier]) + refill(f, tier))
