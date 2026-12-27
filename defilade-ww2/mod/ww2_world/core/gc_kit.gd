extends RefCounted
## Whose tanks, rifles and uniforms a side has in Defilade. The game knows two sets: 0 "the West" (Leopard 2A7V, Bradley, M119) and
## 1 "the East" (T-90, BMP-3, Grad). It gives the player the West unless the match config says otherwise (cfg.factions, one set for each team).

const Strikes := preload("gc_strikes.gd")
const WEST := 0
const EAST := 1
const EASTERN_TOO := ["bashkir", "grey", "garrisons", "transnistria", "bd_caucasus"]

static func of(country: String) -> int:
	return EAST if country in Strikes.EASTERN or country in EASTERN_TOO else WEST

static func factions(player: String, enemy: String) -> Array:
	## [set of the player's team, set of the enemy's]. Two armies with the same set could not be told apart on the field:
	## the player's is right then, and the enemy has the other one.
	var ours := of(player)
	return [ours, 1 - ours] if of(enemy) == ours else [ours, of(enemy)]

static func guns(m: Dictionary, sets: Array) -> Dictionary:
	## The East has no howitzers in Defilade ("artillery is not this side's", and the group stays away): its guns are rocket launchers,
	## two in a squad as well. By the set, whoever plays it.
	for g in m["groups"]:
		if sets[0 if g["side"] == "PLAYER" else 1] == EAST:
			g["units"] = g["units"].map(func(u): return "grad" if u == "artillery" else u)
	return m
