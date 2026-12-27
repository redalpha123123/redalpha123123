extends RefCounted
## The fall of the giant: in the player's campaign for Ukraine Russia cracks as it is beaten, and in the end its master loses power.
## Nothing is made up here: pressure() is counted every week from the map and the books of others (land, losses, the player's battles,
## Russia's stability and support, regions held by risings). `strain` goes after it slowly, so one battle does not decide everything
## and a passive defence alone does not get past the second stage.
##   stage 0 holds   1 murmur   2 cracks (troops refuse)   3 splits (regions and garrisons rise)   4 falls: a fate is chosen
## fates: treaty civil_war palace abdication accident retirement strike; stood = the last week and he still rules; kyiv = Kyiv has fallen;
## lost = the last week, Kyiv stands and most of the country does not. Lost battles add up (slide) until the front gives way (_front).
## A fate stops the war and settles the land (_settle), the event gf_<fate> tells it, gc_outcome gives the verdict once it is read.
## After "stood" the player may go on, and a later fate takes its place.
## State, saved with the world: factions[RUS].giant = {strain, stage, men0, risen0, fate, rose, rose_t, slide, lost, at, broke, balked, back, ended, epilogue, sues, riots}.
## gc_nation leaves `sues` and `riots` here instead of a peace or a new government of the common kind; the rest only this file writes.
## Events ask {"giant": key, op, value}, {"fate": "none"|"any"|id}, {"near": region, "not": true} (the enemy next door to it)
## and move it with {"do": "giant", "add": n}, {"do": "fate", "id": id}.

const Tx := preload("gc_text.gd")
const Difficulty := preload("gc_difficulty.gd")
const FOE := "RUS"
const KYIV := "ukr_kyiv"
const MOSCOW := "rus_moscow"
const STAGES := [25.0, 45.0, 70.0, 85.0]
const SLACK := 8.0               # a stage is over when the strain is this much under its threshold
const UP := 3.0                  # a week
const DOWN := 1.5
const EVENT_ADD := 6.0           # the most one event moves
const AHEAD := 8.0               # events never carry the strain further than this over what the front gives
const WEIGHT := {"land": 45.0, "foreign": 15.0, "losses": 20.0, "battles": 12.0, "mood": 12.0, "risings": 10.0}
const FOREIGN := 2.0             # regions of Russia that count in full
const BLED := 8.0                # men lost that count in full, in armies: everybody in the ranks and the reserve at the start is one
const LOST_WEIGHT := 0.2         # a lost battle takes away so much of a great one
const GREAT := 8.0               # decisive and heroic battles of the player that count in full
const RISEN := 5.0
const CALM := [0.0, -0.2, -0.4, -0.6, -0.8]        # Russia's stability a week by the stage
const BALK_EVERY := 4
const RISE_EVERY := 5
const RISINGS := [["bashkir", "rus_ufa"], ["garrisons", "rus_nizhny"], ["committees", "rus_petersburg"], ["bashkir", "rus_kazan"], ["garrisons", "rus_yekaterinburg"],
	["committees", "rus_samara"], ["garrisons", "rus_saratov"], ["committees", "rus_perm"]]
const ACCIDENT := 0.006          # a week from the third stage on
const CIVIL := [7, 3]            # new regions in the hands of risings: by themselves, with mem_regions
const MOST := 0.65              # so much of the lost land back is a front that has fallen apart
const FATES := ["treaty", "civil_war", "palace", "abdication", "accident", "retirement", "strike"]
const LINE := ["retirement", "stood", "kyiv", "lost"]      # the front stays where it is
const SLIDE := {"rout": 1.5, "defeat": 1.0, "orderly": 1.0, "withdrawal": 1.0, "costly": -1.0, "victory": -1.5, "covered": -1.0, "decisive": -2.5, "heroic": -3.0}
const SLIDE_MAX := 8.0
const BREAK := 5.0               # lost battles, less the won ones, after which the front gives way with every further loss
const BREAK_EVERY := 6
const MUTED := {"p_russia_coup": 2, "n_moscow_column": 2, "w_mutiny_front": 2, "s_kazan": 1}      # older events wait for a stage

