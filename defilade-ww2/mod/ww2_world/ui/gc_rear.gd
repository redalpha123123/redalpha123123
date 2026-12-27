extends RefCounted
## The rear in a battle: keeps Defilade's purse, training queue, reserve row and strikes to what the map gives (core/gc_purse.gd).
## Reads and sets fields of the running game: logistics/campaign_economy.gd (stock, queue), logistics/front_reserve.gd (held),
## logistics/supply_net.gd (supply, *_ready, stock_*), modes/campaign_book.gd (units and the sides that may have them).

const Purse := preload("../core/gc_purse.gd")
const STRIKES := [["strikes_ready", "stock_strike"], ["jets_ready", "stock_jet"], ["jdams_ready", "stock_jdam"], ["mines_ready", "stock_mines"], ["napalms_ready", "stock_napalm"]]
const SIDE_WORDS := ["BLUE", "RED"]
const ENEMY_POINTS := 600.0      # the enemy builds with it; his men are all in the battle already

var purse := {}
var called := {}                 # reserve number -> id of the unit
var strikes_left := 0
var flown := 0
var game = null
var full := false                # no room for anybody else on the field
var refused := ""                # the unit just turned down, for the line on the screen; the reader clears it
var _eco = null
var _reserve = null
var _net = null
var _units = null
var _queue := []
var _money := 0.0
var _theirs := 0.0

static func book():
	## The units of Defilade's front battles, or null.
	var b = load("res://scripts/modes/campaign_book.gd")
	var it = b.call("i") if b != null else null
	return it.get("units") if it is Object else null

static func hide(order: Dictionary, mission: Dictionary) -> Dictionary:
	## Before the match: only what we have behind us stands on its panel. {index in the book: who may have it, as the game had it}.
	## The groups of the mission go by the same book, so the enemy's side stays as it was, and so does whatever we bring ourselves.
	var units = book()
	var out := {}
	if order.get("purse", {}).is_empty() or units == null:
		return out
	var bring := {}
	for g in mission["groups"]:
		if g["side"] == "PLAYER":
			for u in g["units"]:
				bring[str(u)] = true
	var ours: String = SIDE_WORDS[clampi(int(order.get("kits", [0, 1])[0]), 0, 1)]
	for i in units.size():
		var id := str(units[i]["id"])
		if bring.has(id) or Purse.can(order["purse"]["behind"], id):
			continue
		out[i] = units[i].get("sides")
		units[i]["sides"] = (out[i] if out[i] is Array else ["BLUE", "RED", "REBELS"]).filter(func(s): return s != ours)
	return out

static func show_again(hidden: Dictionary) -> void:
	## The book is the game's own: its other battles get it back as it was.
	var units = book()
	for i in hidden:
		if units == null or i >= units.size():
			return
		if hidden[i] == null:
			units[i].erase("sides")
		else:
			units[i]["sides"] = hidden[i]

static func _cap():
	## Defilade's limit for an army in a front battle (logistics/front_cap.gd), or null where it keeps it elsewhere.
	var c = load("res://scripts/logistics/front_cap.gd") if ResourceLoader.exists("res://scripts/logistics/front_cap.gd") else null
	return c if c != null and c.has_method("set_on") and c.has_method("held_cap") and c.has_method("side_room") else null

static func room_now() -> int:
	var c = _cap()
	return int(c.call("side_room")) if c != null else 0

static func room_back(was: int) -> void:
	## The limit is the game's own too: its other battles get it back.
	var c = _cap()
	if c != null and was > 0:
		c.call("set_on", true, was)

const FAR := 20000.0        # metres: no field of Defilade is a tenth of that

static func near_lines(lines: Array) -> Array:
	## The lines both ends of which are on the field or near it.
	return lines.filter(func(l): return not l is Array or l.all(func(p): return not p is Vector3 or (p.is_finite() and p.length() < FAR)))

