extends RefCounted
## Stories of the General Staff campaign: long branching chains around the people of the tree (political satire, invented people).
## A decision comes back weeks later: it chooses the next page, leaves a mark other stories can see, and is recalled in the text.
## Data: data/world2026/staff_stories.json, the map of all branches: docs/design/11-staff-stories.md (tools/story_graph.py).
##
## Short chains (data/world2026/staff_events.json, docs/design/12-staff-events.md) use the same pages, but they are many, start often,
##   need the state of the war more, and may do without "gone" and "cut": then they simply break off when the man or the road is gone.
##
## A story: {id, path: hydra|reform|peace|europe (short chains also "war", "power", "any"), title, hero?: id of a man of the tree, need: [conditions], first: node, nodes: {id: node},
##   gone: node    where it goes when the hero is not at his desk any more (jailed by the player, given away in a report),
##   cut: node     where it goes when the campaign changes its path (the takeover, a change of mind)}
##   secret: true   (short chains) the turn of the campaign nobody announces: it begins by itself as soon as its need is met, and the deed it
##   leaves (known()) opens the page of the desk that speaks of it.
## A node:  {title, image, text: ["paragraph" | {"if": [conditions], "say": "..."}], fx?, without?: the hero may be absent, options: [...]}
##   "{town}" is the town of the lie, "{place}" a region of ours at the front.
## An option: {need?: [conditions; the option is not on the page without them], text, say, past, after, fx, set?: [deeds], risk?: {chance, text, fx, set?, go?}, go?: [{to, in: [min, max], if?: [conditions]}], end?: "epilogue"}
##   No "go" means that the story ends here; "end" is what the verdict of the campaign tells about it.
## A condition: a deed left by an option, a fact of gc_staff.facts() or below, "in:ID" (the man of the first day is at his desk),
##   a season, "month:5", or a value of number() against a border, "trust<35", "week>20"; "!" turns it round.
## State in staff.tales {id: {node, due, at, past, hero, town, done, end}}, staff.deeds {deed: turn}, staff.tale_next.

const Words := preload("gc_staff_words.gd")
const Lang := preload("gc_lang.gd")
const LIMIT := 2                  # stories running at the same time
const FIRST := 2                  # weeks before the first one
const EVERY := {"hydra": [7, 10], "reform": [2, 4], "peace": [1, 3], "europe": [2, 4]}
const SHORT_LIMIT := 4            # short chains running at the same time
const SHORT_EVERY := [2, 3]       # weeks between the beginnings of two short chains
const APT := 4.0                  # a chain that asks for something fits the moment better than one that always may come
const WAYS := {"war": ["hydra", "reform"], "power": ["peace", "europe"], "any": ["hydra", "reform", "peace", "europe"]}
const FIGHT := 4                  # weeks a battle of the player is talked about
const BREATH := 3               # pages in a row, and then a week of peace
const REST := 2                   # weeks without a small card after a page of a story
const MARK := "@"                 # a page of a story as a card: "@story/node"

var staff = null
var book := {}                    # story id -> story, "short" for the short ones
var pictures := {}                # a photograph that may not be there yet -> the one shown instead

func _init(owner) -> void:
	staff = owner
	for file in ["staff_stories.json", "staff_events.json"]:
		var path: String = str(staff.w.data_dir).path_join(file)
		if staff.w.data_dir != "" and FileAccess.file_exists(path):
			var d: Dictionary = staff.w.read_json(path)
			pictures.merge(d.get("pictures", {}))
			for x in d.get("stories", []):
				book[x["id"]] = x
				if file == "staff_events.json":
					x["short"] = true

func tales() -> Dictionary:
	var st: Dictionary = staff.s()
	if not st.has("tales"):
		st.merge({"tales": {}, "deeds": {}, "tale_next": int(st["start"]) + FIRST})
	return st["tales"]

func path() -> String:
	if staff.in_power():
		return staff.goal() if staff.goal() != "" else "peace"
	return "hydra" if staff.hydra() else "reform"