var w = null
var sim = null
var rng := RandomNumberGenerator.new()

func _init(world, simulation) -> void:
	w = world
	sim = simulation

func hero() -> String:
	## Whose campaign it is: the player's country at war with the giant, "" when there is no such story.
	return "UKR" if w.factions.has("UKR") and w.factions.has(FOE) and sim.home.active("UKR") else ""

func of() -> Dictionary:
	return w.factions.get(FOE, {}).get("giant", {})

func begin() -> void:
	if hero() == "" or w.factions[FOE].has("giant") or not w.at_war(hero(), FOE):
		return
	w.factions[FOE]["giant"] = {"strain": 0.0, "stage": 0, "men0": maxf(1.0, _men()), "risen0": _risen(), "fate": "", "rose": 0, "rose_t": w.turn, "balked": w.turn}

func on() -> bool:
	return hero() != "" and not of().is_empty()

func stage() -> int:
	return int(of().get("stage", 0)) if on() else 0

func fate() -> String:
	return str(of().get("fate", "")) if on() else ""

func over() -> bool:
	return not fate() in ["", "stood"]

func pending() -> bool:
	## The end has come and is still being told: the verdict waits for the last page.
	return w.player_events.any(func(p): return str(p["id"]).begins_with("gf_")) or w.scheduled.any(func(p): return str(p["id"]).begins_with("gf_"))

func muted(id: String) -> bool:
	return on() and MUTED.has(id) and (stage() < int(MUTED[id]) or over())

# ------------------------------------------------------------------ what the map says

func _men() -> float:
	var n := float(w.factions[FOE]["stock"]["manpower"])
	for a in w.armies_of(FOE):
		n += sim.Machines.men_of(a)
	return n

func back() -> float:
	## The share of the land lost before the campaign that is ours again; below zero when more is lost.
	var f := hero()
	var all: float = w.land_in(sim.outcome.home(f))
	var own0 := float(sim.home.of(f).get("own0", all))
	return (sim.home._own(f) - own0) / maxf(0.01, all - own0)

func taken() -> float:
	## Russia's own land in our hands, in regions.
	return w.land_in(w.regions_of(hero()).filter(func(id): return str(w.regions[id].get("core", "")) == FOE))

func _risen() -> int:
	return sim.outcome.home(FOE).filter(func(id): return str(w.factions.get(w.regions[id]["owner"], {}).get("movement", "")) != "").size()

func risings() -> int:
	## Russian regions in the hands of risings, over those that were there before the campaign.
	return maxi(0, _risen() - int(of().get("risen0", 0)))

func lost_men() -> float:
	return float(w.factions[FOE].get("losses", {}).get("infantry", 0.0))

func parts() -> Dictionary:
	## What presses on Russia now, each from 0 (land: below zero when we lose more) to its weight.
	var fd: Dictionary = w.factions[FOE]
	var fights: Dictionary = sim.outcome.aim(hero()).get("fights", {})
	var great := float(fights.get("decisive", 0)) + float(fights.get("heroic", 0)) - LOST_WEIGHT * float(of().get("lost", 0))
	var share := {"land": clampf(back(), -0.5, 1.0), "foreign": taken() / FOREIGN, "losses": lost_men() / (BLED * float(of()["men0"])), "battles": great / GREAT,
		"mood": (100.0 - float(fd.get("stability", 50.0)) - float(fd.get("war_support", 50.0))) / 80.0, "risings": risings() / RISEN}
	var out := {}
	for k in WEIGHT:
		out[k] = float(WEIGHT[k]) * (share[k] if k == "land" else clampf(share[k], -1.0 if k == "battles" else 0.0, 1.0))
	return out

func pressure() -> float:
	var x := 0.0
	for k in parts().values():
		x += k
	return clampf(x * Difficulty.crack(w), 0.0, 100.0)

