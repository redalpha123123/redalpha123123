extends RefCounted
## The battle played in Defilade decides, the map only prepares it.
##   worth_fighting(battle)      small or hopelessly one-sided clashes resolve themselves
##   view(battle)                both sides, the odds and what is at stake, for the card before the battle
##   dress(battle)               the operation, reconnaissance, guns and trenches go into the order (gc_battlefield.gd builds them)
##   judge / after               what a battle fought by hand decides on the map beyond losses and retreat
##   withdraw(battle)            give the ground up without a battle
## An auto-resolved battle never gets the bonuses of judge(): the commander does an average job.

const Tx := preload("gc_text.gd")
const State := preload("gc_battle_state.gd")
const FieldSky := preload("gc_sky.gd")
const Words := preload("gc_staff_words.gd")
const Mission := preload("gc_mission.gd")
const Targets := preload("gc_targets.gd")
const Effects := preload("gc_target_effects.gd")
const Airfields := preload("gc_airfields.gd")
const SMALL := 4.0            # power of the weaker side below which a clash is a skirmish
const ONE_SIDED := 4.0        # ... or our superiority that leaves nothing to decide
const WITHDRAW_LOSS := 0.04
const TIRED := 0.25           # organisation spent on storming a region in one go
const GRADES := {
	"heroic": {"name": "HEROIC VICTORY", "text": "Our troops defeated an enemy with a great advantage.", "good": true},
	"decisive": {"name": "DECISIVE VICTORY", "text": "The enemy is defeated and retreating.", "good": true},
	"victory": {"name": "VICTORY", "text": "The field is ours.", "good": true},
	"costly": {"name": "COSTLY VICTORY", "text": "The position is ours, but our losses are very heavy.", "good": true},
	"orderly": {"name": "ORDERLY RETREAT", "text": "The battle is lost, the troops are saved.", "good": false},
	"defeat": {"name": "DEFEAT", "text": "The field is theirs.", "good": false},
	"rout": {"name": "ROUT", "text": "Most of the force was killed or captured.", "good": false},
	"covered": {"name": "FIGHTING WITHDRAWAL", "text": "The positions have been given up, but the army is intact. The enemy suffered losses as he advanced.", "good": true},
	"sortie": {"name": "THE PARTY IS BACK", "text": "The group carried out its task and returned.", "good": true},
	"sortie_lost": {"name": "THE SORTIE FAILED", "text": "The enemy spotted the group, and the task was not carried out.", "good": false},
	"sortie_cost": {"name": "THE TARGET IS DESTROYED", "text": "The task is done, but the way back went wrong.", "good": true},
	"sortie_empty": {"name": "BACK WITHOUT SUCCESS", "text": "The party is home, but the target still stands.", "good": false},
	"withdrawal": {"name": "WITHDRAWAL", "text": "The ground is given up without a battle.", "good": false},
}

var w = null
var sim = null
var last := {}                # the last battle fought by hand, for the card after it (not saved)

func _init(world, simulation) -> void:
	w = world
	sim = simulation

# ------------------------------------------------------------------ before the battle

func powers(b: Dictionary) -> Array:
	## [attacker, defender] as the automatic battle would count them.
	return [sim.side_power(b["attackers"], true) * float(b.get("factor", 1.0)) * sim.season_factor(b["season"]),
		sim.side_power(b["defenders"]) * sim.defence_factor(b) * float(b.get("def_mult", 1.0))]

func ratio(b: Dictionary, f: String) -> float:
	## f's superiority in the battle.
	var p := powers(b)
	return float(p[0]) / maxf(0.1, float(p[1])) if b["attacker"] == f else float(p[1]) / maxf(0.1, float(p[0]))

func worth_fighting(b: Dictionary, f: String) -> bool:
	var p := powers(b)
	return minf(float(p[0]), float(p[1])) >= SMALL and ratio(b, f) < ONE_SIDED

func odds(b: Dictionary, f: String) -> float:
	return chance(ratio(b, f))

static func chance(superiority: float) -> float:
	## One scale for the staff's estimate of an operation and for the card before its battle.
	return clampf(0.5 + 0.35 * log(maxf(0.05, superiority)), 0.03, 0.97)