func known(deed: String) -> bool:
	## Has the story told the player of it? "exit": how a war may end for a rich man; "plot": what the officers talk about at night.
	return staff.in_power() or staff.s().get("deeds", {}).has(deed)

func fits_path(id: String, now: String) -> bool:
	var p: String = book[id]["path"]
	return p == now or now in WAYS.get(p, [])

static func is_page(id: String) -> bool:
	return id.begins_with(MARK)

# ------------------------------------------------------------------ conditions

func number(name: String) -> float:
	## What a condition may compare: the state of the campaign and of the country.
	var st: Dictionary = staff.s()
	var fd: Dictionary = staff.w.factions[staff.F]
	match name:
		"trust", "knows", "army", "cash", "abroad", "talks", "jailed", "gone", "lost_land", "quiet":
			return float(st[name])
		"stability", "war_support":
			return float(fd[name])
		"supply", "manpower":
			return float(fd["stock"][name])
		"week":
			return float(staff.war_weeks())
		"power":       # weeks since the takeover
			return float(staff.w.turn - int(st.get("took", staff.w.turn)))
		"lies":
			return float(st["lies"].size())
		"clients":
			return float(st["clients"].size())
		"land":        # regions more than on the first day
			return staff.w.land(staff.F) - float(st["land0"])
		"wars":
			return float(staff.sim.outcome.wars(staff.F).size())
		"share":       # of Europe, in hundredths
			return 100.0 * staff.europe_share()
	if name.begins_with("loyal:"):
		return float(staff.person(name.substr(6)).get("loyalty", 50.0))
	if st["levels"].has(name):
		return float(st["levels"][name])
	push_error("stories: no such number: " + name)
	return 0.0

func fact(name: String, tale := {}) -> bool:
	var st: Dictionary = staff.s()
	for sign_ in ["<", ">"]:
		if sign_ in name:
			var x := number(name.get_slice(sign_, 0))
			var border := float(name.get_slice(sign_, 1))
			return x < border if sign_ == "<" else x > border
	if name.begins_with("month:"):
		return int(staff.w.month) == int(name.substr(6))
	if name.begins_with("in:"):
		return staff.original(name.substr(3))
	match name:
		"winter", "spring", "summer", "autumn":
			return staff.w.season() == name
		"won", "beaten":    # the player's own battle, not long ago
			var f: Dictionary = st.get("fight", {})
			return not f.is_empty() and staff.w.turn - int(f["turn"]) <= FIGHT and bool(f["good"]) == (name == "won")
		"fought":
			return st.has("fight")
		"ordered":
			return not st["order"].is_empty()
		"town_lied":
			return not staff.lie_at(str(tale.get("town", ""))).is_empty()
		"town_ours":
			return str(tale.get("town", "")) != "" and staff._held(tale["town"])
		"doubted":
			return float(st["trust"]) < 35.0
		"watched":
			return float(st["knows"]) >= 45.0
		"liked":
			return float(st["army"]) >= 45.0
		"calls":
			return float(st["talks"]) >= 30.0
		"winning":
			return staff.w.land(staff.F) > float(st["land0"]) + 0.05
	if st.get("deeds", {}).has(name):
		return true
	return bool(staff.facts().get(name, false))

func all(list: Array, tale := {}) -> bool:
	for c in list:
		var n := str(c)
		if n.begins_with("!") == fact(n.trim_prefix("!"), tale):
			return false
	return true

func missing(list: Array, tale := {}) -> String:
	## What an answer lacks when only a measure of the day keeps it closed: "supply", "trust", "arms"; "" when it is open.
	## An answer that belongs to another past stays hidden ("" too): the player has not lived it.
	var lack := ""
	for c in list:
		var n := str(c)
		if n.begins_with("!") != fact(n.trim_prefix("!"), tale):
			continue
		if not ">" in n or n.begins_with("!"):
			return ""
		lack = n.get_slice(">", 0)
	return lack