static func mend_lines(root: Node, dir: String) -> bool:
	## Puts ui/gc_reserve_lines.gd on Defilade's row of the reserve. true when there is nothing left to do in this battle.
	const ROW := "res://scripts/ui/front_reserve_chip.gd"        # the script ui/gc_reserve_lines.gd grows from
	if not ResourceLoader.exists(ROW):
		return true
	for n in root.find_children("*", "Control", true, false):
		var s = n.get_script()
		if s == null or not str(s.resource_path).ends_with("ui/front_reserve_chip.gd"):
			continue
		if not n.has_method("_marks_pass"):
			return true
		var fixed = load(dir + "ui/gc_reserve_lines.gd")
		if fixed == null or not fixed.can_instantiate():
			return true
		var kept := {}
		for p in n.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				kept[p["name"]] = n.get(p["name"])
		var ran: bool = n.is_processing()
		n.set_script(fixed)
		for k in kept:
			n.set(k, kept[k])
		n.set_process(ran)
		return true
	return false

static func start(game, war, order: Dictionary, was := {}):
	## null where the battle has no rear, or this version of Defilade keeps it elsewhere. was: what keep() said, for a battle that goes on.
	if order.get("purse", {}).is_empty():
		return null
	var r = new()
	r.purse = order["purse"]
	for sy in war.get("systems"):
		if sy is Object and str(sy.get("name")) == "economy":
			r._eco = sy
		elif sy is Object and str(sy.get("name")) == "frontreserve":
			r._reserve = sy
	r._net = game.get("supply")
	r._units = book()
	if r._eco == null or r._reserve == null or r._net == null or r._units == null:
		return null
	r.game = game
	var cap = _cap()
	if cap != null:
		cap.call("set_on", true, Purse.room(int(cap.call("held_cap", game, 0, 0).x), int(cap.call("held_cap", game, 1, 0).x)))
	r._money = float(r.purse["supply"])
	r._theirs = ENEMY_POINTS
	r.strikes_left = int(r.purse["strikes"])
	if not was.is_empty():
		r._go_on(was)
	r._stock(0, r._money)
	r._stock(1, r._theirs)
	for s in STRIKES:
		r._net.call(s[1], 0, r.strikes_left - int(r._net.call(s[0], 0)))
	r.pulse()
	return r

func keep() -> Dictionary:
	## For a battle that waits (core/gc_hold.gd).
	return {"called": called, "money": _money, "theirs": _theirs, "strikes": strikes_left, "flown": flown}

func _go_on(was: Dictionary) -> void:
	## The game's own save brings its purse, its queue and its strikes; whatever is less counts, so that loading makes nobody richer.
	called = was["called"]
	_queue = _in_queue()
	_money = minf(float(was["money"]), minf(float(_net.get("supply")[0]), float(_eco.get("stock")[0]["supply"])))
	_theirs = minf(float(was["theirs"]), float(_net.get("supply")[1]))
	strikes_left = int(was["strikes"])
	flown = int(was["flown"])
	# The save has its own stores: one that is lower than the others has flown, and so has what all of them lack. All empty: it does not keep them.
	var stores: Array = STRIKES.map(func(s): return int(_net.call(s[0], 0)))
	var most: int = stores.max()
	if most > 0:
		var there := maxi(0, stores.reduce(func(n, x): return n - (most - x), most))
		if there < strikes_left:
			flown += strikes_left - there
			strikes_left = there

func _in_queue() -> Array:
	return _eco.get("queue")[0].map(func(q): return [int(q["def"]), float(q["paid"].get("supply", 0.0))])

func _id(def: int) -> String:
	return str(_units[def]["id"]) if def >= 0 and def < _units.size() else ""

func held() -> Array:
	return _reserve.get("held")[0]

func used() -> Array:
	return called.values() + _eco.get("queue")[0].map(func(q): return _id(int(q["def"])))

func on_field() -> Array:
	## The units called that have left the reserve.
	var waiting: Array = held().map(func(h): return int(h["n"]))
	return called.keys().filter(func(n): return not n in waiting).map(func(n): return called[n])

func _def(id: String) -> int:
	for i in _units.size():
		if str(_units[i]["id"]) == id:
			return i
	return -1

