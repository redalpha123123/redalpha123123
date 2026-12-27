extends RefCounted
## BattleOrder -> Defilade mission.json (format version 1, fields as in the game's shipped missions),
## and the mission_system state at the end of a match -> BattleResult.
## GDScript twin of tools/mission_gen.py and tools/mission_result.py; keep them in step.

const Kit := preload("gc_kit.gd")
const Battlefield := preload("gc_battlefield.gd")
const Ground := preload("gc_ground.gd")
const Layout := preload("gc_layout.gd")
const Words := preload("gc_text_field.gd")
const Raids := preload("gc_raids.gd")
const Targets := preload("gc_targets.gd")
const DEFAULT_MAP := "W2-1C4T-R1H1W1-F-4ZK2"
const OBJECTIVE := [1417, 1640]
const APPROACH := [1417, 1330]
const RULES := {"player": "WEST", "general": "OFF",
	"leave_out": ["economy", "reserve", "morale", "zones", "utility", "drops", "air"]}
const REAR := ["economy", "reserve"]       # on where the player has troops and stores behind him (gc_purse.gd)
const SIDES := ["BLUE", "RED"]   # side 0 is the player, side 1 the enemy

const FOOT := ["rifles", "mg", "at", "atgm", "mortar", "recon", "sf", "snipers"]      # a machine brings no men to the rear: with it in the count everybody had to get out alive

static func from_order(order: Dictionary) -> Dictionary:
	## order["kits"]: whose weapons [the player, the enemy] have (gc_kit.gd factions).
	return Words.mission(Kit.guns(_built(order), order.get("kits", [Kit.WEST, Kit.EAST])))

static func _built(order: Dictionary) -> Dictionary:
	var kind := str(order.get("type", "hold"))
	if kind == "raid":
		return Ground.lay(Layout.turn(raid_mission(order), int(order.get("side", 0))), order)
	if kind == "ambush":
		return Ground.lay(ambush_mission(order), order)
	var m: Dictionary = take_mission(order) if kind == "take" else hold_mission(order)
	m = Ground.lay(Layout.turn(Targets.lay(Battlefield.dress(m, order), order), int(order.get("side", 0))), order)      # trenches, guns, reserves: what the map prepared; the holes of the battles before
	# The game writes the name of the place on its task card: "Take BELGOROD", not "Take OBJECTIVE".
	return _renamed(m, "OBJECTIVE", str(order["place"]).to_upper()) if str(order.get("place", "")) != "" else m

static func goals(m: Dictionary) -> Dictionary:
	## The places the objectives speak of, in the words of the game's task card: name -> metres of the map.
	var out := {}
	for o in m.get("objectives", []):
		for k in ["place", "to"]:
			var at: Dictionary = m["names"].get(str(o.get(k, "")), {})
			var p = at.get("zone", at.get("point"))
			if p is Array:
				out[str(o[k])] = Vector2(float(p[0]), float(p[1]))
	return out

static func _renamed(x, from: String, to: String):
	if x is Dictionary:
		var out := {}
		for k in x:
			out[to if k is String and k == from else k] = _renamed(x[k], from, to)
		return out
	if x is Array:
		return x.map(func(v): return _renamed(v, from, to))
	return to if x is String and x == from else x

static func _base(order: Dictionary) -> Dictionary:
	var rules := RULES.duplicate(true)
	if not order.get("purse", {}).is_empty():
		rules["leave_out"] = rules["leave_out"].filter(func(x): return not x in REAR)
	return {"version": 1, "name": order["name"], "title": order.get("title", str(order["name"]).to_upper()),
		"blurb": "",
		"map": _map(order), "rules": rules}

static func _map(order: Dictionary) -> Dictionary:
	## The generator code, plus the front switches the game keeps next to it (campaigns/front.json "front").
	var m := {"from": order.get("map", DEFAULT_MAP)}
	var look: Dictionary = order.get("look", {})
	if not look.is_empty():
		m["seed"] = int(look.get("map_seed", 4242))
		m["autumn"] = bool(look.get("autumn", false))
		m["desert"] = bool(look.get("desert_map", false))
		m["soviet"] = bool(look.get("soviet_city", false))
		m["capital"] = bool(look.get("capital", false))
		m["industrial"] = bool(look.get("industrial_town", false))
	return m