static func why(lack: String) -> String:
	## The closed answer in the voice of the page, without numbers.
	match lack:
		"supply":
			return Words.pick("На складах не хватает припасов.", "There are not enough supplies in the depots.")
		"trust":
			return Words.pick("В Кремле вам сейчас не доверяют.", "The Kremlin does not trust you at present.")
		"arms":
			return Words.pick("Людей, которые могли бы это сделать, в штабе почти не осталось.", "Hardly anyone who could do this is left on the staff.")
	return Words.pick("Сейчас это невозможно.", "This is not possible at present.")

# ------------------------------------------------------------------ the week

func week() -> bool:
	## Puts the page that is due on the player's desk. True when it did.
	var st: Dictionary = staff.s()
	var all_tales := tales()
	var now: String = path()
	for id in book:
		if book[id].has("secret") and _fits(id, now):
			start(id)
	var due := []
	for id in all_tales:
		var t: Dictionary = all_tales[id]
		if t["done"]:
			continue
		if not fits_path(id, now) and not book[id].has("cut"):
			t["done"] = true
			continue
		if not fits_path(id, now) and not t.get("cut", false):
			t.merge({"cut": true, "node": book[id]["cut"], "due": staff.w.turn + due.size()}, true)
		if staff.w.turn >= int(t["due"]):
			due.append(id)
	if not st["ask"].is_empty():
		return false
	if int(st.get("row", 0)) >= BREATH:
		st["row"] = 0
		st["card_next"] = maxi(int(st["card_next"]), staff.w.turn + 1)
		return false
	if due.is_empty():
		var fresh := _begin(now)
		if fresh == "":
			fresh = _begin_short(now)
		if fresh == "":
			st["row"] = 0
			return false
		due.append(fresh)
	due.sort_custom(func(a, b): return int(all_tales[a]["due"]) < int(all_tales[b]["due"]) or (int(all_tales[a]["due"]) == int(all_tales[b]["due"]) and str(a) < str(b)))
	return due.any(_open)      # the first that still has something to say

func _begin(now: String) -> String:
	var st: Dictionary = staff.s()
	if staff.w.turn < int(st["tale_next"]) or _running(false) >= LIMIT:
		return ""
	var fit := book.keys().filter(func(id): return not book[id].has("short") and _may_begin(id, now))
	if fit.is_empty():
		return ""
	fit.sort()
	var id: String = fit[int(staff._roll("tale") * fit.size()) % fit.size()]
	start(id)
	return id

func _running(short: bool) -> int:
	return tales().keys().filter(func(id): return not tales()[id]["done"] and book[id].has("short") == short).size()

func _may_begin(id: String, now: String) -> bool:
	return not book[id].has("secret") and _fits(id, now)

func _fits(id: String, now: String) -> bool:
	return fits_path(id, now) and not tales().has(id) and all(book[id].get("need", [])) and (not book[id].has("hero") or staff.original(book[id]["hero"]))

func _begin_short(now: String) -> String:
	## A short chain, rather one that the war itself has called for.
	var st: Dictionary = staff.s()
	if staff.w.turn < int(st.get("short_next", int(st["start"]) + 1)) or _running(true) >= SHORT_LIMIT:
		return ""
	var fit := book.keys().filter(func(id): return book[id].has("short") and _may_begin(id, now))
	if fit.is_empty():
		return ""
	fit.sort()
	var sum := 0.0
	for id in fit:
		sum += _weight(id)
	var at: float = staff._roll("short") * sum
	var pick: String = fit[-1]
	for id in fit:
		at -= _weight(id)
		if at < 0.0:
			pick = id
			break
	start(pick)
	return pick

func _weight(id: String) -> float:
	## Every campaign keeps some of the chains back, another campaign keeps others back.
	var shy: bool = ("%s %d" % [id, staff.w.seed]).hash() % 5 < 2
	return (1.0 if book[id].get("need", []).is_empty() else APT) * (0.1 if shy else 1.0)

# ------------------------------------------------------------------ repeated events (gc_radiant)

func open_to(way: String, need := []) -> bool:
	## May a repeated event of the General Staff come this week? way: a path or a key of WAYS, need: conditions of the pages.
	if not staff.on():
		return false
	var now: String = path()
	if way != "" and way != now and not now in WAYS.get(way, []):
		return false
	var ts := tales()
	for id in ts:       # a page of a running story is due: it goes first
		if not ts[id]["done"] and fits_path(id, now) and int(ts[id]["due"]) <= staff.w.turn:
			return false
	return staff.s()["ask"].is_empty() and all(need)

