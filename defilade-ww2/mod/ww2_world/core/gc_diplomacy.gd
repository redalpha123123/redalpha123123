extends RefCounted
## AI diplomacy: who declares war, who joins a defence pact. Rule-based, deterministic (world rng).
##
## War: an AI country at most in one war, with an economy on a war footing, stable, with war support,
## next to a target that is not an ally and not under truce. Reasons:
##   claim        - the target holds land that is our core (Crimea for Ukraine, Golan for Syria...)
##   opportunity  - authoritarian regimes only, against a much weaker neighbour
## The attacker must outweigh the whole coalition that would answer (the target and its pact).
## Joining: a non-aligned country next to a fresh aggressor joins the defence pact most of its neighbours
## are in. Peace keeps a truce for gc_world.TRUCE_TURNS. State lives in factions (saved with the world).

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const CHECK_EVERY := 4
const WAR_CHANCE := 0.15
const MIN_STABILITY := 40.0
const MIN_WAR_SUPPORT := 55.0
const CLAIM_RATIO := 1.5
const OPPORTUNITY_RATIO := 4.0
const AGGRESSION_COOLDOWN := 156   # a war of choice at most once in three years per country
const THREAT_MEMORY := 52
const PROVOCATION_TURNS := 26     # an exposed operation is a reason for war this long
const PACTS := ["NATO", "CSTO", "SHIELD"]
const JOIN_CHANCE := 0.25          # per check, once a threat is next door
const JOIN_STABILITY := 50.0
# Who a pact takes in: NATO democracies, CSTO the others; never a country with open border claims.
const PACT_REGIMES := {"NATO": ["full_democracy", "flawed_democracy"], "CSTO": ["authoritarian", "hybrid"],
	"SHIELD": ["full_democracy", "flawed_democracy", "hybrid"]}
const REVANCHE := 0.3              # war support a turn for a country whose core land a neighbour holds
const REVANCHE_CAP := 70.0
const AUTOCRAT := 0.25             # authoritarian regimes slowly warm to war again
const AUTOCRAT_CAP := 60.0

var w = null

func _init(world) -> void:
	w = world

func power(f: String) -> float:
	var p := 0.0
	for a in w.armies_of(f):
		p += w.army_power(a)
	return p

func coalition(target: String, attacker: String) -> Array:
	## Who would fight the attacker: the target and its alliance (as in declare_war).
	var out := [target]
	var al: String = w.alliance_of(target)
	if al != "":
		for f in w.factions:
			if f != target and f != attacker and w.factions[f]["alive"] and w.alliance_of(f) == al:
				out.append(f)
	return out

func neighbours(f: String) -> Array:
	var out := {}
	for id in w.regions_of(f):
		for n in w.regions[id]["neighbors"]:
			var o: String = w.regions[n]["owner"]
			if o != f and w.factions.has(o):
				out[o] = true
	return out.keys()

func claims(f: String, target: String) -> int:
	## Regions held by target whose core is f.
	var n := 0.0
	for id in w.regions_of(target):
		if str(w.regions[id].get("core", "")) == f:
			n += w.size(id)
	return ceili(n - 0.001)

func provoked_by(f: String, by: String) -> bool:
	return w.turn - int(w.factions[f].get("provoked", {}).get(by, -9999)) <= PROVOCATION_TURNS

func regime_of(f: String) -> String:
	var gov = w.factions[f].get("info", {}).get("government", {})
	return str(gov.get("regime", "")) if gov is Dictionary else ""

func authoritarian(f: String) -> bool:
	return regime_of(f) == "authoritarian"

func disputed(f: String) -> bool:
	## Holds someone's core land, or someone holds ours.
	for n in neighbours(f):
		if claims(f, n) > 0 or claims(n, f) > 0:
			return true
	return false

func war_reason(f: String, target: String) -> String:
	## "" when f would not attack target now.
	if target == f or not w.factions[target]["alive"] or w.allied(f, target) or w.at_war(f, target) or w.in_truce(f, target):
		return ""
	var mine := power(f)
	var theirs := 0.0
	for d in coalition(target, f):
		theirs += power(d)
	if claims(f, target) > 0 and mine >= CLAIM_RATIO * theirs:
		return "claim"
	if provoked_by(f, target) and mine >= CLAIM_RATIO * theirs:
		return "provocation"
	var calm: bool = w.turn - int(w.factions[f].get("aggression_turn", -9999)) >= AGGRESSION_COOLDOWN
	if calm and authoritarian(f) and w.alliance_of(target) == "" and mine >= OPPORTUNITY_RATIO * maxf(theirs, 1.0):
		return "opportunity"
	return ""

