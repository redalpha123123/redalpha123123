extends RefCounted
## Bridge between a strategic battle and a Defilade tactical mission.
##   battle_order(battle, player_faction) -> BattleOrder (JSON shape read by tools/run_battle.py and the mod)
##   apply_result(battle, result)        -> loss shares + winner on the battle, from a BattleResult
## A BattleOrder fields: name, title, type ("hold" | "take"), hold, defenders [unit ids],
## attackers [[unit ids] per wave] (for "hold"), player [unit ids] / enemy [unit ids] (for "take"), map.

const WOUNDED := 0.5             # a wounded man counts half a dead one in the grade of the battle
const State := preload("gc_battle_state.gd")
const Machines := preload("gc_machines.gd")
const Words := preload("gc_staff_words.gd")
const Difficulty := preload("gc_difficulty.gd")
const Ground := preload("gc_ground.gd")
const Layout := preload("gc_layout.gd")
const Purse := preload("gc_purse.gd")
const Raids := preload("gc_raids.gd")
const MACHINES := ["tanks", "ifv", "artillery"]     # Defilade's squads that are vehicles or guns
const DEFAULT_MAP := "W2-1C4T-R1H1W1-F-4ZK2"

var w = null

func _init(world) -> void:
	w = world

func _list(who: Dictionary) -> Array:
	## {rifles: 6, tank: 4 ...} as Defilade's squads.
	var out := []
	for k in ["rifles", "mg", "at", "recon", "mortar", "tank", "ifv", "artillery"]:
		for i in int(who.get(k, 0)) / int(State.PER_SQUAD.get(k, 1)):
			out.append(w.units.get(k, {}).get("mission", k))
	return out

func _party(ids: Array, cap: int, cond: Dictionary) -> Array:
	## A raiding party or the guards of a camp: at most `cap` squads on foot, the army's own mix.
	var who: Dictionary = State.force(State.available(w, ids), {"men": 5 * cap, "tank": 0, "ifv": 0, "artillery": 0}, null, true)
	return _list(who).slice(0, cap)

func room(b: Dictionary, side: String) -> Dictionary:
	## What one side of a battle has on the spot and the most it can send: {have, most, on_foot}.
	var ids: Array = b[side + "s"]
	var on_foot: bool = side == "attacker" and bool(b.get("waves", false))
	# A well-prepared attack brings its full force, a botched one arrives piecemeal (gc_offensive factor); infantry waves are more men and no armour.
	var share := 1.0
	if side == "attacker":
		share = 1.5 if on_foot else clampf(float(b.get("factor", 1.0)), 0.6, 1.0)
	return {"have": State.available(w, ids), "most": State.limits(State.condition(w, ids, b[side]), share), "on_foot": on_foot}

func battle_order(b: Dictionary, player: String) -> Dictionary:
	var r: Dictionary = w.regions[b["region"]]
	var player_attacks: bool = b["attacker"] == player
	var att_state: Dictionary = State.condition(w, b["attackers"], b["attacker"])
	var def_state: Dictionary = State.condition(w, b["defenders"], b["defender"])
	# Real men and machines: whoever goes to the field is missing from the army if he does not come back.
	var who := {}
	for side in ["attacker", "defender"]:
		var x := room(b, side)
		if b[side] != player:
			var share := Difficulty.foe_on_field(w)      # an easier campaign: the others stay in their army
			if player_attacks:
				share *= State.thin(float(b.get("factor", 1.0)))
			x["most"] = State.part_of(x["have"], x["most"], share)
		who[side] = State.force(x["have"], x["most"], b.get("pick") if b[side] == player else null, x["on_foot"])
		if who[side].is_empty():
			who[side] = {"rifles": 1}
	var ours: Dictionary = who["attacker" if player_attacks else "defender"]
	var foes: Dictionary = who["defender" if player_attacks else "attacker"]
	var mine := _list(ours)
	var theirs := _list(foes)
	var name := "gc_t%d_%s" % [int(b["turn"]), b["region"]]
	var order := {"name": name, "map": r.get("mapgen", DEFAULT_MAP),
		"region": b["region"], "place": str(r["name"]), "turn": b["turn"],
		"sent": {"player": mine.size(), "enemy": theirs.size()},
		"force": {"player": ours, "enemy": foes}, "men": {"player": State.men_in(ours), "enemy": State.men_in(foes)},
		"battle": {"player": State.in_battle(w, b["attackers" if player_attacks else "defenders"], ours), "enemy": State.in_battle(w, b["defenders" if player_attacks else "attackers"], foes)}}
	if player_attacks:
		order["type"] = "take"
		order["title"] = Words.pick("ВЗЯТЬ: %s", "TAKE %s") % str(r["name"]).to_upper()
		order["player"] = mine
		order["enemy"] = theirs
	else:
		order["type"] = "hold"
		order["title"] = Words.pick("УДЕРЖАТЬ: %s", "HOLD %s") % str(r["name"]).to_upper()
		order["hold"] = stand(str(b.get("hold", "8:00")), mine, theirs)     # the stand the player ordered (gc_field.STANDS)
		order["defenders"] = mine
		order["attackers"] = waves_of(theirs, b.get("waves", false))
		if b.get("delay", false):
			order["type"] = "delay"
			order["name"] = name + "_delay"
			order["title"] = Words.pick("ЗАДЕРЖАТЬ ВРАГА: %s", "DELAY THEM AT %s") % str(r["name"]).to_upper()
	order["dug"] = def_state["dug"]
	order["state"] = State.lines(att_state if player_attacks else def_state, true) + State.lines(def_state if player_attacks else att_state, false)
	order["look"] = battle_look(b["region"])
	order["map"] = map_code(b["region"])
	order["ground"] = r.get("ground", {}).duplicate(true)
	order["side"] = side_of(b)
	b["order"] = order
	b["player"] = player
	return order

