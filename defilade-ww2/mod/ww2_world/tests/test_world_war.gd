extends SceneTree
## The player's side of the world war: orders over the sea, voyages, the navy, blocs, wars and peace, the aims and the ends of the campaign,
## and a save in the middle of a voyage. Prints PASS or FAIL for every check and leaves with code 1 when one has failed.
##   godot --headless --path mod/ww2_world --script res://tests/test_world_war.gd [-- --only sea,blocs]
const Campaign := preload("res://core/gc_campaign.gd")
const PLAYERS := ["DEU", "GBR", "USA", "JPN", "SOV", "CHI", "CHE", "NLD"]

var bad := 0
var good := 0
var c = null
var w = null
var S = null
var K = null
var D = null
var O = null

func _init() -> void:
	var only: PackedStringArray = []
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		if args[i] == "--only":
			only = args[i + 1].split(",")
	for t in ["start", "countries", "sea", "distances", "afloat", "several", "landing", "abroad", "navy", "blocs", "leaving", "exile", "friends", "coasts", "peace", "aims", "fates", "ends", "halfway", "windows"]:
		if only.is_empty() or t in only:
			print("-- ", t)
			await call("_" + t)
	print("%d passed, %d failed" % [good, bad])
	quit(1 if bad > 0 else 0)

func ok(what: String, yes: bool, more = "") -> void:
	if yes:
		good += 1
	else:
		bad += 1
	print("%s  %s%s" % ["PASS" if yes else "FAIL", what, "" if yes or str(more) == "" else "   (%s)" % str(more)])

func begin(player: String, seed := 1) -> void:
	c = Campaign.new()
	c.new_game("res://data", "world1939/scenario.json", seed, player)
	_take(c)

func _take(x) -> void:
	c = x
	w = c.world
	S = c.sim
	K = S.command
	D = S.diplomacy
	O = S.outcome

func plain(world):
	## The state as a save keeps it: every number a float, and nothing shared with the running game.
	return JSON.parse_string(JSON.stringify(world.to_dict(), "", false, true))

func differs(a, b, at := "", slack := 1e-12) -> String:
	## Where two states part, "" when they are the same. A number may lose its last digit on the way through the file.
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return "%s: other entries" % at
		for k in a:
			if not b.has(k):
				return "%s/%s is missing" % [at, k]
			var d := differs(a[k], b[k], at + "/" + str(k), slack)
			if d != "":
				return d
		return ""
	if a is Array and b is Array:
		if a.size() != b.size():
			return "%s: %d and %d entries" % [at, a.size(), b.size()]
		for i in a.size():
			var d := differs(a[i], b[i], "%s/%d" % [at, i], slack)
			if d != "":
				return d
		return ""
	if a is float and b is float:
		return "" if absf(a - b) <= slack * maxf(1.0, absf(a)) else "%s: %s and %s" % [at, a, b]
	return "" if a == b else "%s: %s and %s" % [at, a, b]

func saved(what: String, player: String):
	## Saves the campaign, loads it again and compares the two. Returns the loaded one.
	S.update_supply()                # the checks before moved borders by hand; in a campaign the end of the week does these two
	K.count(player)
	var x = reload(player)
	var before = plain(w)            # saving gives the running world the numbers of the file (gc_campaign.save_game)
	var d: String = differs(before, plain(x.world)) if x != null else "the save was not read"
	ok(what, d == "", d)
	return x

func reload(player: String):
	var path := "user://test_world_war.json"
	c.save_game(path)
	var x = Campaign.new()
	var read: bool = x.load_game(path, player, "res://data")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return x if read else null

func week() -> void:
	## A week without letting a dilemma or a battle hold it up.
	c.step([])
	if c.phase == c.Phase.BATTLES:
		c.auto_resolve_pending()

func crossing(f: String, kind: String, least := 1) -> Array:
	## [army, region] of an order over the sea that is possible now.
	for a in w.armies_of(f):
		if S.sea.coasts(a["region"]).is_empty() or a.has("voyage"):
			continue
		for id in w.regions:
			if S.sea.coasts(id).is_empty() or w.regions[id]["owner"] == "":
				continue
			var x: Dictionary = K.way_to(a, id)
			if x["kind"] == kind and int(x["weeks"]) >= least:
				return [a, id, x]
	return []

# ------------------------------------------------------------------ every player's start

func _start() -> void:
	var aims := {"DEU": "world", "GBR": "world", "USA": "world", "JPN": "world", "SOV": "world", "CHI": "world", "CHE": "endure", "NLD": "endure"}
	var foes := {"DEU": ["GBR", "FRA"], "GBR": ["DEU"], "USA": [], "JPN": ["CHI"], "SOV": [], "CHI": ["JPN"], "CHE": [], "NLD": []}
	for f in PLAYERS:
		begin(f)
		var a: Dictionary = O.aim(f)
		ok("%s: the aim is %s" % [f, aims[f]], str(a["kind"]) == aims[f], a["kind"])
		var standing: Array = O.powers(f)["standing"]
		standing.sort()
		var want: Array = foes[f].duplicate()
		want.sort()
		ok("%s: its great enemies are %s" % [f, want], standing == want, standing)
		var t: Dictionary = O.words(f)
		ok("%s: the aim is told in words" % f, t.values().all(func(x): return str(x).length() > 8), t)
		ok("%s: 400 weeks lie ahead" % f, O.weeks_left(f) == 400, O.weeks_left(f))
		week()
		ok("%s: the first week brings no verdict" % f, str(O.aim(f)["verdict"]) == "" and w.turn == 2, O.aim(f)["verdict"])
		saved("%s: saved and loaded, the state is the same" % f, f)
	var last: Dictionary = w.date_at(400)
	ok("week 400 is December 1947", int(last["month"]) == 12 and int(last["year"]) == 1947, last)

func _countries() -> void:
	## All 77 countries: the words of the first week.
	begin("CHE")
	var odd := []
	for f in w.factions:
		O.begin(f)
		var t: Dictionary = O.words(f)
		var land: bool = w.factions[f]["alive"]
		var state: String = S.total.state(f)
		for k in t:
			var x := str(t[k])
			if x.length() < 9 or "%" in x.replace("% of the homeland", "") or "<null>" in x or "  " in x or ".." in x or (k == "title") == x.ends_with(".") or x.left(1) != x.left(1).to_upper():
				odd.append([f, k, x])
		if land and ("abroad" in t["goal"] or "occupied" in t["now"]) or not land and state == "exile" and not ("homeland is occupied by" in t["now"] and "abroad" in t["goal"]):
			odd.append([f, t])
		if land and w.alliance_of(f) == "" and not "until the end of 1947" in t["goal"] or O.verdict(f) != "":
			odd.append([f, O.verdict(f), t["goal"]])
	ok("the aim of all %d countries is told in whole sentences" % w.factions.size(), odd.is_empty() and w.factions.size() == 77, odd.slice(0, 5))
	for x in [["KOR", "Japan"], ["ETH", "Italy"], ["CZE", "Germany"], ["ALB", "Italy"]]:
		ok("%s: it knows who has occupied it" % x[0], x[1] in O.words(x[0])["now"], O.words(x[0])["now"])
	ok("CHI: it knows who holds the rest", "held by Japan" in O.words("CHI")["now"], O.words("CHI")["now"])