func ready_for_war(f: String) -> bool:
	var fd: Dictionary = w.factions[f]
	return fd["alive"] and fd.get("ai", true) and fd.has("base_supply") and w.enemies_of(f).is_empty() \
		and str(fd.get("posture", "peace")) != "peace" and float(fd.get("stability", 0)) >= MIN_STABILITY \
		and float(fd.get("war_support", 0)) >= MIN_WAR_SUPPORT

func has_target(f: String) -> bool:
	## Someone we would attack once ready (used by the AI to mobilise in advance).
	for t in neighbours(f):
		if war_reason(f, t) != "":
			return true
	return false

func _tension() -> void:
	## Peacetime war support: lost land breeds revanche, autocrats drift toward war.
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or not fd.has("base_supply") or not w.enemies_of(f).is_empty():
			continue
		var lost := false
		for n in neighbours(f):
			if claims(f, n) > 0:
				lost = true
		var ws := float(fd["war_support"])
		if lost and ws < REVANCHE_CAP:
			fd["war_support"] = minf(REVANCHE_CAP, ws + REVANCHE)
		elif authoritarian(f) and ws < AUTOCRAT_CAP:
			fd["war_support"] = minf(AUTOCRAT_CAP, ws + AUTOCRAT)

const NO_FRONT_PEACE := 26       # turns without any contact after which two AI states end a war they cannot fight

func end_turn() -> void:
	_tension()
	_contacts()
	if w.turn % CHECK_EVERY != 0:
		return
	var ids: Array = w.factions.keys()
	ids.sort()
	for f in ids:
		if not ready_for_war(f) or w.rng.randf() >= WAR_CHANCE:
			continue
		for t in neighbours(f):
			var why := war_reason(f, t)
			if why != "":
				w.declare_war(f, t, {"claim": "claims", "provocation": Tx.t("exposed covert operations")}.get(why, Tx.t("a weak neighbour")))
				w.factions[f]["aggression_turn"] = w.turn
				break
	_join_pacts()
	_ceasefires()
	_no_front_peace()

func _contacts() -> void:
	## When two states at war last touched: neighbouring regions, or one holding the other's land.
	for k in w.wars:
		var p: PackedStringArray = k.split("|")
		if p.size() != 2 or not (w.factions.has(p[0]) and w.factions.has(p[1])):
			continue
		var wc: Dictionary = w.factions[p[0]].get("war_contact", {})
		w.factions[p[0]]["war_contact"] = wc
		if not wc.has(p[1]) or _touch(p[0], p[1]):
			wc[p[1]] = w.turn

func _touch(a: String, b: String) -> bool:
	for id in w.regions_of(a):
		if str(w.regions[id].get("core", "")) == b:
			return true
		for n in w.regions[id]["neighbors"]:
			if w.regions[n]["owner"] == b:
				return true
	for id in w.regions_of(b):
		if str(w.regions[id].get("core", "")) == a:
			return true
	return false

func _no_front_peace() -> void:
	for k in w.wars.duplicate():
		var p: PackedStringArray = k.split("|")
		if p.size() != 2 or not (w.factions.has(p[0]) and w.factions.has(p[1])):
			continue
		var a: Dictionary = w.factions[p[0]]
		var b: Dictionary = w.factions[p[1]]
		if not a.get("ai", true) or not b.get("ai", true) or str(a.get("movement", "")) != "" or str(b.get("movement", "")) != "":
			continue
		if w.turn - int(a.get("war_contact", {}).get(p[1], w.turn)) >= NO_FRONT_PEACE:
			w.make_peace(p[0], p[1])   # the war had no front: a quiet peace