func came() -> void:
	## A repeated event has taken this week: no new short chain and no small card beside it.
	var st: Dictionary = staff.s()
	tales()
	st["short_next"] = maxi(int(st.get("short_next", 0)), staff.w.turn + 1)
	st["tale_next"] = maxi(int(st["tale_next"]), staff.w.turn + 1)
	st["card_next"] = maxi(int(st["card_next"]), staff.w.turn + 1)

func _place() -> String:
	## A region of ours that touches the enemy.
	var w = staff.w
	var front: Array = w.regions_of(staff.F).filter(func(id): return w.regions[id]["neighbors"].any(func(n): return w.regions.has(n) and staff._enemy_land(n)))
	if front.is_empty():
		return str(w.factions[staff.F]["capital"])
	front.sort()
	return front[int(staff._roll("place") * front.size()) % front.size()]

func start(id: String) -> void:
	var t := {"node": book[id]["first"], "due": staff.w.turn, "at": staff.w.turn, "past": "", "town": "", "done": false, "end": ""}
	if not staff.s()["lies"].is_empty():
		t["town"] = staff.s()["lies"][0]["region"]
	tales()[id] = t
	if book[id].has("short"):
		t["place"] = _place()
		staff.s()["short_next"] = staff.w.turn + SHORT_EVERY[0] + int(staff._roll("shorts") * (SHORT_EVERY[1] - SHORT_EVERY[0] + 1))
		return
	var e: Array = EVERY[book[id]["path"]]
	staff.s()["tale_next"] = staff.w.turn + e[0] + int(staff._roll("tales") * (e[1] - e[0] + 1))

func _open(id: String) -> bool:
	var t: Dictionary = tales()[id]
	var story: Dictionary = book[id]
	if story.has("hero") and not staff.original(story["hero"]) and not node(id, t["node"]).get("without", false):
		if not story.has("gone"):
			t["done"] = true
			return false
		t["node"] = story["gone"]
	var n := node(id, t["node"])
	staff.apply(n.get("fx", {}), str(story.get("hero", "")))
	staff.s()["ask"] = {"kind": "card", "card": "%s%s/%s" % [MARK, id, t["node"]], "who": str(story.get("hero", "")),
		"open": range(n["options"].size()).filter(func(i): return all(n["options"][i].get("need", []), t)),
		"closed": range(n["options"].size()).filter(func(i): return missing(n["options"][i].get("need", []), t) != "")}
	staff.s()["card_next"] = maxi(int(staff.s()["card_next"]), staff.w.turn + REST)
	staff.s()["row"] = int(staff.s().get("row", 0)) + 1
	return true

func node(id: String, at: String) -> Dictionary:
	return book.get(id, {}).get("nodes", {}).get(at, {})

# ------------------------------------------------------------------ a page

func ago(weeks: int) -> String:
	if Words.Tx.lang == "en":
		return _ago_en(weeks)
	if weeks <= 1:
		return "Неделю назад"
	if weeks <= 3:
		return ["Две недели назад", "Три недели назад"][weeks - 2]
	if weeks <= 5:
		return "Месяц назад"
	if weeks <= 7:
		return "Полтора месяца назад"
	if weeks <= 10:
		return "Два месяца назад"
	return "Этой зимой" if staff.w.season() == "winter" and weeks < 14 else "Давно, несколько месяцев назад,"

func _ago_en(weeks: int) -> String:
	if weeks <= 1:
		return "A week ago"
	if weeks <= 3:
		return ["Two weeks ago", "Three weeks ago"][weeks - 2]
	if weeks <= 5:
		return "A month ago"
	if weeks <= 7:
		return "Six weeks ago"
	if weeks <= 10:
		return "Two months ago"
	return "This winter" if staff.w.season() == "winter" and weeks < 14 else "A long time ago, months back,"