static func stand(time: String, mine: Array, theirs: Array) -> String:
	## Foot without armour against armour is relieved a minute and a half earlier (never under five minutes): left alone in a
	## trench it held 6 to 7 minutes in six battles out of six, so eight could not be won.
	var hulls := func(units: Array) -> bool: return units.has("tanks") or units.has("ifv")
	if hulls.call(mine) or not hulls.call(theirs):
		return time
	var s := maxi(300, int(time.get_slice(":", 0)) * 60 + int(time.get_slice(":", 1)) - 90)
	return "%d:%02d" % [s / 60, s % 60]

static func waves_of(units: Array, infantry := false) -> Array:
	## Two thirds of the men first, all the armour with the second wave, as in Defilade's own "defend the line": tanks in the first
	## wave pin the trench down and nobody in it shoots. Infantry waves come three times.
	var foot: Array = units.filter(func(u): return not u in MACHINES)
	var out := []
	for share in ([0.34, 0.5, 1.0] if infantry else [0.67, 1.0]):
		var n := int(ceil(foot.size() * share))
		out.append(foot.slice(0, n))
		foot = foot.slice(n)
	out[1].append_array(units.filter(func(u): return u in MACHINES))
	return out.filter(func(x): return not x.is_empty())

func sortie_order(b: Dictionary) -> Dictionary:
	## The order of a raid or an ambush (gc_sortie.gd): a party on foot against a camp or a convoy.
	var r: Dictionary = w.regions[b["region"]]
	## A raid with one task (gc_raids.gd) is a raid on another kind of camp.
	var aimed: bool = Raids.has(b["sortie"])
	var raid: bool = aimed or b["sortie"] == "raid"
	var cap := int(Raids.SPECS[b["sortie"]]["party"]) if aimed else (6 if raid else 4)
	var mine := _party(b["attackers"], cap, State.condition(w, b["attackers"], b["attacker"])).filter(func(u): return u != "mortar")
	while mine.size() < (cap if aimed else cap - 1):
		mine.append("rifles")
	if not "at" in mine:
		mine[mine.size() - 1] = "at"       # somebody has to stop the vehicles
	while mine.count("at") < int({"ambush": 2, "tanks": Raids.KILLERS}.get(str(b["sortie"]), 0)) and "rifles" in mine:
		mine[mine.rfind("rifles")] = "at"       # a truck and a carrier: one rocket team got only one of them (Bakhmut)
	var theirs := ["apc", "ammo_truck", "rifles"]
	var late := []
	if b["sortie"] == "raid":
		theirs = _party(b["defenders"], 2, {}).filter(func(u): return u != "mortar") + ["mortar"]
		if theirs.size() < 2:
			theirs.append("rifles")
		late = ["rifles", "rifles"]
	var order := {"name": "gc_t%d_%s_%s" % [int(b["turn"]), b["region"], b["sortie"]], "region": b["region"], "turn": b["turn"],
		"type": "raid" if aimed else b["sortie"], "title": "%s: %s" % [Words.pick({"raid": "РЕЙД", "ambush": "ЗАСАДА"}.get(str(b["sortie"]), ""), str(b["sortie"]).to_upper()) if not aimed else Words.pick(Raids.TITLES[b["sortie"]][0], Raids.TITLES[b["sortie"]][1]), str(r["name"]).to_upper()],
		"player": mine, "cover": ["mortar"] if raid else [], "enemy": theirs, "late": late, "sent": {"player": mine.size() + (1 if raid else 0), "enemy": theirs.size() + late.size()},
		"state": [], "look": battle_look(b["region"]), "map": map_code(b["region"]), "ground": r.get("ground", {}).duplicate(true),
		"side": side_of(b) if raid else 0}      # an ambush waits by the road of the map: it cannot be turned
	if aimed:
		order.merge(Raids.order(self, b), true)
		order["sent"]["enemy"] = order["enemy"].size() + order["prize"].size() + order["late"].size()
	b["order"] = order
	b["player"] = b["attacker"]
	return order