static func hold_mission(order: Dictionary) -> Dictionary:
	var m := _base(order)
	var defenders: Array = order.get("defenders", ["rifles", "rifles", "mg"])
	var attackers: Array = order.get("attackers", [["rifles", "rifles"], ["rifles", "mg"]])
	var groups := [{"name": "OUR POSITION", "side": "PLAYER", "units": defenders, "at": "OBJECTIVE", "dug": int(order.get("dug", 2)),
		"auto": {"do": "HOLD", "place": "OBJECTIVE"}}]
	var triggers := []
	for i in attackers.size():
		var group := "ENEMY WAVE %d" % (i + 1)
		groups.append({"name": group, "side": "ENEMY", "units": attackers[i], "at": "OBJECTIVE",
			"arrive": {"from": "APPROACH", "walk": "APPROACH"}})      # no order: the game's general leads them
		triggers.append({"name": "WAVE %d" % (i + 1), "when": wave_time(i),
			"then": [{"send": group}, {"radio": "The enemy is coming. Wave %d on the approach." % (i + 1)}]})
	m["names"] = {"OBJECTIVE": {"zone": OBJECTIVE, "r": 55}, "APPROACH": {"point": APPROACH}}
	m["groups"] = groups
	# Defilade's own general leads every enemy group without an order of the mission. Only when they attack: in our attacks he
	# opens fire with their guns on the men walking up (46 of 76 dead in ninety seconds), and the game's own attack missions do without him.
	m["rules"]["general"] = "FULL"
	m["objectives"] = [{"name": "HOLD THE POSITION", "do": "DEFEND", "for": order.get("hold", "4:00"), "place": "OBJECTIVE"}]
	m["triggers"] = triggers
	if str(order.get("type", "")) == "delay":
		# Hold them up, then bring out who is left. Their armour follows a minute and a half after the word to go: with the usual
		# second wave it came at that very minute and shot everybody in the open.
		for i in range(1, triggers.size()):
			triggers[i]["when"] = {"after": "%d:30" % (3 + 2 * i)}
		m["names"]["THE REAR"] = {"zone": [1417, 1840], "r": 45}
		m["objectives"] = [{"name": "HOLD THE POSITION", "do": "DELAY", "for": "4:00", "place": "OBJECTIVE"},
			{"name": "FALL BACK", "do": "REACH", "place": "THE REAR", "after": "HOLD THE POSITION", "count": maxi(2, defenders.filter(func(u): return u in FOOT).size() * 2)}]
		triggers.append({"name": "GO", "when": {"done": "HOLD THE POSITION"}, "then": [{"radio": "Enough! Everybody back to the rear, now."}]})
		triggers.append({"name": "TOO LATE", "when": {"after": "12:00"}, "then": [{"fail": "FALL BACK"}]})
	return m

static func wave_time(i: int) -> Dictionary:
	## The rhythm of Defilade's own preset "defend the line": the first wave after a minute and a half, the next one when half of
	## the last is gone or the time is up.
	if i == 0:
		return {"after": "1:30"}
	return {"any": [{"half": "ENEMY WAVE %d" % i}, {"after": "%d:00" % (2 + 2 * i)}]}

static func take_mission(order: Dictionary) -> Dictionary:
	var m := _base(order)
	m["names"] = {"OBJECTIVE": {"zone": OBJECTIVE, "r": 55}, "START": {"point": APPROACH}}
	m["groups"] = [
		{"name": "OUR ASSAULT", "side": "PLAYER", "units": order.get("player", ["rifles", "rifles", "mg"]), "at": "START"},
		{"name": "ENEMY HOLDING FORCE", "side": "ENEMY", "units": order.get("enemy", ["rifles", "mg"]), "at": "OBJECTIVE",
			"dug": mini(1, int(order.get("dug", 1))), "order": {"do": "DEFEND AN AREA", "place": "OBJECTIVE"}}]
	m["objectives"] = [
		{"name": "TAKE THE OBJECTIVE", "do": "TAKE", "place": "OBJECTIVE"},
		{"name": "HOLD THE OBJECTIVE", "do": "HOLD", "place": "OBJECTIVE", "for": order.get("hold", "2:00"),
			"after": "TAKE THE OBJECTIVE"}]
	m["triggers"] = []
	return m

