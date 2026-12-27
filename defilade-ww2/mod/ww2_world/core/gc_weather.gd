extends RefCounted
## Weather by weather district and week. No state to save: the campaign seed, the week and the place give it,
## so the forecast knows the truth and blurs it with distance in time.
##   attack / armour  battle power of an attacker's infantry / vehicles
##   strike           harm done by bombs, rockets and drones
##   detect           how well reconnaissance sees preparations
##   prep             how fast an operation is prepared (mud and storms hold the lorries)

const KINDS := {
	"clear": {"name": "Clear", "attack": 1.03, "armour": 1.05, "strike": 1.0, "detect": 1.15, "prep": 1.05},
	"overcast": {"name": "Overcast", "attack": 1.0, "armour": 1.0, "strike": 0.95, "detect": 0.95, "prep": 1.0},
	"rain": {"name": "Rain", "attack": 0.95, "armour": 0.9, "strike": 0.85, "detect": 0.8, "prep": 0.9},
	"mud": {"name": "Mud", "attack": 0.88, "armour": 0.65, "strike": 0.95, "detect": 0.95, "prep": 0.7},
	"fog": {"name": "Fog", "attack": 1.0, "armour": 0.92, "strike": 0.7, "detect": 0.5, "prep": 0.95},
	"snow": {"name": "Snowfall", "attack": 0.92, "armour": 0.88, "strike": 0.8, "detect": 0.75, "prep": 0.85},
	"frost": {"name": "Hard frost", "attack": 0.95, "armour": 1.04, "strike": 1.0, "detect": 1.1, "prep": 0.95},
	"storm": {"name": "Storm", "attack": 0.85, "armour": 0.85, "strike": 0.55, "detect": 0.55, "prep": 0.75},
}
## Chances by climate and month group, in the order they are rolled.
const NORTH := {
	"winter": {"snow": 0.28, "frost": 0.25, "overcast": 0.25, "storm": 0.08, "clear": 0.14},
	"thaw": {"mud": 0.42, "rain": 0.16, "fog": 0.12, "overcast": 0.14, "clear": 0.16},
	"warm": {"clear": 0.5, "overcast": 0.25, "rain": 0.17, "storm": 0.08},
	"late": {"mud": 0.33, "rain": 0.25, "fog": 0.18, "overcast": 0.16, "clear": 0.08},
}
const SOUTH := {
	"winter": {"rain": 0.35, "overcast": 0.3, "clear": 0.25, "storm": 0.1},
	"thaw": {"clear": 0.5, "overcast": 0.25, "rain": 0.25},
	"warm": {"clear": 0.85, "overcast": 0.1, "storm": 0.05},
	"late": {"clear": 0.45, "overcast": 0.25, "rain": 0.25, "storm": 0.05},
}
const TROPIC := {                 # the year has two parts there
	"dry": {"clear": 0.62, "overcast": 0.25, "rain": 0.1, "storm": 0.03},
	"wet": {"rain": 0.42, "mud": 0.2, "overcast": 0.18, "storm": 0.12, "clear": 0.08},
}
const DESERT := {"clear": 0.86, "overcast": 0.08, "storm": 0.06}       # sand storms
const NORTH_FROM := 44.0          # latitude
const TROPIC_TO := 21.0
const SURE := [0.9, 0.75, 0.6, 0.5]   # how often the forecast for +1, +2... weeks is right

var w = null

func _init(world) -> void:
	w = world

func _table(region: String, turn: int) -> Dictionary:
	var m: int = w.date_at(turn)["month"]
	var p = w.regions[region].get("lonlat")
	var lat := float(p[1]) if p is Array else 50.0
	if lat < 0.0:                     # the other half of the world has its winter in July
		m = posmod(m + 5, 12) + 1
	if w.regions[region]["terrain"] == "desert":
		return DESERT
	if absf(lat) <= TROPIC_TO:
		return TROPIC["wet" if m in [6, 7, 8, 9] else "dry"]
	var part := "warm"
	if m in [12, 1, 2]:
		part = "winter"
	elif m in [3, 4]:
		part = "thaw"
	elif m in [10, 11]:
		part = "late"
	return NORTH[part] if absf(lat) >= NORTH_FROM else SOUTH[part]

func _roll(region: String, turn: int, salt := "") -> float:
	var p = w.regions[region].get("lonlat")
	var cell := "0,0" if not (p is Array) else "%d,%d" % [int(floor(float(p[0]) / 8.0)), int(floor(float(p[1]) / 5.0))]
	return float(abs(hash("%d|weather|%d|%s%s" % [w.seed, turn, cell, salt])) % 10007) / 10007.0

func _pick(t: Dictionary, x: float) -> String:
	for k in t:
		x -= float(t[k])
		if x <= 0.0:
			return k
	return t.keys()[-1]

var _now := {}                    # region -> this week's weather: every road and every battle asks for it
var _now_turn := -1

func at(region: String, turn := -1) -> String:
	if turn >= 0 and turn != w.turn:
		return _pick(_table(region, turn), _roll(region, turn))
	if _now_turn != w.turn:
		_now_turn = w.turn
		_now = {}
	if not _now.has(region):
		_now[region] = _pick(_table(region, w.turn), _roll(region, w.turn))
	return _now[region]

func effect(region: String, key: String) -> float:
	return float(KINDS[at(region)][key])

func forecast(region: String, weeks: int) -> Array:
	## [{kind, sure}] for the next weeks; the further, the more often it is wrong.
	var out := []
	for i in range(1, weeks + 1):
		var t: int = w.turn + i
		var sure: float = SURE[mini(i - 1, SURE.size() - 1)]
		var k := at(region, t)
		if _roll(region, t, "|miss%d" % i) > sure:
			k = _pick(_table(region, t), _roll(region, t, "|guess%d" % i))
		out.append({"kind": k, "sure": sure})
	return out