func _op(b: Dictionary) -> Dictionary:
	return sim.offensives.op_on(b["attacker"], b["region"]) if b["attacker"] != "" else {}

func can_storm(b: Dictionary) -> bool:
	## A decisive victory takes the region at once: open ground always, dug-in lines only out of a prepared operation.
	return int(b.get("dug", 0)) == 0 or b.has("op")

func stakes(b: Dictionary, f: String) -> Array:
	## What the battle decides, in plain words.
	var name: String = w.regions[b["region"]]["name"]
	if b["attacker"] == f:
		return [Tx.t("A decisive victory takes %s at once, without a siege") % name if can_storm(b) else
				Tx.t("A decisive victory tears two trench lines open; without a prepared operation it cannot take %s") % name,
			Tx.t("A victory breaks a trench line and shortens the siege"),
			Tx.t("A defeat throws our troops back")]
	if b.get("local", false):
		return [Words.pick("Противник атакует силами одной бригады, чтобы захватить передовые траншеи", "The enemy makes a local attack to seize the forward trenches"),
			Words.pick("При поражении мы потеряем линию траншей, но район останется у нас: %s", "A defeat costs us a trench line, but the district stays ours: %s") % name]
	return [Tx.t("A decisive victory wrecks the enemy's offensive for weeks"), Tx.t("A victory holds the line"),
		Tx.t("A defeat gives up the field at %s") % name]

func side(ids: Array) -> Dictionary:
	## Units and generals of one side.
	var units := {}
	var gens := []
	var org := 0.0
	var men := 0.0
	for id in ids:
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		org += float(a["org"]) * w.army_power(a)
		men += w.army_power(a)
		for u in a["units"]:
			units[u] = int(units.get(u, 0)) + int(a["units"][u])
		var g = sim.nation.general_of(a)
		if g != null:
			gens.append(g)
	gens.sort_custom(func(x, y): return int(x["level"]) > int(y["level"]))
	return {"units": units, "generals": gens, "power": men, "org": org / men if men > 0.0 else 0.0}

func count(ids: Array) -> Dictionary:
	## What the armies are made of right now, in the units of the country's pool: {men, tank, ifv, artillery, sup, armies: {id: strength}}.
	var out := {"men": 0.0, "tank": 0, "ifv": 0, "artillery": 0, "sup": 0.0, "armies": {}}
	for id in ids:
		if not w.armies.has(id):
			continue
		var a: Dictionary = w.armies[id]
		out["sup"] = float(out["sup"]) + float(a.get("sup", 1.0))
		out["armies"][id] = float(a["strength"])
	out["men"] = float(sim.machines.people(ids))
	for k in State.PER_SQUAD:
		out[k] = sim.machines.count(ids, k)
	out["sup"] = float(out["sup"]) / maxf(1.0, out["armies"].size())
	return out

func bill(b: Dictionary, f: String, before: Array) -> void:
	## What the battle cost, for the card after it: before = [ours, theirs] from count(). Called once the losses are applied.
	if last.is_empty():
		return
	var att: bool = b["attacker"] == f
	var now := [count(b["attackers"] if att else b["defenders"]), count(b["defenders"] if att else b["attackers"])]
	var out := []
	for i in 2:
		var d := {}
		for k in ["men", "tank", "ifv", "artillery"]:
			d[k] = maxf(0.0, float(before[i][k]) - float(now[i][k]))
		out.append(d)
	var need := {"manpower": 0.0, "supply": 0.0}
	for id in now[0]["armies"]:
		var gone := maxf(0.0, float(before[0]["armies"].get(id, 0.0)) - float(now[0]["armies"][id]))
		var c: Dictionary = sim.cost_of(w.armies[id]["units"])
		need["manpower"] += float(c["manpower"]) * gone
		need["supply"] += 0.5 * float(c["supply"]) * gone
	last["bill"] = {"ours": out[0], "theirs": out[1], "left": now[0], "spent": b.get("spent", {}), "sup": [before[0]["sup"], now[0]["sup"]], "need": need,
		"pool": {"manpower": float(w.factions[f]["stock"]["manpower"]), "supply": float(w.factions[f]["stock"]["supply"])}}

