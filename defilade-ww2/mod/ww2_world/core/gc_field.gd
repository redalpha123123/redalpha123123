extends RefCounted
## The player's hand in military operations: weekly orders of an assault, reserves, incidents with a choice, the stand
## of a threatened defence, the debriefing and what follows it. The AI uses none of this, it only does the arithmetic
## of gc_offensive.gd. Everything lives in the operation's Dictionary, so it is saved with the world.

const Tx := preload("gc_text.gd")
const Lang := preload("gc_lang.gd")
const Words := preload("gc_staff_words.gd")
const INCIDENTS_FILE := "operation_incidents.json"
const INCIDENT_CHANCE := 0.45
const INCIDENTS_MAX := 3
const LOG_MAX := 40
## Orders of the week during an assault. factor: added to the attack power; loss: own losses; stores: share of the plan's stores.
const ORDERS := {
	"press": {"name": "Press on", "text": "Attack along the whole front, as planned.", "factor": 0.0, "loss": 1.0, "stores": 0.0},
	"barrage": {"name": "Barrage", "text": "All the artillery will shell one sector, and then the infantry will go in. This takes a third of the supplies. During a siege such a bombardment saves a week.", "factor": 0.14, "loss": 0.85, "stores": 0.30},
	"main": {"name": "Everything on one blow", "text": "The reserves of all units are committed in one sector. The blow is stronger, but losses are a third higher.", "factor": 0.18, "loss": 1.35, "stores": 0.10},
	"careful": {"name": "Step by step", "text": "The troops advance gradually and evacuate the wounded at once. The blow is weaker, and losses are a third lower.", "factor": -0.08, "loss": 0.65, "stores": 0.0},
	"regroup": {"name": "Pause and regroup", "text": "No attack this week: units rest and refill, convoys bring shells. The enemy digs too.", "factor": 0.0, "loss": 1.0, "stores": 0.0},
}
## How our troops meet an enemy operation. def: power of the defence; own: its losses; enemy: losses of the attacker; hold: time in a battle fought by hand.
const STANDS := {
	"line": {"name": "Hold the line", "text": "The usual defence.", "def": 1.0, "own": 1.0, "enemy": 1.0, "hold": "8:00"},
	"death": {"name": "Not a step back", "text": "The troops are forbidden to withdraw. The defence is stronger, but losses are a third higher.", "def": 1.15, "own": 1.35, "enemy": 1.1, "hold": "10:00"},
	"elastic": {"name": "Give ground, save men", "text": "Units slip back to the second line and counterattack: far fewer losses, but the region is easier to lose.", "def": 0.88, "own": 0.55, "enemy": 1.1, "hold": "5:00"},
}
const SPOIL_SUPPLY := 120.0
const EXPLOIT_PREP := 60.0
const EXPLOIT_TURNS := 2

var w = null
var sim = null
var incidents := {}              # id -> incident (operation_incidents.json)
var rng := RandomNumberGenerator.new()

func _init(world, simulation) -> void:
	w = world
	sim = simulation
	var p := str(w.data_dir).path_join(INCIDENTS_FILE)
	if w.data_dir != "" and FileAccess.file_exists(p):
		var d = w.read_json(p)
		if d is Dictionary:
			for x in d.get("incidents", []):
				incidents[str(x["id"])] = x

func _ops():
	return sim.offensives

func _seed(op_id: String, tag: String) -> void:
	rng.seed = hash("%d|%d|%s|%s" % [w.seed, w.turn, op_id, tag])

static func say(v) -> String:
	## A text of the incident file: {"en": .., "ru": ..}.
	return str(v.get(Tx.lang, v.get("en", ""))) if v is Dictionary else str(v)

# ------------------------------------------------------------------ chronicle

func record(op: Dictionary, kind: String, text: String) -> void:
	## kind: order, good, bad, info
	if not _ops()._is_player(op["faction"]):
		return
	if not op.has("log"):
		op["log"] = []
	op["log"].append([w.turn, kind, text])
	if op["log"].size() > LOG_MAX:
		op["log"].pop_front()

# ------------------------------------------------------------------ the assault, week by week

func order_of(op: Dictionary) -> Dictionary:
	return ORDERS[str(op.get("order", "press"))]

