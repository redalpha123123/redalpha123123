extends RefCounted
## Diplomacy of a world war: the player's side of it. Who goes to war and who changes sides in this world is told by the events
## (gc_events) and by the player; the computer countries start no wars and make no peace of their own.
##   declare(f, target)      war with a country and with the bloc that stands behind it
##   offer_peace(f, enemy)   the leader of a bloc speaks for its members; peace_mood() says how ready the other side is, and why
##   join(f, bloc)           into a bloc and into the wars of its leader, when mood() finds that the bloc wants us
##   leave(f)                out of it; the wars go on, the troops come home from the land of the old friends
##   side_with(f, bloc)      two blocs with the same enemy open their land to each other
## The rules of the blocs themselves are in gc_total. Peace keeps a truce for gc_world.TRUCE_TURNS. State lives in factions (saved with the world).

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const THREAT_MEMORY := 52
const PROVOCATION_TURNS := 26     # an exposed operation is a reason for war this long
const BLOC_LOCK := 24             # a country that has just joined a bloc stays in it for half a year
const WELCOME := 50               # the mood from which a bloc takes a country in
const DEMOCRACIES := ["full_democracy", "flawed_democracy"]

var w = null

func _init(world) -> void:
	w = world

func _total():
	## The rules of the blocs (gc_total); the world knows them through the hook that draws neutrals into a war.
	return w.drawn.get_object() if w.drawn.is_valid() else null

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

const PACTS := []                     # nobody asks for entry by petition any more; the old embassy window in gc_screen still looks here
const PACT_REGIMES := {"NATO": []}      # a programme of 2027 (gc_focus) still asks who may join that alliance: nobody

func disputed(f: String) -> bool:
	## Holds someone's core land, or someone holds ours.
	return neighbours(f).any(func(n): return claims(f, n) > 0 or claims(n, f) > 0)

func was_aggressive(f: String, weeks: int) -> bool:
	return w.turn - int(w.factions[f].get("aggression_turn", -9999)) <= weeks

func end_turn() -> void:
	## Nothing happens by itself: see above.
	pass

# ------------------------------------------------------------------ words

func the(f: String) -> String:
	## The name of a country inside a sentence.
	var n := _name(f)
	return ("the " + n) if n.begins_with("United ") or n in ["Soviet Union", "Netherlands", "British Raj", "Dominican Republic", "Chinese Communists"] else n