func view(b: Dictionary, f: String) -> Dictionary:
	var att: bool = b["attacker"] == f
	return {"attack": att, "ours": side(b["attackers"] if att else b["defenders"]), "theirs": side(b["defenders"] if att else b["attackers"]),
		"have": [count(b["attackers"] if att else b["defenders"]), count(b["defenders"] if att else b["attackers"])], "force": b.get("order", {}).get("force", {}), "men": b.get("order", {}).get("men", {}), "battle": b.get("order", {}).get("battle", {}),
		"enemy": b["defender"] if att else b["attacker"], "odds": odds(b, f), "ratio": ratio(b, f), "stakes": stakes(b, f), "op": _op(b) if b.has("op") else {},
		"weather": str(b.get("weather", "clear")), "field": b.get("order", {}).get("field", {})}

func works(b: Dictionary) -> int:
	## Trench lines on the field, 0 to 3: what they have dug there lately or the fortifications of the region, whichever is more. The odds count
	## both; without the second a fortress of the map was open ground in Defilade (Zaporizhzhia, "little hope", taken without a loss).
	var r: Dictionary = w.regions[b["region"]]
	return clampi(maxi(int(b.get("dug", 0)), int(r.get("fort", 0)) if b["defender"] == r["owner"] else 0), 0, 3)

func field_lines(b: Dictionary, f: String) -> Array:
	## The preparation as the player will meet it on the field: [[+1 | 0 | -1, text]].
	var d: Dictionary = b.get("order", {}).get("field", {})
	var att: bool = b["attacker"] == f
	var out := []
	var lines := mini(2, int(d.get("dug", 0)))
	var before := int(b.get("order", {}).get("ground", {}).get("battles", 0))
	if before > 0:
		out.append([0, Tx.t("The same field as before, battles fought here: %d") % before])
	var sky := str(d.get("weather", "clear"))
	if sky in FieldSky.HIDES:
		out.append([1 if att else -1, Tx.t("Nobody sees far: we start closer to them") if att else Tx.t("Nobody sees far: they come up close unseen")])
	elif sky == "mud":
		out.append([-1 if att else 1, Tx.t("Mud: our armour comes late") if att else Tx.t("Mud: their armour comes late")])
	var old := int(d.get("old_trench", 0))
	out.append([0, Tx.t(["We attack from the north", "We attack from the east", "We attack from the south", "We attack from the west"][int(b.get("order", {}).get("side", 0))] if att
		else ["They come from the north", "They come from the east", "They come from the south", "They come from the west"][int(b.get("order", {}).get("side", 0))])])
	if att:
		out.append([-1, Tx.t("They are dug in, trench lines: %d") % lines] if lines > 0 else [1, Tx.t("They have no trenches")] if old == 0 else [-1, Tx.t("They sit in the trench of an earlier battle")])
		if b.has("op") and State.thin(float(b.get("factor", 1.0))) <= 0.6:
			out.append([1, Tx.t("We strike where they are few")])
		if bool(b.get("waves", false)):
			out.push_front([-1, Tx.t("Frontal infantry assault: our tanks and vehicles stay behind")])
		elif few_hulls(b.get("order", {})):
			out.append([-1, Tx.t("Little armour of our own: such an assault usually fails")])
		if bool(d.get("surprise", false)):
			out.append([1, Tx.t("Surprise: a third of them comes late")])
		elif float(d.get("recon", 0.0)) < 0.5:
			out.append([-1, Tx.t("Poor reconnaissance: expect a counterattack from the side")])
		else:
			out.append([1, Tx.t("Reconnaissance has mapped the position")])
		if bool(d.get("barrage", false)):
			out.append([1, Tx.t("Our guns shell the trenches before the attack")])
		if bool(d.get("reserve", false)):
			out.append([1, Tx.t("Well prepared: a second echelon joins you")])
		if bool(d.get("their_guns", false)):
			out.append([-1, Tx.t("Their mortars answer once you are in")])
	else:
		if b.get("order", {}).has("hold"):
			out.append([0, Tx.t("Hold for %s minutes") % str(b["order"]["hold"]).trim_suffix(":00")])
		out.append([1, Tx.t("Our trench lines: %d") % lines] if lines > 0 else [-1, Tx.t("We have no trenches here")] if old == 0 else [1, Tx.t("We sit in the trench of an earlier battle")])
		if str(d.get("plan", "")) == "waves":
			out.append([-1, Tx.t("Infantry waves: more of them, but no armour")])
		if bool(d.get("barrage", false)):
			out.append([-1, Tx.t("They shell us before the attack")])
		if bool(d.get("our_guns", false)):
			out.append([1, Tx.t("Our mortars are in range")])
		if bool(d.get("reserve", false)):
			out.append([1, Tx.t("The second line comes up to help")])
		if float(d.get("recon", 0.0)) >= 0.6:
			out.append([1, Tx.t("We know where they will come from")])
	for x in b.get("order", {}).get("state", []):
		out.append([0, str(x)])
	return out