func can_order(op: Dictionary, k: String) -> Dictionary:
	if op["stage"] != "assault":
		return {"ok": false, "text": Tx.t("The assault has not begun")}
	var cost := float(ORDERS[k]["stores"]) * float(op["stores_need"])
	if op["plan"] == "waves" and k in ["main", "careful"]:
		return {"ok": false, "text": Tx.t("No other order is possible during a frontal assault")}
	if float(op["stores"]) < cost:
		return {"ok": false, "text": Tx.t("Needs %.0f of the operation's stores") % cost}
	return {"ok": true, "text": (Tx.t("Takes %.0f of the operation's stores") % cost) if cost > 0.0 else ""}

func set_order(id: String, k: String) -> Dictionary:
	var op: Dictionary = _ops().find(id)
	if op.is_empty() or not ORDERS.has(k):
		return {"ok": false, "text": Tx.t("The operation is over")}
	var chk := can_order(op, k)
	if not chk["ok"]:
		return chk
	op["order"] = k
	op["ask"] = ""
	return {"ok": true, "text": Tx.t("Order of the week: %s") % Tx.t(ORDERS[k]["name"])}

func delegate(id: String, on := true) -> void:
	## The commander runs the assault: no weekly cards, only when an attack is beaten off.
	var op: Dictionary = _ops().find(id)
	if not op.is_empty():
		op["delegate"] = on
		op["ask"] = ""

func reserves(op: Dictionary) -> Array:
	## Free armies that can still join: [[army id, weeks away]].
	return _ops().free_armies(op["faction"], op["target"], 2)

func reinforce(id: String, army: String) -> Dictionary:
	var op: Dictionary = _ops().find(id)
	if op.is_empty() or not w.armies.has(army) or w.armies[army]["faction"] != op["faction"] or not _ops().op_of_army(army).is_empty():
		return {"ok": false, "text": Tx.t("No such army or region")}
	if w.armies[army].has("voyage"):
		return {"ok": false, "text": sim.command.afloat(w.armies[army])}
	w.armies[army].erase("goal")
	w.armies[army]["move_to"] = ""
	op["armies"].append(army)
	op["power0"] = float(op["power0"]) + w.army_power(w.armies[army])
	if op["stage"] != "assault":
		op["stores_need"] = _ops().stores_for(op["armies"], op["plan"])
	record(op, "order", Tx.t("Reserves join the operation: %s") % _army_name(army))
	return {"ok": true, "text": Tx.t("The reserves are on their way")}

func _army_name(id: String) -> String:
	var g = sim.nation.general_of(w.armies[id])
	if g == null:
		return sim.command.title(w.armies[id])
	return name_of(g)

static func name_of(g) -> String:
	return Lang.person(g)

func before_moves(op: Dictionary) -> void:
	## The order of the week takes hold (only in an assault).
	if op["stage"] != "assault" or not _ops()._is_player(op["faction"]):
		return
	if bool(op.get("delegate", false)) and str(op.get("order", "press")) == "press":
		op["order"] = _commander_order(op)
	var k := str(op.get("order", "press"))
	if not can_order(op, k)["ok"]:
		k = "press"
		op["order"] = k
	var cost := float(ORDERS[k]["stores"]) * float(op["stores_need"])
	op["stores"] = float(op["stores"]) - cost
	if k == "regroup":
		for a in _ops()._troops(op):
			a["org"] = minf(1.0, float(a["org"]) + 0.12)
		var st: Dictionary = w.factions[op["faction"]]["stock"]
		var got: float = minf(float(st["supply"]), maxf(0.0, 0.5 * float(op["stores_need"]) - 0.5 * float(op["stores"]))) * (0.3 + 0.7 * sim.logistics.region_share(op["depot"]))
		st["supply"] = float(st["supply"]) - got
		op["stores"] = float(op["stores"]) + got
		var r: Dictionary = w.regions[op["target"]]
		if r["owner"] != op["faction"]:
			r["dug_t"] = mini(sim.DUG_EVERY * sim.DUG_MAX, int(r.get("dug_t", 0)) + 1)
	elif k == "barrage" and int(w.regions[op["target"]].get("siege_left", 0)) > 0 and str(w.regions[op["target"]].get("siege", "")) == op["faction"]:
		w.regions[op["target"]]["siege_left"] = int(w.regions[op["target"]]["siege_left"]) - 1
	if k != "press":
		record(op, "order", Tx.t(ORDERS[k]["name"]))

func holds_fire(op: Dictionary) -> bool:
	return op["stage"] == "assault" and str(op.get("order", "press")) == "regroup"

func _commander_order(op: Dictionary) -> String:
	var tired: bool = _ops()._troops(op).any(func(a): return float(a["org"]) < 0.35)
	if tired:
		return "regroup"
	if int(op["failed"]) > 0 and can_order(op, "barrage")["ok"]:
		return "barrage"
	return "press"