# ------------------------------------------------------------------ over the sea

func _distances() -> void:
	## Weeks at sea as the convoys of the time needed them, in a world without danger on the way.
	begin("CHE")
	for x in [["GBR", "kent", "normandy", 1, 1], ["GBR", "manchester", "casablanca", 1, 1], ["CAN", "halifax", "manchester", 2, 2], ["USA", "new_york", "manchester", 2, 2], ["USA", "san_francisco", "hawaii", 1, 2],
			["USA", "san_francisco", "manila", 4, 4], ["USA", "san_francisco", "sydney", 4, 4], ["JPN", "tokyo", "manila", 1, 2], ["JPN", "tokyo", "singapore", 2, 2], ["GBR", "yorkshire", "singapore", 5, 6], ["AUS", "sydney", "suez_canal", 5, 6]]:
		var y: Dictionary = S.sea.way(x[0], x[1], x[2])
		ok("%s: from %s to %s in %d weeks, %d miles" % [x[0], x[1], x[2], y["weeks"], int(y["miles"])], y["ok"] and int(y["weeks"]) >= x[3] and int(y["weeks"]) <= x[4], y)
	var round_africa := {}
	for g in ["suez_canal", "gibraltar"]:                # in the hands of an enemy both gates of the Mediterranean are shut
		round_africa[g] = w.regions[g]["owner"]
		w.set_owner(g, "DEU")
	S.sea.refresh()
	var cape: Dictionary = S.sea.way("GBR", "manchester", "bombay")
	ok("with the Mediterranean shut the convoys go round the Cape, %d weeks" % cape["weeks"], "cape" in cape["zones"] and int(cape["weeks"]) in [6, 7, 8], cape)
	for g in round_africa:
		w.set_owner(g, round_africa[g])
	S.sea.refresh()
	for f in ["GBR", "USA", "NOR", "DEU", "JPN"]:
		ok("%s: no convoy through the Siberian ice" % f, not S.sea.reach(f, {"GBR": "yorkshire", "USA": "kodiak", "NOR": "tromso", "DEU": "hamburg", "JPN": "sapporo"}[f]).has("arctic_ru") and not S.sea.linked(f).has("arctic_ru"))
	ok("SOV: its own ships know the way", "arctic_ru" in S.sea.way("SOV", "archangel", "kamchatka")["zones"], S.sea.way("SOV", "archangel", "kamchatka"))
	S.total.pact("ALLIES", "COMINTERN")
	S.sea.refresh()
	ok("GBR: beside the Soviet Union it is open too", S.sea.reach("GBR", "yorkshire").has("arctic_ru"))

func _afloat() -> void:
	## An army that has sailed stands nowhere until it lands.
	begin("GBR")
	var x := crossing("GBR", "sail", 3)
	var a: Dictionary = x[0]
	var id: String = a["id"]
	var from: String = a["region"]
	w.factions["GBR"]["stock"]["supply"] = 9000.0
	K.march(id, x[1])
	var op_id: String = S.offensives.plan({"faction": "GBR", "target": "", "armies": []})["id"]
	ok("an empty plan is refused", op_id == "")
	week()
	ok("it is at sea: %s" % K.duty(a)["text"], a.has("voyage"))
	var v: Dictionary = a["voyage"].duplicate(true)
	ok("it takes no second order", not S.order_sail(id, x[1]) and not S.order_land(id, "hamburg") and not S.order_move(id, w.regions[from]["neighbors"][0]) and a["voyage"] == v and str(a.get("move_to", "")) == "", a)
	ok("the refusal says why: " + str(S.can_sail(id, x[1])["text"]), "at sea" in S.can_sail(id, x[1])["text"])
	ok("it is not in its port any more", not w.armies_in(from).has(a) and w.armies_of("GBR").has(a))
	var mate: String = w.add_army("GBR", from, {"rifles": 5})
	ok("nobody merges with it", not S.merge(mate, id) and not S.merge(id, mate))
	w.remove_army(mate)
	# Germans in the port it has left: no fight, and the port falls to them.
	for b in w.armies_in(from):
		w.move_army(b, w.regions[from]["neighbors"].filter(func(n): return w.regions[n]["owner"] == w.regions[from]["owner"])[0])
	var foe: String = w.add_army("DEU", from, {"rifles": 60, "mg": 20})
	ok("the enemy in that port meets nobody", not from in S.contested_regions() and w.power_in(from, "GBR") == 0.0 and w.hostile_power_in(from, "DEU") == 0.0)
	var target := ""
	for n in w.regions[from]["neighbors"]:
		target = n
	w.set_owner(target, "DEU")
	ok("the staff does not count on it", not S.offensives.free_armies("GBR", target).any(func(y): return y[0] == id) and not S.field.reserves({"faction": "GBR", "target": target}).any(func(y): return y[0] == id))
	var no: Dictionary = S.offensives.check({"faction": "GBR", "target": target, "armies": [id], "plan": "hasty", "sea": true})
	ok("no operation can have it: " + no["text"], not no["ok"] and "at sea" in no["text"], no)
	var good: Array = w.armies_of("GBR").filter(func(b): return b["id"] != id and not b.has("voyage"))
	var plan: Dictionary = S.offensives.plan({"faction": "GBR", "target": target, "armies": [good[0]["id"]], "plan": "hasty", "sea": true})
	ok("nor can it be sent as a reinforcement", plan["ok"] and not S.field.reinforce(plan["id"], id)["ok"], plan)
	S.offensives.cancel(plan["id"])
	w.remove_army(foe)
	w.set_owner(target, "GBR")
	# Both ports are lost.
	w.set_owner(from, "DEU")
	w.set_owner(v["to"], "DEU")
	S.sea.refresh()
	S._voyages()
	ok("with both ports lost it sails on to another one: %s" % K.duty(a)["text"], a.has("voyage") and w.allied("GBR", w.regions[a["voyage"]["to"]]["owner"]) and int(a["voyage"]["left"]) >= 1, a.get("voyage", {}))
	ok("and the player is told: %s" % w.log[-1]["text"], "sails on" in w.log[-1]["text"] and w.log[-1]["faction"] == "GBR")
	w.set_owner(from, "GBR")
	w.set_owner(a["voyage"]["to"], "DEU")
	S.sea.refresh()
	S._voyages()
	ok("with only the goal lost it turns back: %s" % w.log[-1]["text"], not a.has("voyage") and a["region"] == from and "turns back" in w.log[-1]["text"])
	# Handed over at sea, and its country gone.
	begin("CHE")
	var pole: Dictionary = w.armies_of("POL")[0]
	pole["voyage"] = {"to": "kent", "left": 1, "danger": 0.0}
	w.regions[pole["region"]]["owner"] = "POL"
	S.total._hand_army(pole, "GBR")
	S.total.strays()
	S._voyages()
	ok("handed over at sea, an army lands under the new flag", pole["faction"] == "GBR" and pole["region"] == "kent" and not pole.has("voyage"), pole)
	pole["voyage"] = {"to": "hamburg", "left": 1, "danger": 0.0}
	S._retreat(pole, "kent")
	ok("nobody retreats at sea", not pole.has("voyage"))
	S.total.fall("POL", "DEU")
	ok("no Polish army is left without a country", w.armies_of("POL").is_empty())