static func few_hulls(order: Dictionary) -> bool:
	## Assaults played against 12 to 14 machines: 12 of ours and more won five of five, 10 and fewer won none.
	var f: Dictionary = order.get("force", {})
	var hulls := func(who: String) -> int: return int(f.get(who, {}).get("tank", 0)) + int(f.get(who, {}).get("ifv", 0))
	return not f.is_empty() and hulls.call("enemy") > 0 and hulls.call("player") < 0.85 * hulls.call("enemy")

func _guns(s: Dictionary, ids: Array, f: String) -> bool:
	## Guns and mortars that have something to fire.
	return int(s["units"].get("artillery", 0)) + int(s["units"].get("mortar", 0)) > 0 and float(State.condition(w, ids, f)["guns"]) >= 0.4

func dress(b: Dictionary, f: String) -> void:
	## Everything the map knows about this battle, for gc_battlefield.gd.
	var att: bool = b["attacker"] == f
	var op: Dictionary = _op(b) if b.has("op") else {}
	var ours := side(b["attackers"] if att else b["defenders"])
	var theirs := side(b["defenders"] if att else b["attackers"])
	var plan := str(op.get("plan", ""))
	# Nobody has dug here this time, but a trench of an earlier battle is still a trench.
	var lines := works(b)
	var old := mini(1, int(sim.w.regions[b["region"]].get("ground", {}).get("trench", 0))) if lines == 0 else 0
	var d := {"dug": lines, "old_trench": old, "plan": plan, "weather": str(b.get("weather", "clear")),
		"our_guns": _guns(ours, b["attackers"] if att else b["defenders"], f),
		"their_guns": _guns(theirs, b["defenders"] if att else b["attackers"], b["defender"] if att else b["attacker"])}
	if att:
		var recon := float(op.get("recon", 0.0))
		var known: float = sim.offensives.seen_by(op, b["defender"]) if not op.is_empty() and int(op.get("assaults", 0)) == 0 else 100.0
		if op.has("seen0") and int(op.get("assaults", 0)) == 0:
			known = float(op["seen0"])
		d["name"] = str(op.get("name", ""))
		d["recon"] = recon
		d["surprise"] = not op.is_empty() and int(op.get("assaults", 0)) == 0 and known < 30.0
		d["barrage"] = d["our_guns"] and (plan == "fires" or str(op.get("order", "")) == "barrage") and float(op.get("stores", 0.0)) > 0.0
		d["reserve"] = not op.is_empty() and plan != "waves" and float(op.get("ready0", 0.0)) >= 85.0
	else:
		d["recon"] = clampf(sim.offensives.seen_by(op, f) / 100.0, 0.0, 1.0) if not op.is_empty() else 0.0
		d["barrage"] = d["their_guns"]             # nobody walks into a trench line without shelling it first
		d["heavy"] = d["their_guns"] and plan == "fires"
		d["reserve"] = str(op.get("stand", "")) == "elastic"       # the second line counterattacks
	if b.get("delay", false):
		d["reserve"] = false       # the rear is where everybody falls back to
		d["our_guns"] = false
	b["order"]["field"] = d
	_aims(b, f, d)