func value(key: String) -> float:
	match key:
		"stage": return float(stage())
		"strain": return float(of()["strain"])
		"back": return back()
		"taken": return taken()
		"lost_men": return lost_men() / 1000.0
		"risings": return float(risings())
		"weeks_left": return float(sim.outcome.weeks_left(hero()))
	push_warning("gc_giant: unknown key " + key)
	return 0.0

func condition(c: Dictionary) -> bool:
	if not on():
		return false
	if c.has("giant"):
		return sim.events._compare(value(str(c["giant"])), c)
	if c.has("near"):
		var foes: Array = sim.outcome.wars(hero())
		var r := str(c["near"])
		return w.regions.has(r) and w.regions[r]["neighbors"].any(func(n): return w.regions.has(n) and w.regions[n]["owner"] in foes) != bool(c.get("not", false))
	var id := str(c["fate"])
	return fate() == "" if id == "none" else (fate() != "" if id == "any" else fate() == id)

func effect(ef: Dictionary) -> void:
	if not on() or over() or not w.at_war(hero(), FOE):
		return
	if str(ef["do"]) == "fate":
		if str(ef["id"]) in FATES:
			_end(str(ef["id"]))
	else:
		var add := clampf(float(ef.get("add", 0)), -EVENT_ADD, EVENT_ADD)
		_strain(minf(add, maxf(0.0, pressure() + AHEAD - float(of()["strain"]))) if add > 0.0 else add)

# ------------------------------------------------------------------ the week

func _roll(tag: String) -> float:
	rng.seed = hash("%d|%d|giant|%s" % [w.seed, w.turn, tag])
	return rng.randf()

func _strain(d: float) -> void:
	var g := of()
	g["strain"] = clampf(float(g["strain"]) + d, 0.0, 100.0)
	var s := int(g["stage"])
	while s < STAGES.size() and float(g["strain"]) >= STAGES[s]:
		s += 1
	while s > 0 and float(g["strain"]) < STAGES[s - 1] - SLACK:
		s -= 1
	g["stage"] = s

func end_turn() -> void:
	if not on() or over():
		return
	var f := hero()
	if str(sim.outcome.aim(f).get("verdict", "")) == "defeat":
		return
	if w.at_war(f, FOE) and sim.outcome.fallen(f) and back() < 0.0:
		for r in _road():
			_falls(r)     # a state that has collapsed while losing ground no longer defends its capital
	elif w.at_war(f, FOE):
		_front()
	if w.regions[KYIV]["owner"] in sim.outcome.wars(f):
		_end("kyiv")
		return
	if not w.at_war(f, FOE):
		return            # a peace made otherwise
	var g := of()
	if g.has("riots"):    # the state would have fallen by the common rule (gc_nation): here it is a blow, not the end
		g.erase("riots")
		_strain(2.0 * EVENT_ADD)
	_strain(clampf(pressure() - float(g["strain"]), -DOWN, UP))
	if fate() == "stood" and pending():
		return
	var free: bool = sim.outcome.have(f) >= int(sim.outcome.aim(f).get("need", 999))
	var last: bool = fate() == "" and w.turn + 1 >= int(sim.outcome.aim(f)["until"])
	var sues: bool = g.has("sues")
	g.erase("sues")
	var id := _choose(free, last, sues)
	if id != "":
		_end(id)
		return
	_shake()

func _choose(free: bool, last: bool, sues: bool) -> String:
	## The front opens the door, what the player decided before tilts the choice behind it.
	var s := stage()
	if s >= 3 and back() >= 0.25 and _roll("accident") < ACCIDENT:
		return "accident"
	if s >= 4 or free or w.regions[MOSCOW]["owner"] == hero():
		if risings() >= CIVIL[0]:
			return "civil_war"
		if free or back() >= MOST:
			return "abdication"
		if w.flags.has("mem_regions") and risings() >= CIVIL[1]:
			return "civil_war"
		if w.flags.has("mem_plot"):
			return "palace"
		if w.flags.has("mem_talks") or sues:
			return "treaty"
		var p := parts()
		return "palace" if p["losses"] >= 0.8 * WEIGHT["losses"] else "treaty"
	if (last and float(of()["strain"]) >= STAGES[2]) or (s >= 3 and sues and w.flags.has("mem_talks")):
		return "palace" if w.flags.has("mem_plot") else "treaty"
	var need: int = sim.outcome.stand_at(hero())
	if last and s >= 2 and sim.outcome.have(hero()) >= need:
		return "retirement"
	if last and sim.outcome.have(hero()) + sim.outcome.traded(hero()) >= need:
		return "stood"
	return "lost" if last else ""