func upper(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

func several(list: Array, most := 4) -> String:
	## "Canada, Australia and 5 more".
	var names: Array = list.slice(0, most).map(func(f): return the(f))
	if list.size() > most:
		return ", ".join(names) + " and %d more" % (list.size() - most)
	return names[0] if names.size() == 1 else (", ".join(names.slice(0, -1)) + " and " + names[-1] if names.size() > 1 else "")

func date_of(turn: int) -> String:
	var d: Dictionary = w.date_at(turn)
	return "%s %d" % [["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][clampi(int(d["month"]), 1, 12) - 1], int(d["year"])]

# ------------------------------------------------------------------ war
## Each action returns {"ok": bool, "text": String}; the text explains a refusal or the result.

const UNJUST_WAR_STABILITY := 6.0    # a war without a claim costs stability, half as much when the country is at war already
const PROPAGANDA := {"supply": 100.0, "war_support": 5.0}
const REFORMS := {"supply": 150.0, "stability": 3.0}
const POLITICS_EVERY := 4            # turns between two political campaigns

func _r(ok: bool, text: String) -> Dictionary:
	return {"ok": ok, "text": text}

func _name(f: String) -> String:
	return str(w.factions.get(f, {}).get("name", f))

func _exile(f: String) -> bool:
	return not w.factions[f]["alive"]

func _unjust(f: String, target: String) -> float:
	## The stability a declaration of war costs.
	if not w.factions[f].has("stability") or provoked_by(f, target) or claims(f, target) > 0:
		return 0.0
	return UNJUST_WAR_STABILITY * (1.0 if w.enemies_of(f).is_empty() else 0.5)

func _drawn_to(attacker: String, target: String) -> String:
	## The bloc a neutral finds itself in when one side of the great war attacks it (gc_total.drawn_in), "" when it stays alone.
	var t = _total()
	if t == null or w.alliance_of(target) != "" or w.alliance_of(attacker) == "":
		return ""
	var best := ""
	var most := 0.0
	for e in w.enemies_of(attacker):
		var al: String = w.alliance_of(e)
		if al != "" and al != w.alliance_of(attacker) and t.LEADERS.has(al) and float(w.factions[e].get("base_supply", 0.0)) > most:
			most = float(w.factions[e].get("base_supply", 0.0))
			best = al
	return best

func can_declare(f: String, target: String) -> Dictionary:
	if not w.factions.has(target) or target == f or not w.factions[target]["alive"]:
		return _r(false, Tx.t("No such country"))
	if _exile(f):
		return _r(false, "Our government is in exile and has no armies of its own to send.")
	if w.at_war(f, target):
		return _r(false, "We are already at war with %s." % the(target))
	if w.alliance_of(f) != "" and w.alliance_of(f) == w.alliance_of(target):
		return _r(false, "%s belongs to our own bloc." % upper(the(target)))
	if w.allied(f, target):
		return _r(false, "%s fights on our side." % upper(the(target)))
	if w.in_truce(f, target):
		return _r(false, "A truce with %s holds until %s." % [the(target), date_of(int(w.factions[f]["truce"][target]))])
	for g in coalition(target, f).slice(1):
		if w.in_truce(f, g) and not w.at_war(f, g):
			return _r(false, "%s would come to its defence, and our truce with that country holds until %s." % [upper(the(g)), date_of(int(w.factions[f]["truce"][g]))])
	var with: Array = coalition(target, f).slice(1).filter(func(g): return not w.at_war(f, g) and not w.allied(f, g))
	var t := "%s comes to its defence." % upper(several(with)) if with.size() == 1 else ("%s come to its defence." % upper(several(with)) if not with.is_empty() else "")
	var to := _drawn_to(f, target)
	if to != "":
		t = "%s will join %s." % [upper(the(target)), _total().name_of(to)]
	if t == "":
		t = "Nobody comes to its defence."
	var price := _unjust(f, target)
	if price > 0.0:
		t += " We have no grounds for this war, and stability at home falls by %d." % roundi(price)
	elif claims(f, target) > 0:
		t += " It holds land that is ours, and the country will understand this war."
	return _r(true, t)

func declare(f: String, target: String) -> Dictionary:
	var c := can_declare(f, target)
	if not c["ok"]:
		return c
	var price := _unjust(f, target)
	if price > 0.0:
		w.factions[f]["stability"] = maxf(0.0, float(w.factions[f]["stability"]) - price)
	w.declare_war(f, target, "claims" if claims(f, target) > 0 else "")
	w.factions[f]["aggression_turn"] = w.turn
	_settle(f)
	return _r(true, Tx.t("%s declares war on %s") % [upper(the(f)), the(target)] + ".")

func _settle(f: String) -> void:
	## After any change of sides between two weeks: nobody stays on land that is closed to him, the ways over the sea and the supply
	## are counted anew, and the player's aim follows.
	var t = _total()
	if t == null:
		return
	t.strays()
	t.sim.sea.refresh()
	t.sim.roads_changed()
	t.sim.outcome.follow(f)

# ------------------------------------------------------------------ peace

const TIRED := 50.0               # an enemy whose will to go on is below this signs
const WORN_OUT := 20.0            # a people that backs the war as little as this wants peace at any price

func speaks_for(f: String) -> Array:
	## Whom the signature of f binds: the leader of a bloc signs for all of it, also for the governments in exile; every other country for itself.
	var t = _total()
	var al: String = w.alliance_of(f)
	if t != null and al != "" and t.leader(al) == f:
		return w.factions.keys().filter(func(g): return w.alliance_of(g) == al and t.living(g))
	return [f]

func peace_mood(f: String, enemy: String) -> Dictionary:
	## {ok: the enemy would sign, text: why or why not in one line, ready: 0..1, talk_to: whom to ask instead, ""}.
	var out := {"ok": false, "text": "", "ready": 0.0, "talk_to": ""}
	if not w.at_war(f, enemy):
		out["text"] = "We are not at war with %s." % the(enemy)
		return out
	var t = _total()
	var fd: Dictionary = w.factions[enemy]
	var al: String = w.alliance_of(enemy)
	var head: String = t.leader(al) if t != null and al != "" else ""
	var lost: float = 1.0 - clampf(t.home_share(enemy), 0.0, 1.0) if t != null else 0.0
	var will := float(fd.get("war_support", 50.0))
	if head != "" and head != enemy and w.at_war(f, head) and lost < 0.5 and will >= 30.0:
		out["talk_to"] = head
		out["text"] = "%s signs no peace of its own while %s fights on. Offer peace to %s, which speaks for the whole bloc." % [upper(the(enemy)), the(head), the(head)]
		return out
	# The will to go on: the mood of the people, who is stronger, what is lost already, how long it has lasted.
	var ours := 0.0
	for g in w.enemies_of(enemy):
		ours += power(g)
	var theirs := power(enemy)
	for g in (t.members(al) if t != null and al != "" else []):
		if g != enemy and w.at_war(f, g):
			theirs += power(g)
	var odds := clampf((ours / maxf(1.0, theirs) - 1.0) * 20.0, -15.0, 40.0)
	var began := maxi(int(fd.get("attacked", {}).get(f, 0)), int(w.factions[f].get("attacked", {}).get(enemy, 0)))
	var long := minf(25.0, (w.turn - began) / 4.0)
	var proud := 20.0 if head == enemy else 0.0       # it answers for its partners too
	var tired := will < WORN_OUT
	will += 25.0 + proud - odds - 80.0 * lost - long
	if tired:
		will = minf(will, TIRED - 1.0)
	out["ok"] = will < TIRED
	out["ready"] = clampf(1.0 - (will - TIRED) / 90.0, 0.0, 1.0)
	if out["ok"]:
		out["text"] = "%s would sign: %s." % [upper(the(enemy)), "a large part of the country is lost" if lost >= 0.25 else ("its people are tired of the war" if float(fd.get("war_support", 50.0)) < 45.0 else "it no longer believes that it can win")]
	elif w.turn - began < 12:
		out["text"] = "%s refuses: the war has only begun." % upper(the(enemy))
	elif odds <= 0.0:
		out["text"] = "%s refuses: it is stronger than we are and expects to win." % upper(the(enemy))
	elif float(fd.get("war_support", 50.0)) >= 60.0:
		out["text"] = "%s refuses: its people stand behind the war. Defeats and lost land would change that." % upper(the(enemy))
	else:
		out["text"] = "%s refuses for now: %s." % [upper(the(enemy)), "it has lost little of its own land" if lost < 0.1 else "it still hopes to turn the war around"]
	return out

func offer_peace(f: String, enemy: String) -> Dictionary:
	## The line freezes where the troops stand: what has been taken stays taken.
	var m := peace_mood(f, enemy)
	if not m["ok"]:
		if m["talk_to"] == "" and w.at_war(f, enemy):
			w.note("peace", Tx.t("%s offers peace; %s refuses") % [_name(f), _name(enemy)], {"faction": f, "with": enemy})
		return _r(false, m["text"])
	var mine := speaks_for(f)
	var theirs := speaks_for(enemy)
	w.hush = true
	for a in mine:
		for b in theirs:
			w.make_peace(a, b)
	w.hush = false
	var more: int = mine.size() + theirs.size() - 2
	w.note("peace", Tx.t("%s offers peace; %s accepts") % [_name(f), _name(enemy)] + (". Their partners sign too" if more > 0 else ""), {"faction": f, "with": enemy})
	_settle(f)
	return _r(true, "Peace with %s%s. Everybody keeps the land he holds, and the truce lasts a year." % [the(enemy), " and its bloc" if theirs.size() > 1 else ""])

# ------------------------------------------------------------------ blocs

func blocs() -> Array:
	## The blocs that have a leader today: [{id, name, leader, members, foes: enemies of the leader, sides: blocs that fight together with it}].
	var t = _total()
	var out := []
	if t == null:
		return out
	for al in t.BLOCS:
		var all: Array = t.members(al)
		if all.is_empty():
			continue
		var head: String = t.leader(al)
		all.sort_custom(func(a, b): return a == head or (b != head and float(w.factions[a].get("base_supply", 0.0)) > float(w.factions[b].get("base_supply", 0.0))))
		out.append({"id": al, "name": t.name_of(al), "leader": head, "members": all, "foes": w.enemies_of(head),
			"sides": t.BLOCS.keys().filter(func(x): return x != al and w.pacts.has(w.war_key(al, x)) and not t.members(x).is_empty())})
	return out

func mood(f: String, al: String) -> Dictionary:
	## How a bloc looks at a country that wants to join: {score 0..100, text: one line that names what weighs most}.
	var t = _total()
	var head: String = t.leader(al) if t != null else ""
	if head == "":
		return {"score": 0, "text": ""}
	var plus := []                  # [weight, words]
	var minus := []
	var common: Array = w.enemies_of(f).filter(func(e): return w.at_war(e, head))
	if not common.is_empty():
		plus.append([25, "we have the same enemy, %s" % the(common[0])])
	if t.state(f) == "exile" and w.enemies_of(head).any(func(e): return t.home_share_by(f, e) >= 0.5):
		plus.append([35, "our homeland is in the hands of its enemies"])
	var ours: bool = regime_of(f) in DEMOCRACIES
	var theirs: bool = regime_of(head) in DEMOCRACIES
	if ours and theirs:
		plus.append([15, "both countries are democracies"])
	elif ours:
		minus.append([25, "it does not trust a democracy"])
	elif al == "COMINTERN":
		minus.append([15, "it does not trust our government"])
	elif not theirs:
		plus.append([5, "our governments are of the same kind"])
	if theirs and was_aggressive(f, THREAT_MEMORY):
		minus.append([30, "we have started a war of our own within the last year"])
	if t.members(al).any(func(g): return claims(f, g) > 0 or claims(g, f) > 0):
		minus.append([20, "a member of the bloc quarrels with us over land"])
	if w.turn - int(w.factions[f].get("left_bloc", {}).get(al, -9999)) <= 2 * THREAT_MEMORY:
		minus.append([30, "we have left this bloc before"])
	var score := WELCOME
	for x in plus:
		score += x[0]
	for x in minus:
		score -= x[0]
	var yes := score >= WELCOME
	var why: Array = plus if yes else minus
	why.sort_custom(func(a, b): return a[0] > b[0])
	return {"score": clampi(score, 0, 100), "text": "%s %s%s." % [upper(the(head)), "would welcome us" if yes else "does not want us", (": " + why[0][1]) if not why.is_empty() else ""]}

func can_join(f: String, al: String) -> Dictionary:
	## Only a bloc whose members are not our enemies, out of no other bloc, and only when its leader wants us.
	var t = _total()
	if t == null or not t.BLOCS.has(al):
		return _r(false, "There is no such bloc.")
	var name: String = t.name_of(al)
	if t.leader(al) == "":
		return _r(false, "Nobody leads %s any more." % name)
	var now: String = w.alliance_of(f)
	if now == al:
		return _r(false, "We belong to %s already." % name)
	var foes: Array = t.members(al).filter(func(g): return w.at_war(f, g))
	if not foes.is_empty():
		return _r(false, "We are at war with %s. Peace comes first." % several(foes))
	if now != "" and t.members(now).any(func(g): return g != f):
		return _r(false, "We lead %s." % t.name_of(now) if t.leader(now) == f else "We belong to %s and would have to leave it first." % t.name_of(now))
	var new_foes: Array = w.enemies_of(t.leader(al)).filter(func(g): return g != f and not w.at_war(f, g) and w.alliance_of(g) != al)
	for g in new_foes:
		if w.in_truce(f, g) and t.state(f) != "exile":       # a peace that the occupier has dictated binds nobody
			return _r(false, "%s is at war with %s, and we have signed a truce with that country until %s." % [upper(the(t.leader(al))), the(g), date_of(int(w.factions[f]["truce"][g]))])
	var m := mood(f, al)
	if int(m["score"]) < WELCOME:
		return _r(false, m["text"])
	return _r(true, m["text"] + (" We would be at war with %s at once." % several(new_foes) if not new_foes.is_empty() else ""))

func join(f: String, al: String) -> Dictionary:
	var c := can_join(f, al)
	if not c["ok"]:
		return c
	var t = _total()
	t.enter(f, al)
	for g in w.factions:             # also with a government in exile that belongs to the bloc
		if w.alliance_of(g) == al and w.at_war(f, g):
			w.make_peace(f, g)
	w.factions[f]["bloc_turn"] = w.turn
	_settle(f)
	return _r(true, "%s joins %s." % [upper(the(f)), t.name_of(al)])

func can_leave(f: String) -> Dictionary:
	var al: String = w.alliance_of(f)
	var t = _total()
	if al == "" or t == null:
		return _r(false, "We belong to no bloc.")
	if _exile(f) or t.state(f) == "exile":
		return _r(false, "Our government lives in exile among its allies and cannot leave them.")
	var others: Array = t.members(al).filter(func(g): return g != f)
	if t.leader(al) == f and not others.is_empty():
		return _r(false, "We lead %s, and a leader does not leave his own bloc." % t.name_of(al))
	var since := int(w.factions[f].get("bloc_turn", -9999))
	if w.turn - since < BLOC_LOCK:
		return _r(false, "We have only just joined %s. We are bound to it until %s." % [t.name_of(al), date_of(since + BLOC_LOCK)])
	var away: int = w.armies_of(f).filter(func(a): return w.regions[a["region"]]["owner"] in others).size()
	var said := "Stability at home falls by %d." % roundi(_leaving(f))
	if away > 0:
		said += (" %d armies come home from the land of our old allies." % away) if away > 1 else " One army comes home from the land of our old allies."
	if not w.enemies_of(f).is_empty():
		said += " The war with %s goes on until we make peace." % several(w.enemies_of(f), 2)
	return _r(true, said)

func _leaving(f: String) -> float:
	return 5.0 if w.enemies_of(f).is_empty() else 10.0

func leave(f: String) -> Dictionary:
	var c := can_leave(f)
	if not c["ok"]:
		return c
	var al: String = w.alliance_of(f)
	var t = _total()
	var fd: Dictionary = w.factions[f]
	if fd.has("stability"):
		fd["stability"] = maxf(0.0, float(fd["stability"]) - _leaving(f))
	fd["alliance"] = ""
	fd.get_or_add("left_bloc", {})[al] = w.turn
	w.note("alliance", "%s leaves %s" % [_name(f), t.name_of(al)], {"faction": f, "alliance": al})
	_settle(f)
	return _r(true, "%s leaves %s." % [upper(the(f)), t.name_of(al)])

func can_side(f: String, al: String) -> Dictionary:
	## Two blocs side by side: the leaders have a common enemy and are not at war with anybody in the other bloc.
	var t = _total()
	var mine: String = w.alliance_of(f)
	if t == null or mine == "" or mine == al or t.leader(mine) != f or t.leader(al) == "" or w.pacts.has(w.war_key(mine, al)):
		return _r(false, "")
	var head: String = t.leader(al)
	if t.members(mine).any(func(a): return t.members(al).any(func(b): return w.at_war(a, b))):
		return _r(false, "Members of the two blocs are at war with each other.")
	var common: Array = w.enemies_of(f).filter(func(e): return w.at_war(e, head))
	if common.is_empty():
		return _r(false, "The two blocs have no common enemy.")
	return _r(true, "The two blocs fight %s together: our troops may use their ports and land, and theirs may use ours." % the(common[0]))

func side_with(f: String, al: String) -> Dictionary:
	var c := can_side(f, al)
	if not c["ok"]:
		return c
	var t = _total()
	t.pact(w.alliance_of(f), al)
	w.note("alliance", "%s and %s fight side by side" % [upper(t.name_of(w.alliance_of(f))), t.name_of(al)], {"faction": f, "alliance": al})
	_settle(f)
	return _r(true, "%s and %s fight side by side from now on." % [upper(t.name_of(w.alliance_of(f))), t.name_of(al)])

# ------------------------------------------------------------------ at home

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