func _sea() -> void:
	for f in ["GBR", "USA", "NLD", "JPN"]:
		begin(f)
		var x := crossing(f, "sail", 1 if f == "JPN" else 2)
		ok("%s: an army can go somewhere by sea" % f, not x.is_empty())
		if x.is_empty():
			continue
		var a: Dictionary = x[0]
		var to: String = x[1]
		var weeks := int(x[2]["weeks"])
		ok("%s: the line names weeks, danger and price: %s" % [f, x[2]["text"]], "week" in x[2]["text"] and "supplies" in x[2]["text"])
		ok("%s: the weeks are those of the way over the sea" % f, weeks == int(S.sea.way(f, a["region"], to)["weeks"]))
		var from: String = a["region"]
		var had := float(w.factions[f]["stock"]["supply"])
		var r: Dictionary = K.march(a["id"], to)
		ok("%s: the order is taken: %s" % [f, r["text"]], r["ok"])
		ok("%s: nothing is paid before the week ends" % f, float(w.factions[f]["stock"]["supply"]) == had)
		ok("%s: the price is counted as promised" % f, is_equal_approx(K.promised(f), float(x[2]["cost"])), [K.promised(f), x[2]["cost"]])
		K.halt(a["id"])
		ok("%s: the order can be taken back" % f, K.idle(a) and K.promised(f) == 0.0)
		K.march(a["id"], to)
		week()
		if weeks == 1:
			ok("%s: a short crossing takes one week" % f, a["region"] == to and not a.has("voyage"), a["region"])
			continue
		ok("%s: the army is at sea" % f, a.has("voyage") and a["region"] == from and int(a["voyage"]["left"]) == weeks - 1, a.get("voyage", {}))
		if not a.has("voyage"):
			continue
		var d: Dictionary = K.duty(a)
		ok("%s: it says so: %s" % [f, d["text"]], d["kind"] == "sea" and d["to"] == to and int(d["weeks"]) == weeks - 1)
		ok("%s: at sea it takes no orders" % f, not K.march(a["id"], from)["ok"] and not K.halt(a["id"])["ok"] and K.way_to(a, from)["kind"] == "" and not K.can_split(a)["ok"] \
			and not K.can_attack(a["id"], to)["ok"] and a.has("voyage") and not a.has("goal"))
		var other: Array = w.armies_of(f).filter(func(b): return b["id"] != a["id"] and b["region"] == a["region"])
		ok("%s: nobody can be joined to it" % f, other.is_empty() or not K.can_join([other[0]["id"], a["id"]])["ok"])
		K.assign([a["id"]], "vs:DEU")
		ok("%s: no front can have it" % f, str(a.get("front", "")) == "")
		var t: Dictionary = S.sea.voyage_track(a)
		ok("%s: the map knows its way" % f, t["line"].size() in range(maxi(2, a["voyage"]["zones"].size()), a["voyage"]["zones"].size() + 3) and range(1, t["line"].size()).all(func(i): return absf(t["line"][i].x - t["line"][i - 1].x) <= 180.0), t)
		var y = saved("%s: a save in the middle of the voyage is the same state" % f, f)
		var here = c
		var id: String = a["id"]
		_take(y)
		c.advise()
		ok("%s: the staff leaves the ships alone" % f, w.armies[id].has("voyage") and not w.armies[id].has("goal") and S.offensives.op_of_army(id).is_empty())
		for i in weeks - 1:
			week()
		ok("%s: it has landed" % f, not w.armies.has(id) or (not w.armies[id].has("voyage") and w.armies[id]["region"] == to), w.armies.get(id, {}).get("region", ""))
		_take(here)
	begin("DEU")
	var inland: Array = w.armies_of("DEU").filter(func(a): return S.sea.coasts(a["region"]).is_empty())
	var far: Array = w.regions.keys().filter(func(id): return not S.sea.coasts(id).is_empty() and w.at_war("DEU", w.regions[id]["owner"]) and w.regions[id]["owner"] in ["GBR", "CAN"])
	var no: Dictionary = K.way_to(inland[0], far[0])
	ok("an inland army is sent to a coast first: " + no["text"], no["kind"] == "" and "coast" in no["text"])
	begin("USA")
	var x := crossing("USA", "sail", 2)
	w.factions["USA"]["stock"]["supply"] = 5.0
	var poor: Dictionary = K.way_to(x[0], x[1])
	ok("without supplies no ship sails: " + poor["text"], poor["kind"] == "" and "supplies" in poor["text"])

func _several() -> void:
	begin("USA")
	var x := crossing("USA", "sail", 2)
	var ids := [x[0]["id"]]
	for a in w.armies_of("USA"):
		if a["id"] != x[0]["id"] and ids.size() < 3 and K.way_to(a, x[1])["kind"] == "sail" and int(K.way_to(a, x[1])["weeks"]) >= 2:
			ids.append(a["id"])
	var way: Dictionary = K.way_for(ids, x[1])
	ok("several armies go together: " + way["text"], ids.size() == 3 and way["kind"] == "sail" and "3 armies" in way["text"])
	for id in ids:
		K.march(id, x[1])
	ok("all of them have the order", ids.all(func(id): return w.armies[id].has("goal")))
	var cost: float = K.promised("USA")
	w.factions["USA"]["stock"]["supply"] = cost + 1.0
	var late: Array = w.armies_of("USA").filter(func(a): return not a["id"] in ids and not S.sea.coasts(a["region"]).is_empty() and S.can_sail(a["id"], x[1])["ok"] and int(K.route(a, x[1])["weeks"]) == 0)
	if not late.is_empty():
		var n: Dictionary = K.way_to(late[0], x[1])
		ok("a fourth finds the depots promised: " + n["text"], n["kind"] == "" and "other crossings" in n["text"])
	w.factions["USA"]["stock"]["supply"] = 9000.0
	week()
	ok("all of them are at sea", ids.all(func(id): return w.armies[id].has("voyage")))
	ok("the navy desk sees them", S.sea.crossing("USA").size() >= 3)