func _shake() -> void:
	var g := of()
	var s := stage()
	sim.events._stat(FOE, "stability", CALM[s])
	if s >= 2 and w.turn - int(g["balked"]) >= BALK_EVERY:
		var front: Array = w.armies_of(FOE).filter(func(a): return float(a["org"]) > 0.3 and w.regions[a["region"]]["neighbors"].any(func(n): return w.regions.has(n) and w.regions[n]["owner"] == hero()))
		front.sort_custom(func(a, b): return float(a["org"]) < float(b["org"]) if a["org"] != b["org"] else str(a["id"]) < str(b["id"]))
		if not front.is_empty():
			var a: Dictionary = front[0]
			a["org"] = maxf(0.1, float(a["org"]) - 0.35)
			g["balked"] = w.turn
			w.note("mutiny", Tx.t("Russian troops refuse to attack: %s") % w.regions[a["region"]]["name"], {"faction": FOE, "region": a["region"]})
	if s >= 3 and w.turn - int(g["rose_t"]) >= RISE_EVERY:
		_next_rising(4)

func _next_rising(rifles: int) -> bool:
	var g := of()
	while int(g["rose"]) < RISINGS.size():
		var x: Array = RISINGS[int(g["rose"])]
		g["rose"] = int(g["rose"]) + 1
		g["rose_t"] = w.turn
		if w.regions.has(x[1]) and w.regions[x[1]]["owner"] == FOE and sim.events.rise(x[0], x[1], {"rifles": rifles}):
			return true
	return false

# ------------------------------------------------------------------ the end

func _end(id: String) -> void:
	var g := of()
	var f := hero()
	g["fate"] = id
	g["back"] = back()
	g["epilogue"] = ""
	g["ended"] = w.turn
	if id != "stood" and id != "kyiv":
		_settle(id)
		if id == "civil_war":
			for i in 4:
				_next_rising(5)
	var e: Dictionary = sim.events.events.get("gf_" + id, {})
	if not e.is_empty():
		sim.events.fire(e, f, KYIV)
	sim.roads_changed()

func _road() -> Array:
	## The districts between the Russian army and Kyiv, the nearest to it first, Kyiv the last. It comes from the occupied land;
	## over its own border only when it holds nothing of Ukraine.
	var f := hero()
	for occupied in [true, false]:
		var from := {KYIV: ""}
		var ring := [KYIV]
		while not ring.is_empty():
			var next := []
			for id in ring:
				if w.regions[id]["owner"] == FOE and (not occupied or str(w.regions[id].get("core", "")) == f):
					var out := []
					var r: String = from[id]
					while r != "":
						if w.regions[r]["owner"] == f:
							out.append(r)
						r = from[r]
					return out
				for x in w.regions[id]["neighbors"]:
					if w.regions.has(x) and not from.has(x) and w.regions[x]["owner"] in [FOE, f]:
						from[x] = id
						next.append(x)
			ring = next
	return []

func _falls(id: String) -> void:
	## A district is lost at once, with the open country around it; who stood there falls back, the nearest Russian army moves in.
	if w.regions[id]["owner"] != hero():
		return
	sim.hand_over(id, FOE)
	for r in [id] + sim.wake(id, FOE, hero(), INF):
		for a in w.armies_in(r, hero()):
			w.move_army(a, _refuge(r, hero()))
			a["org"] = maxf(0.1, float(a["org"]) - 0.2)
	var near: Array = w.armies_of(FOE).filter(func(a): return id in w.regions[a["region"]]["neighbors"])
	near.sort_custom(func(a, c): return [-w.army_power(a), str(a["id"])] < [-w.army_power(c), str(c["id"])])
	if not near.is_empty():
		w.move_army(near[0], id)