func week_over(op: Dictionary) -> void:
	## End of an assault week: a new order is due.
	op["order"] = "press"

# ------------------------------------------------------------------ the defence

func stand_of(op: Dictionary) -> Dictionary:
	return STANDS[str(op.get("stand", "line"))]

func can_stand(op: Dictionary, f: String) -> bool:
	var t: String = _ops().shown_target(op, f)
	return t != "" and w.regions[t]["owner"] == f

func set_stand(id: String, k: String, f: String) -> Dictionary:
	var op: Dictionary = _ops().find(id)
	if op.is_empty() or not STANDS.has(k) or not can_stand(op, f):
		return {"ok": false, "text": Tx.t("We do not know their target yet")}
	op["stand"] = k
	op["stand_at"] = _ops().shown_target(op, f)
	return {"ok": true, "text": Tx.t("The troops have the order: %s") % Tx.t(STANDS[k]["name"])}

func can_spoil(op: Dictionary, f: String) -> Dictionary:
	if op["stage"] == "assault":
		return {"ok": false, "text": Tx.t("The assault has begun")}
	if int(op.get("spoiled", -1)) == w.turn:
		return {"ok": false, "text": Tx.t("Done this turn")}
	if _raiders(op, f) == "":
		return {"ok": false, "text": Tx.t("We have no army next to their staging area")}
	if float(w.factions[f]["stock"]["supply"]) < SPOIL_SUPPLY:
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % SPOIL_SUPPLY}
	return {"ok": true, "text": Tx.t("%.0f supply") % SPOIL_SUPPLY}

func _raiders(op: Dictionary, f: String) -> String:
	## Our strongest army within reach of the gathering troops.
	var best := ""
	var p := 0.0
	for a in w.armies_of(f):
		if float(a["org"]) >= 0.3 and not a.has("voyage") and (op["staging"] in w.regions[a["region"]]["neighbors"]) and w.army_power(a) > p:
			p = w.army_power(a)
			best = a["id"]
	return best

func spoil(id: String, f: String) -> Dictionary:
	## A short blow at the gathering troops before they are ready.
	var op: Dictionary = _ops().find(id)
	if op.is_empty():
		return {"ok": false, "text": Tx.t("The operation is over")}
	var chk := can_spoil(op, f)
	if not chk["ok"]:
		return chk
	var mine := _raiders(op, f)
	var here: Array = _ops()._troops(op).filter(func(a): return a["region"] == op["staging"]).map(func(a): return a["id"])
	var ours: float = w.army_power(w.armies[mine]) * sim.nation.general_factor(w.armies[mine], true)
	var theirs := 0.0
	for x in here:
		theirs += w.army_power(w.armies[x])
	_seed(id, "spoil")
	var k := clampf(ours / maxf(1.0, ours + theirs) * rng.randf_range(0.8, 1.2), 0.1, 0.9)
	w.factions[f]["stock"]["supply"] = float(w.factions[f]["stock"]["supply"]) - SPOIL_SUPPLY
	op["spoiled"] = w.turn
	var hit := minf(float(op["prep"]), 40.0 * k)
	op["prep"] = float(op["prep"]) - hit
	op["damage"] = float(op["damage"]) + hit
	sim._apply_loss([mine], 0.08 * (1.0 - k))
	sim._apply_loss(here, 0.08 * k)
	return {"ok": true, "text": Words.pick("Удар застал их врасплох. Собираться им придётся заново." if hit >= 20.0 else "Удар застал их врасплох и отнял у них несколько дней.", "The blow caught them unready. They will have to gather anew." if hit >= 20.0 else "The blow caught them unready and cost them some days.")}

func tag_battle(b: Dictionary) -> void:
	## Adds the orders of both sides to a battle (after gc_offensive.tag_battle).
	var op: Dictionary = _ops().op_on(b["attacker"], b["region"]) if b["attacker"] != "" else {}
	if op.is_empty() or op["stage"] != "assault":
		return
	if b.has("op") and _ops()._is_player(op["faction"]):
		var o := order_of(op)
		b["factor"] = clampf(float(b["factor"]) + float(o["factor"]) + float(op.get("boost", 0.0)), 0.5, 1.6)
		b["loss_mult"] = float(b.get("loss_mult", 1.0)) * float(o["loss"])
	if str(op.get("stand_at", "")) == b["region"] and w.factions.has(b["defender"]) and _ops()._is_player(b["defender"]):
		var s := stand_of(op)
		b["def_mult"] = float(s["def"])
		b["def_loss"] = float(s["own"])
		b["loss_mult"] = float(b.get("loss_mult", 1.0)) * float(s["enemy"])
		b["hold"] = s["hold"]