func _landing() -> void:
	for f in ["JPN", "GBR"]:
		begin(f)
		w.factions[f]["stock"]["supply"] = 9000.0
		if f == "GBR":                 # the home fleet clears the way
			w.factions["GBR"]["fleet"] = 400.0
			S.sea.refresh()
		var x := crossing(f, "land")
		ok("%s: a landing is possible somewhere" % f, not x.is_empty())
		if x.is_empty():
			continue
		ok("%s: the line says what it means: %s" % [f, x[2]["text"]], "landing" in x[2]["text"] and "supplies" in x[2]["text"])
		var a: Dictionary = x[0]
		var r: Dictionary = K.attack([a["id"]], x[1])
		ok("%s: the order is taken: %s" % [f, r["text"]], r["ok"] and K.duty(a)["kind"] == "attack")
		saved("%s: saved and loaded with the landing ordered" % f, f)
		week()
		ok("%s: the landing took place" % f, w.log.any(func(e): return e["kind"] == "landing" and str(e.get("region", "")) == x[1] and str(e.get("faction", "")) == f))
	begin("DEU")
	var coast: Array = w.armies_of("DEU").filter(func(a): return not S.sea.coasts(a["region"]).is_empty())
	var no: Dictionary = K.can_attack(coast[0]["id"], "kent")
	ok("no landing in England while the Royal Navy rules the Channel: " + no["text"], not no["ok"])

func _abroad() -> void:
	## A front on the land of an ally.
	begin("GBR")
	for a in w.armies_in("lille", "GBR"):
		w.move_army(a, "kent")
	ok("without troops in France there is no front there", not K.fronts("GBR").any(func(x): return "@FRA" in x["key"]))
	var line: Array = w.regions_of("FRA").filter(func(id): return K.front_at(id, "GBR") == "vs:DEU@FRA")
	ok("France borders Germany", line.size() >= 2, line)
	var two: Array = w.armies_of("GBR").filter(func(a): return w.regions[a["region"]]["country"] == "GBR").slice(0, 2)
	for a in two:
		w.move_army(a, "lille")
	var f: Array = K.fronts("GBR").filter(func(x): return x["key"] == "vs:DEU@FRA")
	ok("with the army in Lille the staff knows the front in France", f.size() == 1 and f[0]["name"] == "Germany, in France" and f[0]["districts"].size() >= 2 and f[0]["threat"] > 0.0, f)
	ok("the French hold it with us", f[0]["power"] > 0.0, f[0]["power"])
	var home: Array = w.armies_in("yorkshire", "GBR")
	var far: Dictionary = K.assign([home[0]["id"]], "vs:DEU@FRA")
	ok("an army in Yorkshire has to be shipped first: " + far["text"], not far["ok"] and "ship" in far["text"] and not home[0].has("front"))
	for b in w.armies_of("FRA"):                    # the French line is empty in one place
		if b["region"] == line[0]:
			w.move_army(b, "paris")
	var r: Dictionary = K.assign(two.map(func(a): return a["id"]), "vs:DEU@FRA")
	ok("the army goes to it: " + r["text"], r["ok"] and "the front against Germany in France" in r["text"])
	ok("it says so: " + K.duty(two[0])["text"], K.duty(two[0])["kind"] == "front" and "Holding the front against Germany in France" in K.duty(two[0])["text"])
	saved("saved and loaded with an army on a front abroad", "GBR")
	for i in 3:
		week()
	var now: Array = K.fronts("GBR").filter(func(x): return x["key"] == "vs:DEU@FRA")
	ok("three weeks later it stands on the line", now.is_empty() or two.any(func(a): return a["region"] in now[0]["districts"]), two.map(func(a): return a["region"]))
	ok("on our own land nothing has changed", not K.front_at(w.regions_of("GBR")[0], "GBR").contains("@"))

# ------------------------------------------------------------------ the navy

func _navy() -> void:
	for f in ["GBR", "USA", "NLD"]:
		begin(f)
		var sea = S.sea
		var was: float = sea.station(f, "MED")
		sea.move_station(f, "MED")
		var sum := 0.0
		for k in w.factions[f]["stations"]:
			sum += float(w.factions[f]["stations"][k])
		ok("%s: ships move to the Mediterranean" % f, sea.station(f, "MED") > was and is_equal_approx(sum, 1.0), [was, sea.station(f, "MED"), sum])
		sea.move_station(f, "MED", 1.0)
		ok("%s: the whole fleet can go to one sea and come back" % f, is_equal_approx(sea.station(f, "MED"), sea.fleet(f)))
		sea.move_station(f, "ATL", 0.5)
		ok("%s: half of it leaves again" % f, is_equal_approx(sea.station(f, "ATL"), 0.5 * sea.fleet(f)))
		var had := float(w.factions[f]["stock"]["supply"])
		var fleet: float = sea.fleet(f)
		var free: float = sea.slips(f)
		var item: Dictionary = sea.yard_list(f)[0]
		var n := minf(1.0, free)
		var r: Dictionary = sea.order_ships(f, item["id"], n)
		ok("%s: ships are built for supplies: %s" % [f, r["text"]], r["ok"] and is_equal_approx(sea.fleet(f), fleet + n) and is_equal_approx(float(w.factions[f]["stock"]["supply"]), had - n * float(item["cost"])))
		w.factions[f]["stock"]["supply"] = 99999.0
		r = sea.order_ships(f, item["id"], free + 5.0)
		ok("%s: the slips have an end: %s" % [f, r["text"]], not r["ok"])
		var full: Dictionary = sea.order_ships(f, item["id"], sea.slips(f))
		week()
		ok("%s: a week later there is room again" % f, full["ok"] and sea.slips(f) > 0.0 and sea.slips(f) <= 1.5 * sea.slips_a_week(f), [sea.slips(f), sea.slips_a_week(f)])
		var four: Array = sea.waters(f)
		ok("%s: the four waters are told" % f, four.size() == 4 and four.all(func(x): return x["rule"] in ["we", "foe", "both", "calm"] and float(x["ours"]) >= 0.0))
	begin("CHE")
	ok("Switzerland builds no warships", not S.sea.order_ships("CHE", "fleet", 1.0)["ok"] and S.sea.slips("CHE") == 0.0)
	begin("DEU")
	var by := {}
	for x in S.sea.waters("DEU"):
		by[x["id"]] = x
	ok("DEU: the Atlantic belongs to the enemy, and no enemy sails where there is none", by["ATL"]["rule"] == "foe", by["ATL"])

# ------------------------------------------------------------------ blocs, wars and peace