func _ceasefires() -> void:
	## A defender that freed its whole homeland and stands stronger offers a ceasefire; the beaten
	## aggressor takes it. The line freezes where it is (occupied land stays occupied).
	for k in w.wars.duplicate():
		var p: PackedStringArray = k.split("|")
		if p.size() != 2:
			continue
		for pair in [[p[0], p[1]], [p[1], p[0]]]:
			var dfn: String = pair[0]
			var agg: String = pair[1]
			if not (w.factions.has(dfn) and w.factions.has(agg)) or not w.aggressor(agg, dfn) or w.aggressor(dfn, agg):
				continue
			if not w.factions[dfn].get("ai", true) or not w.factions[agg].get("ai", true):
				continue
			if claims(dfn, agg) == 0 and power(dfn) >= 1.5 * maxf(power(agg), 1.0):
				w.make_peace(dfn, agg)
				w.note("peace", Tx.t("%s and %s agree a ceasefire along the front") % [w._fname(dfn), w._fname(agg)], {"faction": dfn, "with": agg})
				break

func was_aggressive(f: String, weeks: int) -> bool:
	return w.turn - int(w.factions[f].get("aggression_turn", -9999)) <= weeks

func _join_pacts() -> void:
	## Non-aligned countries next to a fresh aggressor seek protection.
	for f in w.factions:
		var fd: Dictionary = w.factions[f]
		if not fd["alive"] or w.alliance_of(f) != "" or not fd.has("base_supply") or not w.enemies_of(f).is_empty():
			continue
		if not fd.get("ai", true) or float(fd.get("stability", 0)) < JOIN_STABILITY or disputed(f):
			continue
		var threat := ""
		for n in neighbours(f):
			if was_aggressive(n, THREAT_MEMORY):
				threat = n
		if threat == "":
			continue
		if w.rng.randf() >= JOIN_CHANCE:
			continue
		var regime := regime_of(f)
		var votes := {}
		for n in neighbours(f):
			var al: String = w.alliance_of(n)
			if al in PACTS and al != w.alliance_of(threat) and regime in PACT_REGIMES[al]:
				votes[al] = int(votes.get(al, 0)) + 1
		var best := ""
		for al in votes:
			if best == "" or votes[al] > votes[best]:
				best = al
		if best != "":
			fd["alliance"] = best
			w.note("alliance", Tx.t("%s joins %s, fearing %s") % [fd.get("name", f), Tx.t(best), w.factions[threat].get("name", threat)],
				{"faction": f, "alliance": best, "threat": threat})

# ------------------------------------------------------------------ the player's actions
## Each returns {"ok": bool, "text": String}; the text explains a refusal or the result.

const UNJUST_WAR_STABILITY := 10.0   # a war without a claim costs stability
const PROPAGANDA := {"supply": 100.0, "war_support": 5.0}
const REFORMS := {"supply": 150.0, "stability": 3.0}
const POLITICS_EVERY := 4            # turns between two political campaigns

func _r(ok: bool, text: String) -> Dictionary:
	return {"ok": ok, "text": text}

func _name(f: String) -> String:
	return str(w.factions.get(f, {}).get("name", f))

func can_declare(f: String, target: String) -> Dictionary:
	if not w.factions.has(target) or target == f or not w.factions[target]["alive"]:
		return _r(false, Tx.t("No such country"))
	if w.at_war(f, target):
		return _r(false, Tx.t("Already at war"))
	if w.allied(f, target):
		return _r(false, Tx.t("%s is an ally") % _name(target))
	if w.in_truce(f, target):
		return _r(false, Tx.t("Truce with %s until turn %d") % [_name(target), int(w.factions[f]["truce"][target])])
	var just := claims(f, target) > 0
	return _r(true, Tx.t("War over our land in %s") % _name(target) if just else Words.pick("Повода для войны нет. Такое решение вызовет недовольство внутри страны.", "There are no grounds for war. Such a decision will cause discontent at home."))

func declare(f: String, target: String) -> Dictionary:
	var c := can_declare(f, target)
	if not c["ok"]:
		return c
	var just := claims(f, target) > 0
	if not just and w.factions[f].has("stability"):
		w.factions[f]["stability"] = maxf(0.0, float(w.factions[f]["stability"]) - UNJUST_WAR_STABILITY)
	w.declare_war(f, target, "claims" if just else "")
	w.factions[f]["aggression_turn"] = w.turn
	return _r(true, Tx.t("%s declares war on %s") % [_name(f), _name(target)])