func on_battle(b: Dictionary, op: Dictionary, own: float, enemy: float) -> void:
	var won: bool = b["winner"] == op["faction"]
	record(op, "good" if won else "bad", Words.pick("%s. %s", "%s. %s") % [Words.pick("Их выбили с позиций" if won else "Атака отбита", "The defenders are thrown back" if won else "The attack is beaten off"),
		Words.pick("Наши потери больше" if own > enemy * 1.3 else ("Потери противника больше" if enemy > own * 1.3 else "Потери сторон равны"), "Our losses are heavier" if own > enemy * 1.3 else ("The enemy's losses are heavier" if enemy > own * 1.3 else "Losses are equal"))])

# ------------------------------------------------------------------ incidents

func roll_incident(op: Dictionary) -> void:
	## Now and then the operation needs a decision nobody planned for. One card at a time, never the same twice.
	if incidents.is_empty() or str(op["ask"]) != "" or not _ops()._is_player(op["faction"]):
		return
	var had: Array = op.get("incidents", [])
	if had.size() >= INCIDENTS_MAX or w.turn - int(op["start"]) < 1:
		return
	_seed(op["id"], "incident")
	if rng.randf() >= INCIDENT_CHANCE:
		return
	var fit := []
	for k in incidents:
		if not (k in had) and _fits(incidents[k].get("when", {}), op):
			fit.append(k)
	if fit.is_empty():
		return
	fit.sort()
	var id: String = fit[rng.randi() % fit.size()]
	op["incidents"] = had + [id]
	op["incident"] = id
	op["ask"] = "incident"
	op["ask_turn"] = w.turn

func _fits(c: Dictionary, op: Dictionary) -> bool:
	var stage: String = "assault" if op["stage"] == "assault" else "prep"
	if str(c.get("stage", "prep")) not in ["any", stage]:
		return false
	if c.has("weather") and not (sim.weather.at(op["staging"]) in c["weather"]):
		return false
	if c.has("plan") and not (op["plan"] in c["plan"]):
		return false
	if c.has("seen_min") and _ops().exposure(op) < float(c["seen_min"]):
		return false
	if c.has("seen_max") and _ops().exposure(op) > float(c["seen_max"]):
		return false
	if c.has("damage_min") and float(op["damage"]) < float(c["damage_min"]):
		return false
	if c.has("failed_min") and int(op["failed"]) < int(c["failed_min"]):
		return false
	if c.get("general", false) and _ops().general(op["faction"], str(op["commander"])) == null:
		return false
	return true

func incident_of(op: Dictionary) -> Dictionary:
	return incidents.get(str(op.get("incident", "")), {})

func fill(op: Dictionary, s: String) -> String:
	## Names in an incident's text.
	var g = _ops().general(op["faction"], str(op["commander"]))
	var gn := Tx.t("the commander")
	if g != null:
		gn = name_of(g)
	if s.begins_with("{general}"):
		gn = Words.up(gn)
	return s.replace("{target}", str(w.regions[op["target"]]["name"])).replace("{staging}", str(w.regions[op["staging"]]["name"])) \
		.replace("{depot}", str(w.regions[op["depot"]]["name"])).replace("{general}", gn).replace("{name}", Tx.t(str(op["name"])))

const EFFECTS := {
	"prep": "readiness %+d", "stores": "stores %+d%%", "supply": "supply %+d", "men": "men %+d", "seen": "enemy's knowledge %+d%%", "recon": "target mapped %+d%%",
	"hidden": "camouflage %+d%%", "cover": "air defence %+d%%", "boost": "attack %+d%%", "org": "organisation %+d%%", "loss": "losses %d%% of the force",
	"support": "war support %+d", "due": "date %+d weeks", "dug": "enemy trenches %+d", "enemy_loss": "enemy losses %d%%"}
const PERCENT := ["hidden", "cover", "recon", "boost", "org", "loss", "enemy_loss", "stores"]

func effects_text(e: Dictionary) -> String:
	## What an option does, in plain words: the player always sees the price.
	var out := []
	for k in EFFECTS:
		if e.has(k):
			out.append(Tx.t(EFFECTS[k]) % int(round(float(e[k]) * (100.0 if k in PERCENT else 1.0))))
	if e.has("chance"):
		out.append(Tx.t("%d%% of success: %s; otherwise: %s") % [int(round(float(e["chance"]) * 100)), _or_nothing(e.get("good", {})), _or_nothing(e.get("bad", {}))])
	return ", ".join(out)