func _blocs() -> void:
	begin("DEU")
	ok("no war on the own bloc: " + D.can_declare("DEU", "SVK")["text"], not D.can_declare("DEU", "SVK")["ok"] and not D.can_declare("DEU", "ITA")["ok"])
	ok("no second war on the same enemy", not D.declare("DEU", "GBR")["ok"])
	ok("no way into the bloc of the enemy: " + D.can_join("DEU", "ALLIES")["text"], not D.can_join("DEU", "ALLIES")["ok"])
	ok("the leader stays with his bloc: " + D.can_leave("DEU")["text"], not D.can_leave("DEU")["ok"])
	var n: int = w.wars.size()
	var r: Dictionary = D.declare("DEU", "DNK")
	ok("a neutral that is attacked joins the other side: " + r["text"], r["ok"] and w.at_war("DEU", "DNK") and w.alliance_of("DNK") == "ALLIES" and w.wars.size() > n)
	ok("no war without a country", not D.can_declare("DEU", "XXX")["ok"] and not D.can_declare("DEU", "CZE")["ok"] and not D.can_declare("DEU", "DEU")["ok"])
	ok("the list of blocs has leaders and members", D.blocs().size() == 6 and D.blocs().all(func(b): return b["leader"] in b["members"] and b["members"][0] == b["leader"]))
	for f in ["CHE", "NLD"]:
		begin(f)
		var ax: Dictionary = D.can_join(f, "AXIS")
		ok("%s and the Axis: %s" % [f, ax["text"]], not ax["ok"])
		var can: Dictionary = D.can_join(f, "ALLIES")
		ok("%s and the Allies: %s" % [f, can["text"]], can["ok"] and "Germany" in can["text"])
		ok("%s joins" % f, D.join(f, "ALLIES")["ok"] and w.alliance_of(f) == "ALLIES" and w.at_war(f, "DEU") and w.allied(f, "GBR"))
		ok("%s shares the aim of the bloc" % f, str(O.aim(f)["kind"]) == "world" and O.powers(f)["standing"] == ["DEU"] and not O.aim(f).has("told"), O.powers(f))
		ok("%s does not walk out again: %s" % [f, D.can_leave(f)["text"]], not D.can_leave(f)["ok"])
		ok("%s cannot be in two blocs" % f, not D.can_join(f, "COMINTERN")["ok"] and not D.can_join(f, "ALLIES")["ok"])
		week()
		ok("%s plays on in the war" % f, w.turn == 2 and w.at_war(f, "DEU"))
	begin("USA")
	ok("alone in its bloc the United States may go over to the Allies", D.can_join("USA", "ALLIES")["ok"] and not D.can_join("USA", "COMINTERN")["ok"], D.can_join("USA", "COMINTERN"))
	ok("the United States declares war on Germany: " + D.can_declare("USA", "DEU")["text"], D.declare("USA", "DEU")["ok"] and w.at_war("USA", "DEU") and O.powers("USA")["standing"] == ["DEU", "ITA"], O.powers("USA"))
	var side: Dictionary = D.can_side("USA", "ALLIES")
	ok("two blocs with one enemy fight side by side: " + side["text"], side["ok"] and D.side_with("USA", "ALLIES")["ok"] and w.allied("USA", "GBR") and not D.can_declare("USA", "GBR")["ok"])
	begin("SOV")
	ok("the Soviet Union leads its bloc", not D.can_leave("SOV")["ok"] and not D.can_join("SOV", "AXIS")["ok"])
	ok("no pact with the Axis without a common enemy", not D.can_side("SOV", "AXIS")["ok"])
	var wars: int = w.wars.size()
	D.end_turn()
	ok("the computer countries make no wars of their own", w.wars.size() == wars)
	# A bloc whose leader fights somebody we have signed a truce with stays closed.
	begin("CHE")
	w.set_truce("CHE", "DEU")
	ok("a truce is kept: " + D.can_join("CHE", "ALLIES")["text"], not D.can_join("CHE", "ALLIES")["ok"] and not D.can_declare("CHE", "DEU")["ok"])

func _leaving() -> void:
	## In the middle of a week, with armies on the land of the old friends, on the road there and at sea.
	begin("ITA")
	var mine: Array = w.armies_of("ITA")
	var guest: Dictionary = mine[0]
	w.move_army(guest, "munich")
	var x := crossing("ITA", "sail", 1)
	var sailor: Dictionary = x[0]
	sailor["voyage"] = {"to": "hamburg", "left": 2, "danger": 0.1}
	var walker: Dictionary = mine.filter(func(a): return a["id"] != guest["id"] and a["id"] != sailor["id"])[0]
	walker["goal"] = {"to": "munich", "by": "march"}
	var host: Dictionary = w.armies_of("DEU")[0]
	w.move_army(host, "milan")
	var can: Dictionary = D.can_leave("ITA")
	ok("Italy may leave the Axis: " + can["text"], can["ok"])
	ok("Italy leaves", D.leave("ITA")["ok"] and w.alliance_of("ITA") == "" and not w.allied("ITA", "DEU"))
	ok("its army is home again", w.regions[guest["region"]]["owner"] == "ITA", guest["region"])
	ok("the German army has left Milan", w.regions[host["region"]]["owner"] != "ITA", host["region"])
	ok("the aim has changed with it", str(O.aim("ITA")["kind"]) == "endure")
	week()
	week()
	ok("nobody stands or sails where he may not be", w.armies_of("ITA").all(func(a): return w.may_enter("ITA", a["region"]) and not (a.has("voyage") and a["voyage"]["to"] == "hamburg")) and not walker.has("goal"))
	ok("the Allies would take Italy now: " + D.can_join("ITA", "ALLIES")["text"], str(D.can_join("ITA", "ALLIES")["text"]) != "")
	saved("saved and loaded after the break", "ITA")
	begin("GBR")
	ok("a leader with partners cannot leave", not D.leave("GBR")["ok"] and w.alliance_of("GBR") == "ALLIES")

func _exile() -> void:
	## A government that fled comes back when its capital is behind the front, and does not flee again the week after.
	begin("SWE")
	var T = S.total
	w.turn = 100
	w.open_war("GRC", "DEU")
	w.open_war("GBR", "DEU")
	w.factions["GRC"]["alliance"] = "ALLIES"
	for id in w.regions.keys():
		if w.regions[id]["owner"] == "GRC":
			w.set_owner(id, "DEU")
	T.fall("GRC", "DEU")
	ok("GRC: the government is in exile", not w.factions["GRC"]["alive"] and T.state("GRC") == "exile")
	var cap := str(w.factions["GRC"]["capital0"])
	w.turn = 105
	ok("GRC: five weeks later the liberators keep the capital", T.freed(cap, "GBR") == "GBR")
	for id in w.regions.keys():
		if str(w.regions[id].get("country", "")) == "GRC":
			w.set_owner(id, "GBR")
	T.check()
	ok("GRC: still in exile", not w.factions["GRC"]["alive"])
	w.turn = 118
	T.check()
	ok("GRC: back in its capital once the front has moved on", w.factions["GRC"]["alive"] and w.regions[cap]["owner"] == "GRC" and w.factions["GRC"]["capital"] == cap, w.regions[cap]["owner"])
	var held: Array = w.regions_of("GRC")
	var last: String = held.filter(func(id): return id != cap)[0]
	for id in held:
		if id != last:
			w.set_owner(id, "DEU")
	w.turn = 121
	T.check()
	ok("GRC: it does not flee three weeks after its return", w.factions["GRC"]["alive"] and held.size() > 1)
	w.turn = 140
	T.check()
	ok("GRC: later it can fall again", T.state("GRC") == "exile")
	begin("SWE")
	S.total._annex("ISL", "GBR", "occupied")
	ok("ISL: occupied, not annexed", w.log.any(func(n): return n["text"] == "Iceland is occupied by United Kingdom"))

