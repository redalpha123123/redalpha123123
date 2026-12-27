extends RefCounted
## When a battle is over before Defilade says so. Its missions wait for a clock ("hold it for eight minutes") also over an empty field:
## one battle for Bakhmut went on for three minutes after the last enemy was dead, another for five men out of 57. The player asked for an end.
## Nobody left and nobody expected: over. A handful without help against many: they surrender, and it is over.

const GUNS := [3, 8, 9]         # campaign_unit.gd Kind: mortar, artillery, grad; they stand far behind and hold nothing
const HULLS := [5, 6, 14]       # tanks, ifv, apc
const HULL_WORTH := 5           # a machine with its crew fights like a squad
const SURE := 3.0               # seconds the field has to stay empty
const SHAKEN := 15.0            # ... and a handful has to stand against many
const HANDS_UP := 9.0           # time to see them surrender
const MANY := 3                 # times as many as they are

static func strength(units: Array, side: int) -> int:
	var n := 0
	for u in units:
		if int(u["side"]) != side or int(u["kind"]) in GUNS:
			continue
		n += int(u["hulls"]) * HULL_WORTH if int(u["kind"]) in HULLS and int(u["hulls"]) > 0 else int(u["men"])
	return n

static func men(units: Array, side: int) -> int:
	return units.filter(func(u): return int(u["side"]) == side and not int(u["kind"]) in GUNS).reduce(func(n, u): return n + int(u["men"]), 0)

static func rolling(units: Array, side: int) -> bool:
	return units.any(func(u): return int(u["side"]) == side and int(u["kind"]) in HULLS and int(u["hulls"]) > 0)

static func few(came: int) -> int:
	## How many of a side are only a handful: an eighth of those who came, three to eight.
	return clampi(int(round(came * 0.125)), 3, 8)

static func expected(memory: Dictionary, mission: Dictionary, side: String, alive: Callable) -> Array:
	## Names of the groups that have still to come. A group that was here once is here or dead.
	var seen: Dictionary = memory.get_or_add("seen", {})
	var out := []
	for g in mission.get("groups", []):
		if g["side"] != side or seen.has(g["name"]):
			continue
		if int(alive.call(g["name"])) > 0:
			seen[g["name"]] = true
		elif g.has("arrive"):
			out.append(g["name"])
	return out

static func seconds_to(mission: Dictionary, group: String, t: float) -> int:
	## By the clock of its trigger; -1 when it may come at any moment.
	for tr in mission.get("triggers", []):
		if not tr["then"].any(func(x): return x.get("send", x.get("reinforce", "")) == group):
			continue
		for w in [tr["when"]] + tr["when"].get("any", []):
			if w.has("after"):
				var p: PackedStringArray = str(w["after"]).split(":")
				var left := int(p[0]) * 60 + int(p[1]) - int(t)
				return left if left > 0 else -1
	return -1

static func judge(memory: Dictionary, mission: Dictionary, units: Array, t: float, alive: Callable, officers: bool) -> Dictionary:
	## {"end": "" | "won" | "lost", "why", "hands_up": bool (now is the moment), "coming": seconds | -1 (only when their field is all but empty)}.
	var out := {"end": "", "why": "", "hands_up": false}
	var theirs := strength(units, 1)
	var ours := strength(units, 0)
	var to_come := expected(memory, mission, "ENEMY", alive)
	var help := expected(memory, mission, "PLAYER", alive)
	memory["most"] = maxi(int(memory.get("most", 0)), men(units, 1))
	memory["our_most"] = maxi(int(memory.get("our_most", 0)), men(units, 0))
	if memory.has("hands_up"):
		if t - float(memory["hands_up"]) >= HANDS_UP:
			return {"end": "won", "why": "the last of them surrendered", "hands_up": false}
		return out
	if int(memory["most"]) == 0 and to_come.is_empty():
		return out          # nobody has been seen yet
	if not to_come.is_empty():
		memory.erase("empty")
		memory.erase("shaken")
		if theirs <= few(int(memory["most"])):
			out["first"] = int(memory["most"]) == 0
			out["coming"] = to_come.map(func(g): return seconds_to(mission, g, t)).min()
	elif theirs == 0 and ours > 0:
		if t - float(memory.get_or_add("empty", t)) >= SURE:
			return {"end": "won", "why": "nobody of them is left", "hands_up": true}
	elif theirs <= few(int(memory["most"])) and ours >= MANY * theirs and not rolling(units, 1):
		memory.erase("empty")
		if t - float(memory.get_or_add("shaken", t)) >= SHAKEN:
			memory["hands_up"] = t
			out["hands_up"] = true
	else:
		memory.erase("empty")
		memory.erase("shaken")
	# Our own handful in an attack: the officers call it off. The player may go on, and whoever defends holds to the last.
	var attack: bool = mission.get("objectives", []).any(func(o): return o["do"] == "TAKE")
	if officers and attack and help.is_empty() and ours > 0 and ours <= few(int(memory["our_most"])) and theirs >= MANY * ours:
		if t - float(memory.get_or_add("ours_shaken", t)) >= SHAKEN:
			return {"end": "lost", "why": "the officers called it off", "hands_up": false}
	else:
		memory.erase("ours_shaken")
	return out