func _or_nothing(e: Dictionary) -> String:
	var s := effects_text(e)
	return s if s != "" else Tx.t("nothing changes")

func can_answer(op: Dictionary, i: int) -> Dictionary:
	var e: Dictionary = incident_of(op)["options"][i].get("effect", {})
	var st: Dictionary = w.factions[op["faction"]]["stock"]
	if float(e.get("supply", 0)) < 0 and float(st["supply"]) < -float(e["supply"]):
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % -float(e["supply"])}
	if float(e.get("men", 0)) < 0 and float(st["manpower"]) < -float(e["men"]):
		return {"ok": false, "text": Tx.t("Not enough men")}
	return {"ok": true, "text": ""}

func answer(id: String, i: int) -> Dictionary:
	## Applies an option. Returns {"ok", "text": how it turned out}.
	var op: Dictionary = _ops().find(id)
	var inc := incident_of(op) if not op.is_empty() else {}
	if inc.is_empty() or i < 0 or i >= inc["options"].size() or not can_answer(op, i)["ok"]:
		return {"ok": false, "text": ""}
	var o: Dictionary = inc["options"][i]
	var e: Dictionary = o.get("effect", {})
	apply(op, e)
	var res := say(o.get("result", ""))
	if e.has("chance"):
		_seed(id, "answer|" + str(op["incident"]))
		var good: bool = rng.randf() < float(e["chance"])
		apply(op, e.get("good" if good else "bad", {}))
		res = say(o.get("good" if good else "bad", res))
	record(op, "info", "%s: %s" % [fill(op, say(inc["title"])), fill(op, res)])
	op.erase("incident")
	if str(op["ask"]) == "incident":
		op["ask"] = ""
	return {"ok": true, "text": fill(op, res)}

func apply(op: Dictionary, e: Dictionary) -> void:
	var f: String = op["faction"]
	var st: Dictionary = w.factions[f]["stock"]
	st["supply"] = maxf(0.0, float(st["supply"]) + float(e.get("supply", 0)))
	st["manpower"] = maxf(0.0, float(st["manpower"]) + float(e.get("men", 0)))
	op["prep"] = clampf(float(op["prep"]) + float(e.get("prep", 0)), 0.0, _ops().MAX_READY)
	op["stores"] = clampf(float(op["stores"]) + float(e.get("stores", 0)) * float(op["stores_need"]), 0.0, float(op["stores_need"]))
	for k in ["recon", "hidden"]:
		op[k] = clampf(float(op[k]) + float(e.get(k, 0)), 0.0, 1.0)
	op["cover"] = clampf(float(op["cover"]) + float(e.get("cover", 0)), 0.0, 0.4)
	op["boost"] = clampf(float(op.get("boost", 0.0)) + float(e.get("boost", 0)), -0.2, 0.2)
	if e.has("seen"):
		for x in w.enemies_of(f):
			if sim.nation.active(x):
				op["intel"][x] = clampf(float(op["intel"].get(x, 0.0)) + float(e["seen"]), 0.0, 100.0)
	if e.has("due") and op["stage"] != "assault":
		op["due"] = maxi(w.turn, int(op["due"]) + int(e["due"]))
	if e.has("dug"):
		var r: Dictionary = w.regions[op["target"]]
		r["dug_t"] = clampi(int(r.get("dug_t", 0)) + int(e["dug"]) * sim.DUG_EVERY, 0, sim.DUG_EVERY * sim.DUG_MAX)
	if e.has("support"):
		sim.nation._support(f, float(e["support"]))
	if e.has("org"):
		for a in _ops()._troops(op):
			a["org"] = clampf(float(a["org"]) + float(e["org"]), 0.05, 1.0)
	if e.has("loss"):
		sim._apply_loss(op["armies"].duplicate(), float(e["loss"]))
	if e.has("enemy_loss"):
		sim._apply_loss(w.armies_in(op["target"]).filter(func(a): return w.at_war(a["faction"], f)).map(func(a): return a["id"]), float(e["enemy_loss"]))

# ------------------------------------------------------------------ after the operation

func debriefing(f: String) -> Dictionary:
	## The player's finished operation that has not been talked over yet.
	for d in w.offensives_done:
		if d["faction"] == f and str(d.get("debrief", "")) == "open":
			return d
	return {}