func _friends() -> void:
	## Beyond the land of a friend: supplies come over his roads, and soldiers without a country fight on with him.
	begin("SWE")
	for id in w.regions.keys():
		if str(w.regions[id].get("country", "")) in ["FRA", "BEL", "LUX", "NLD"]:
			w.set_owner(id, "GBR")
	w.factions["USA"]["alliance"] = "ALLIES"
	w.open_war("USA", "DEU")
	var inland: Array = w.regions_of("DEU").filter(func(id): return w.regions[id].get("seas", []).is_empty() and w.regions[id]["neighbors"].any(func(n): return w.regions[n]["owner"] == "GBR"))
	ok("there is German land behind the front of the British", not inland.is_empty())
	w.set_owner(inland[0], "USA")
	S.update_supply()
	ok("USA: supplies reach %s over the land of a friend" % inland[0], w.regions[inland[0]]["supplied"] and S.logistics.level[inland[0]] > 0.2, S.logistics.level.get(inland[0]))
	w.set_owner(inland[0], "TUR")
	S.update_supply()
	ok("TUR: not over the land of a stranger", not w.regions[inland[0]]["supplied"])
	begin("SWE")
	var men: Array = w.armies_of("POL").slice(0, 2)
	for a in men:
		a["region"] = "paris"
	w._stale = true
	var had: int = w.armies_of("GBR").size()
	for id in w.regions_of("POL"):
		w.set_owner(id, "DEU")
	S.check_victory()
	ok("POL: the two armies in Paris fight on for Britain", w.armies_of("GBR").size() == had + 2 and w.armies_of("POL").is_empty(), [w.armies_of("GBR").size() - had, w.armies_of("POL").size()])

func _coasts() -> void:
	## Against a player with a fleet the computer leaves no coast of its own bare.
	begin("GBR")
	for i in 10:
		c.step([])
	var bare: Array = w.regions_of("DEU").filter(func(id): return not w.regions[id].get("seas", []).is_empty() and w.armies_in(id).is_empty())
	ok("DEU: troops on every coast after ten weeks", bare.size() <= 1, bare)

func _peace() -> void:
	begin("DEU")
	var m: Dictionary = D.peace_mood("DEU", "GBR")
	ok("no peace in the first week: " + m["text"], not m["ok"] and not D.offer_peace("DEU", "GBR")["ok"] and w.at_war("DEU", "GBR"))
	m = D.peace_mood("DEU", "CAN")
	ok("a member points to its leader: " + m["text"], not m["ok"] and m["talk_to"] == "GBR")
	ok("no peace with a friend", not D.peace_mood("DEU", "ITA")["ok"])
	w.factions["GBR"]["war_support"] = 12.0
	w.turn += 60
	S.sea.refresh()
	m = D.peace_mood("DEU", "GBR")
	ok("a tired enemy signs: " + m["text"], m["ok"])
	var r: Dictionary = D.offer_peace("DEU", "GBR")
	ok("the peace binds both blocs: " + r["text"], r["ok"] and D.speaks_for("GBR").all(func(b): return not w.at_war("DEU", b)) and not w.at_war("SVK", "POL"))
	ok("no new war during the truce: " + D.can_declare("DEU", "GBR")["text"], not D.can_declare("DEU", "GBR")["ok"])
	ok("nobody stands on closed land", w.armies.values().all(func(a): return w.may_enter(a["faction"], a["region"])))
	ok("Britain has left the war, and that is no victory", O.powers("DEU")["left"].has("GBR") and O.verdict("DEU") == "", O.powers("DEU"))
	saved("saved and loaded during the truce", "DEU")
	w.turn = int(w.factions["DEU"]["truce"]["GBR"]) + 1
	S.sea.refresh()
	ok("after the truce a new war is possible, and it is a war with the whole bloc", D.can_declare("DEU", "GBR")["ok"] and D.declare("DEU", "GBR")["ok"] and w.at_war("DEU", "CAN"), D.can_declare("DEU", "GBR"))
	O.check("DEU")
	ok("Britain is an enemy to beat again", "GBR" in O.powers("DEU")["standing"], O.powers("DEU"))

# ------------------------------------------------------------------ aims and ends

func _aims() -> void:
	begin("USA")
	D.declare("USA", "JPN")
	O.check("USA")
	ok("USA: Japan is the enemy to beat", O.powers("USA")["standing"] == ["JPN"] and O.verdict("USA") == "")
	S.total.fall("JPN", "USA")
	O.check("USA")
	var a: Dictionary = O.aim("USA")
	ok("USA: Japan has fallen, the war is won", a["verdict"] == "victory" and a["card"]["verdict"] == "victory" and a["card"]["beaten"] == ["JPN"], a["verdict"])
	D.declare("USA", "DEU")
	O.check("USA")
	ok("USA: a new great enemy opens the aim again", a["verdict"] == "" and O.powers("USA")["standing"] == ["DEU", "ITA"], [a["verdict"], O.powers("USA")])
	begin("SOV")
	w.declare_war("DEU", "SOV")
	O.check("SOV")
	ok("SOV: attacked, it has an enemy", O.powers("SOV")["standing"] == ["DEU"], O.powers("SOV"))
	S.total.fall("SOV", "DEU")
	O.check("SOV")
	ok("SOV: beaten, the campaign is lost", O.aim("SOV")["verdict"] == "defeat")
	begin("DEU")
	S.total.fall("FRA", "DEU")
	O.check("DEU")
	ok("DEU: France has fallen, Britain fights on", O.powers("DEU")["beaten"] == ["FRA"] and O.verdict("DEU") == "")
	S.total.fall("DEU", "GBR")
	O.check("DEU")
	ok("DEU: its own fall is the defeat", O.aim("DEU")["verdict"] == "defeat")
	begin("NLD")
	D.join("NLD", "ALLIES")
	S.total.fall("NLD", "DEU")
	O.check("NLD")
	var t: Dictionary = O.words("NLD")
	ok("NLD: the government goes into exile and plays on: " + t["title"], S.total.state("NLD") == "exile" and O.aim("NLD")["verdict"] == "" and "homeland" in t["title"], [S.total.state("NLD"), O.aim("NLD")["verdict"]])
	week()
	ok("NLD: a week in exile", w.turn == 2 and O.aim("NLD")["verdict"] == "")
	S.total.fall("DEU", "GBR")
	for id in O.home("NLD"):
		w.set_owner(id, "GBR" if id != str(w.factions["NLD"]["capital0"]) else "NLD")
	O.check("NLD")
	ok("NLD: Germany has fallen and the homeland is free: victory out of exile", O.aim("NLD")["verdict"] == "victory", [O.powers("NLD"), O.home_share("NLD")])
	begin("POL")
	S.total.fall("POL", "DEU")
	O.check("POL")
	ok("POL: without any land its government still plays on", not w.factions["POL"]["alive"] and O.aim("POL")["verdict"] == "" and "exile" in S.total.state("POL"))
	week()
	ok("POL: a week without land", w.turn == 2)

