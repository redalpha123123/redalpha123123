extends RefCounted
## What the player fights for and how the campaign ends. The aim belongs to the side the country stands on and follows it:
##   world    in a bloc: the war is won when every great power (gc_total.GREAT) that fights our side has fallen and the homeland is held
##   endure   in no bloc: come through to the end of the campaign with the homeland whole. Who joins a bloc shares its aim from then on
## A great power that has signed a peace is no longer an enemy, but a war that ended with a signature is no victory yet: the end decides.
## Defeat is the fall of the player's own country (gc_total: state "beaten", or not alive). A government in exile plays on and can win.
## The last week is the end of 1947 (LAST_WEEK); then the verdict goes by who still stands and who holds what.
## Verdicts: victory, stood (we came through on the better side), peace (nobody has won), lost (the homeland is not ours), defeat (the country fell).
## The player may go on after a verdict; then a victory or the fall of the country brings another one, and a new great enemy opens the aim again.
## State: w.factions[player].aim = {kind, side, start, own, need, until, verdict, card, fights, foes, lost, apart, rivals}, saved with the world.
## apart: homeland that a country at peace with us held when the campaign began (the Canal Zone of Panama); nobody asks us to win it back.
## A campaign with a book of its own (gc_home, gc_giant, gc_staff) keeps its own ends.

const Words := preload("gc_staff_words.gd")
const LAST_WEEK := 400   # the last week of December 1947
const WHOLE := 0.8       # share of the homeland (by its key points) that counts as holding it
const CAME_THROUGH := 0.9
const FALLS := 3         # the state does not survive this many falls of its government (campaigns with "hold")
const STAND := 0.6       # share of the homeland a state must keep to say that it stood (the same campaigns)
const FALL := 0.25       # a country left with less of its homeland than this has fallen (the same campaigns)
const FOR_GOOD := ["DEU", "ITA", "JPN"]      # whose fall no liberation undoes: they surrender or change sides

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
	## All that is its land by right, the colonies too (the homeland alone: home_share).
	return w.regions.keys().filter(func(id): return str(w.regions[id].get("core", "")) == f)

func hubs(ids: Array) -> Array:
	## The aim counts key points: every undivided region, and the big towns and junctions of the districts (w.hub).
	return ids.filter(func(id): return w.hub(id))

func _held(f: String) -> int:
	return hubs(home(f)).filter(func(id): return w.regions[id]["owner"] == f).size()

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
	var a := {"kind": "world" if w.alliance_of(f) != "" else "endure", "start": held, "own": hubs(own).size(), "need": held, "until": LAST_WEEK + 1, "verdict": "", "card": {}, "fights": {},
		"foes": wars(f), "lost": own.filter(func(id): return w.regions[id]["owner"] != f), "rivals": []}
	a["side"] = w.alliance_of(f)
	a["apart"] = a["lost"].filter(func(id): return w.factions[f]["alive"] and not w.at_war(f, w.regions[id]["owner"]) and not w.allied(f, w.regions[id]["owner"]))
	if sim.home.active(f):
		_book(a)
	w.factions[f]["aim"] = a
	follow(f)
	sim.giant.begin()

func _book(a: Dictionary) -> void:
	a["hold"] = int(sim.home.book.get("hold", 0))
	a["trade"] = maxi(1, int(sim.home.book.get("trade", 1)))

func follow(f: String) -> void:
	## The aim follows the country into a bloc and out of it, and remembers whom it has fought.
	var a := aim(f)
	if a.is_empty() or sim.home.active(f):
		return
	for e in wars(f):
		if not e in a["foes"]:
			a["foes"].append(e)
	var known: Array = a.get_or_add("rivals", [])
	for g in sim.total.GREAT:
		if not g in known and hostile(f, g):
			known.append(g)
	var side: String = w.alliance_of(f)
	if side != str(a.get("side", side)):
		a.erase("told")          # the screen tells the new aim
		if side != "" and str(a["side"]) != "" and int(w.factions[f].get("capitulated", 0)) > 0 and w.factions[f]["alive"]:
			a["turned"] = true   # beaten, and gone over to the victors by an armistice
	a["side"] = side
	a["kind"] = "world" if side != "" else "endure"

# ------------------------------------------------------------------ the great powers

func hostile(f: String, g: String) -> bool:
	## A great power that fights us, or the leader or another great power of our bloc.
	if g == f or not w.factions.has(g) or w.allied(f, g):
		return false
	if w.at_war(f, g):
		return true
	var al: String = w.alliance_of(f)
	return al != "" and sim.total.GREAT.any(func(x): return x != f and w.factions.has(x) and w.alliance_of(x) == al and w.at_war(x, g))

func down(g: String) -> bool:
	## It has fallen: gone, in exile, beaten, or not yet back on its feet. A country freed by its allies stands again.
	var fd: Dictionary = w.factions[g]
	if not fd["alive"] or sim.total.state(g) in ["exile", "beaten"]:
		return true
	return w.flags.has("fallen_" + g) and (g in FOR_GOOD or sim.total.home_share(g) < 0.6)