func offer_peace(f: String, enemy: String) -> Dictionary:
	## The enemy accepts unless its people still back the war (gc_nation.ACCEPT_PEACE) and it is winning.
	if not w.at_war(f, enemy):
		return _r(false, Tx.t("Not at war with %s") % _name(enemy))
	var ws := float(w.factions[enemy].get("war_support", 0.0))
	var theirs := power(enemy)
	var mine := power(f)
	if ws >= 50.0 and theirs >= mine:
		w.note("peace", Tx.t("%s offers peace; %s refuses") % [_name(f), _name(enemy)], {"faction": f, "with": enemy})
		return _r(false, Words.pick("%s отклоняет предложение о мире: правительство рассчитывает на победу.", "%s rejects the peace offer: its government expects to win.") % _name(enemy))
	w.make_peace(f, enemy)
	w.note("peace", Tx.t("%s offers peace; %s accepts") % [_name(f), _name(enemy)], {"faction": f, "with": enemy})
	return _r(true, Tx.t("Peace with %s") % _name(enemy))

func can_join(f: String, al: String) -> Dictionary:
	if not (al in PACTS):
		return _r(false, Tx.t("Only NATO and CSTO take members"))
	if w.alliance_of(f) == al:
		return _r(false, Tx.t("Already in %s") % Tx.t(al))
	if w.alliance_of(f) != "":
		return _r(false, Tx.t("Leave %s first") % Tx.t(w.alliance_of(f)))
	if not (regime_of(f) in PACT_REGIMES[al]):
		return _r(false, Tx.t("%s does not take a %s") % [Tx.t(al), Tx.t(regime_of(f).replace("_", " "))])
	if disputed(f):
		return _r(false, Tx.t("%s does not take a country with border disputes") % Tx.t(al))
	for e in w.enemies_of(f):
		if w.alliance_of(e) == al:
			return _r(false, Tx.t("At war with a %s member") % Tx.t(al))
	if not w.enemies_of(f).is_empty():
		return _r(false, Tx.t("%s does not take a country at war") % Tx.t(al))
	return _r(true, Tx.t("Join %s") % Tx.t(al))

func join(f: String, al: String) -> Dictionary:
	var c := can_join(f, al)
	if not c["ok"]:
		return c
	w.factions[f]["alliance"] = al
	w.note("alliance", Tx.t("%s joins %s") % [_name(f), Tx.t(al)], {"faction": f, "alliance": al})
	return _r(true, Tx.t("%s joins %s") % [_name(f), Tx.t(al)])

func leave(f: String) -> Dictionary:
	var al: String = w.alliance_of(f)
	if al == "":
		return _r(false, Tx.t("Not in an alliance"))
	if not w.enemies_of(f).is_empty():
		return _r(false, Tx.t("Cannot leave an alliance during a war"))
	w.factions[f]["alliance"] = ""
	w.note("alliance", Tx.t("%s leaves %s") % [_name(f), Tx.t(al)], {"faction": f, "alliance": al})
	return _r(true, Tx.t("%s leaves %s") % [_name(f), Tx.t(al)])

func _politics(f: String, cost: float) -> Dictionary:
	var fd: Dictionary = w.factions[f]
	if not fd.has("stability"):
		return _r(false, Tx.t("No politics for this faction"))
	var left: int = int(fd.get("politics_turn", -99)) + POLITICS_EVERY - w.turn
	if left > 0:
		return _r(false, Tx.one(Tx.t("Next campaign in %d turns") % left))
	if float(fd["stock"]["supply"]) < cost:
		return _r(false, Tx.t("Needs %.0f supply") % cost)
	fd["stock"]["supply"] = float(fd["stock"]["supply"]) - cost
	fd["politics_turn"] = w.turn
	return _r(true, "")

func propaganda(f: String) -> Dictionary:
	var c := _politics(f, PROPAGANDA["supply"])
	if not c["ok"]:
		return c
	w.factions[f]["war_support"] = minf(100.0, float(w.factions[f]["war_support"]) + PROPAGANDA["war_support"])
	return _r(true, Words.pick("По стране прошли концерты и встречи с военными. Уверенность в победе выросла.", "Concerts and meetings with soldiers were held across the country. Confidence in victory has grown."))

func reforms(f: String) -> Dictionary:
	var c := _politics(f, REFORMS["supply"])
	if not c["ok"]:
		return c
	w.factions[f]["stability"] = minf(100.0, float(w.factions[f]["stability"]) + REFORMS["stability"])
	return _r(true, Words.pick("Правительство выплатило задержанные пенсии и восстановило городской транспорт. Протестов стало меньше.", "The government paid the overdue pensions and restored public transport. There are fewer protests."))