func _aims(b: Dictionary, f: String, d: Dictionary) -> void:
	## The side targets: gc_targets.gd chooses them from what the map knows, the same ones however often the order is written anew.
	var id: String = b["region"]
	var att: bool = b["attacker"] == f
	var name := Airfields.named(w, id)
	var owner := str(w.regions[id]["owner"])          # the land may belong to one ally and the troops on it to another
	var flies: bool = att and w.factions.has(owner) and w.at_war(f, owner) and Airfields.here(w, id) and not Airfields.out(w, id)
	var stores = w.regions[id].get("depot")
	d["aims"] = Targets.facts(hash("%s|%d|%d" % [id, int(b["turn"]), w.seed]), att, name, flies, stores is Dictionary and w.factions.has(str(stores.get("owner", ""))) and w.at_war(f, str(stores["owner"])),
		not side(b["defenders"])["generals"].is_empty())
	d["targets"] = Targets.card(Mission.from_order(b["order"]), name)

# ------------------------------------------------------------------ after the battle

func judge(b: Dictionary, f: String) -> void:
	## A result from Defilade is in the battle already (gc_bridge.apply_result). Grades it by the field;
	## the losses are exactly the men and machines that did not come back.
	var att: bool = b["attacker"] == f
	var own := float(b["attacker_loss" if att else "defender_loss"])
	var foe := float(b["defender_loss" if att else "attacker_loss"])
	var won: bool = b["winner"] == f
	var r := ratio(b, f)
	var g := "defeat"
	if won:
		if r <= 0.7 and own < 0.7:
			g = "heroic"
		elif foe >= 0.6 and own <= 0.4:
			g = "decisive"
		else:
			g = "costly" if own >= 0.65 else "victory"
	elif own >= 0.8:
		g = "rout"
	elif own <= 0.4:
		g = "orderly"
	if b.get("delay", false):
		# The field goes to them either way; a good rearguard saves the army behind it.
		b["winner"] = b["attacker"]
		if won:
			g = "covered"
	b["grade"] = g
	b["fought"] = f
	b["odds"] = odds(b, f)

func after(b: Dictionary) -> void:
	## The map moves. Called once the losses and the retreat are done, before the turn is finished.
	var f := str(b.get("fought", ""))
	if f == "":
		return
	var g := str(b["grade"])
	var att: bool = b["attacker"] == f
	var r: Dictionary = w.regions[b["region"]]
	var enemy: String = b["defender"] if att else b["attacker"]
	var big: bool = g in ["heroic", "decisive"]
	var news := []
	var ours: Array = b["attackers"] if att else b["defenders"]
	var theirs: Array = b["defenders"] if att else b["attackers"]
	if att and b["winner"] == f:
		if big and can_storm(b):
			r["stormed"] = f
			if w.at_war(f, str(r["owner"])):         # relieving a town of our own leaves our own trenches as they are
				r.erase("dug_t")
			r["siege_left"] = 0
			_org(ours, -TIRED)
			news.append(Tx.t("%s is taken by storm") % r["name"])
		elif g != "costly" and w.at_war(f, str(r["owner"])):
			var lines := 2 if big else 1
			r["dug_t"] = maxi(0, int(r.get("dug_t", 0)) - lines * sim.DUG_EVERY)
			if str(r.get("siege", "")) == f:
				r["siege_left"] = maxi(0, int(r.get("siege_left", 0)) - lines)
			news.append(Tx.t("Trench lines broken: %d") % lines)
	elif not att and b["winner"] == f and big:
		_org(theirs, -0.35)
		var op := _op(b)
		if not op.is_empty():
			op["failed"] = int(op["failed"]) + 1
			op["stores"] = 0.3 * float(op["stores"])
		news.append(Words.pick("Атака отбита, бригаде противника нужны недели, чтобы восстановиться", "The attack has been beaten off, and the enemy's troops need weeks to recover") if b.get("local", false)
			else Tx.t("The enemy's offensive is wrecked: their troops need weeks to recover"))
	elif not att and b["winner"] != f and b.get("local", false):
		news.append(Words.pick("Противник занял передовые траншеи, из боя никто не вернулся", "The enemy has taken the forward trenches, and nobody came back from the battle") if nobody_back(b, att)
			else Words.pick("Противник занял передовые траншеи, наши войска отошли на вторую линию", "The enemy has taken the forward trenches, and our troops have fallen back to the second line"))
	elif g == "covered":
		_org(ours, 0.1)
		_org(theirs, -0.15)
		var op := _op(b)
		if not op.is_empty():
			op["stores"] = 0.6 * float(op["stores"])
		news.append(Tx.t("The troops are out in good order; the enemy lost time and stores"))
	elif g == "rout":
		_org(ours, -0.2)
		news.append(Words.pick("Из боя никто не вернулся", "Nobody came back from the battle") if nobody_back(b, att)
			else Tx.t("The troops that got away are not fit to fight for now"))
	if GRADES[g]["good"]:
		sim.nation._support(f, {"heroic": 3.0, "decisive": 2.0, "victory": 0.5}.get(g, 0.0))
		if big:
			sim.nation._support(enemy, -1.5)
			var hero = side(ours)["generals"]
			for id in ours:
				if w.armies.has(id):
					w.armies[id]["xp"] = minf(1.0, float(w.armies[id]["xp"]) + (0.15 if g == "heroic" else 0.1))
					sim.nation._general_win(w.armies[id])      # fame: such a day counts twice
					w.armies[id]["glory"] = int(w.armies[id].get("glory", 0)) + 1
			if not hero.is_empty():
				news.append(Tx.t("The commander has been decorated after the victory: %s") % sim.field.name_of(hero[0]))
	var aims: Array = b.get("result", {}).get("targets", [])
	news.append_array(Effects.apply(w, sim, b, f, aims))
	last = {"targets": aims, "turn": w.turn, "region": b["region"], "grade": g, "attack": att, "local": b.get("local", false), "enemy": enemy, "news": news, "odds": b.get("odds", 0.5), "men": _men(b, att),
		"own_loss": float(b["attacker_loss" if att else "defender_loss"]), "enemy_loss": float(b["defender_loss" if att else "attacker_loss"])}
	w.note("showdown", Tx.t("%s, %s: %s") % [r["name"], Tx.t(GRADES[g]["name"]).to_lower(), "; ".join(news) if not news.is_empty() else Tx.t(GRADES[g]["text"])],
		{"region": b["region"], "faction": f, "grade": g})

