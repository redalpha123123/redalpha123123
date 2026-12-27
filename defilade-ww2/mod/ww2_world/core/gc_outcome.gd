extends RefCounted
## What the player fights for and how the campaign ends. The aim is chosen from the country's situation at the start:
## Land of the enemy held at the end is exchanged for the lost regions (liberate); a campaign book sets the price ("trade": regions for one).
##   liberate  at war, more of the homeland is lost than foreign land is held: take all of it back
##   conquer   at war and holding foreign land: hold the homeland and take TAKE regions more
##   endure    at peace: come through the years of the crisis without losing the homeland
## The end comes with the aim reached, the fall of the country, the end of the war or the last week (WEEKS).
## With a campaign book (gc_home, "hold") the first aim is to stand: reach the last week with a stable country that keeps most of its
## homeland. Land taken back on top makes it a victory. The third fall of the government ends everything.
## Verdicts: victory, stood (the state came through), hollow (it did, but the country behind the front is broken), peace (a draw: no worse than at the start), lost (land lost for good), defeat (the country fell).
## The player may go on after the verdict; then only a victory or the fall of the country brings a second one.
## State: w.factions[player].aim = {kind, start, own, need, until, verdict, card, fights}, saved with the world.

const WEEKS := 72        # a year and a half: from July 2027 to January 2029
const TAKE := 3
const FALLS := 3         # the state does not survive this many falls of its government (campaigns with "hold")
const STAND := 0.6       # share of the homeland a state must keep to say that it stood
const FALL := 0.25       # a country left with less of its homeland than this has fallen

var w
var sim

func _init(world, s) -> void:
	w = world
	sim = s

func aim(f: String) -> Dictionary:
	return w.factions.get(f, {}).get("aim", {})

func wars(f: String) -> Array:
	## The states it is at war with: a rising at home is not the war that decides the campaign.
	return w.enemies_of(f).filter(func(e): return str(w.factions[e].get("movement", "")) == "")

func home(f: String) -> Array:
	return w.regions.keys().filter(func(id): return str(w.regions[id].get("core", "")) == f)

func hubs(ids: Array) -> Array:
	## The aim counts key points: every undivided region, and the big towns and junctions of the districts (w.hub).
	return ids.filter(func(id): return w.hub(id))

func _held(f: String) -> int:
	return hubs(home(f)).filter(func(id): return w.regions[id]["owner"] == f).size()

func _take(f: String) -> int:
	## TAKE regions of the enemy, or as many key points as they have on average.
	var most := 1.0
	for e in wars(f):
		var land: Array = w.regions_of(e)
		most = maxf(most, hubs(land).size() / maxf(1.0, w.land_in(land)))
	return roundi(TAKE * most)

func begin(f: String) -> void:
	if w.factions.has(f) and w.factions.size() > 2:
		sim.home.begin(f)
		if w.factions[f].has("aim") and sim.home.active(f):
			_book(w.factions[f]["aim"])
			sim.giant.begin()
	if not w.factions.has(f) or w.factions[f].has("aim") or w.factions.size() <= 2:
		return
	var own := home(f)
	var held := _held(f)
	var all: int = hubs(w.regions_of(f)).size()
	var points := hubs(own).size()
	var a := {"kind": "endure", "start": held, "own": points, "need": points, "until": w.turn + WEEKS, "verdict": "", "card": {}, "fights": {}, "foes": wars(f),
		"lost": own.filter(func(id): return w.regions[id]["owner"] != f)}
	if not wars(f).is_empty() and points - held > all - held:
		a["kind"] = "liberate"
	elif not wars(f).is_empty():
		a["kind"] = "conquer"
		a["own"] = held
		a["start"] = all
		a["need"] = all + _take(f)
	else:
		a["need"] = held
	if sim.home.active(f):
		_book(a)
	w.factions[f]["aim"] = a
	sim.giant.begin()

func _book(a: Dictionary) -> void:
	a["hold"] = int(sim.home.book.get("hold", 0))
	a["trade"] = maxi(1, int(sim.home.book.get("trade", 1)))

func have(f: String) -> int:
	## Regions that count toward the aim.
	if str(aim(f).get("kind", "")) == "conquer":
		return hubs(w.regions_of(f)).size()
	return _held(f)