func powers(f: String) -> Dictionary:
	## Our great enemies of this war: {standing: they still fight us, beaten, left: they have made peace}.
	var out := {"standing": [], "beaten": [], "left": []}
	for g in aim(f).get("rivals", []):
		if w.allied(f, g) and not (g in FOR_GOOD and w.flags.has("fallen_" + g)):
			continue             # an enemy of yesterday on whose side we stand now; one that has changed over to us counts as fallen
		if down(g):
			out["beaten"].append(g)
		elif hostile(f, g):
			out["standing"].append(g)
		else:
			out["left"].append(g)
	return out

func home_share(f: String) -> float:
	## How much of the homeland, by its key points, is in the hands of our side. Colonies are not homeland, and neither is what was signed
	## away for good. A country whose land counts as another's homeland (the Chinese Communists, Vichy France) goes by its capital.
	var n := 0.0
	var all := 0.0
	var apart: Array = aim(f).get("apart", [])
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		if str(r.get("country", "")) == f and str(r.get("core", "")) == f and not id in apart:
			var v := float(r.get("vp", 1))
			all += v
			if r["owner"] == f or w.allied(f, r["owner"]):
				n += v
	return n / all if all > 0.0 else float(_capital_held(f))

func _capital_held(f: String) -> bool:
	var cap := str(w.factions[f].get("capital0", w.factions[f]["capital"]))
	return not w.regions.has(cap) or w.allied(f, w.regions[cap]["owner"])

func holder(f: String) -> String:
	## Who has most of the homeland that is not in the hands of our side, "" when nobody has.
	var by := {}
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		if str(r.get("country", "")) == f and str(r.get("core", "")) == f and r["owner"] != "" and not w.allied(f, r["owner"]) and not id in aim(f).get("apart", []):
			by[r["owner"]] = float(by.get(r["owner"], 0.0)) + float(r.get("vp", 1))
	var cap := str(w.factions[f].get("capital0", ""))
	if by.is_empty() and w.regions.has(cap) and not w.allied(f, w.regions[cap]["owner"]):
		return w.regions[cap]["owner"]
	var best := ""
	for o in by:
		if best == "" or by[o] > by[best] or by[o] == by[best] and o < best:
			best = o
	return best

func home_held(f: String) -> bool:
	return _capital_held(f) and home_share(f) >= WHOLE

# ------------------------------------------------------------------ what other files read

func have(f: String) -> int:
	## Key points of the homeland in our hands; "need" is how many they were at the start.
	return _held(f)

func traded(_f: String) -> int:
	return 0          # land for land was a rule of the campaign of 2027

func empty_front(f: String) -> Array:
	## Regions of its own with enemy troops next door and nobody inside; an army that is at sea does not hold its port.
	var foes := {}
	for e in wars(f):
		foes[e] = true
	if foes.is_empty():
		return []
	return w.regions_of(f).filter(func(id): return w.regions[id]["neighbors"].any(func(n): return foes.has(w.regions[n]["owner"]) and w.hostile_power_in(n, f) > 0.0) \
		and w.armies_in(id, f).is_empty())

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
	## The country can no longer go on. A government in exile can.
	var fd: Dictionary = w.factions[f]
	if int(aim(f).get("hold", 0)) > 0:
		return not fd["alive"] or int(fd.get("capitulated", 0)) > 0 or _held(f) < FALL * int(aim(f)["own"]) or falls_left(f) == 0
	var state: String = sim.total.state(f)
	return state == "beaten" or (not fd["alive"] and not state in ["exile", "dormant"])

func weeks_left(f: String) -> int:
	return maxi(0, int(aim(f).get("until", 0)) - w.turn)

# ------------------------------------------------------------------ the verdict

func verdict(f: String) -> String:
	## "" while the war goes on.
	var a := aim(f)
	if a.is_empty():
		return ""
	if sim.staff.on(f):
		return sim.staff.verdict()          # the General Staff has its own ends
	if sim.giant.hero() == f and sim.giant.verdict() != "-":
		return sim.giant.verdict()
	if fallen(f):
		return "defeat"
	var over: bool = w.turn >= int(a["until"])
	if str(a["kind"]) == "endure":
		if not over:
			return ""
		return "victory" if home_held(f) and home_share(f) >= CAME_THROUGH and w.factions[f]["alive"] else ("peace" if home_held(f) else "lost")
	var p := powers(f)
	var held := home_held(f)
	if held and not p["beaten"].is_empty() and p["standing"].is_empty() and (over or p["left"].is_empty()):
		return "stood" if a.get("turned", false) else "victory"      # who has lost his own war does not win that of the others
	if not over:
		return ""
	if not held:
		return "lost"
	if a["rivals"].is_empty() or (not p["beaten"].is_empty() and p["beaten"].size() >= p["standing"].size()):
		return "stood"
	return "peace"

