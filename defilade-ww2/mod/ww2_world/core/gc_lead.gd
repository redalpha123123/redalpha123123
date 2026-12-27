extends RefCounted
## Who does what in our attack while the player leaves the command to his officers. The orders are Defilade's own mission orders
## (mission_system.give), the squads carry them out by the game's AI. The game gives them even while the player has full control,
## and only then its general does not march idle squads to points a kilometre away.
## The team for the side targets (gc_targets.gd) has orders of its own.

const Targets := preload("gc_targets.gd")

const FOOT_AFTER := 5.0
const CLOSE := 190.0            # metres: half of the foot has come level with the armour, now all of them go in at once
const TOGETHER_AT := 170.0      # ... or so late, if the foot is pinned down on the way
const FIRE_AFTER := 5.0
const FEW := 4                  # so many defenders left: somebody has to go and get them, or the place is never taken
const HUNT_AFTER := 60.0        # ... but a garrison that is so small from the start is attacked like any other first
const RAID_AFTER := 45.0        # the mortar first: a rush without fire loses everybody
const HOME_AFTER := 285.0       # their reserve sets out after 5:00

static func plan(mission: Dictionary) -> Array:
	## [{group, at (seconds), order}] for the groups with an `auto` order and for the guns behind them.
	var out := []
	var goal := ""
	for g in mission.get("groups", []):
		if g["name"] == "OUR RAIDERS":
			var mortar: bool = mission["groups"].any(func(x): return x["name"] == "OUR MORTAR")
			if mortar:
				out.append({"group": "OUR MORTAR", "at": FIRE_AFTER, "order": {"do": "FIRE MISSION", "place": str(g["auto"]["place"])}})
			out.append({"group": g["name"], "at": RAID_AFTER if mortar else 0.0, "order": g["auto"].duplicate()})
			# Two guards in a hole kept a raid open for nine minutes: the last ones have to be found.
			# Not before the mortar has done its work: a tank hunt meets three guards, and "the last ones" were hunted at the first second.
			out.append({"group": g["name"], "few": "GUARDS", "from": RAID_AFTER if mortar else 0.0, "until": HOME_AFTER, "order": {"do": "PURSUE", "target": "GUARDS"}})
			var prize: Array = mission["groups"].filter(func(x): return x["side"] == "ENEMY" and x.has("target") and x["name"] != "GUARDS").map(func(x): return x["name"])
			for p in prize:         # the guns or the tanks they came for (gc_raids.gd)
				out.append({"group": g["name"], "or_dead": "GUARDS", "aim": p, "order": {"do": "PURSUE", "target": p}})
			out.append({"group": g["name"], "at": HOME_AFTER, "or_dead": ["GUARDS"] + prize, "order": {"do": "WITHDRAW", "place": "HOME"}})
			# Donetsk: two squads went home, the others lay down in front of the reserve and shot back until the time was up.
			for i in range(1, 11):
				out.append({"group": g["name"], "at": HOME_AFTER + 30.0 * i, "order": {"do": "WITHDRAW", "place": "HOME"}})
			return out
	for g in mission.get("groups", []):
		if g["side"] != "PLAYER" or g["name"] == Targets.TEAM or g.get("auto", {}).get("do", "") != "ATTACK":
			continue
		goal = str(g["auto"]["place"])
		if g["units"].all(func(u): return u in ["tanks", "ifv"]) and mission.get("names", {}).has("FIRE LINE"):
			# Sent in alone they burn first (Kharkiv, 79 against 51: 7 and 14 of 16 machines); kept back until the defence is worn down, the foot
			# pays for it (53 of 79 men). All together from a line 180 m away they broke 33 defenders in half a minute.
			# The place of SUPPORT BY FIRE is where they stand, not what they shoot at.
			out.append({"group": g["name"], "at": 0.0, "order": {"do": "SUPPORT BY FIRE", "place": "FIRE LINE"}})
			out.append({"group": g["name"], "at": TOGETHER_AT, "close": CLOSE, "order": g["auto"].duplicate()})
		else:
			out.append({"group": g["name"], "at": FOOT_AFTER, "order": g["auto"].duplicate()})
	if out.is_empty():
		return _defence(mission)
	if out.all(func(s): return s["at"] > 0.0):
		for s in out:
			s["at"] = 0.0          # nobody to wait for
	for s in out.filter(func(x): return x["order"]["do"] == "ATTACK").slice(0, 1):
		out.append({"group": s["group"], "few": "ENEMY HOLDING FORCE", "from": float(s["at"]) + HUNT_AFTER, "order": {"do": "PURSUE", "target": "ENEMY HOLDING FORCE"}})
	for g in mission.get("groups", []):
		if goal != "" and g["name"] == "OUR GUNS":
			out.append({"group": g["name"], "at": FIRE_AFTER, "order": {"do": "FIRE MISSION", "place": goal}})
	out.append_array(Targets.steps(mission))
	return out