func nobody_back(b: Dictionary, att: bool) -> bool:
	## Of those the player sent; an army may still have men who were not in the battle.
	var x: Dictionary = _men(b, att)[0]
	return not x.is_empty() and int(x["came"]) > 0 and int(x["came"]) <= int(x["dead"]) + int(x["wounded"]) + int(x["caught"])

func _men(b: Dictionary, att: bool) -> Array:
	## [ours, theirs]: {came, dead, wounded} of the whole battle and "field": the same and the burnt machines on the player's sector; empty when nobody counted.
	return ["attacker" if att else "defender", "defender" if att else "attacker"].map(func(x):
		return {"came": int(b[x + "_people_came"]), "dead": maxi(0, int(b[x + "_people_lost"]) - int(b[x + "_people_wounded"]) - int(b.get(x + "_people_caught", 0))), "caught": int(b.get(x + "_people_caught", 0)), "wounded": int(b[x + "_people_wounded"]), "field": b.get(x + "_field", {}), "machines": b.get(x + "_machines_lost", {})} if b.has(x + "_people_came") else {})

func after_sortie(b: Dictionary, r: Dictionary) -> void:
	## The card after a raid or an ambush.
	var home: bool = b["winner"] == b["attacker"]
	var g := ("sortie" if home else "sortie_cost") if r["won"] else ("sortie_empty" if home else "sortie_lost")
	last = {"targets": b.get("result", {}).get("targets", []), "turn": w.turn, "region": b["region"], "grade": g, "attack": true, "enemy": b["defender"],
		"news": r["news"], "odds": 0.5, "men": _men(b, true), "own_loss": float(b["attacker_loss"]), "enemy_loss": float(b["defender_loss"])}

func _org(ids: Array, d: float) -> void:
	for id in ids:
		if w.armies.has(id):
			w.armies[id]["org"] = clampf(float(w.armies[id]["org"]) + d, 0.05, 1.0)

func withdraw(b: Dictionary, f: String) -> void:
	## Sets the battle's result: we leave, nearly unhurt.
	var att: bool = b["attacker"] == f
	b["attacker_loss"] = WITHDRAW_LOSS if att else 0.0
	b["defender_loss"] = 0.0 if att else WITHDRAW_LOSS
	b["winner"] = b["defender"] if att else b["attacker"]
	b["status"] = "withdrawn"