func side_of(b: Dictionary) -> int:
	## The side of the field from which the attacker comes: where most of his men started the week.
	var here: Dictionary = w.regions[b["region"]]
	var men := {}
	for id in b["attackers"]:
		if w.armies.has(id):
			var a: Dictionary = w.armies[id]
			var home := str(a.get("from", a["region"]))
			if home != b["region"] and w.regions.has(home):
				men[home] = float(men.get(home, 0.0)) + w.army_power(a)
	var best := ""
	for x in men:
		if best == "" or men[x] > men[best]:
			best = x
	return Layout.side_of(here.get("lonlat", []), w.regions[best].get("lonlat", [])) if best != "" else 0

const SOVIET := ["RUS", "UKR", "BLR", "MDA", "GEO", "ARM", "AZE", "KAZ", "EST", "LVA", "LTU"]
const STYLE := {"winter": 1, "spring": 0, "summer": 0, "autumn": 0}   # Defilade's match "style" (1 = snow)

const STYLE_LETTER := {"winter": "W", "spring": "S", "summer": "S", "autumn": "S", "desert": "D"}

func map_code(region: String) -> String:
	## Defilade map generator code: <style><size>-<1C city><nI industry><nT towns>-R1H1W1-F-<seed>.
	## Known from the game's kept maps: W2-1C4T-R1H1W1-F-4ZK2 (winter), D2-1C1I2T-R1H1W1-F-4242 (desert).
	var r: Dictionary = w.regions[region]
	if r.has("mapgen"):
		return str(r["mapgen"])
	var t := str(r.get("terrain", "plains"))
	var letter: String = STYLE_LETTER["desert"] if t == "desert" else STYLE_LETTER.get(w.season(), "W")
	var towns: int = {"urban": 4, "plains": 3, "hills": 2, "forest": 2, "marsh": 2, "mountains": 1, "desert": 2}.get(t, 2)
	var mid := ("1C" if bool(r.get("city", false)) or t == "urban" else "") + ("1I" if float(r.get("industry", 0)) / float(r.get("size", 1.0)) >= 4.0 else "") + "%dT" % towns
	var n: int = abs(hash("%s|%d" % [region, w.seed])) % 1679616   # 4 base-36 digits
	var seed := ""
	for i in 4:
		seed = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"[n % 36] + seed
		n /= 36
	return "%s2-%s-R1H1W1-F-%s" % [letter, mid, seed]

func battle_look(region: String) -> Dictionary:
	## How the battle map looks: the game's own generator switches, picked from the region and the season.
	var r: Dictionary = w.regions[region]
	var t := str(r.get("terrain", "plains"))
	var s: String = w.season()
	var desert := t == "desert"
	return {"style": 0 if desert else int(STYLE.get(s, 0)), "autumn": s != "winter" and not desert, "real_autumn": s == "autumn" and not desert,
		"desert_map": desert, "soviet_city": str(r.get("country", "")) in SOVIET,
		"industrial_town": float(r.get("industry", 0)) / float(r.get("size", 1.0)) >= 4.0, "capital": bool(r.get("city", false)),
		"map_seed": abs(hash("%s|%d" % [region, w.seed])) % 1000000}