func _fates() -> void:
	## What becomes of the aim when the war turns: a minor ally, a neutral, an occupied country, one that changes sides, two governments in one land.
	begin("CAN")
	S.total.fall("DEU", "GBR")
	O.check("CAN")
	ok("CAN: Germany has fallen, and a small ally has won too", O.aim("CAN")["verdict"] == "victory" and O.powers("CAN")["beaten"] == ["DEU"], O.powers("CAN"))
	begin("SWE")
	w.declare_war("DEU", "SWE")
	O.check("SWE")
	ok("SWE: attacked, the neutral stands with the Allies", w.alliance_of("SWE") == "ALLIES" and O.aim("SWE")["kind"] == "world" and O.powers("SWE")["standing"] == ["DEU"], O.powers("SWE"))
	begin("HUN")
	w.declare_war("SOV", "HUN")
	O.check("HUN")
	ok("HUN: a neutral at war knows it: " + O.words("HUN")["now"], O.aim("HUN")["verdict"] == "")
	saved("HUN: saved and loaded after the attack", "HUN")
	# Occupied, exile, freed.
	begin("NOR")
	w.declare_war("DEU", "NOR")
	S.total.fall("NOR", "DEU")
	O.check("NOR")
	var t: Dictionary = O.words("NOR")
	ok("NOR: from exile: %s %s" % [t["title"], t["now"]], S.total.state("NOR") == "exile" and "Free the homeland" in t["title"] and "Germany" in t["now"] and O.aim("NOR")["verdict"] == "")
	saved("NOR: saved and loaded in exile", "NOR")
	week()
	var cap: String = w.factions["NOR"]["capital0"]
	w.turn = 70                       # before week 60 nobody brings a fallen country back
	for id in O.home("NOR"):
		if w.regions[id]["owner"] == "DEU":
			for a in w.armies_in(id):
				w.remove_army(a["id"])
			S.hand_over(id, "GBR")
	O.check("NOR")
	t = O.words("NOR")
	ok("NOR: freed: %s %s" % [t["title"], t["now"]], w.factions["NOR"]["alive"] and w.regions[cap]["owner"] == "NOR" and S.total.state("NOR") == "" and t["title"] == "Win the world war" and "whole" in t["now"], [cap, w.regions[cap]["owner"], S.total.state("NOR"), t])
	ok("NOR: the war goes on", O.aim("NOR")["verdict"] == "" and w.at_war("NOR", "DEU"))
	S.total.fall("DEU", "GBR")
	O.check("NOR")
	ok("NOR: freed and Germany fallen: victory", O.aim("NOR")["verdict"] == "victory", [O.aim("NOR")["verdict"], O.powers("NOR")])
	# Changing sides.
	begin("ROU")
	S.total.enter("ROU", "AXIS")
	w.declare_war("DEU", "SOV")
	w.open_war("ROU", "SOV")
	O.check("ROU")
	ok("ROU: with the Axis its enemies are those of the Axis", O.aim("ROU")["kind"] == "world" and "SOV" in O.powers("ROU")["standing"], O.powers("ROU"))
	S.total.fall("ROU", "SOV")
	O.check("ROU")
	t = O.words("ROU")
	ok("ROU: beaten, it goes over and plays on: " + t["goal"], w.factions["ROU"]["alive"] and w.alliance_of("ROU") == "COMINTERN" and O.aim("ROU")["verdict"] == "" and "changed sides" in t["goal"])
	ok("ROU: yesterday's enemies are not beaten and not at peace, they are friends", not "SOV" in O.powers("ROU")["beaten"] + O.powers("ROU")["left"] and "DEU" in O.powers("ROU")["standing"], O.powers("ROU"))
	saved("ROU: saved and loaded after the change of sides", "ROU")
	for g in ["DEU", "ITA"]:
		S.total.fall(g, "SOV")
	O.check("ROU")
	ok("ROU: on the better side, and that is no victory of its own", O.aim("ROU")["verdict"] in ["stood", ""] and (O.aim("ROU")["verdict"] == "stood" or not O.powers("ROU")["standing"].is_empty() or not O.powers("ROU")["left"].is_empty()), [O.aim("ROU")["verdict"], O.powers("ROU")])
	begin("GBR")
	w.declare_war("ITA", "GBR")
	O.check("GBR")
	S.total.fall("ITA", "GBR")
	O.check("GBR")
	ok("GBR: Italy has changed sides and counts as fallen", O.powers("GBR")["beaten"] == ["ITA"] and w.allied("GBR", "ITA") and O.powers("GBR")["standing"] == ["DEU"], O.powers("GBR"))
	# The Chinese Communists, Vichy France.
	begin("CCP")
	ok("CCP: the land of the Communists is theirs", O.home_held("CCP") and O.powers("CCP")["standing"] == ["JPN"], [O.home_share("CCP"), O.powers("CCP")])
	S.total.fall("JPN", "CHI")
	O.check("CCP")
	ok("CCP: Japan has fallen: %s" % O.aim("CCP")["verdict"], O.aim("CCP")["verdict"] == "victory")
	begin("CCP")
	w.set_owner(w.factions["CCP"]["capital"], "JPN")
	O.check("CCP")
	ok("CCP: with Yenan lost the homeland is lost: " + O.words("CCP")["now"], not O.home_held("CCP") and "Japan" in O.words("CCP")["now"])
	begin("VIC")
	t = O.words("VIC")
	ok("VIC: before the armistice it waits: " + t["goal"], "not on the map yet" in t["goal"] and O.verdict("VIC") == "")
	week()
	S.total.fall("FRA", "DEU")
	O.check("VIC")
	t = O.words("VIC")
	ok("VIC: it is there: %s %s" % [t["title"], t["now"]], w.factions["VIC"]["alive"] and w.factions["VIC"]["capital"] == "vichy" and O.aim("VIC")["kind"] == "endure" and O.aim("VIC")["verdict"] == "" and "whole" in t["now"], [O.aim("VIC"), t])
	saved("VIC: saved and loaded", "VIC")
	week()
	S.total._torch()
	O.check("VIC")
	ok("VIC: when the Germans march in it is over: %s" % O.aim("VIC")["verdict"], O.aim("VIC")["verdict"] == "defeat")
	begin("SVK")
	ok("SVK: a country without a coast", not S.sea.has_coast("SVK") and S.sea.crossing("SVK").is_empty() and O.powers("SVK")["standing"] == ["GBR", "FRA"])
	S.total.fall("DEU", "GBR")
	O.check("SVK")
	ok("SVK: without Germany the war goes on for it or is lost, and nothing breaks: %s" % O.words("SVK")["title"], O.aim("SVK")["verdict"] in ["", "defeat"])
	week()