func done(id: String) -> Dictionary:
	for d in w.offensives_done:
		if str(d["id"]) == id:
			return d
	return {}

func survivors(d: Dictionary) -> Array:
	return d.get("armies", []).filter(func(a): return w.armies.has(a) and w.armies[a]["faction"] == d["faction"] and not w.armies[a].has("voyage") and _ops().op_of_army(a).is_empty())

func next_targets(d: Dictionary) -> Array:
	## Enemy regions behind the one we took.
	if d["result"] != "success" or survivors(d).is_empty():
		return []
	return Array(w.regions[d["target"]]["neighbors"]).filter(func(n): return n in _ops().targets(d["faction"]))

func why(d: Dictionary) -> Array:
	## The staff's reading of how it went: [good?, text].
	var out := []
	var ready := float(d.get("ready0", 0.0))
	if ready > 0.0:
		if ready >= 85.0:
			out.append([true, Words.pick("Войска были хорошо подготовлены к атаке", "The troops were well prepared for the attack")])
		elif ready < 55.0:
			out.append([false, Words.pick("Атака началась до окончания подготовки", "The attack began before preparations were complete")])
	if float(d.get("damage", 0.0)) >= 20.0:
		out.append([false, Words.pick("Удары противника помешали подготовке", "Enemy strikes disrupted the preparations")])
	if ready > 0.0 and float(d.get("seen0", 0.0)) < 30.0:
		out.append([true, Tx.t("The enemy noticed nothing until the first day")])
	elif float(d.get("seen0", 0.0)) >= 60.0:
		out.append([false, Tx.t("The enemy knew where we would strike")])
	if d["plan"] == "waves":
		out.append([false, Tx.t("The infantry advanced without armour and suffered heavy losses")])
	var own := float(d["own_loss"])
	var foe := float(d["enemy_loss"])
	if own + foe > 5.0:
		if foe >= own * 1.3:
			out.append([true, Tx.t("The enemy lost more than we did")])
		elif own >= foe * 1.5:
			out.append([false, Tx.t("We lost much more than the enemy")])
	return out

func conclude(id: String, choice: String, target := "") -> Dictionary:
	## The commander-in-chief's decision: exploit (a fast follow-up), fortify, rest or lessons.
	var d := done(id)
	if d.is_empty() or str(d.get("debrief", "")) != "open":
		return {"ok": false, "text": Tx.t("The operation is over")}
	var f: String = d["faction"]
	var out := {"ok": true, "text": ""}
	match choice:
		"exploit":
			var r: Dictionary = _ops().plan({"faction": f, "target": target, "armies": survivors(d), "plan": "breakthrough", "turns": EXPLOIT_TURNS, "commander": d.get("commander", "")})
			if not r["ok"]:
				return r
			var op: Dictionary = _ops().find(r["id"])
			op["prep"] = EXPLOIT_PREP      # the columns are rolling already; so are the enemy's eyes
			op["intel"][op["enemy"]] = 30.0
			out["text"] = r["text"]
		"fortify":
			var at: String = d["target"] if w.regions[d["target"]]["owner"] == f else str(d.get("staging", ""))
			if w.regions.has(at) and w.regions[at]["owner"] == f:
				w.regions[at]["dug_t"] = mini(sim.DUG_EVERY * sim.DUG_MAX, int(w.regions[at].get("dug_t", 0)) + sim.DUG_EVERY)
				out["text"] = Tx.t("%s digs in") % w.regions[at]["name"]
		"rest":
			for a in survivors(d):
				w.armies[a]["org"] = minf(1.0, float(w.armies[a]["org"]) + 0.25)
			out["text"] = Tx.t("The troops get their rest")
		"lessons":
			if not w.factions[f].has("lessons"):
				w.factions[f]["lessons"] = {}
			w.factions[f]["lessons"][d["target"]] = true
			out["text"] = Tx.t("The next operation here starts with a mapped target")
	d["debrief"] = choice
	return out

func on_plan(op: Dictionary) -> void:
	## Lessons of an earlier failure against the same target.
	var le: Dictionary = w.factions[op["faction"]].get("lessons", {})
	if le.has(op["target"]):
		op["recon"] = maxf(float(op["recon"]), 0.6)
		le.erase(op["target"])

func end_turn() -> void:
	## A debriefing nobody opened: the troops simply rest.
	for d in w.offensives_done:
		if str(d.get("debrief", "")) == "open" and w.turn - int(d["turn"]) >= 2:
			conclude(d["id"], "rest")