const HIDE := [1375, 1650]
const EXIT := [1417, 1850]

const RAID_HOME := [1335, 1470]      # the party has crept up in the dark: 180 m from the camp, on its flank

static func raid_mission(order: Dictionary) -> Dictionary:
	## In, destroy the camp, out again before their reserve closes the way.
	var m := _base(order)
	m["names"] = {"CAMP": {"zone": OBJECTIVE, "r": 55}, "HOME": {"zone": RAID_HOME, "r": 45}, "EAST ENTRY": {"point": [1690, 1470]}}
	m["groups"] = [
		{"name": "OUR RAIDERS", "side": "PLAYER", "units": order["player"], "at": "HOME", "auto": {"do": "ATTACK", "place": "CAMP"}},
		{"name": "GUARDS", "side": "ENEMY", "units": order["enemy"], "at": "CAMP", "order": {"do": "HOLD", "place": "CAMP"}}]
	m["objectives"] = [{"name": "RAID THE CAMP", "do": "RAID", "place": "CAMP", "groups": ["GUARDS"], "to": "HOME"}]
	m["triggers"] = [{"name": "THE ORDER", "when": {"after": "0:05"}, "then": [{"radio": "Hit the camp, then straight back. Their reserve is minutes away."}]},
		{"name": "TOO LATE", "when": {"after": "14:00"}, "then": [{"fail": "RAID THE CAMP"}]}]
	if not order.get("cover", []).is_empty():
		# The officers fire it at once (gc_lead.gd); the radio speaks to a player who has taken command.
		m["names"]["MORTAR PIT"] = {"zone": [1417, 1300], "r": 25}
		m["groups"].append({"name": "OUR MORTAR", "side": "PLAYER", "units": order["cover"], "at": "MORTAR PIT"})
		m["triggers"].append({"name": "OUR MORTAR IS READY", "when": {"after": "0:12"}, "then": [{"radio": "The mortar waits for your order: put its fire on the camp, go in while they keep their heads down."}]})
	if not order.get("late", []).is_empty():
		m["groups"].append({"name": "THEIR RESERVE", "side": "ENEMY", "units": order["late"], "at": "CAMP",
			"arrive": {"from": "EAST ENTRY", "walk": "EAST ENTRY"}, "order": {"do": "COUNTERATTACK", "place": "CAMP"}})
		m["triggers"].append({"name": "THEIR RESERVE", "when": {"after": "5:00"}, "then": [{"send": "THEIR RESERVE"}, {"radio": "Their reserve is coming from the east. Get out!"}]})
	m["briefing"] = [{"from": "HOME", "draw": "arrow", "to": "CAMP", "ink": "blue"},
		{"note": "Their camp. Destroy it and come home.", "on": "CAMP", "ink": "black", "objective": "RAID THE CAMP"}]
	return Raids.mission(m, order) if Raids.has(order.get("aim", "")) else m

