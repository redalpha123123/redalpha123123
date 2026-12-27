extends Control
## Operations headquarters: the player's side of core/gc_offensive.gd. Three desks and an archive:
##   ours   operations under way: readiness, stores, exposure, and the measures of the week
##   new    planning: target, operational sketch, forecast, plan, troops, commander, date, the staff's estimate
##   intel  enemy preparations our reconnaissance has uncovered, with strikes and counter-measures
##   done   finished operations and their price
## open_decision() / open_report() show single cards: an operation in trouble, a discovered enemy plan.

signal closed
signal changed
signal strike_launched(entry: Dictionary)

const Tx := preload("../core/gc_text.gd")
const Offensive := preload("../core/gc_offensive.gd")
const Look := preload("gc_style.gd")
const Say := preload("gc_say.gd")
const Lang := preload("../core/gc_lang.gd")
const MapView := preload("gc_map_view.gd")
const Faces := preload("gc_faces.gd")
const GOLD := Look.HEAD
const PALE := Look.INK
const DIM := Look.FAINT
const GOOD := Look.GREEN
const BAD := Look.RED
const BLUE := Look.PEN
const PLATE := Look.FOLDER
const CARD := Look.SHEET
const EDGE := Look.EDGE

var campaign = null
var player := ""
var geo := {}                    # the map view's geometry (gc_map_view._geo, Mercator), for the sketches
var texture: Callable = Callable()   # path -> Texture2D
var tab := "ours"
var troops := []                 # armies the player had in hand when he opened the desk
var pick := {}                   # the plan being drawn up (gc_offensive.plan order)
var _plate: PanelContainer = null
var _body: Control = null
var _foot: VBoxContainer = null  # under the scrolling part of a card
var _says := ""                  # answer to the last action
var _scroll_at := {}

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = _theme()

static func _theme() -> Theme:
	return Look.theme()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))

static func sees(e: Dictionary, f: String) -> bool:
	return Offensive.visible_to(e, f)

func setup(c, who: String, map_geo: Dictionary, tex: Callable) -> void:
	campaign = c
	player = who
	geo = map_geo
	texture = tex

func _o():
	return campaign.sim.offensives

func _f():
	return campaign.sim.field

func _name(region: String) -> String:
	return str(campaign.world.regions.get(region, {}).get("name", region))

func _country(f: String) -> String:
	return campaign.world._fname(f)

# ------------------------------------------------------------------ the headquarters

func open(start := "", target := "") -> void:
	var ops = _o()
	if start == "":
		start = "new" if target != "" and target in ops.targets(player) else ("ours" if not ops.prepared_of(player).is_empty() else ("intel" if not ops.known(player).is_empty() else "new"))
	tab = start
	if tab == "new":
		_begin(target)
	resized.connect(_build)
	_build()

func _begin(target := "") -> void:
	var ts: Array = _o().targets(player)
	if ts.is_empty():
		pick = {}
		return
	if not (target in ts):
		target = ts[0]
		for t in ts:                 # somewhere the troops in hand can get to
			if not troops.is_empty() and _o().free_armies(player, t).any(func(x): return x[1] == 0 and x[0] in troops):
				target = t
				break
	var near: Array = _o().free_armies(player, target)
	var armies := near.filter(func(x): return x[1] == 0).slice(0, 4).map(func(x): return x[0])
	if armies.is_empty() and not near.is_empty():
		armies = [near[0][0]]
	var wanted := near.filter(func(x): return x[0] in troops).map(func(x): return x[0])
	if not wanted.is_empty():
		armies = wanted
	pick = {"kind": "offensive", "faction": player, "target": target, "armies": armies, "plan": str(pick.get("plan", "breakthrough")), "turns": 3,
		"name": _o().NAMES[randi() % _o().NAMES.size()], "commander": "", "camouflage": false, "decoy": "", "auto": true}