func fought(b: Dictionary, given_up := false) -> void:
	## A battle of the player is over (gc_campaign). Lost ones add up until the front gives way. One left to the commander counts half,
	## one given up without a fight counts as lost.
	if not on() or over() or not FOE in [b["attacker"], b["defender"]]:
		return
	var g := of()
	var grade := str(b.get("grade", ""))
	var x := float(SLIDE.get(grade, 0.0))
	if given_up:
		x = SLIDE["withdrawal"]
	elif grade == "":
		x = -0.5 if b["winner"] == hero() else 0.5
	g["slide"] = clampf(float(g.get("slide", 0.0)) + x, 0.0, SLIDE_MAX)
	if x > 0.0:
		g["lost"] = int(g.get("lost", 0)) + 1
		g["at"] = b["region"]

func _front() -> void:
	## Battle after battle lost: the Russian army breaks through, there and on the road to Kyiv.
	var g := of()
	if float(g.get("slide", 0.0)) < BREAK or w.turn - int(g.get("broke", -99)) < BREAK_EVERY or not g.has("at"):
		return
	g["broke"] = w.turn
	_falls(str(g["at"]))
	g.erase("at")
	var road := _road()
	if not road.is_empty():
		w.note("breakthrough", Tx.t("The front has given way: the enemy breaks through to %s") % w.regions[road[0]]["name"], {"faction": FOE, "region": road[0]})
		_falls(road[0])
	sim.roads_changed()

func _settle(id: String) -> void:
	## The guns fall silent. Everywhere but on the frozen line both sides go home.
	var f := hero()
	var foes: Array = sim.outcome.wars(f)
	if not id in LINE:
		for r in w.regions.keys():
			var core := str(w.regions[r].get("core", ""))
			var own: String = w.regions[r]["owner"]
			if core == f and own in foes:
				_leave(r, f)
			elif core in foes and own == f:
				_leave(r, core)
	for e in foes:
		w.make_peace(f, e)
	for a in w.armies.values():           # nobody is left behind on foreign land
		var o: String = w.regions[a["region"]]["owner"]
		if (a["faction"] == f and o in foes) or (o == f and a["faction"] in foes):
			w.move_army(a, _refuge(a["region"], a["faction"]))

func _leave(region: String, to: String) -> void:
	w.set_owner(region, to)

func _refuge(region: String, own: String) -> String:
	## The nearest region of its own country that is not to be handed over.
	var ring := [region]
	var seen := {region: true}
	while not ring.is_empty():
		var next := []
		for id in ring:
			for x in w.regions[id]["neighbors"]:
				if not w.regions.has(x) or seen.has(x):
					continue
				if w.regions[x]["owner"] == own and str(w.regions[x].get("core", "")) == own:
					return x
				seen[x] = true
				next.append(x)
		ring = next
	return str(w.factions[own]["capital"])

func verdict() -> String:
	## For gc_outcome: "" while the end is still being told, "-" when the common rules decide (no fate yet, or the front stays where it is).
	if not on():
		return "-"
	if pending():
		return ""
	var f := hero()
	if fate() == "kyiv" or w.regions[KYIV]["owner"] in sim.outcome.wars(f):
		return "defeat"
	if not over() or fate() in LINE:
		return "-"
	if not sim.outcome.stable(f):
		return "hollow"
	return "victory" if sim.outcome.have(f) >= int(sim.outcome.aim(f)["need"]) else "stood"

func answered(id: String, o: Dictionary) -> void:
	## The page of the end has been read (gc_events.choose): what the player answered may have an epilogue of its own, and now the verdict comes.
	if on() and id == "gf_" + fate():
		of()["epilogue"] = str(o.get("epilogue", sim.events.events[id].get("epilogue", "")))
		sim.outcome.check(hero())

func epilogue() -> String:
	## What became of everybody, for the last card.
	return sim.events.Lang.of(of().get("epilogue", "")) if on() else ""