static func ambush_mission(order: Dictionary) -> Dictionary:
	## The convoy drives from the north, halts next to our hiding place and then goes on; it must not reach the south.
	## The halt matters: the way between two points follows the roads of the generated map and may pass far from us.
	var m := _base(order)
	m["names"] = {"OBJECTIVE": {"zone": OBJECTIVE, "r": 90}, "HIDE": {"zone": HIDE, "r": 30}, "HALT": {"zone": OBJECTIVE, "r": 25}, "APPROACH": {"point": APPROACH}, "EXIT": {"zone": EXIT, "r": 40}}
	m["groups"] = [
		{"name": "OUR AMBUSH", "side": "PLAYER", "units": order["player"], "at": "HIDE", "auto": {"do": "HOLD", "place": "HIDE"}},
		{"name": "THE CONVOY", "side": "ENEMY", "units": order["enemy"].filter(func(u): return u != "rifles"), "at": "APPROACH",
			"arrive": {"from": "APPROACH"}, "order": {"do": "MOVE", "place": "HALT"}},
		{"name": "THEIR ESCORT", "side": "ENEMY", "units": ["rifles"], "at": "APPROACH", "arrive": {"from": "APPROACH"}, "order": {"do": "MOVE", "place": "HALT"}}]
	m["objectives"] = [{"name": "AMBUSH THE CONVOY", "do": "STOP THE CONVOY", "groups": ["THE CONVOY"], "place": "EXIT"}]
	m["triggers"] = [{"name": "THE CONVOY SETS OFF", "when": {"after": "1:00"}, "then": [{"send": "THE CONVOY"}, {"send": "THEIR ESCORT"}, {"radio": "The convoy is on the road. It will halt next to you. Let them in, then hit them."}]},
		{"name": "THE CONVOY GOES ON", "when": {"after": "6:00"}, "then": [{"do": {"do": "MOVE", "place": "EXIT"}, "order": "THE CONVOY"}, {"do": {"do": "MOVE", "place": "EXIT"}, "order": "THEIR ESCORT"}, {"radio": "They are starting their engines!"}]},
		{"name": "TOO LATE", "when": {"after": "12:00"}, "then": [{"fail": "AMBUSH THE CONVOY"}]}]
	m["briefing"] = [{"from": "APPROACH", "draw": "arrow", "to": "EXIT", "ink": "red"},
		{"note": "They halt here. Wait, then hit them.", "on": "OBJECTIVE", "ink": "black", "objective": "AMBUSH THE CONVOY"}]
	return m

const GEAR := {5: "tank", 6: "ifv", 8: "artillery", 9: "artillery"}      # Defilade's unit kind (campaign_unit.gd Kind) -> our unit

static func enlist(roster: Dictionary, units: Array) -> void:
	## Remembers every unit seen on the field: {unit id: {side, kind, who: {man id: true}, hulls}}.
	for u in units:
		var id := int(u["id"])
		if not roster.has(id):
			roster[id] = {"side": int(u["side"]), "kind": int(u["kind"]), "who": {}, "men": 0, "hulls": 0}
		var x: Dictionary = roster[id]
		for m in u["who"]:
			x["who"][m] = true
		x["men"] = maxi(maxi(int(x["men"]), int(u["men"])), x["who"].size())
		x["hulls"] = maxi(int(x["hulls"]), int(u["hulls"]))

const LAST_COMERS := 200.0      # seconds: by then every reserve of ours is on the field

static func nobody_left(raw: Dictionary) -> bool:
	if not raw["started"]:
		return false
	return float(raw["t"]) > LAST_COMERS and not raw["units"].any(func(u): return int(u["side"]) == 0 and int(u["men"]) > 0)

static func fielded(roster: Dictionary) -> Dictionary:
	var out := {"BLUE": 0, "RED": 0}
	for x in roster.values():
		out[SIDES[clampi(int(x["side"]), 0, 1)]] += int(x["men"])
	return out

static func gear(roster: Dictionary, units: Array) -> Dictionary:
	## {side: {tank | ifv | artillery: [vehicles that came, vehicles left]}}; a gun without a vehicle counts while its crew lives.
	var now := {}
	for u in units:
		now[int(u.get("id", -1))] = u
	var out := {"BLUE": {}, "RED": {}}
	for id in roster:
		var x: Dictionary = roster[id]
		if not GEAR.has(int(x["kind"])):
			continue
		var side: Dictionary = out[SIDES[clampi(int(x["side"]), 0, 1)]]
		var n: Array = side.get_or_add(GEAR[int(x["kind"])], [0, 0])
		var u: Dictionary = now.get(id, {})
		n[0] += maxi(1, int(x["hulls"]))
		n[1] += int(u.get("hulls", 0)) if int(x["hulls"]) > 0 else (1 if int(u.get("men", 0)) > 0 else 0)
	return out