func _file(id: String) -> String:
	return "staff_events" if book.get(id, {}).has("short") else "staff_stories"

func card(mark: String) -> Dictionary:
	## The page in the form of an ordinary card; what it says depends on what the player has done.
	var id := mark.trim_prefix(MARK).get_slice("/", 0)
	var n := node(id, mark.get_slice("/", 1))
	if n.is_empty():
		return {}
	var t: Dictionary = tales().get(id, {})
	var parts := []
	if str(t.get("past", "")) != "":
		parts.append(Words.pick("%s вы %s.", "%s you %s.") % [ago(staff.w.turn - int(t["at"])), Lang.of(t["past"], _file(id))])
	for p in Lang.all(n["text"], _file(id)):
		if p is String:
			parts.append(p)
		elif all(p["if"], t):
			parts.append(p["say"])
	var names := _places(t)
	# What may be answered was settled when the page came: the list must not change under the player's hand.
	var all_: Array = range(n["options"].size()).map(func(i): return Lang.all(n["options"][i], _file(id)).merged({"at": i}))
	var options := all_
	var ask: Dictionary = staff.s().get("ask", {})
	if str(ask.get("card", "")) == mark and ask.has("open"):
		options = ask["open"].map(func(i): return all_[int(i)])
	var closed: Array = (ask.get("closed", []) if str(ask.get("card", "")) == mark else []).map(func(i):
		var o: Dictionary = all_[int(i)]
		return {"text": o["text"], "why": why(str(o["need"].filter(func(x): return ">" in str(x))[0]).get_slice(">", 0))})
	return {"id": mark, "title": Lang.of(n["title"], _file(id)), "closed": _named(closed, names), "image": picture(str(n.get("image", ""))), "text": _named("\n\n".join(parts), names), "options": _named(options, names), "story": id}

func picture(name: String) -> String:
	if not pictures.has(name) or FileAccess.file_exists(str(staff.sim.events.folder()).path_join("images/%s.jpg" % name)):
		return name
	return pictures[name]

func _places(t: Dictionary) -> Dictionary:
	var out := {}
	for k in ["town", "place"]:
		out["{%s}" % k] = str(staff.w.regions[t[k]]["name"]) if str(t.get(k, "")) != "" else ""
	return out

func _named(x, names: Dictionary):
	## The names of the places in every text of the page.
	if x is String:
		for k in names:
			x = x.replace(k, names[k])
		return x
	if x is Array:
		return x.map(func(y): return _named(y, names))
	if x is Dictionary:
		var out := {}
		for k in x:
			out[k] = _named(x[k], names)
		return out
	return x

func answered(mark: String, o: Dictionary, hit: bool) -> void:
	## The choice is made: what it leaves behind and when the next page comes.
	var id := mark.trim_prefix(MARK).get_slice("/", 0)
	var t: Dictionary = tales()[id]
	if o.has("at"):          # the state keeps the text of the file, not its translation
		o = node(id, mark.get_slice("/", 1))["options"][int(o["at"])]
	var risk: Dictionary = o.get("risk", {}) if hit else {}
	for d in o.get("set", []) + risk.get("set", []):
		staff.s()["deeds"][d] = staff.w.turn
	t["past"] = str(o.get("past", ""))
	t["at"] = staff.w.turn
	var ways: Array = risk.get("go", o.get("go", []))
	for g in ways:
		if all(g.get("if", []), t):
			t["node"] = g["to"]
			t["due"] = staff.w.turn + int(g["in"][0]) + int(staff._roll("page" + id) * (int(g["in"][1]) - int(g["in"][0]) + 1))
			return
	t["done"] = true
	t["end"] = str(risk.get("end", o.get("end", "")))

func town() -> String:
	return str(tales().get("town", {}).get("town", ""))

func ends() -> Array:
	## What became of the people: for the verdict.
	if not staff.s().has("tales"):
		return []
	var ts := tales()
	return ts.keys().filter(func(id): return ts[id]["done"] and str(ts[id]["end"]) != "").map(func(id): return _named(Lang.of(ts[id]["end"], _file(id)), _places(ts[id])))