func traded(f: String) -> int:
	## Land for land: regions held of a country it began the war with buy back its own when the guns fall silent.
	if sim.giant.hero() == f and sim.giant.fate() == "retirement":
		return 0                  # that peace is signed on the line where the troops stand
	var foes: Array = aim(f).get("foes", [])
	var theirs: Array = w.regions_of(f).filter(func(id): return str(w.regions[id].get("core", "")) in foes)
	var own := home(f)            # key town for key town; a whole region of theirs is worth as many as a region of ours has on average
	var worth: float = maxf(hubs(theirs).size(), w.land_in(theirs) * hubs(own).size() / maxf(1.0, w.land_in(own)))
	return mini(int(worth / int(aim(f).get("trade", 1)) + 0.001), maxi(0, int(aim(f)["need"]) - have(f)))

func empty_front(f: String) -> Array:
	## Regions of its own with enemy troops next door and nobody inside.
	return w.regions_of(f).filter(func(id): return w.armies_in(id, f).is_empty() \
		and w.regions[id]["neighbors"].any(func(n): return w.regions[n]["owner"] in wars(f) and w.hostile_power_in(n, f) > 0.0))

func fought(f: String, grade: String) -> void:
	var a := aim(f)
	if not a.is_empty():
		a["fights"][grade] = int(a["fights"].get(grade, 0)) + 1

func stable(f: String) -> bool:
	return float(w.factions[f].get("stability", 100.0)) >= float(aim(f).get("hold", 0))

func stand_at(f: String) -> int:
	return int(ceil(STAND * int(aim(f)["own"])))

func falls_left(f: String) -> int:
	return maxi(0, FALLS - int(w.factions[f].get("falls", 0)))

func fallen(f: String) -> bool:
	## The country can no longer go on: beaten in the field, or its government fell for the last time.
	var fd: Dictionary = w.factions[f]
	return not fd["alive"] or int(fd.get("capitulated", 0)) > 0 or _held(f) < FALL * int(aim(f)["own"]) or (int(aim(f).get("hold", 0)) > 0 and falls_left(f) == 0)

func verdict(f: String) -> String:
	## "" while the war goes on.
	var a := aim(f)
	if a.is_empty():
		return ""
	if sim.staff.on(f):
		return sim.staff.verdict()          # the General Staff has its own ends
	if sim.giant.hero() == f and sim.giant.verdict() != "-":
		return sim.giant.verdict()
	var own := _held(f)
	if fallen(f):
		return "defeat"
	var n := have(f)
	if str(a["kind"]) != "endure" and n >= int(a["need"]) and (str(a["kind"]) == "liberate" or own >= int(a["own"])) and stable(f):
		return "victory"
	var over: bool = w.turn >= int(a["until"])
	if str(a["kind"]) == "endure":
		return "" if not over else ("victory" if n >= int(a["need"]) else "lost")
	if over or wars(f).is_empty():
		var with_trade := n + (traded(f) if str(a["kind"]) == "liberate" else 0)
		if int(a.get("hold", 0)) > 0 and (over or with_trade >= int(a["need"])):
			if with_trade < stand_at(f):
				return "lost"
			return "hollow" if not stable(f) else ("victory" if with_trade >= int(a["need"]) else "stood")
		return "victory" if with_trade >= int(a["need"]) else ("peace" if with_trade >= int(a["start"]) else "lost")
	return ""

func check(f: String) -> void:
	## After every turn. A new verdict leaves its card for the screen.
	begin(f)
	var a := aim(f)
	if a.is_empty():
		return
	var v := verdict(f)
	if v == "" or v == str(a["verdict"]) or (str(a["verdict"]) != "" and not v in ["victory", "stood", "defeat"]) or str(a["verdict"]) in ["victory", "defeat"]:
		return
	a["verdict"] = v
	var foe := {}
	for e in a.get("foes", []):
		_sum(foe, w.factions.get(e, {}).get("losses", {}))
	var own := {}
	_sum(own, w.factions[f].get("losses", {}))
	a["card"] = {"verdict": v, "have": have(f), "traded": traded(f) if str(a["kind"]) == "liberate" and v != "defeat" else 0, "turn": w.turn, "ours": own, "theirs": foe}

func _sum(into: Dictionary, losses: Dictionary) -> void:
	for k in losses:
		into[k] = float(into.get(k, 0.0)) + float(losses[k])

func weeks_left(f: String) -> int:
	return maxi(0, int(aim(f).get("until", 0)) - w.turn)
