extends RefCounted
## The weather of the week on the Defilade battlefield (gc_weather.gd rolls it).
##   fog, snowfall, storm  the attackers get close unseen: they start NEARER metres nearer
##   mud                   the attackers' tanks and carriers stick on the way and come after the foot
## and what the player sees: a veil over the field, rain, the game's own snowfall.

const HIDES := ["fog", "snow", "storm"]
const NEARER := 60
const STUCK := "2:30"
const STUCK_WAVE := "5:00"       # on dry ground their armour comes at 4:00
const STUCK_LATE := "6:30"       # in a fighting withdrawal, where dry ground gives 5:30
## The game's own sky (logistics/campaign_weather.gd Skies): it drives the snowfall of a winter field.
const SKIES := {"clear": 0, "overcast": 1, "rain": 1, "mud": 1, "fog": 4, "snow": 2, "frost": 0, "storm": 3}
## [red, green, blue, thickness of the veil], [strength of the rain]
const VEIL := {"overcast": [0.30, 0.33, 0.38, 0.12, 0.0], "rain": [0.27, 0.31, 0.36, 0.24, 0.9], "mud": [0.30, 0.29, 0.27, 0.16, 0.0],
	"fog": [0.72, 0.74, 0.76, 0.42, 0.0], "snow": [0.78, 0.80, 0.84, 0.16, 0.0], "storm": [0.24, 0.27, 0.33, 0.34, 1.0]}

static func dress(m: Dictionary, kind: String, attack: bool) -> void:
	if kind in HIDES:
		var from: Dictionary = m["names"]["START" if attack else "APPROACH"]
		from["point"] = [from["point"][0], from["point"][1] + NEARER]
		for g in m["groups"]:
			if attack and g["side"] == "PLAYER" and g.get("at") is Array:
				g["at"] = [g["at"][0], g["at"][1] + NEARER]
	if kind == "mud":
		_stuck(m, attack)

static func _stuck(m: Dictionary, attack: bool) -> void:
	var cars := []
	for g in m["groups"].duplicate():
		if g["side"] != ("PLAYER" if attack else "ENEMY") or not (attack or str(g["name"]).begins_with("ENEMY WAVE")):
			continue
		var foot: Array = g["units"].filter(func(u): return not u in ["tank", "tanks", "ifv"])
		if foot.size() == g["units"].size():
			continue
		if foot.is_empty():
			if g["name"] in ["OUR ASSAULT", "ENEMY WAVE 1"] or not attack:
				continue        # nobody but the machines: they grind on
			m["groups"].erase(g)
			for t in m["triggers"]:         # nobody is called who is not there any more
				t["then"] = t["then"].filter(func(x): return str(x.get("reinforce", x.get("send", ""))) != g["name"])
		cars.append_array(g["units"].filter(func(u): return not u in foot))
		g["units"] = foot
	if cars.is_empty():
		return
	if attack:
		m["groups"].append({"name": "THE ARMOUR IN THE MUD", "side": "PLAYER", "units": cars, "at": "START", "arrive": {"from": "START"}})
		m["triggers"].append({"name": "THE ARMOUR IN THE MUD", "when": {"after": STUCK}, "then": [{"reinforce": "THE ARMOUR IN THE MUD"}, {"radio": "The armour is out of the mud and with you."}]})
	else:
		m["groups"].append({"name": "THE ARMOUR IN THE MUD", "side": "ENEMY", "units": cars, "at": "OBJECTIVE",
			"arrive": {"from": "APPROACH", "walk": "APPROACH"}})
		m["triggers"].append({"name": "THE ARMOUR IN THE MUD", "when": {"after": STUCK_LATE if m["names"].has("THE REAR") and m["objectives"].size() > 1 else STUCK_WAVE}, "then": [{"send": "THE ARMOUR IN THE MUD"}, {"radio": "Their armour is out of the mud. Here it comes."}]})