func apply_result(b: Dictionary, result: Dictionary) -> void:
	## A BattleResult (tools/mission_result.py shape) becomes losses of the armies behind it, man for man and machine for machine:
	##   b["attacker_people_lost"] (dead, wounded and surrendered), b["attacker_people_wounded"], b["attacker_people_came"],
	##   b["attacker_machines_lost"] = {tank: n ...}, the same for the defender; gc_machines.gd writes them off
	##   b["attacker_loss"], b["defender_loss"]: how badly each side was mauled, a share of those who went; for the grade, the stores, the order
	var player: String = b.get("player", "")
	Purse.spend(w, b, player, result)
	var player_attacks: bool = b["attacker"] == player
	var won: bool = result.get("outcome", "") == "won"
	var left: Dictionary = result.get("men_left", {})
	var start: Dictionary = result.get("men_start", {})
	var hurt: Dictionary = result.get("wounded", {})
	for side in ["BLUE", "RED"]:
		var who := "attacker" if (side == "BLUE") == player_attacks else "defender"
		var came := int(start.get(side, 0))
		if left.is_empty() or came <= 0:
			b[who + "_loss"] = 0.5          # the match broke off, nobody counted
			continue
		var dead := clampi(came - int(left.get(side, 0)), 0, came)
		var caught := clampi(int(result.get("prisoners", {}).get(side, 0)), 0, came - dead)      # they surrendered: gone for their army
		var wounded := clampi(int(hurt.get(side, 0)), 0, came - dead - caught)
		# The field is the main sector: the rest of the battle went the same way (Machines.SCALE). A raid is one party, man for man.
		var order: Dictionary = b.get("order", {})
		var key := "player" if side == "BLUE" else "enemy"
		var sent: Dictionary = order.get("battle", {}).get(key, {})
		var there := maxi(came, int(order.get("men", {}).get(key, 0)))       # a reserve that never came up lost nobody
		b[who + "_field"] = {"came": came, "dead": dead, "wounded": wounded, "caught": caught}
		if sent.is_empty():
			b[who + "_people_came"] = came
			b[who + "_people_lost"] = dead + wounded + caught
			b[who + "_people_caught"] = caught
			b[who + "_people_wounded"] = wounded
		else:
			b[who + "_people_came"] = int(sent["people"])
			b[who + "_people_caught"] = Machines.to_map("people", caught, there, int(sent["people"]))
			b[who + "_people_wounded"] = mini(int(sent["people"]) - int(b[who + "_people_caught"]), Machines.to_map("people", wounded, there, int(sent["people"])))
			b[who + "_people_lost"] = mini(int(sent["people"]), Machines.to_map("people", dead, there, int(sent["people"])) + int(b[who + "_people_wounded"]) + int(b[who + "_people_caught"]))
		b[who + "_loss"] = (dead + caught + WOUNDED * wounded) / came
	# Machines are counted one by one.
	if result.has("gear"):
		for side in ["BLUE", "RED"]:
			var lost := {}
			for k in result["gear"].get(side, {}):
				var g: Array = result["gear"][side][k]
				var key := "player" if side == "BLUE" else "enemy"
				var sent: Dictionary = b.get("order", {}).get("battle", {}).get(key, {})
				var burnt := maxi(0, int(g[0]) - int(g[1]))
				var there := maxi(int(g[0]), int(b.get("order", {}).get("force", {}).get(key, {}).get(k, 0)))
				lost[k] = burnt if sent.is_empty() else Machines.to_map(k, burnt, there, int(sent.get(k, 0)))
				b.get_or_add(("attacker" if (side == "BLUE") == player_attacks else "defender") + "_field", {})[k] = burnt
			var who := "attacker" if (side == "BLUE") == player_attacks else "defender"
			b[who + "_machines_lost"] = lost
	# The next battle here is fought on the same field, with what this one left on it.
	if w.regions.has(b["region"]):
		Ground.remember(w.regions[b["region"]], result.get("ground", {}), int(b.get("dug", 0)), int(b.get("order", {}).get("side", 0)))
	result.erase("ground")
	b["winner"] = player if won else (b["defender"] if player_attacks else b["attacker"])
	b["result"] = result
	b["status"] = "result"
