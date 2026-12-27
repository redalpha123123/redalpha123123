extends RefCounted
## Small actions the player starts between two turns and fights in Defilade: the war is not only big battles.
##   raid     hit the troops gathering behind their line: their preparation, stores and order suffer
##   ambush   catch a supply convoy on its road: the way is cut, the armies fed through it go hungry, part of the load is ours
##   outpost, battery, tanks, airfield   one target behind their line (gc_raids.gd)
## A sortie waits in world.pending_battles like any battle (battle["sortie"]), but it does not end the turn.
## One sortie a week. The commander can lead it instead of the player, with an even chance and half the effect.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const BattleState := preload("gc_battle_state.gd")
const Raids := preload("gc_raids.gd")
const Machines := preload("gc_machines.gd")
const SUPPLY := 15.0
const SQUADS := 4
const RISK := 0.12            # a wiped-out party costs the army behind it this share
const KINDS := {
	"raid": {"name": "Raid their camp", "supply": SUPPLY, "title": "Raid on %s",
		"text": "Six squads slip behind their line, burn what they find and come home. You lead them in Defilade; once a week.",
		"stake": "Success throws their preparation back, burns stores and shakes the troops there"},
	"ambush": {"name": "Ambush a convoy", "supply": SUPPLY, "title": "Ambush in %s",
		"text": "Four squads wait at the road for a supply convoy. You lead them in Defilade; once a week.",
		"stake": "Success cuts the road, starves the armies behind it and brings trophies"},
	"outpost": {"name": "Take out an outpost", "supply": SUPPLY, "title": "Outpost at %s",
		"text": "Five squads go for an outpost with a machine gun, take it out and come home. You lead them in Defilade; once a week.",
		"stake": "Success shakes the troops here, and where they have dug in it undoes weeks of their work"},
	"battery": {"name": "Silence a battery", "supply": SUPPLY, "title": "Battery at %s",
		"text": "Six squads slip through to their guns, silence them and come home. You lead them in Defilade; once a week.",
		"stake": "Success destroys guns of theirs; if they prepare an attack here, it loses shells"},
	"tanks": {"name": "Hunt their tanks", "supply": SUPPLY, "title": "Tank hunt at %s",
		"text": "Six squads with anti-tank weapons creep up to a tank park at night. The crews sleep beside their tanks and will fight. You lead them in Defilade; once a week.",
		"stake": "Every tank burnt here is missing from their army"},
	"airfield": {"name": "Wreck the airfield", "supply": SUPPLY, "title": "Airfield raid: %s",
		"text": "Six squads get onto the airfield, burn what stands there and come home. You lead them in Defilade; once a week.",
		"stake": "Success puts the airfield out of action for weeks, and the enemy can fly fewer air strikes"},
}

var w = null
var sim = null

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func party(f: String, region: String) -> String:
	## Our strongest fit army next to the region.
	var best := ""
	var p := 0.0
	for a in w.armies_of(f):
		if float(a["org"]) >= 0.3 and not a.has("voyage") and region in w.regions[a["region"]]["neighbors"] and w.army_power(a) > p:
			p = w.army_power(a)
			best = a["id"]
	return best

func can(f: String, kind: String, region: String) -> Dictionary:
	var enemy: String = w.regions[region]["owner"]
	var here: Array = w.armies_in(region).filter(func(a): return w.at_war(f, a["faction"]))
	if int(w.factions[f].get("sortie_t", -1)) == w.turn:
		return {"ok": false, "text": Tx.t("Done this turn")}
	if kind == "raid" and here.is_empty():
		return {"ok": false, "text": Tx.t("There are no enemy troops in this region")}
	if kind == "ambush":
		if not w.factions.has(enemy) or not w.at_war(f, enemy):
			return {"ok": false, "text": Tx.t("This is not enemy land")}
		sim.logistics.ready()
		if float(sim.logistics.traffic.get(region, 0.0)) <= 0.0:
			return {"ok": false, "text": Tx.t("No convoys drive here")}
	if Raids.has(kind) and Raids.missing(w, sim, f, kind, region) != "":
		return {"ok": false, "text": Raids.missing(w, sim, f, kind, region)}
	if party(f, region) == "":
		return {"ok": false, "text": Tx.t("We have no fit army next to it")}
	if float(w.factions[f]["stock"]["supply"]) < SUPPLY:
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % SUPPLY}
	return {"ok": true, "text": Tx.t("%.0f supply") % SUPPLY}

func board(f: String) -> Array:
	## What a party could go for along the front this week: [{region, kinds}], the regions with the most to hit first.
	var out := []
	var seen := {}
	for a in w.armies_of(f):
		for id in w.regions[a["region"]]["neighbors"]:
			if seen.has(id):
				continue
			seen[id] = true
			var kinds: Array = Raids.SPECS.keys().filter(func(k): return Raids.missing(w, sim, f, k, id) == "" and party(f, id) != "")
			if not kinds.is_empty():
				out.append({"region": id, "kinds": kinds})
	out.sort_custom(func(a, b): return a["kinds"].size() > b["kinds"].size() if a["kinds"].size() != b["kinds"].size() else a["region"] < b["region"])
	return out

func battle(f: String, kind: String, region: String, op_id := "") -> Dictionary:
	## Pays for the sortie and makes its battle; gc_bridge.sortie_order adds the order.
	var r: Dictionary = w.regions[region]
	var here: Array = w.armies_in(region).filter(func(a): return w.at_war(f, a["faction"]))
	w.factions[f]["sortie_t"] = w.turn
	w.factions[f]["stock"]["supply"] = float(w.factions[f]["stock"]["supply"]) - SUPPLY
	return {"sortie": kind, "op_id": op_id, "region": region, "turn": w.turn, "attacker": f,
		"defender": str(here[0]["faction"]) if kind != "ambush" and not here.is_empty() else str(r["owner"]),
		"attackers": [party(f, region)], "defenders": here.map(func(a): return a["id"]), "status": "pending",
		"terrain": r["terrain"], "season": w.season_at(region), "dug": 0, "fort": 0}