func _halfway() -> void:
	## Saves in the middle of things. The loaded campaign must also go on exactly like the one that was not interrupted.
	begin("CHE")
	w.factions["GBR"]["tides"] = [{"mult": 0.5, "until": w.turn + 4, "water": "ATL", "why": "A test"}]
	S.sea.refresh()                  # as the event does it
	w.set_truce("SWE", "FIN")
	var from: String = "taihoku" if w.regions.has("taihoku") else ""
	var to := ""
	for a in w.armies_of("JPN"):
		if S.sea.coasts(a["region"]).is_empty():
			continue
		for id in w.regions_of("CHI"):
			var y: Dictionary = S.sea.way("JPN", a["region"], id)
			if y["ok"] and not S.sea.too_far(y["zones"].size(), y["miles"]):
				from = a["region"]
				to = id
				break
		if to != "":
			break
	ok("Japan can plan a landing in China", to != "")
	w.factions["JPN"]["landings"] = [{"from": from, "to": to, "until": w.turn + 8}]
	var a: Dictionary = w.armies_of("NZL")[0]
	var far: Array = w.regions_of("GBR").filter(func(id): return S.can_sail(a["id"], id)["ok"] and int(S.can_sail(a["id"], id)["weeks"]) >= 5)
	ok("New Zealand sends troops to Britain's lands", not far.is_empty() and S.order_sail(a["id"], far[0]), far.size())
	ok("a surprise halves the ships in the Atlantic", is_equal_approx(S.sea.station("GBR", "ATL"), 0.5 * S.sea.fleet("GBR") * float(w.factions["GBR"]["stations"]["ATL"])))
	var x = saved("a landing plan, a surprise at sea, a truce and a voyage are the same after loading", "CHE")
	var first = c
	for i in 5:
		week()
	var one = plain(w)
	var id: String = a["id"]
	ok("the surprise is over", is_equal_approx(S.sea.tide("GBR", "ATL"), 1.0))
	_take(x)
	for i in 5:
		week()
	ok("the loaded campaign goes on like the other one", differs(one, plain(w), "", 1e-8) == "", differs(one, plain(w), "", 1e-8))
	ok("the ships have come five weeks further in both", first.world.armies.has(id) == w.armies.has(id) and (not w.armies.has(id) or w.armies[id]["region"] == first.world.armies[id]["region"]))
	ok("the truce holds after loading", w.in_truce("SWE", "FIN"))

func _ends() -> void:
	for x in [["CHE", "victory"], ["NLD", "victory"], ["USA", "stood"], ["GBR", "peace"], ["JPN", "peace"]]:
		begin(x[0])
		w.turn = 400
		O.check(x[0])
		ok("%s: week 400 is still played" % x[0], O.aim(x[0])["verdict"] == "" and O.weeks_left(x[0]) == 1)
		w.turn = 401
		O.check(x[0])
		ok("%s: after it the verdict is %s" % x, O.aim(x[0])["verdict"] == x[1] and not O.aim(x[0])["card"].is_empty(), O.aim(x[0])["verdict"])
		O.aim(x[0])["card"] = {}
		w.turn = 402
		O.check(x[0])
		ok("%s: playing on brings no second card" % x[0], O.aim(x[0])["card"].is_empty())
	begin("CHE")
	for id in O.home("CHE"):
		if id != w.factions["CHE"]["capital"]:
			w.set_owner(id, "DEU")
	w.turn = 401
	O.check("CHE")
	ok("CHE: without its homeland it has lost", O.aim("CHE")["verdict"] == "lost", O.aim("CHE")["verdict"])
	begin("GBR")
	S.total.fall("DEU", "GBR")
	O.check("GBR")
	ok("GBR: Germany has fallen", O.aim("GBR")["verdict"] == "victory", O.aim("GBR")["verdict"])

func _said(win) -> String:
	## Everything a window says, buttons included.
	var out := ""
	for x in win.find_children("*", "Control", true, false):
		if "text" in x:
			out += str(x.text) + "\n"
	return out

func _windows() -> void:
	## The navy desk and the blocs desk for every player, on every page, with the cards of the aim and of the end. (Without a tree they are only built.)
	var Navy = load("res://ui/gc_navy_desk.gd")
	var Blocs = load("res://ui/gc_blocs_desk.gd")
	var open := func(script, f: String):
		var win = script.new()
		win.set_anchors_preset(Control.PRESET_TOP_LEFT)
		win.size = Vector2(1500, 900)
		win.setup(c, f, {}, Callable())
		return win
	for f in PLAYERS + ["POL"]:
		begin(f)
		if f == "POL":
			S.total.fall("POL", "DEU")
		var win = open.call(Navy, f)
		win.start()
		var t := _said(win)
		ok("%s: the navy desk has its three columns" % f, "Pacific" in t and "The shipyards" in t and "The last battles at sea" in t)
		if S.sea.fleet(f) > 0.0 and w.factions[f]["alive"]:      # a government in exile cannot order its ships
			for b in win.find_children("*", "Button", true, false):
				if b.text == "The whole fleet" and not b.disabled:
					b.pressed.emit()           # the first water on the desk: the Atlantic, unless everything is there
					break
			await process_frame                # the buttons work at the end of the frame
			ok("%s: a button of the desk moves the fleet" % f, _said(win) != t and is_equal_approx(w.factions[f]["stations"].values().reduce(func(a, b): return a + b, 0.0), 1.0))
		win.queue_free()
		win = open.call(Blocs, f)
		win.start()
		t = _said(win)
		ok("%s: the blocs desk names every bloc, the wars and our aim" % f, S.total.BLOCS.keys().all(func(b): return S.total.members(b).is_empty() or S.total.name_of(b).to_lower() in t.to_lower()) and "Who is at war with whom" in t and O.words(f)["title"] in t)
		var odd := []
		for g in w.factions:
			if g != f:
				win._choose(g)
				var page := _said(win)
				if not "Back to our own country" in page or page.count("Peace\n") + page.count("War\n") != (1 if w.factions[g]["alive"] else 0):
					odd.append(g)
		ok("%s: it has a page for each of the other %d countries" % [f, w.factions.size() - 1], odd.is_empty(), odd)
		win.queue_free()
		for v in ["", "victory", "stood", "peace", "lost", "defeat"]:
			win = open.call(Blocs, f)
			var last := "New campaign"
			if v == "":
				last = "To the map"
				win.open_aim()
			else:
				O.aim(f)["verdict"] = v
				var d := {"verdict": v, "turn": 401, "ours": {"infantry": 1000.0}, "theirs": {"infantry": 2000.0}, "home": 0.5}
				d.merge(O.powers(f))
				win.open_verdict(d, Callable())
			if not last in _said(win) or not "\n" in Blocs.aim_line(c, f):
				odd.append(v)
			win.queue_free()
		ok("%s: the cards of the aim and of the end" % f, odd.is_empty(), odd)