func check(f: String) -> void:
	## After every turn. A new verdict leaves its card for the screen.
	begin(f)
	var a := aim(f)
	if a.is_empty():
		return
	follow(f)
	var v := verdict(f)
	var old := str(a["verdict"])
	if v == "" and old == "victory" and not powers(f)["standing"].is_empty():
		a["verdict"] = ""        # a war that was won is followed by another one
		a.erase("told")
		return
	if v == "" or v == old or old == "defeat" or (old != "" and not v in ["victory", "defeat"]):
		return
	a["verdict"] = v
	var foe := {}
	for e in a.get("foes", []):
		_sum(foe, w.factions.get(e, {}).get("losses", {}))
	var own := {}
	_sum(own, w.factions[f].get("losses", {}))
	a["card"] = {"verdict": v, "have": have(f), "traded": 0, "turn": w.turn, "ours": own, "theirs": foe, "home": home_share(f)}
	var p := powers(f)
	if v == "defeat":            # the peace after a surrender is none of ours
		p["standing"] += p["left"]
		p["left"] = []
	a["card"].merge(p)

func _sum(into: Dictionary, losses: Dictionary) -> void:
	for k in losses:
		into[k] = float(into.get(k, 0.0)) + float(losses[k])

# ------------------------------------------------------------------ in words (the side panel, the card of the aim, the card of the end)

func words(f: String) -> Dictionary:
	## {title, goal: what has to be done, now: how far we are, time}.
	var a := aim(f)
	var D = sim.diplomacy
	var p := powers(f)
	var out := {"title": "", "goal": "", "now": "", "time": ""}
	var exile: bool = sim.total.state(f) == "exile"
	var share := home_share(f)
	var by := holder(f) if share < 0.995 else ""
	var land := "The homeland is whole." if share >= 0.995 else (("Our side holds %d%% of the homeland." % roundi(100.0 * share) + (" Most of the rest is held by %s." % D.the(by) if by != "" else "")) if share >= 0.005 \
		else "The whole homeland is occupied" + (" by %s." % D.the(by) if by != "" else "."))
	if sim.total.state(f) == "dormant":
		out["title"] = "Wait for the hour of the country"
		out["goal"] = "%s is not on the map yet. It comes into being when France is beaten and signs an armistice. From then on its homeland must stay whole until the end of 1947." % D.upper(D.the(f))
		out["now"] = "Until then you watch how the war goes."
	elif str(a.get("verdict", "")) == "defeat":
		out["title"] = "Our country has fallen"
		out["goal"] = "The war goes on without us, and the campaign is lost. You may watch how it ends or begin a new campaign."
		out["now"] = "Our government has surrendered." + (" " + land if share < 0.995 else "")
	elif str(a.get("kind", "")) == "endure" and exile:
		out["title"] = "Free the homeland"
		out["goal"] = "The country is occupied, but its government carries on from abroad. Join a bloc that fights the occupier: when it frees the homeland and wins the war, we win with it."
		out["now"] = land
	elif str(a.get("kind", "")) == "endure":
		out["title"] = "Come through the world war"
		out["goal"] = "%s belongs to no bloc. Keep the homeland whole until the end of 1947 and the campaign is won. If the country joins a bloc, the aim of that bloc becomes ours." % D.upper(D.the(f))
		out["now"] = ("At war with %s. " % D.several(wars(f), 3) if not wars(f).is_empty() else "We are at peace. ") + land
	elif a.get("rivals", []).is_empty():
		out["title"] = "Be ready for the great war"
		out["goal"] = "No great power is our enemy yet, and until the end of 1947 the homeland must stay in our hands. When the great war reaches us, it is won when every great power that fights us has fallen."
		out["now"] = "No great power fights us. " + land
	else:
		out["title"] = "Free the homeland and win the war" if exile or not home_held(f) else "Win the world war"
		out["goal"] = "The war is won when every great power that fights us has fallen and our side holds the capital and at least four fifths of our homeland."
		if a.get("turned", false):
			out["goal"] = "Our country was beaten and has changed sides. When every great power that fights us now has fallen and the homeland is ours, it has come through on the better side."
		if exile:
			out["goal"] = "The government carries on from abroad and can still win. " + out["goal"]
		var parts := []
		if not p["standing"].is_empty():
			parts.append("Still to be beaten: %s." % D.several(p["standing"], 8))
		if not p["beaten"].is_empty():
			parts.append("Fallen: %s." % D.several(p["beaten"], 8))
		if not p["left"].is_empty():
			parts.append("At peace with us: %s." % D.several(p["left"], 8))
		out["now"] = " ".join(parts + [land])
	var left := weeks_left(f)
	out["time"] = "The campaign ends in December 1947, %s from now." % Words.weeks(left) if left > 0 else "The time of the campaign is over, and you may play on."
	return out