func price(id: String) -> float:
	var i := _def(id)
	return float(_units[i]["cost"]["supply"]) if i >= 0 else INF

func send_for(id: String) -> bool:
	## The officers call a unit: straight into the reserve, paid for like the player's.
	if not Purse.can(Purse.left(purse["behind"], used()), id) or price(id) > _money:
		return false
	var before: Array = held().map(func(h): return int(h["n"]))
	_reserve.call("add", 0, _def(id), 0, 0)
	for h in held():          # noted at once: it may be on its way before the next pulse
		if not int(h["n"]) in before:
			called[int(h["n"])] = id
	_money -= price(id)
	_stock(0, _money)
	return true

func points() -> float:
	return maxf(0.0, float(purse["supply"]) - _money)

func waiting() -> bool:
	return not held().is_empty() or not _eco.get("queue")[0].is_empty()

func _stock(side: int, points_now: float) -> void:
	## The economy compares the battle's purse with the one it offered: all three say the same, or it books the difference as spent.
	_eco.get("stock")[side]["supply"] = points_now
	_net.get("supply")[side] = points_now
	if _eco.get("_offered") is Array and _eco.get("_offered").size() > side and _eco.get("_offered")[side] is Dictionary:
		_eco.get("_offered")[side]["supply"] = points_now

func pulse() -> void:
	_strikes()
	var cap = _cap()
	if cap != null:
		var now_on = cap.call("held_cap", game, 0, 0)
		full = now_on.y > 0.0 and now_on.x >= now_on.y
	# What has left the queue is either in the reserve now or was called off; only the latter gives its price back.
	var back := 0.0
	var fresh := []
	for h in held():
		if not called.has(int(h["n"])):
			called[int(h["n"])] = _id(int(h["def"]))
			fresh.append(int(h["def"]))
	var now := _in_queue()
	var before := _queue.duplicate()
	var paid := 0.0
	for q in now:
		var at := before.find(q)
		if at >= 0:
			before.remove_at(at)
		else:
			paid += q[1]
	for q in before:
		if q[0] in fresh:
			fresh.erase(q[0])
		else:
			back += q[1]
	_queue = now
	var has := minf(float(_net.get("supply")[0]), float(_eco.get("stock")[0]["supply"]))
	_money = maxf(0.0, minf(has, _money - paid + back))      # no income out of nowhere: only the map fills the purse
	_turn_down()
	_stock(0, _money)
	var rest := Purse.left(purse["behind"], used())
	var crews := {}
	for u in [["tanks", "tank"], ["ifv", "ifv"], ["artillery", "artillery"]]:
		for x in _units:
			if x["id"] == u[0]:
				crews[u[1]] = int(x["cost"]["manpower"]) - (5 if u[1] == "ifv" else 0)
	crews["artillery"] = int(crews.get("artillery", 8)) / 2
	_eco.get("stock")[0]["manpower"] = float(Purse.men_of(rest, crews))
	_eco.get("stock")[1]["manpower"] = 0.0
	_theirs = minf(_theirs, float(_net.get("supply")[1]))
	_stock(1, _theirs)

func _turn_down() -> void:
	## A squad or a machine the armies here do not have cannot be trained: out of the queue, its price back.
	var q: Array = _eco.get("queue")[0]
	for i in range(q.size() - 1, -1, -1):
		if Purse.left(purse["behind"], used()).values().any(func(n): return int(n) < 0) or not Purse.TAKES.has(_id(int(q[i]["def"]))):
			_money += float(q[i]["paid"].get("supply", 0.0))
			refused = _id(int(q[i]["def"]))
			q.remove_at(i)
			_queue.remove_at(i)

func _strikes() -> void:
	## One store of strikes for all the cards: whichever flies, there is one less of the others too.
	var gone := 0
	for s in STRIKES:
		gone += maxi(0, strikes_left - int(_net.call(s[0], 0)))
	if gone == 0:
		return
	flown += gone
	strikes_left = maxi(0, strikes_left - gone)
	for s in STRIKES:
		_net.call(s[1], 0, strikes_left - int(_net.call(s[0], 0)))