func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_plate = _panel(self, PLATE, EDGE, 16)
	var s := (size - Vector2(40, 40)).min(Vector2(1320, 860)).max(Vector2(640, 420))
	_plate.size = s
	_plate.custom_minimum_size = s
	_plate.position = ((size - s) * 0.5).floor()
	var box := _v(_plate, 10)
	var head := _h(box, 8)
	_text(head, Tx.t("OPERATIONS HEADQUARTERS"), 22, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st: Dictionary = campaign.world.factions[player]["stock"]
	_text(head, Say.pick("На складах припасов: %s, в запасе людей: %s", "Supplies in the depots: %s, men in reserve: %s") % [Say.num(float(st["supply"])), Say.men(float(st["manpower"]))], 14, DIM)
	_button(head, "✕", _close)
	var tabs := _h(box, 6)
	var ops = _o()
	for t in [["ours", Tx.t("Our operations: %d") % ops.prepared_of(player).size()], ["new", Tx.t("Plan an operation")],
			["intel", Tx.t("Enemy plans uncovered: %d") % ops.known(player).size()], ["done", Tx.t("Archive")]]:
		var b := _button(tabs, t[1], func():
			tab = t[0]
			_says = ""
			if tab == "new" and pick.is_empty():
				_begin()
			_build())
		b.toggle_mode = true
		b.set_pressed_no_signal(tab == t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 36
	if _says != "":
		_text(box, _says, 14, BLUE)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_body)
	match tab:
		"new": _planning()
		"intel": _intel()
		"done": _archive()
		_: _ours()

func _do(r: Dictionary) -> void:
	_says = str(r.get("text", ""))
	changed.emit()
	_build()

func _list() -> VBoxContainer:
	## A scrolling column that keeps its place when the window is rebuilt.
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(sc)
	var key := tab
	sc.get_v_scroll_bar().value_changed.connect(func(v): _scroll_at[key] = v)
	var was: float = _scroll_at.get(key, 0.0)
	(func(): if is_instance_valid(sc): sc.scroll_vertical = int(was)).call_deferred()
	var v := _v(sc, 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v

# ------------------------------------------------------------------ our operations

func _ours() -> void:
	var ops = _o()
	var list := _list()
	var mine: Array = ops.prepared_of(player)
	if mine.is_empty():
		_text(list, Tx.t("No operation is under way. Draw one up at the planning desk: pick a target, gather armies, set the date."), 15, PALE)
	for op in mine:
		var row := _h(_v(_panel(list, CARD, EDGE, 12), 6), 14)
		_sketch(row, op["target"], op["staging"], op["depot"], op["armies"], Vector2(290, 230), str(op["decoy"]))
		var v := _v(row, 6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := _h(v, 8)
		_text(h, "“%s”" % Tx.t(op["name"]), 20, GOLD)
		_text(h, "%s · %s" % [Tx.t(ops.PLANS[op["plan"]]["name"]), _name(op["target"])], 15, PALE)
		var left: int = int(op["due"]) - campaign.world.turn
		var stage: String = Tx.t("Assault, week %d: %s beaten off") % [int(op["assault_turns"]) + 1, "%d attack%s" % [int(op["failed"]), "" if int(op["failed"]) == 1 else "s"]] if op["stage"] == "assault" \
			else (Tx.t("Waiting for your word") if op["stage"] == "ready" else Tx.one(Tx.t("Preparation: %d weeks to the attack") % maxi(0, left)))
		_text(v, stage, 14, BLUE)
		_person(v, op["faction"], str(op["commander"]), 52)
		_timeline(v, op)
		var ready: float = ops.readiness(op)
		var est: Dictionary = ops.estimate(op)
		if op["stage"] == "assault":
			_bar(v, Say.pick("Ударная группа", "The strike force"), ops.power_of(op) / maxf(1.0, float(op["power0"])), Say.force(ops.power_of(op) / maxf(1.0, float(op["power0"]))), BLUE)
			_siege(v, op)
		else:
			_bar(v, Tx.t("Readiness"), ready / 120.0, Say.ready(ready), GOOD if ready >= 65 else (GOLD if ready >= 40 else BAD))
		_bar(v, Tx.t("Chance to break in this week"), float(est["odds"]), Say.odds(float(est["odds"])), GOOD if est["odds"] >= 0.6 else (GOLD if est["odds"] >= 0.4 else BAD))
		_bar(v, Tx.t("Stores"), float(op["stores"]) / maxf(1.0, float(op["stores_need"])), Say.stores(float(op["stores"]) / maxf(1.0, float(op["stores_need"]))), GOLD)
		var ex: float = ops.exposure(op)
		if op["stage"] != "assault":
			_bar(v, Tx.t("Exposed to the enemy (staff's guess)"), ex / 100.0, Tx.t("hidden") if ex < 30 else (Tx.t("troops noticed") if ex < 60 else (Tx.t("direction guessed") if ex < 90 else Tx.t("plan uncovered"))), BAD if ex >= 60 else BLUE)
		if float(op["damage"]) > 0.5:
			_text(v, Say.pick("Удары противника задержали подготовку.", "Enemy shelling and air raids have delayed the preparations."), 13, BAD)
		if float(op["own_loss"]) + float(op["enemy_loss"]) > 0.0:
			_text(v, _price(op), 13, DIM)
		_weather(v, op["target"])
		var id: String = op["id"]
		if op["stage"] == "assault":
			_text(v, Tx.t("Order of the week"), 14, GOLD)
			_orders(v, op, func(k): _do(_f().set_order(id, k)))
			var cb := CheckBox.new()
			cb.text = Tx.t("The commander runs the assault, ask me only after a repulse")
			cb.add_theme_font_size_override("font_size", 13)
			cb.button_pressed = bool(op.get("delegate", false))
			cb.toggled.connect(func(on):
				_f().delegate(id, on)
				_build.call_deferred())
			v.add_child(cb)
		var acts := _flow(v)
		if op["stage"] != "assault":
			for k in ops.ACTIONS:
				_action(acts, ops.ACTIONS[k], ops.can_act(id, k), func(): _do(ops.act(id, k)))
		var orders := _flow(v)
		if op["stage"] != "assault":
			_button(orders, Tx.t("ATTACK NOW"), func(): ops.launch(id); _do({"text": Tx.t("The order is given")}), GOOD)
			_button(orders, Tx.t("Postpone 2 weeks"), func(): ops.postpone(id); _do({"text": Tx.t("The date is moved")}))
		if op["plan"] != "waves":
			_button(orders, Tx.t("Send the infantry into a frontal assault"), func(): ops.launch(id, true); _do({"text": Tx.t("The order is given")}), BAD).tooltip_text = Tx.t(ops.PLANS["waves"]["text"])
		_button(orders, Tx.t("Call it off"), func(): ops.cancel(id); _do({"text": Tx.t("The troops stand down")}))
		_reserves(v, op, func(r): _do(r))
		_columns(v, est["reasons"], op.get("log", []))

# ------------------------------------------------------------------ planning

func _planning() -> void:
	var ops = _o()
	var w = campaign.world
	if pick.is_empty() or not (pick["target"] in ops.targets(player)):
		_begin(str(pick.get("target", "")))
	if pick.is_empty():
		_text(_body, Tx.t("There is no enemy land next to ours. To land on an enemy coast, choose an army that stands on the sea and right-click the coast on the map."), 15, PALE)
		return
	pick["armies"] = pick["armies"].filter(func(a): return w.armies.has(a))
	if w.armies_of(player).any(func(a): return campaign.sim.nation.general_of(a) == null):
		campaign.sim.nation.assign_generals(player)      # the first week: the commanders are named before the plan
	var row := _h(_body, 14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 1. The target, the sketch and the forecast.
	var left := _v(row, 6)
	left.custom_minimum_size.x = 440
	_text(left, Tx.t("1. The target"), 16, GOLD)
	var ob := OptionButton.new()
	var ts: Array = ops.targets(player)
	for t in ts:
		ob.add_item("%s · %s" % [_name(t), _country(w.regions[t]["owner"])])
	ob.select(ts.find(pick["target"]))
	ob.item_selected.connect(func(i):
		_begin(ts[i])
		_build())
	ob.fit_to_longest_item = false
	ob.clip_text = true
	left.add_child(ob)
	var est: Dictionary = ops.preview(pick)
	_sketch(left, pick["target"], est["staging"], est["depot"], pick["armies"], Vector2(440, 230), str(pick["decoy"]))
	left.get_child(-1).size_flags_vertical = Control.SIZE_EXPAND_FILL
	var r: Dictionary = w.regions[pick["target"]]
	_text(left, Say.up("%s, %s. " % [Tx.t(str(r["terrain"])), Say.trenches(campaign.sim.dug(pick["target"]))]) + Say.balance(ops.balance(player, pick["target"], pick["armies"])), 13, DIM)
	_text(left, Tx.t("Troops gather in %s, stores in %s") % [_name(est["staging"]), _name(est["depot"])], 13, DIM)
	_weather(left, pick["target"])
	# 2. The plan and the troops.
	var mid := _v(row, 6)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nh := _h(mid, 6)
	_text(nh, Tx.t("2. The plan"), 16, GOLD)
	var le := LineEdit.new()
	le.text = Tx.t(str(pick["name"]))
	le.max_length = 24
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.tooltip_text = Tx.t("Code name of the operation")
	le.text_changed.connect(func(s): pick["name"] = s)
	nh.add_child(le)
	var grid := GridContainer.new()
	grid.columns = 2
	mid.add_child(grid)
	for k in ops.PLANS:
		if k == ops.HASTY:
			continue
		var b := _button(grid, Tx.t(ops.PLANS[k]["name"]), func():
			pick["plan"] = k
			if k == "waves":
				pick["turns"] = 1
			_build(), BAD if k == "waves" else PALE)
		b.toggle_mode = true
		b.set_pressed_no_signal(pick["plan"] == k)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = Tx.t(ops.PLANS[k]["text"])
	_text(mid, Tx.t(ops.PLANS[pick["plan"]]["text"]), 13, DIM)
	if pick["plan"] == "waves":
		_text(mid, Tx.t("No tank and no vehicle of ours will be in this battle. The enemy may well bring his."), 15, BAD)
	_text(mid, Tx.t("3. The troops"), 16, GOLD)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size.y = 110
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(sc)
	var al := _v(sc, 2)
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for x in ops.free_armies(player, pick["target"]):
		var a: Dictionary = w.armies[x[0]]
		var cb := CheckBox.new()
		var g = campaign.sim.nation.general_of(a)
		var busy: String = campaign.sim.command.duty(a)["text"] if not campaign.sim.command.idle(a) else ""
		cb.text = "%s, %s: %s%s" % [campaign.sim.command.title(a), _name(a["region"]), Say.order(float(a["org"])),
			"" if x[1] == 0 else Say.pick(" · недель пути: %d" % x[1], " · %s away" % Say.weeks(x[1]))]
		cb.clip_text = true
		cb.add_theme_font_size_override("font_size", 13)
		cb.tooltip_text = ("%s\n" % _gname(g) if g != null else "") + ("%s\n" % busy if busy != "" else "") + ", ".join(a["units"].keys().map(func(u): return "%d %s" % [int(a["units"][u]), Tx.t(u)]))
		cb.button_pressed = x[0] in pick["armies"]
		cb.toggled.connect(func(on):
			if on:
				pick["armies"].append(x[0])
			else:
				pick["armies"].erase(x[0])
			_build.call_deferred())
		al.add_child(cb)
	if al.get_child_count() == 0:
		_text(al, Tx.t("No free army within three weeks' march"), 13, BAD)
	# 3. Command, date, deception, estimate.
	var side := _v(row, 6)
	side.custom_minimum_size.x = 340
	var rs := ScrollContainer.new()          # in a low window the orders scroll, the estimate and the button stay
	rs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(rs)
	var right := _v(rs, 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(right, Tx.t("4. The command"), 16, GOLD)
	var gens := []
	for id in pick["armies"]:
		var g = campaign.sim.nation.general_of(w.armies[id])
		if g != null:
			gens.append(g)
	gens.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
	if not gens.any(func(g): return g["id"] == pick["commander"]):
		pick["commander"] = gens[0]["id"] if not gens.is_empty() else ""
	if gens.size() > 1:
		var go := OptionButton.new()
		for g in gens:
			go.add_item("%s, %s" % [_gname(g), Say.skill(int(g["level"]))])
			if g["id"] == pick["commander"]:
				go.select(go.item_count - 1)
		go.item_selected.connect(func(i):
			pick["commander"] = gens[i]["id"]
			_build())
		go.fit_to_longest_item = false         # "one of the country's best generals" must not push the column out of a small window
		go.clip_text = true
		right.add_child(go)
	_person(right, player, str(pick["commander"]), 64)
	_text(right, Tx.t("5. Date and deception"), 16, GOLD)
	var th := _h(right, 8)
	_text(th, Tx.t("Weeks: %d") % int(pick["turns"]), 14, PALE).custom_minimum_size.x = 90
	var sl := HSlider.new()
	sl.min_value = 1
	sl.max_value = ops.MAX_TURNS
	sl.value = int(pick["turns"])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(func(v):
		pick["turns"] = int(v)
		_build.call_deferred())
	th.add_child(sl)
	_check(right, Say.pick("Маскировка с первого дня", "Camouflage from the first day"), "camouflage")
	_check(right, Tx.t("Attack on the day without asking me"), "auto")
	var dec: Array = Array(w.regions[est["staging"]]["neighbors"]).filter(func(n): return n != pick["target"] and w.at_war(player, w.regions[n]["owner"]) and w.regions[n]["owner"] != "")
	if not (pick["decoy"] in dec):
		pick["decoy"] = ""
	if not dec.is_empty():
		var dob := OptionButton.new()
		dob.add_item(Tx.t("No false direction"))
		for d in dec:
			dob.add_item(Say.pick("Ложный удар: %s", "Fake an attack: %s") % _name(d))
		dob.select(dec.find(pick["decoy"]) + 1)
		dob.item_selected.connect(func(i):
			pick["decoy"] = "" if i == 0 else dec[i - 1]
			_build())
		dob.fit_to_longest_item = false
		right.add_child(dob)
	_text(right, Tx.t("What decides the attack"), 16, GOLD)
	_reasons(right, est["reasons"])
	_text(side, Tx.t("The staff's estimate"), 16, GOLD)
	_bar(side, Tx.t("Readiness on the day"), float(est["ready"]) / 120.0, Say.ready(float(est["ready"])), GOOD if est["ready"] >= 65 else BAD)
	_bar(side, Tx.t("Chance to break in"), float(est["odds"]), Say.odds(float(est["odds"])), GOOD if est["odds"] >= 0.6 else (GOLD if est["odds"] >= 0.4 else BAD))
	if int(pick["turns"]) >= 2:
		_text(side, Say.pick("Штаб учёл резервы, которые враг успеет подтянуть, пока мы готовимся.", "The staff has counted the reserves the enemy can bring up while we prepare."), 13, DIM)
	_bar(side, Say.seen_label(), float(est["seen"]) / 100.0, Say.seen(float(est["seen"])), BAD if est["seen"] >= 60 else BLUE)
	_text(side, Say.pick("Потери будут %s. На подготовку уйдёт припасов: %d.", "The losses will be %s. Supplies needed: %d.") % [Say.losses(float(est["loss"])), int(est["stores"])], 13, DIM)
	var chk: Dictionary = ops.check(pick)
	var go_b := _button(side, Tx.t("APPROVE THE PLAN"), func():
		var res: Dictionary = ops.plan(pick)
		if res["ok"]:
			tab = "ours"
			pick = {}
		_do(res), GOLD)
	go_b.custom_minimum_size.y = 42
	go_b.disabled = not chk["ok"]
	go_b.tooltip_text = chk["text"]
	if not chk["ok"]:
		_text(side, chk["text"], 13, BAD)

func _check(box: Control, label: String, key: String) -> void:
	var cb := CheckBox.new()
	cb.text = label
	cb.clip_text = true
	cb.tooltip_text = label
	cb.add_theme_font_size_override("font_size", 13)
	cb.button_pressed = bool(pick[key])
	cb.toggled.connect(func(on):
		pick[key] = on
		_build.call_deferred())
	box.add_child(cb)

# ------------------------------------------------------------------ intelligence

func _intel() -> void:
	var ops = _o()
	var list := _list()
	var seen: Array = ops.known(player)
	if seen.is_empty():
		_text(list, Tx.t("Intelligence has found no signs that the enemy is preparing an offensive."), 15, PALE)
	for v in seen:
		var row := _h(_v(_panel(list, CARD, BAD.darkened(0.4), 12), 6), 14)
		_enemy(row, v, true)

func _enemy(row: Control, v: Dictionary, sketch: bool) -> void:
	## Everything we know about one enemy operation, and what can be done about it.
	var ops = _o()
	var id: String = v["id"]
	if sketch:
		_sketch(row, str(v["target"]) if v["target"] != "" else str(v["staging"]), v["staging"], v["depot"], [], Vector2(290, 230), "", v["target"] == "")
	var box := _v(row, 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(box, (Tx.t("%s attacks %s") % [_country(v["faction"]), _name(v["target"])]) if v["assault"] else
		(Tx.t("%s is preparing an attack on %s") % [_country(v["faction"]), _name(v["target"])] if v["target"] != "" else Tx.t("%s gathers troops: target unknown") % _country(v["faction"])), 18, BAD)
	_bar(box, Tx.t("Plan uncovered"), float(v["intel"]) / 100.0, Say.known(float(v["intel"])), BLUE)
	var facts := [Tx.t("gathering in %s") % _name(v["staging"])]
	if v["depot"] != "":
		facts.append(Tx.t("stores in %s") % _name(v["depot"]))
	if v["power"] >= 0.0:
		facts.append(Say.pick("Силы противника: %s", "Enemy forces: %s") % Say.strength(float(v["power"]), campaign.world.armies_of(player).reduce(func(s, a): return maxf(s, campaign.world.army_power(a)), 1.0)))
	if v["plan"] != "":
		facts.append(Say.pick("Замысел: %s", "Plan: %s") % Tx.t(ops.PLANS[v["plan"]]["name"]).to_lower())
	if v["due"] >= 0:
		facts.append(Say.pick("%s, удар через %s", "%s, the attack in %s") % [Say.ready(float(v["ready"])), Say.over(int(v["due"]))]
			if int(v["due"]) > 0 else Say.pick("%s, удар на этой неделе", "%s, the attack this week") % Say.ready(float(v["ready"])))
	_text(box, ". ".join(facts.map(func(x): return Say.up(x))) + ".", 14, PALE)
	var op: Dictionary = ops.find(id)
	if _f().can_stand(op, player):
		var line := _flow(box)
		_text(line, Tx.t("Our troops there:"), 13, GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
		for k in _f().STANDS:
			var b := _button(line, Tx.t(_f().STANDS[k]["name"]), func(): _after(_f().set_stand(id, k, player), v, sketch))
			b.toggle_mode = true
			b.set_pressed_no_signal(str(op.get("stand", "line")) == k)
			b.tooltip_text = Tx.t(_f().STANDS[k]["text"])
	if v["assault"]:
		return
	var acts := _flow(box)
	for k in ops.COUNTER:
		_action(acts, ops.COUNTER[k], ops.can_act(id, k, player), func(): _after(ops.act(id, k, player), v, sketch))
	_action(acts, {"name": "Strike first", "supply": _f().SPOIL_SUPPLY, "text": "Our army next to them hits the gathering troops before they are ready. It costs us some men, but throws their preparation back."},
		_f().can_spoil(op, player), func(): _after(_f().spoil(id, player), v, sketch))
	if campaign.tactical_battles:
		var so = campaign.sim.sortie
		_action(acts, so.KINDS["raid"], so.can(player, "raid", v["staging"]), func(): _sortie("raid", v["staging"], id))
	var st = campaign.sim.strikes
	if not st.armed(player):
		return
	for spot in [[v["staging"], Tx.t("Strike the troops: %s")], [v["depot"], Tx.t("Strike the depot: %s")]]:
		if spot[0] == "":
			continue
		var line := _flow(box)
		_text(line, spot[1] % _name(spot[0]), 13, GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
		var why := ""
		var shown := 0
		for k in st.WEAPONS:
			var chk: Dictionary = st.can_strike(player, k, spot[0])
			if not chk["ok"]:
				why = chk["text"]
				continue
			shown += 1
			_button(line, Tx.t(st.WEAPONS[k]["name"]), func():
				var r: Dictionary = st.strike(player, k, spot[0])
				if r["ok"]:
					strike_launched.emit(r["entry"])
					_close()
				else:
					_do(r), BAD).tooltip_text = chk["text"]
		if shown == 0:
			_text(line, why, 13, DIM).autowrap_mode = TextServer.AUTOWRAP_OFF

# ------------------------------------------------------------------ archive

func _archive() -> void:
	var list := _list()
	var rows: Array = campaign.world.offensives_done.filter(func(d): return d["faction"] == player or player in d["known"])
	if rows.is_empty():
		_text(list, Tx.t("There are no completed operations yet."), 15, PALE)
	for i in range(rows.size() - 1, -1, -1):
		var d: Dictionary = rows[i]
		var res: String = {"success": Tx.t("success"), "failed": Tx.t("failed"), "cancelled": Tx.t("called off")}[d["result"]]
		var good: bool = (d["result"] == "success") == (d["faction"] == player)
		var h := _h(_panel(list, CARD, EDGE, 8), 12)
		_text(h, Tx.t("“%s” · %s · %s · %s") % [Tx.t(d["name"]), _country(d["faction"]), _name(d["target"]), Tx.t(_o().PLANS[d["plan"]]["name"])], 14, PALE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(h, _price(d), 13, DIM).autowrap_mode = TextServer.AUTOWRAP_OFF
		_text(h, res, 14, GOOD if good else BAD).autowrap_mode = TextServer.AUTOWRAP_OFF
		if not d.get("log", []).is_empty():
			_button(h, Tx.t("Debriefing"), func():
				for c in get_children():
					remove_child(c)
					c.queue_free()
				resized.disconnect(_build)
				open_debrief(d))

# ------------------------------------------------------------------ single cards

func open_decision(op: Dictionary) -> void:
	## The operation needs the commander-in-chief: strikes hit it, the day has come, or an attack was beaten off.
	var ops = _o()
	var id: String = op["id"]
	var box := _card()
	_text(box, Tx.t("Operation “%s”") % Tx.t(op["name"]), 24, GOLD, true)
	_text(box, {"damage": Tx.t("The enemy has struck our staging areas"), "ready": Tx.t("The day of the attack has come"),
		"failed": Tx.t("The attack was beaten off"), "week": Tx.t("Week %d of the assault: what is the order?") % (int(op["assault_turns"]) + 1)}.get(op["ask"], ""), 15,
		BAD if op["ask"] in ["damage", "failed"] else BLUE, true)
	if size.y >= 890 or op["stage"] != "assault":     # the assault card is long: short windows go without the map
		_sketch(box, op["target"], op["staging"], op["depot"], op["armies"], Vector2(640, 170 if op["stage"] == "assault" else 230), "")
		_person(box, player, str(op["commander"]), 64)
	var ready: float = ops.readiness(op)
	if op["stage"] == "assault":
		_text(box, (Say.pick("Отбито атак: %d. ", "Attacks beaten off: %d. ") % int(op["failed"]) if int(op["failed"]) > 0 else "") + _price(op) + Say.pick(" Ударная группа: %s.", " The strike force: %s.") % Say.force(ops.power_of(op) / maxf(1.0, float(op["power0"]))), 15, PALE)
		_siege(box, op)
		var est: Dictionary = ops.estimate(op)
		_bar(box, Tx.t("Chance to break in this week"), float(est["odds"]), Say.odds(float(est["odds"])), GOOD if est["odds"] >= 0.6 else (GOLD if est["odds"] >= 0.4 else BAD))
		_bar(box, Tx.t("Stores"), float(op["stores"]) / maxf(1.0, float(op["stores_need"])), Say.stores(float(op["stores"]) / maxf(1.0, float(op["stores_need"]))), GOLD)
	else:
		_bar(box, Tx.t("Readiness"), ready / 120.0, Say.ready(ready), GOOD if ready >= 65 else (GOLD if ready >= 40 else BAD))
		if float(op["damage"]) > 0.5:
			_text(box, Say.pick("Удары противника задержали подготовку.", "Enemy shelling and air raids have delayed the preparations."), 14, BAD)
	_text(box, Tx.t("The staff advises: %s") % {"go": Tx.t("attack"), "wait": Tx.t("carry on with the preparation"), "waves": Tx.t("attack with infantry without armour"),
		"postpone": Tx.t("postpone"), "cancel": Tx.t("call it off")}[ops.advice(op)], 14, BLUE)
	var end := func(f: Callable): return func():
		f.call()
		changed.emit()
		_close()
	if op["stage"] == "assault":
		for k in _f().ORDERS:
			var o: Dictionary = _f().ORDERS[k]
			var chk: Dictionary = _f().can_order(op, k)
			var b := _wide(box, "%s. %s" % [Tx.t(o["name"]), Tx.t(o["text"])], end.call(func(): _f().set_order(id, k)))
			b.disabled = not chk["ok"]
			b.tooltip_text = chk["text"]
		_reserves(box, op, func(r):
			_says = r["text"]
			changed.emit()
			_again(func(): open_decision(op)))
		if not bool(op.get("delegate", false)):
			_wide(box, Tx.t("Let the commander run the assault"), end.call(func(): _f().delegate(id)))
	else:
		if op["ask"] == "damage" and campaign.world.turn < int(op["due"]):
			_wide(box, Tx.t("Carry on as planned"), end.call(func(): ops.resume(id)))
		_wide(box, Tx.t("Attack now with what we have"), end.call(func(): ops.launch(id)))
		_wide(box, Tx.t("Postpone two weeks, bring up new stores"), end.call(func(): ops.postpone(id)))
	if op["plan"] != "waves":
		_wide(box, Tx.t("Attack with infantry alone: our tanks and vehicles stay behind, losses are very heavy and will cause outrage at home"), end.call(func(): ops.launch(id, true)), BAD)
	_wide(box, Tx.t("Call the operation off and save the men"), end.call(func(): ops.cancel(id)))

func open_report(op_id: String) -> bool:
	## Reconnaissance has uncovered an enemy preparation. False when it is over already.
	for v in _o().known(player):
		if v["id"] == op_id and not v["assault"]:
			var box := _card()
			_text(box, Tx.t("INTELLIGENCE REPORT"), 24, GOLD, true)
			_sketch(box, str(v["target"]) if v["target"] != "" else str(v["staging"]), v["staging"], v["depot"], [], Vector2(640, 230), "", v["target"] == "")
			_enemy(box, v, false)
			if _says != "":
				_text(box, _says, 14, BLUE)
			_wide(box, Tx.t("Noted"), _close)
			return true
	return false

func open_incident(op: Dictionary) -> void:
	## Something nobody planned for: a short story, two or three ways out, each with its price.
	var fi = _f()
	var inc: Dictionary = fi.incident_of(op)
	var id: String = op["id"]
	if inc.is_empty():
		op["ask"] = ""
		_close.call_deferred()
		return
	var box := _card()
	_text(box, Tx.t("Operation “%s”") % Tx.t(op["name"]), 14, DIM, true)
	_text(box, fi.say(inc["title"]), 24, GOLD, true)
	_sketch(box, op["target"], op["staging"], op["depot"], op["armies"], Vector2(640, 170), str(op["decoy"]) if op["stage"] != "assault" else "")
	_text(box, fi.fill(op, fi.say(inc["text"])), 16, PALE)
	_person(box, player, str(op["commander"]), 52)
	for i in inc["options"].size():
		var o: Dictionary = inc["options"][i]
		var chk: Dictionary = fi.can_answer(op, i)
		var b := _wide(box, fi.say(o["text"]), func():
			var r: Dictionary = fi.answer(id, i)
			changed.emit()
			_again(func(): _outcome(fi.say(inc["title"]), str(r["text"]))))
		b.disabled = not chk["ok"]
		b.tooltip_text = chk["text"]
		# Before the answer only what has to be paid; what came of it is told afterwards.
		var cost := {}
		for k in ["supply", "men"]:
			if float(o.get("effect", {}).get(k, 0.0)) < 0.0:
				cost[k] = o["effect"][k]
		var e: String = Say.incident(cost)
		if e != "":
			_text(box, "      " + e, 13, DIM)

func _outcome(title: String, text: String) -> void:
	var box := _card()
	_text(box, title, 22, GOLD, true)
	_text(box, text, 17, PALE, true)
	_wide(box, Tx.t("Noted"), _close).alignment = HORIZONTAL_ALIGNMENT_CENTER

func open_debrief(d: Dictionary) -> void:
	## What came of the operation, why, week by week, and what comes next (only while the question is open).
	var fi = _f()
	var w = campaign.world
	var id: String = d["id"]
	var won: bool = d["result"] == "success"
	var box := _card()
	_text(box, Tx.t("Operation “%s”") % Tx.t(d["name"]), 24, GOLD, true)
	_text(box, {"success": Tx.t("SUCCESS: %s is ours"), "failed": Tx.t("FAILURE: %s was not taken"), "cancelled": Tx.t("CALLED OFF: %s stays with the enemy")}[d["result"]] % _name(d["target"]),
		17, GOOD if won else (BAD if d["result"] == "failed" else BLUE), true)
	var alive: Array = d.get("armies", []).filter(func(a): return w.armies.has(a))
	if size.y >= 850:
		_sketch(box, d["target"], d["staging"], d["depot"], alive, Vector2(640, 170), "")
	_text(box, Say.pick("Операция продолжалась %s. ", "The operation lasted %s. ") % Say.over(maxi(1, int(d["turn"]) - int(d["start"]))) + _price(d), 15, PALE, true)
	for x in fi.why(d):
		_text(box, ("+  " if x[0] else "−  ") + str(x[1]), 14, GOOD if x[0] else BAD)
	_chronicle(box, d.get("log", []), 130)
	if str(d.get("debrief", "")) != "open":
		_wide(box, Tx.t("Close"), _close).alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	_text(box, Tx.t("What next?"), 16, GOLD)
	var end := func(what: String, to := ""): return func():
		var r: Dictionary = fi.conclude(id, what, to)
		changed.emit()
		if r["ok"]:
			_close()
		else:
			_again(func(): _outcome(Tx.t("Operation “%s”") % Tx.t(d["name"]), str(r["text"])))
	for t in fi.next_targets(d).slice(0, 3):
		_wide(box, Tx.t("Continue the offensive: %s (two weeks, half the preparation done)") % _name(t), end.call("exploit", t), GOOD)
	if won or w.regions.get(d["staging"], {}).get("owner", "") == player:
		_wide(box, Tx.t("Dig in on the ground we hold") if won else Tx.t("Strengthen the trenches in %s") % _name(d["staging"]), end.call("fortify"))
	if not fi.survivors(d).is_empty():
		_wide(box, Say.pick("Дать войскам отдохнуть", "Rest the troops"), end.call("rest"))
	if not won:
		_wide(box, Tx.t("Study the mistakes: the next operation here starts with a mapped target"), end.call("lessons"))

func _again(f: Callable) -> void:
	## Another card in the same window.
	if _plate != null:
		remove_child(_plate)
		_plate.queue_free()
	for c in resized.get_connections():
		resized.disconnect(c["callable"])
	f.call()

func _sortie(kind: String, region: String, op_id := "") -> void:
	## A raid or an ambush: the desk gives way to the battle card (gc_screen opens it for the waiting battle).
	var r: Dictionary = campaign.start_sortie(kind, region, op_id)
	if r["ok"]:
		changed.emit()
		_close()
	else:
		_do(r)

func _after(r: Dictionary, v: Dictionary, in_window: bool) -> void:
	## After a measure against an enemy plan: rebuild the desk, or show the intelligence card anew.
	if in_window:
		_do(r)
		return
	_says = str(r["text"])
	changed.emit()
	_again(func():
		if not open_report(v["id"]):
			_close())

func _card() -> VBoxContainer:
	_plate = _panel(self, PLATE, EDGE, 18)
	_plate.custom_minimum_size.x = 676
	var p := _plate
	var place := func():
		if not is_instance_valid(p):          # the window has been built anew since
			return
		p.reset_size()
		p.position = ((size - p.size) * 0.5).floor().max(Vector2(8, 8))
	place.call_deferred()
	resized.connect(place)
	p.minimum_size_changed.connect(func(): place.call_deferred())
	# A card higher than the window scrolls; what stands in _foot (the answers of a long card) is always in sight.
	var whole := _v(p, 8)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	whole.add_child(sc)
	_foot = _v(whole, 6)
	var foot := _foot
	foot.visible = false
	foot.child_entered_tree.connect(func(_n): foot.visible = true)
	var box := _v(sc, 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fit := func():
		if not is_instance_valid(sc):
			return
		sc.custom_minimum_size.y = minf(box.get_combined_minimum_size().y, maxf(200.0, size.y - 56.0 - (foot.get_combined_minimum_size().y + 8.0 if foot.visible else 0.0)))
	box.minimum_size_changed.connect(func(): fit.call_deferred())
	foot.minimum_size_changed.connect(func(): fit.call_deferred())
	resized.connect(fit)
	fit.call_deferred()
	return box

func _close() -> void:
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()

# ------------------------------------------------------------------ parts

func _panel(parent: Control, bg: Color, edge: Color, margin: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Look.paper("folder" if bg == PLATE else "sheet", edge, margin, 14 if bg == PLATE else 4))
	parent.add_child(p)
	return p

func _v(parent: Control, sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v

func _h(parent: Control, sep: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h

func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 4)
	parent.add_child(f)
	return f

func _text(parent: Control, s: String, fs: int, col: Color, centre := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", maxi(fs, 13))
	l.add_theme_color_override("font_color", col)
	if col == GOLD or fs >= 20:
		l.add_theme_font_override("font", Look.font("head"))
	if parent is VBoxContainer:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
	if centre:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(parent: Control, s: String, f: Callable, col := PALE) -> Button:
	var b := Button.new()
	b.text = s
	b.add_theme_font_size_override("font_size", 14)
	if col != PALE:
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", col)
	b.custom_minimum_size.y = 30
	b.pressed.connect(func(): f.call_deferred())   # the handler may rebuild the window the button is in
	parent.add_child(b)
	return b

func _wide(box: Control, s: String, f: Callable, col := PALE) -> Button:
	var b := _button(box, s, f, col)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 34
	return b

func _action(box: Control, a: Dictionary, chk: Dictionary, f: Callable) -> void:
	var b := _button(box, Tx.t(a["name"]), f)
	b.disabled = not chk["ok"]
	b.tooltip_text = "%s\n%s" % [Tx.t(a["text"]), chk["text"] if not chk["ok"] else (Say.pick("Со складов уйдёт припасов: %d", "Supplies from the depots: %d") % int(a["supply"]) if int(a["supply"]) > 0 else "")]

func _bar(box: Control, label: String, share: float, value: String, col: Color) -> void:
	var b := Look.Gauge.new()
	b.label = label
	b.share = clampf(share, 0.0, 1.0)
	b.value = value
	b.col = col
	b.custom_minimum_size = Vector2(200, 30)
	box.add_child(b)

func _price(op: Dictionary) -> String:
	## Who paid more for it.
	var a := float(op["own_loss"])
	var b := float(op["enemy_loss"])
	if a + b < 0.5:
		return Say.pick("Потерь почти нет.", "Hardly any losses.")
	if a > b * 1.4:
		return Say.pick("Наши потери больше, чем у противника.", "Our losses are heavier than the enemy's.")
	return Say.pick("Потери противника намного больше наших.", "The enemy's losses are much heavier than ours.") if b > a * 1.4 else Say.pick("Потери сторон примерно равны.", "Both sides' losses are about equal.")

func _gname(g) -> String:
	return Lang.person(g)

func _face(g: Dictionary, f: String) -> Texture2D:
	var path: String = campaign.photo_path(Faces.general(g, f))
	return texture.call(path) if texture.is_valid() and path != "" else null

func _person(box: Control, f: String, gid: String, h: int) -> void:
	## The commander: portrait, rank of skill, and how this command behaves when things go wrong.
	var g = _o().general(f, gid)
	if g == null:
		return
	var row := _h(box, 10)
	Look.photo(row, _face(g, f), h * 1.25, -2.0, _gname(g)).clip = h >= 60
	var v := _v(row, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(v, _gname(g), 15, PALE)
	_text(v, Say.general(g), 13, DIM)

func _weather(box: Control, region: String) -> void:
	var s := WeatherStrip.new()
	s.now = campaign.sim.weather.at(region)
	s.ahead = campaign.sim.weather.forecast(region, 4)
	s.kinds = campaign.sim.weather.KINDS
	s.custom_minimum_size = Vector2(280, 52)
	s.tooltip_text = Tx.t("Weather decides much: armour drowns in mud, fog hides small groups, storms keep the aircraft on the ground. The further ahead, the less sure the forecast.")
	box.add_child(s)

func _sketch(box: Control, target: String, staging: String, depot: String, armies: Array, s: Vector2, decoy := "", unknown := false) -> void:
	var m := Sketch.new()
	m.world = campaign.world
	m.sim = campaign.sim
	m.geo = geo
	m.target = target
	m.staging = staging
	m.depot = depot
	m.armies = armies
	m.decoy = decoy
	m.unknown = unknown
	m.custom_minimum_size = s
	box.add_child(m)

func _orders(box: Control, op: Dictionary, f: Callable) -> void:
	var row := _flow(box)
	for k in _f().ORDERS:
		var o: Dictionary = _f().ORDERS[k]
		var chk: Dictionary = _f().can_order(op, k)
		var b := _button(row, Tx.t(o["name"]), func(): f.call(k))
		b.toggle_mode = true
		b.set_pressed_no_signal(str(op.get("order", "press")) == k)
		b.disabled = not chk["ok"]
		b.tooltip_text = "%s\n%s" % [Tx.t(o["text"]), chk["text"]]
	_text(box, Tx.t(_f().order_of(op)["text"]), 13, DIM)

func _reserves(box: Control, op: Dictionary, f: Callable) -> void:
	var free: Array = _f().reserves(op)
	if free.is_empty():
		return
	var row := _flow(box)
	_text(row, Tx.t("Commit reserves:"), 13, GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
	for x in free.slice(0, 4):
		var a: Dictionary = campaign.world.armies[x[0]]
		_button(row, "%s, %s%s" % [_f()._army_name(x[0]), Say.order(float(a["org"])), "" if x[1] == 0 else Say.pick(" · недель пути: %d" % x[1], " · %s away" % Say.weeks(x[1]))],
			func(): f.call(_f().reinforce(op["id"], x[0])))

func _siege(box: Control, op: Dictionary) -> void:
	var r: Dictionary = campaign.world.regions[op["target"]]
	if str(r.get("siege", "")) == player:
		_text(box, Tx.one(Tx.t("Our troops are in %s. The last pockets hold for about %d more weeks; a barrage saves one.") % [_name(op["target"]), int(r.get("siege_left", 0)) + 1]), 14, GOOD)

func _columns(box: Control, reasons: Array, entries: Array) -> void:
	var row := _h(box, 14)
	var a := _v(row, 2)
	a.custom_minimum_size.x = 300
	_text(a, Tx.t("What decides the attack"), 14, GOLD)
	_reasons(a, reasons)
	var b := _v(row, 2)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(b, Tx.t("Chronicle"), 14, GOLD)
	_chronicle(b, entries, 0)

func _reasons(box: Control, reasons: Array) -> void:
	var r := Reasons.new()
	r.rows = reasons
	r.custom_minimum_size = Vector2(260, 19 * reasons.size())
	box.add_child(r)

func _chronicle(box: Control, entries: Array, height: int) -> void:
	## height 0: just the last few lines.
	var v := box
	if height > 0:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size.y = mini(height, 21 * entries.size())
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(sc)
		v = _v(sc, 1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in (entries if height > 0 else entries.slice(-6)):
		_text(v, Tx.t("turn %d: %s") % [int(e[0]), Tx.the(str(e[2]))], 13, {"good": GOOD, "bad": BAD, "order": GOLD}.get(e[1], DIM))

func _timeline(box: Control, op: Dictionary) -> void:
	var t := Timeline.new()
	t.start = int(op["start"])
	t.now = campaign.world.turn
	t.due = int(op["due"]) if op["stage"] != "assault" else t.now - int(op["assault_turns"])
	t.assault = op["stage"] == "assault"
	for e in op.get("log", []):
		if e[1] in ["good", "bad", "order"]:
			if not t.marks.has(int(e[0])):
				t.marks[int(e[0])] = []
			t.marks[int(e[0])].append(e[1])
	t.custom_minimum_size = Vector2(280, 34)
	t.tooltip_text = Tx.t("Weeks of the operation. Red: struck or beaten off, green: success, yellow: an order.")
	box.add_child(t)

class Timeline extends Control:
	## Weeks of the operation: preparation, the day of the attack, the assault, with marks for what happened.
	var start := 0
	var now := 0
	var due := 0
	var assault := false
	var marks := {}

	func _draw() -> void:
		var f := get_theme_default_font()
		var last := maxi(now, due) + 2
		var n := maxi(5, last - start + 1)
		var cw := size.x / n
		for i in n:
			var t := start + i
			var r := Rect2(i * cw + 1, 0, cw - 2, 18)
			var col := Look.PEN if t < due else Look.RED
			draw_rect(r, Color(col, 0.55) if t < now else (col if t == now else Color(col, 0.20)))
			if t == now:
				draw_rect(r, Look.INK, false, 1.5)
			var x := r.position.x + 8
			for m in marks.get(t, []):
				var c: Color = {"good": Color(0.6, 0.95, 0.45), "bad": Color(1.0, 0.45, 0.35), "order": Color(1.0, 0.85, 0.4)}[m]
				draw_circle(Vector2(x, 9), 4.5, Color.BLACK)
				draw_circle(Vector2(x, 9), 3.5, c)
				x += 10
			if t == due:
				draw_string(f, Vector2(r.position.x, 31), Tx.t("the attack"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.12, 0.08))
			elif t == now:
				draw_string(f, Vector2(r.position.x, 31), Tx.t("now"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Look.INK)
			elif i == 0:
				draw_string(f, Vector2(r.position.x, 31), Tx.t("start"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Look.FAINT)

class Reasons extends Control:
	## For and against: a short bar to the right or to the left of the middle for every factor.
	var rows := []

	func _draw() -> void:
		var f := get_theme_default_font()
		var mid := size.x * 0.78
		for i in rows.size():
			var y := i * 19.0
			var x := float(rows[i][1])
			var parts: PackedStringArray = str(rows[i][0]).split(": ")
			var label := Tx.t(parts[0]) + ((": " + Tx.t(parts[1]).to_lower()) if parts.size() > 1 else "")
			var len := clampf(absf(x) / 0.5, 0.03, 1.0) * size.x * 0.2
			draw_rect(Rect2(mid if x > 0 else mid - len, y + 5, len, 9), Look.GREEN if x > 0 else Look.RED)
			draw_line(Vector2(mid, y + 1), Vector2(mid, y + 18), Color(Look.INK, 0.4), 1.0)
			draw_string(f, Vector2(0, y + 14), label, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.57, 13, Look.INK)

class WeatherStrip extends Control:
	const COLORS := {"clear": Color(0.95, 0.80, 0.35), "overcast": Color(0.62, 0.65, 0.68), "rain": Color(0.40, 0.58, 0.80), "mud": Color(0.60, 0.44, 0.27),
		"fog": Color(0.75, 0.77, 0.76), "snow": Color(0.90, 0.94, 0.98), "frost": Color(0.60, 0.84, 0.95), "storm": Color(0.52, 0.42, 0.72)}
	var now := "clear"
	var ahead := []
	var kinds := {}

	func _draw() -> void:
		var f := get_theme_default_font()
		var n := ahead.size() + 1
		var cw := size.x / n
		for i in n:
			var k: String = now if i == 0 else ahead[i - 1]["kind"]
			var sure: float = 1.0 if i == 0 else float(ahead[i - 1]["sure"])
			var r := Rect2(i * cw + 1, 0, cw - 2, size.y)
			draw_rect(r, Look.SHEET)
			draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), Color(COLORS[k], sure))
			_icon(k, Vector2(r.position.x + 14, 25), Color(COLORS[k].darkened(0.35), 0.5 + 0.5 * sure))
			draw_string(f, Vector2(r.position.x + 27, 21), Tx.t("now") if i == 0 else Tx.t("+%d wk") % i, HORIZONTAL_ALIGNMENT_LEFT, cw - 30, 12, Look.FAINT)
			draw_string(f, Vector2(r.position.x + 26, 34), Tx.t(kinds[k]["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Look.INK, 0.6 + 0.4 * sure))

	func _icon(k: String, p: Vector2, c: Color) -> void:
		match k:
			"clear":
				draw_circle(p, 5, c)
				for i in 8:
					var d := Vector2.from_angle(TAU * i / 8)
					draw_line(p + d * 7, p + d * 10, c, 1.5)
			"fog", "mud":
				for i in 4:
					draw_line(p + Vector2(-9, -6 + i * 4), p + Vector2(9 - (i % 2) * 4, -6 + i * 4), c, 2.0)
			"frost":
				for i in 6:
					draw_line(p, p + Vector2.from_angle(TAU * i / 6) * 9, c, 1.5)
			_:
				draw_circle(p + Vector2(-4, -2), 4, c)
				draw_circle(p + Vector2(4, -3), 5, c)
				draw_rect(Rect2(p + Vector2(-7, -2), Vector2(15, 4)), c)
				if k == "rain":
					for i in 3:
						draw_line(p + Vector2(-5 + i * 5, 4), p + Vector2(-7 + i * 5, 10), c, 1.5)
				elif k == "snow":
					for i in 3:
						draw_circle(p + Vector2(-5 + i * 5, 7), 1.5, c)
				elif k == "storm":
					draw_polyline(PackedVector2Array([p + Vector2(1, 3), p + Vector2(-2, 7), p + Vector2(2, 7), p + Vector2(-1, 12)]), c, 1.8)

class Sketch extends Control:
	## A staff map: the regions around the target, trenches, the gathering force, the depot and the arrows.
	var world = null
	var sim = null
	var geo := {}
	var target := ""
	var staging := ""
	var depot := ""
	var decoy := ""
	var armies := []
	var unknown := false
	var _at := Vector2.ZERO
	var _k := 1.0

	func _init() -> void:
		clip_contents = true

	func _px(m: Vector2) -> Vector2:
		return size * 0.5 + Vector2(m.x - _at.x, _at.y - m.y) * _k

	func _m(id: String) -> Vector2:
		## Where the region lies on the Mercator map, on the target's side of the date line.
		var p = world.regions[id].get("lonlat", [0, 0])
		var mid = world.regions[target].get("lonlat", [0, 0])
		return MapView.place(float(mid[0]) + wrapf(float(p[0]) - float(mid[0]), -180.0, 180.0), float(p[1]))

	func _c(id: String) -> Vector2:
		return _px(_m(id))

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.74, 0.80, 0.80))
		var key := [target, staging] + ([depot] if depot != "" else []) + ([decoy] if decoy != "" else [])
		for a in armies:
			if world.armies.has(a):
				key.append(world.armies[a]["region"])
		if not world.regions.has(target) or not world.regions.has(staging):
			return           # a report from an older save whose staging area was lost
		var box := Rect2()
		for i in key.size():
			var v := _m(key[i])
			box = Rect2(v, Vector2.ZERO) if i == 0 else box.expand(v)
		box = box.grow(maxf(1.0, 0.12 * maxf(box.size.x, box.size.y)))
		_k = minf(size.x / box.size.x, size.y / box.size.y)
		_at = box.get_center()
		var f := get_theme_default_font()
		_land()
		if not unknown:
			_arrow(_c(staging), _c(target), Color(0.72, 0.12, 0.08), 9.0)
			# Trenches in front of the target: a toothed line for every level.
			var dir := (_c(staging) - _c(target)).normalized()
			var side := Vector2(-dir.y, dir.x)
			for lv in sim.dug(target):
				var line := PackedVector2Array()
				for i in 13:
					line.append(_c(target) + dir * (20.0 + lv * 6.0) + side * (i - 6) * 5.0 + dir * (3.0 if i % 2 == 0 else 0.0))
				draw_polyline(line, Color(0.1, 0.08, 0.05), 1.8, true)
		if decoy != "":
			_dash(_c(staging), _c(decoy), Color(0.50, 0.32, 0.10))
		var from := {}
		for a in armies:
			if world.armies.has(a):
				from[world.armies[a]["region"]] = true
		for id in from:
			if id != staging and id != target:
				_arrow(_c(id), _c(staging) if not (target in world.regions[id]["neighbors"]) else _c(target), Color(0.16, 0.28, 0.52), 4.0)
			draw_rect(Rect2(_c(id) - Vector2(9, 6), Vector2(18, 12)), Color(0.16, 0.28, 0.52))
			draw_line(_c(id) - Vector2(9, 6), _c(id) + Vector2(9, 6), Color(0.97, 0.93, 0.84), 1.0)
			draw_line(_c(id) + Vector2(-9, 6), _c(id) + Vector2(9, -6), Color(0.97, 0.93, 0.84), 1.0)
		if from.is_empty():
			draw_arc(_c(staging), 16, 0, TAU, 28, Color(0.72, 0.12, 0.08), 2.5, true)
		if depot != "" and depot != staging:
			_dash(_c(depot), _c(staging), Color(0.25, 0.38, 0.22))
			var d := _c(depot)
			draw_colored_polygon(PackedVector2Array([d + Vector2(-9, 7), d + Vector2(-9, -2), d + Vector2(0, -9), d + Vector2(9, -2), d + Vector2(9, 7)]), Color(0.25, 0.38, 0.22))
			_name(f, depot, 22)
		var below: bool = _c(staging).y >= _c(target).y
		_name(f, staging, 24 if below else -14)
		if unknown:
			draw_string_outline(f, _c(staging) + Vector2(20, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 5, Color(0.97, 0.93, 0.84))
			draw_string(f, _c(staging) + Vector2(20, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.72, 0.12, 0.08))
		else:
			_name(f, target, -14 if below else 24)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.40, 0.27), false, 2.0)

	func _land() -> void:
		## The regions in their owners' colours, pale as on a printed map, their borders, and the target in red.
		if geo.is_empty():
			return
		var lod: Dictionary = geo["lods"][0 if _k >= 14.0 else mini(1, geo["lods"].size() - 1)]
		var view := Rect2(_at - size * 0.5 / _k, size / _k)
		var red := Color(0.72, 0.12, 0.08)
		for turn in [-360.0, 0.0, 360.0]:           # the same land again beyond the date line
			var here := Rect2(view.position - Vector2(turn, 0), view.size)
			var ids: Array = lod["boxes"].keys().filter(func(id): return world.regions.has(id) and here.intersects(lod["boxes"][id]))
			if ids.is_empty():
				continue
			draw_set_transform_matrix(Transform2D(Vector2(_k, 0), Vector2(0, -_k), _px(Vector2(turn, 0))))
			for id in ids:
				var col := Color(str(world.factions.get(world.regions[id]["owner"], {}).get("color", "#9b9b8b"))).lerp(Color(0.90, 0.85, 0.72), 0.62)
				draw_mesh(lod["meshes"][id], null, Transform2D.IDENTITY, col.lightened(0.22) if id == target and not unknown else col)
			for id in ids:
				if lod["coast"].has(id) and not lod["coast"][id].is_empty():
					draw_multiline(lod["coast"][id], Color(0, 0, 0, 0.45), 1.0 / _k)
				for n in world.regions[id]["neighbors"]:
					var e: String = id + "|" + n
					if lod["edges"].has(e) and not lod["edges"][e].is_empty():
						draw_multiline(lod["edges"][e], Color(0, 0, 0, 0.6 if world.regions[id]["owner"] != world.regions[n]["owner"] else 0.3), (1.8 if world.regions[id]["owner"] != world.regions[n]["owner"] else 1.0) / _k)
			if target in ids and not unknown:
				if lod["coast"].has(target) and not lod["coast"][target].is_empty():
					draw_multiline(lod["coast"][target], red, 2.5 / _k)
				for n in world.regions[target]["neighbors"]:
					var e: String = target + "|" + n if target < n else n + "|" + target
					if lod["edges"].has(e) and not lod["edges"][e].is_empty():
						draw_multiline(lod["edges"][e], red, 2.5 / _k)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	func _name(f: Font, id: String, dy: float) -> void:
		var s := str(world.regions[id]["name"])
		var wd := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var p := _c(id) + Vector2(-wd * 0.5, dy)
		p.x = clampf(p.x, 4.0, maxf(4.0, size.x - wd - 4.0))
		p.y = clampf(p.y, 14.0, size.y - 6.0)
		draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.97, 0.93, 0.84, 0.9))
		draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Look.INK)

	func _arrow(a: Vector2, b: Vector2, col: Color, w: float) -> void:
		if a.distance_to(b) < 4.0:
			return
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		var e := b - d * w * 1.6
		draw_colored_polygon(PackedVector2Array([a + n * w * 0.7, e + n * w * 0.35, e + n * w, b, e - n * w, e - n * w * 0.35, a - n * w * 0.7]), Color(col, 0.85))

	func _dash(a: Vector2, b: Vector2, col: Color) -> void:
		draw_dashed_line(a, b, col, 2.5, 8.0, true, true)