static func _defence(mission: Dictionary) -> Array:
	## For a player who hands his defence over: everybody stays at his place in the trench, the mortars fire on the way they come.
	var out := []
	var rear: bool = mission.get("names", {}).has("THE REAR") and mission.get("objectives", []).size() > 1
	for g in mission.get("groups", []):
		if g["side"] != "PLAYER":
			continue
		if g["name"] == "OUR AMBUSH":
			# They lie in wait; when the convoy has halted next to them, they go for it, and after it when it drives on.
			out.append({"group": g["name"], "at": 0.0, "order": {"do": "HOLD", "place": "HIDE"}})      # not on the halt itself: a carrier that stops among them is too near for a rocket
			out.append({"group": g["name"], "at": 200.0, "order": {"do": "ATTACK", "place": "HALT"}})
			out.append({"group": g["name"], "at": 362.0, "order": {"do": "PURSUE", "target": "THE CONVOY"}})
			continue
		if g["name"] == "OUR MORTARS":
			out.append({"group": g["name"], "at": 95.0, "order": {"do": "FIRE MISSION", "place": "APPROACH"}})
		elif g.has("post"):
			out.append({"group": g["name"], "at": 0.0, "order": {"do": "HOLD", "place": g["post"]}})
		elif g["name"] == "OUR SECOND LINE":
			out.append({"group": g["name"], "at": 0.0, "order": {"do": "DEFEND AN AREA", "place": mission["objectives"][0]["place"]}})
		else:
			continue
		if rear:
			# MOVE left the squads in the trench as long as they saw an enemy (Synelnykove: four of six stayed and died there). Said three times.
			for at in [245.0, 285.0, 335.0]:
				out.append({"group": g["name"], "at": at, "order": {"do": "WITHDRAW", "place": "THE REAR"}})
	return out

static func player_leads_first(mission: Dictionary) -> bool:
	return not mission.get("groups", []).any(func(g): return g["side"] == "PLAYER" and g.get("auto", {}).get("do", "") == "ATTACK")

static func foot_away(units: Array, goal: Vector2) -> float:
	## How far half of our foot still is from the place; units: Defilade's own (campaign_unit.gd), kinds 0 to 2 are rifles, machine guns, rockets.
	var far := []
	for u in units:
		if int(u.get("side")) == 0 and int(u.get("kind")) <= 2 and u.get("pos") is Vector2 and u.get("men") is Array and not u.get("men").is_empty():
			far.append(goal.distance_to(u.get("pos")))
	far.sort()
	return far[far.size() / 2] if not far.is_empty() else INF

static func due(steps: Array, t: float, alive: Callable, foot := INF, taken := false) -> Array:
	## The steps to give now; each one is given once, a later one of the same group takes the place of all before it. A group that is still on its way waits for its turn.
	## taken: the main position is ours. A step marked "open" is only for the time before that, one marked "taken" for the time after it.
	## aim: the target the step is for; when it has fallen nobody has to go there.
	var out := []
	for i in steps.size():
		var s: Dictionary = steps[i]
		var dead: bool = s.has("or_dead") and (s["or_dead"] if s["or_dead"] is Array else [s["or_dead"]]).all(func(g): return int(alive.call(g)) == 0)
		var time: bool = s.has("at") and t >= float(s["at"]) or dead
		if foot <= float(s.get("close", -1.0)):
			time = true
		if s.has("few"):
			time = int(alive.call(s["few"])) in range(1, FEW + 1) and t >= float(s.get("from", 0.0)) and t < float(s.get("until", INF))       # nobody hunts the last guards when the word to go home is out
		if s.has("open"):
			time = time and not taken
		if s.has("taken"):
			time = taken and (dead or not s.has("or_dead"))
		if s.has("aim") and int(alive.call(s["aim"])) == 0:
			time = false
		if time and not s.get("given", false) and int(alive.call(s["group"])) > 0:
			for before in steps.slice(0, i + 1):
				if before["group"] == s["group"]:
					before["given"] = true
			out.append(s)
	return out