func call_off(b: Dictionary) -> void:
	## The party never left: the supply comes back, the week is still used up.
	var s: Dictionary = w.factions[b["attacker"]]["stock"]
	s["supply"] = float(s["supply"]) + SUPPLY

func by_commander(b: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%s|%d|%d" % [b["sortie"], b["region"], w.turn, w.seed])
	var won := rng.randf() < 0.5
	b["winner"] = b["attacker"] if won else b["defender"]
	b["attacker_loss"] = 0.35 if won else 0.7
	b["defender_loss"] = 0.6 if won else 0.2
	# The party's own men, one for one as after a battle in Defilade: they went on foot, and no tank of the army behind them is lost.
	var came: int = b.get("order", {}).get("player", []).reduce(func(n, u): return n + int(Machines.SQUAD.get(u, Machines.SQUAD_ANY)), 0)
	if came > 0:
		b["attacker_people_came"] = came
		b["attacker_people_lost"] = roundi(came * float(b["attacker_loss"]))
		b["attacker_people_wounded"] = int(b["attacker_people_lost"]) / 2
	sim.showdown.after_sortie(b, apply(b, 0.5))

func apply(b: Dictionary, k := 1.0) -> Dictionary:
	## The sortie is over; k scales what it achieved. Returns {won, news}.
	var f: String = b["attacker"]
	var aimed: bool = Raids.has(b["sortie"])
	var won: bool = Raids.hit(b) if aimed else b["winner"] == f
	var r: Dictionary = w.regions[b["region"]]
	var news := []
	# A raid ends a quiet front like any battle does (gc_total.gd): whoever was hit there answers.
	for x in [str(b["defender"]), str(r["owner"])]:
		if w.factions.has(x) and w.at_war(f, x):
			sim.total.wake(f, x)
	BattleState.shoot(w, b["attackers"], 0.0)
	if b.has("attacker_people_lost"):
		sim.machines.write_off_people(b["attackers"], int(b["attacker_people_lost"]), int(b["attacker_people_wounded"]))
	else:
		sim._apply_loss(b["attackers"], RISK * float(b["attacker_loss"]))
	if b.has("defender_people_lost"):
		sim.machines.write_off_people(b["defenders"], int(b["defender_people_lost"]), int(b["defender_people_wounded"]))
	if not won or b["winner"] != f:
		for id in b["attackers"]:
			if w.armies.has(id):
				w.armies[id]["org"] = maxf(0.05, float(w.armies[id]["org"]) - 0.1)
	if not won:
		news.append(Tx.t("The enemy was ready for the raid, and our group suffered losses") if b["winner"] != f else Words.pick("Группа вернулась, но цель уцелела", "The party is back, but the target still stands"))
	elif aimed:
		news.append_array(Raids.reward(w, sim, b, k))
		if b["winner"] != f:
			news.append(Words.pick("Из группы никто не вернулся", "Nobody of the party came back") if sim.showdown.nobody_back(b, true)
				else Words.pick("Цель уничтожена, хотя рейд прошёл не по плану", "The target is destroyed, although the raid did not go to plan"))
	elif b["sortie"] == "raid":
		if not b.has("defender_people_lost"):
			sim._apply_loss(b["defenders"], 0.08 * k * float(b["defender_loss"]))
		for id in b["defenders"]:
			if w.armies.has(id):
				w.armies[id]["org"] = maxf(0.05, float(w.armies[id]["org"]) - 0.2 * k)
		news.append(Tx.t("The troops in %s are shaken") % r["name"])
		var op: Dictionary = sim.offensives.find(str(b.get("op_id", "")))
		if not op.is_empty():
			var hit := minf(float(op["prep"]), 35.0 * k)
			op["prep"] = float(op["prep"]) - hit
			op["damage"] = float(op["damage"]) + hit
			op["stores"] = float(op["stores"]) * (1.0 - 0.3 * k)
			news.append(Words.pick("Подготовка противника задержана, часть его запасов уничтожена", "The enemy's preparations have been delayed, and some of his supplies destroyed"))
	else:
		sim.logistics.break_way(b["region"], 0.6 * k)
		var n := 0
		for a in w.armies.values():
			if a["faction"] == b["defender"] and (a["region"] == b["region"] or a["region"] in r["neighbors"]):
				a["sup"] = maxf(0.0, float(a.get("sup", 1.0)) - 0.25 * k)
				n += 1
		var s: Dictionary = w.factions[f]["stock"]
		s["supply"] = float(s["supply"]) + 45.0 * k
		news.append(Tx.t("The road through %s is cut, enemy armies left short: %d") % [r["name"], n])
		news.append(Tx.t("Trophies: +%d supply") % int(45.0 * k))
	if aimed:
		news.append_array(Raids.burnt(sim, b, k))
	if won and b["winner"] == f:
		for id in b["attackers"]:
			if w.armies.has(id):
				w.armies[id]["xp"] = minf(1.0, float(w.armies[id]["xp"]) + 0.05 * k)
	w.note("showdown", "%s: %s" % [Tx.t(KINDS[b["sortie"]]["title"]) % r["name"], "; ".join(news)], {"region": b["region"], "faction": f})
	return {"won": won, "news": news}