static func man_id(n) -> int:
	## The id of this man in his unit's list ("who"). His record has an id too, but that is another count.
	if n is Dictionary:
		return int(n["campaign_man"])
	if n.has_meta("campaign_man"):
		n.set_meta("ww2_man", int(n.get_meta("campaign_man")))        # ours: it stays when the game takes a captive out of his unit
	return int(n.get_meta("ww2_man", -int(n.get_instance_id())))

static func captives(memory: Dictionary, bodies: Array) -> void:
	## Who has given himself up, by side: memory {"BLUE": {man id: true}, "RED": {}}. A captive led off the field has no body any more
	## and stays a captive; one who was set free or died is none.
	for n in bodies:
		if not "surrendered" in n or not int(n.get("team")) in [0, 1]:
			continue
		var id := man_id(n)
		if n is Node and (id < 0 or n.has_meta("ww2_before")):
			continue        # the hidden dummies at the howitzers and the crews of hulls were never counted in; the captives of the match before stay in the scene
		var box: Dictionary = memory.get_or_add(SIDES[int(n.get("team"))], {})
		if n.get("surrendered") == true and n.get("dead") != true:
			box[id] = true
		else:
			box.erase(id)

static func not_ours(bodies: Array) -> void:
	## At the first second nobody of this battle has surrendered: whoever has is left over from the match before.
	for n in bodies:
		if n is Node and n.get("surrendered") == true:
			n.set_meta("ww2_before", true)

static func wounded(bodies: Array) -> Dictionary:
	## Men who went down and are still alive, by side: the medics pick them up, but they have fought their last battle for a while.
	## A captive is a captive, whether he was hit before or not: his army does not get him back.
	var out := {"BLUE": 0, "RED": 0}
	for n in bodies:
		if "down_count" in n and n.get("dead") != true and n.get("surrendered") != true and (n.get("downed") == true or int(n.get("down_count")) > 0):
			out["BLUE" if int(n.get("team")) == 0 else "RED"] += 1
	return out

static func battle_result(raw: Dictionary, men_start := {}, roster := {}) -> Dictionary:
	## raw: {mission, ended, why, t, objectives[{name,state,optional}], groups{name:{alive}}, units[{id,side,kind,men,who,hulls}], wounded{side:n}, captured{side:n}}
	## The men of the units are those who can still fight; the captives come on top: men_left is everybody who is alive.
	var men := {"BLUE": 0, "RED": 0}
	var units := {"BLUE": 0, "RED": 0}
	for u in raw.get("units", []):
		var side: String = SIDES[clampi(int(u.get("side", 0)), 0, 1)]
		if int(u.get("men", 0)) > 0:
			units[side] += 1
		men[side] += int(u.get("men", 0))
	for side in SIDES:
		men[side] += int(raw.get("captured", {}).get(side, 0))
	var objectives := []
	var required := true
	for o in raw.get("objectives", []):
		objectives.append({"name": o["name"], "state": str(o["state"]), "optional": bool(o.get("optional", false))})
		if not bool(o.get("optional", false)) and str(o["state"]) != "done":
			required = false
	var groups := {}
	for k in raw.get("groups", {}):
		groups[k] = int(raw["groups"][k].get("alive", 0))
	return {"kind": "mission", "mission": raw.get("mission", ""), "outcome": str(raw.get("ended", "")),
		"why": str(raw.get("why", "")), "seconds": snappedf(float(raw.get("t", 0.0)), 0.1),
		"objectives": objectives, "required_done": required, "groups_alive": groups,
		"men_left": men, "wounded": raw.get("wounded", {}), "prisoners": raw.get("captured", {}), "gear": gear(roster, raw.get("units", [])), "units_left": units, "men_start": men_start}

static func zip_path_in_pack(mission_name: String) -> String:
	return "Assets/Missions/%s/mission.json" % mission_name
