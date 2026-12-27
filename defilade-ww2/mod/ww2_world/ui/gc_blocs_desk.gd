extends "gc_offensive_menu.gd"
## Blocs and diplomacy: the player's side of core/gc_diplomacy.gd, and the aim of the campaign (core/gc_outcome.gd).
##   left    the blocs with their leaders and members, the neutral countries, who is at war with whom, the truces
##   right   one country: what it thinks of us, war, peace, agents; or our own place in the world and what the government can do at home
## open_aim() and open_verdict() are the cards of the beginning and the end; aim_line() is what the side panel says in between.

const VERDICTS := {
	"victory": ["Victory", "Every great power that fought against us has fallen, and the homeland is in the hands of our side. The war is won."],
	"stood": ["The country has come through", "The homeland is ours, and we stand on the better side of the peace."],
	"peace": ["A war without a winner", "At the end of 1947 the homeland is ours, but the great powers that fought against us still stand. The war ends where the armies are."],
	"lost": ["A bitter end", "At the end of 1947 the homeland is not in the hands of our side. Others decide about its future."],
	"defeat": ["Defeat", "Our country has fallen. Its government has surrendered, and the victors set the terms."]}
const NEUTRAL_VICTORY := ["The country has come through", "The great war has passed our country by or has been beaten off. At the end of 1947 the homeland is whole. That was the aim, and it has been reached."]

## What the agents of 1939 are sent to do; the names in gc_ops are still those of a later time. What is not named here is not offered.
const AGENTS := {"sabotage": "Sabotage", "disinfo": "Spread rumours and propaganda", "unmarked": "Stir up a border region", "arm_rebels": "Arm the insurgents"}

var target := ""                 # the country the right side speaks of, "" for our own
var _sure := ""                  # the step that waits for a second click

func _d():
	return campaign.sim.diplomacy

func start(at := "") -> void:
	target = at if at != player and campaign.world.factions.has(at) else ""
	resized.connect(_build)
	_build()

func _build() -> void:
	if campaign == null or size.y < 100.0:
		return
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_plate = _panel(self, PLATE, EDGE, 16)
	var s := (size - Vector2(40, 40)).min(Vector2(1420, 880)).max(Vector2(640, 420))
	_plate.size = s
	_plate.custom_minimum_size = s
	_plate.position = ((size - s) * 0.5).floor()
	var box := _v(_plate, 8)
	var head := _h(box, 8)
	_text(head, "BLOCS AND DIPLOMACY", 22, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "✕", _close)
	var o: Dictionary = campaign.sim.outcome.words(player)
	_text(box, _says if _says != "" else "Our aim: %s. %s" % [str(o["title"]).to_lower(), o["now"]], 15, BLUE if _says != "" else PALE)
	var cols := _h(box, 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in 2:
		_body = VBoxContainer.new()
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.size_flags_stretch_ratio = [1.55, 1.0][side]
		cols.add_child(_body)
		tab = "blocs" if side == 0 else "talk:" + target
		var list := _list()
		if side == 0:
			var al: String = campaign.world.alliance_of(player)
			var all: Array = _d().blocs()
			for b in all.filter(func(x): return x["id"] == al):
				_bloc(list, b)
			_wars(list)
			for b in all.filter(func(x): return x["id"] != al):
				_bloc(list, b)
			_neutrals(list)
		elif target != "":
			_talk(list)
		else:
			_ourselves(list)

func _choose(f: String) -> void:
	target = f if f != player else ""
	_says = ""
	_sure = ""
	_build()

func _names(box: Control, list: Array, head := "") -> void:
	## Countries to click on, in the ink of what they are to us.
	var w = campaign.world
	var row := _flow(box)
	for f in list:
		var ink: Color = BLUE if f == player else (BAD if w.at_war(player, f) else (GOOD if w.allied(player, f) else PALE))
		var b := _button(row, _country(f) + (", leader" if f == head else ""), func(): _choose(f), ink)
		b.custom_minimum_size.y = 24
		b.add_theme_font_size_override("font_size", 13)
		if f == target or (target == "" and f == player):
			b.add_theme_stylebox_override("normal", Look.box(Look.SHEET, Look.RED, 5, 8))

func _step(box: Control, key: String, words: String, chk: Dictionary, act: Callable, col := PALE) -> void:
	## A step that cannot be taken back: the button, what it would mean, and a second click to be sure.
	if _sure == key and chk["ok"]:
		_text(box, str(chk["text"]), 14, BAD)
		var row := _flow(box)
		_button(row, "Yes: %s" % (words[0].to_lower() + words.substr(1)), func():
			_sure = ""
			_do(act.call()), BAD)
		_button(row, "No", func():
			_sure = ""
			_build())
		return
	var b := _wide(box, words, func():
		_sure = key
		_build(), col)
	b.disabled = not chk["ok"]
	if str(chk["text"]) != "":
		_text(box, str(chk["text"]), 13, DIM)

# ------------------------------------------------------------------ the blocs

func _bloc(list: Control, b: Dictionary) -> void:
	var w = campaign.world
	var D = _d()
	var al: String = w.alliance_of(player)
	var ours: bool = al == b["id"]
	var v := _v(_panel(list, CARD, BLUE if ours else EDGE, 10), 4)
	var h := _h(v, 8)
	_text(h, Say.up(str(b["name"])), 17, GOLD)
	_text(h, "our bloc" if ours else ("our enemies" if b["members"].any(func(f): return w.at_war(player, f)) else ("on our side" if w.allied(player, b["leader"]) else "")), 14, BLUE if ours else (BAD if b["members"].any(func(f): return w.at_war(player, f)) else GOOD)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_names(v, b["members"], b["leader"])
	var t := "%s leads." % Say.up(D.the(b["leader"]))
	t += " At war with %s." % D.several(b["foes"], 6) if not b["foes"].is_empty() else " At war with nobody."
	for x in b["sides"]:
		t += " Fights side by side with %s." % campaign.sim.total.name_of(x)
	_text(v, t, 13, PALE)
	if ours:
		if b["members"].size() > 1 or b["leader"] != player:
			_step(v, "leave", "Leave %s" % b["name"], D.can_leave(player), func(): return D.leave(player))
		return
	var join: Dictionary = D.can_join(player, b["id"])
	if join["ok"]:
		_step(v, "join:" + b["id"], "Join %s" % b["name"], join, func(): return D.join(player, b["id"]), GOOD)
	elif al == "" or campaign.sim.total.leader(al) != player:        # a leader does not join another bloc at all
		_text(v, "We cannot join %s. %s" % [b["name"], join["text"]], 13, DIM)
	var side: Dictionary = D.can_side(player, b["id"])
	if side["ok"]:
		_step(v, "side:" + b["id"], "Fight side by side with %s" % b["name"], side, func(): return D.side_with(player, b["id"]), GOOD)

func _neutrals(list: Control) -> void:
	var w = campaign.world
	var free: Array = w.factions.keys().filter(func(f): return w.factions[f]["alive"] and w.alliance_of(f) == "" and str(w.factions[f].get("movement", "")) == "")
	free.sort_custom(func(a, b): return _country(a) < _country(b))
	var v := _v(_panel(list, CARD, EDGE, 10), 4)
	_text(v, "Countries in no bloc: %d" % free.size(), 17, GOLD)
	_names(v, free)
	var gone: Array = w.factions.keys().filter(func(f): return campaign.sim.total.state(f) == "exile")
	if not gone.is_empty():
		_text(v, "Governments in exile: %s." % _d().several(gone, 12), 13, DIM)

func _wars(list: Control) -> void:
	## Every war, side against side: a bloc is named once with those of its members who take part.
	var w = campaign.world
	var t = campaign.sim.total
	var v := _v(_panel(list, CARD, EDGE, 10), 4)
	_text(v, "Who is at war with whom", 17, GOLD)
	var fronts := {}                 # "side|side" -> [{country: true}, {country: true}]
	for k in w.wars:
		var p: PackedStringArray = str(k).split("|")
		if not (w.factions.has(p[0]) and w.factions.has(p[1])) or not (w.factions[p[0]]["alive"] and w.factions[p[1]]["alive"]):
			continue
		var a: String = w.alliance_of(p[0]) if w.alliance_of(p[0]) != "" else p[0]
		var b: String = w.alliance_of(p[1]) if w.alliance_of(p[1]) != "" else p[1]
		var turn: bool = a > b
		var f: Array = fronts.get_or_add("%s|%s" % ([b, a] if turn else [a, b]), [{}, {}])
		f[1 if turn else 0][p[0]] = true
		f[0 if turn else 1][p[1]] = true
	if fronts.is_empty():
		_text(v, "The world is at peace.", 14, PALE)
	for k in fronts:
		var ids: PackedStringArray = k.split("|")
		var said := []
		for i in 2:
			var who: Array = fronts[k][i].keys()
			who.sort_custom(func(a, b): return float(w.factions[a].get("base_supply", 0.0)) > float(w.factions[b].get("base_supply", 0.0)))
			said.append("%s (%s)" % [t.name_of(ids[i]), _d().several(who, 5)] if t.BLOCS.has(ids[i]) else _d().the(ids[i]))
		var mine: bool = fronts[k][0].has(player) or fronts[k][1].has(player)
		_text(v, "%s against %s." % [Say.up(said[0]), said[1]], 14, BAD if mine else PALE)
	var held := []
	var truce: Dictionary = w.factions[player].get("truce", {})
	for f in truce:
		if int(truce[f]) > w.turn and w.factions.has(f) and w.factions[f]["alive"]:
			held.append("%s until %s" % [_d().the(f), _d().date_of(int(truce[f]))])
	_text(v, "Our truces: %s." % ", ".join(held) if not held.is_empty() else "We are bound by no truce.", 14, PALE)

# ------------------------------------------------------------------ one country

func _talk(list: Control) -> void:
	var w = campaign.world
	var D = _d()
	var fd: Dictionary = w.factions[target]
	var war: bool = w.at_war(player, target)
	var v := _v(_panel(list, CARD, EDGE, 10), 5)
	var row := _h(v, 12)
	var l: Dictionary = fd["leader"] if fd.get("leader") is Dictionary else {}
	var file: String = Faces.leader(l, target)
	Look.photo(row, texture.call(campaign.photo_path(file)) if texture.is_valid() and file != "" else null, 104.0, -2.0).clip = true
	var t := _v(row, 2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(t, _country(target), 20, GOLD)
	if str(l.get("name", "")) not in ["", "<null>"]:
		_text(t, _gname(l) + (", " + Tx.t(str(l["title"])) if str(l.get("title", "")) not in ["", "<null>"] else ""), 14, PALE)
	_text(t, "At war with us" if war else ("On our side" if w.allied(player, target) else "At peace with us"), 14, BAD if war else GOOD)
	var al: String = w.alliance_of(target)
	_text(t, "Belongs to %s" % campaign.sim.total.name_of(al) if al != "" else "Belongs to no bloc", 13, DIM)
	if not fd["alive"]:
		_text(v, "The government is in exile. Its country will be back on the map when its homeland is free." if campaign.sim.total.state(target) == "exile" else "This country is not on the map %s." % ("yet" if campaign.sim.total.state(target) == "dormant" else "any more"), 14, DIM)
		_back(list)
		return
	if fd.has("stability"):
		_text(v, Say.pick("Страна %s. Настроение в армии и тылу: %s.", "The country is %s. Mood in the army and at home: %s.") % [Say.steady(float(fd["stability"])), Say.will(float(fd["war_support"]))], 14, PALE)
	_text(v, "Its fleet has a strength of %.0f." % campaign.sim.sea.fleet(target) if not w.factions[player]["alive"] else "%s Its fleet has a strength of %.0f, ours %.0f." % [_forces(D.power(target), D.power(player)), campaign.sim.sea.fleet(target), campaign.sim.sea.fleet(player)], 14, PALE)
	var foes: Array = w.enemies_of(target)
	_text(v, "At war with %s." % D.several(foes, 6) if not foes.is_empty() else "At war with nobody.", 14, PALE)
	v = _v(_panel(list, CARD, EDGE, 10), 5)
	if war:
		_text(v, "Peace", 17, GOLD)
		var m: Dictionary = D.peace_mood(player, target)
		if m["talk_to"] != "":
			_text(v, m["text"], 14, PALE)
			_wide(v, "Talk to %s" % D.the(m["talk_to"]), func(): _choose(m["talk_to"]))
		else:
			_bar(v, "Ready for peace", m["ready"], "would sign" if m["ok"] else ("wavers" if m["ready"] >= 0.75 else ("not yet" if m["ready"] >= 0.4 else "will not hear of it")), GOOD if m["ok"] else (GOLD if m["ready"] >= 0.6 else BAD))
			var both: bool = D.speaks_for(target).size() > 1
			_step(v, "peace:" + target, "Offer peace to %s" % (D.the(target) + (" and its bloc" if both else "")), {"ok": m["ok"], "text": m["text"] + (" Everybody would keep the land he holds." if m["ok"] else "")}, func(): return D.offer_peace(player, target), GOOD)
	else:
		_text(v, "War", 17, GOLD)
		_step(v, "war:" + target, "Declare war on %s" % D.the(target), D.can_declare(player, target), func(): return D.declare(player, target), BAD)
	if w.factions[player]["alive"] and not w.allied(player, target):       # nobody sends agents against his own friends
		_agents(list)
	_back(list)

func _forces(theirs: float, ours: float) -> String:
	return "It has hardly any troops." if theirs <= 0.05 * maxf(1.0, ours) else "Its forces are %s." % Say.strength(theirs, ours)

func _back(list: Control) -> void:
	_wide(list, "Back to our own country", func(): _choose(player))

func _agents(list: Control) -> void:
	var ops = campaign.sim.ops
	var v := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(v, "Our agents", 17, GOLD)
	var shut := {}                  # one reason for several orders is said once
	for op in AGENTS:
		if not ops.OPS.has(op):
			continue
		var chk: Dictionary = ops.can_run(player, op, target)
		if not chk["ok"]:
			shut.get_or_add(str(chk["text"]), []).append(AGENTS[op])
			continue
		_wide(v, AGENTS[op], func(): _do(ops.run(player, op, target)))
		_text(v, str(chk["text"]).trim_prefix(Tx.t(ops.OPS[op]["name"]) + ". "), 13, DIM)
	for why in shut:
		_text(v, "%s: %s." % [", ".join(shut[why]), why.trim_suffix(".")], 13, DIM)

# ------------------------------------------------------------------ our own country

func _ourselves(list: Control) -> void:
	var w = campaign.world
	var D = _d()
	var o: Dictionary = campaign.sim.outcome.words(player)
	var v := _v(_panel(list, CARD, EDGE, 10), 5)
	_text(v, o["title"], 18, GOLD)
	_text(v, o["goal"], 14, PALE)
	_text(v, o["now"], 14, BLUE)
	_text(v, o["time"], 13, DIM)
	var foes: Array = campaign.sim.outcome.wars(player)
	if not foes.is_empty():
		v = _v(_panel(list, CARD, EDGE, 10), 5)
		_text(v, "Our enemies and their forces" if w.factions[player]["alive"] else "Our enemies", 17, GOLD)
		foes.sort_custom(func(a, b): return float(w.factions[a].get("base_supply", 0.0)) > float(w.factions[b].get("base_supply", 0.0)))
		for f in foes.slice(0, 12):
			_wide(v, "%s: %s" % [_country(f), Say.strength(D.power(f), D.power(player))] if w.factions[player]["alive"] else _country(f), func(): _choose(f), BAD)
	v = _v(_panel(list, CARD, EDGE, 10), 5)
	_text(v, "At home", 17, GOLD)
	var fd: Dictionary = w.factions[player]
	if not fd["alive"]:
		_text(v, "The country is occupied, and its government can only wait abroad for the victory of its friends." if campaign.sim.total.state(player) == "exile" else ("Our state does not exist yet." if campaign.sim.total.state(player) == "dormant" else "Our state does not exist any more."), 14, DIM)
		_text(list, "Click a country on the left to see how it stands.", 14, DIM)
		return
	_bar(v, "The country", float(fd["stability"]) / 100.0, Say.steady(float(fd["stability"])), GOOD if float(fd["stability"]) >= 55.0 else (GOLD if float(fd["stability"]) >= 35.0 else BAD))
	_bar(v, "Will to fight", float(fd["war_support"]) / 100.0, Say.will(float(fd["war_support"])), GOOD if float(fd["war_support"]) >= 55.0 else (GOLD if float(fd["war_support"]) >= 35.0 else BAD))
	_wide(v, Say.pick("Поддержать дух страны", "Raise the country's spirits"), func(): _do(D.propaganda(player)))
	_text(v, "Concerts and meetings with soldiers across the country. %d supplies." % int(D.PROPAGANDA["supply"]), 13, DIM)
	_wide(v, "Raise payments and repair public transport", func(): _do(D.reforms(player)))
	_text(v, "Less discontent at home. %d supplies." % int(D.REFORMS["supply"]), 13, DIM)
	var ops = campaign.sim.ops
	var chk: Dictionary = ops.can_run(player, "suppress", player)
	var b := _wide(v, "Restore order at home", func(): _do(ops.run(player, "suppress", player)))
	b.disabled = not chk["ok"]
	_text(v, "No district of ours is in unrest." if str(chk["text"]) == Tx.t("No suitable region") else str(chk["text"]), 13, DIM)
	_text(list, "Click a country on the left to talk to it.", 14, DIM)

# ------------------------------------------------------------------ the aim and the end

static func aim_line(c, who: String) -> String:
	## Three short lines at the top of the side panel (bbcode).
	var a: Dictionary = c.sim.outcome.aim(who)
	var o: Dictionary = c.sim.outcome.words(who)
	var brown := "#" + Look.HEAD.to_html(false)
	if str(a["verdict"]) != "":
		return "[b][color=%s]%s[/color][/b]\n%s\n" % [brown, "The campaign is decided: %s" % title_of(a).to_lower(), "You may play on."]
	return "[b][color=%s]%s[/color][/b]\n%s\n%s\n" % [brown, o["title"], o["now"], "%s to the end of 1947." % Say.weeks(c.sim.outcome.weeks_left(who)) if c.sim.outcome.weeks_left(who) > 0 else o["time"]]

static func title_of(a: Dictionary) -> String:
	return NEUTRAL_VICTORY[0] if str(a["verdict"]) == "victory" and str(a["kind"]) == "endure" else VERDICTS[a["verdict"]][0]

func open_aim() -> void:
	var o: Dictionary = campaign.sim.outcome.words(player)
	var D = _d()
	var w = campaign.world
	var box := _card()
	_plate.custom_minimum_size.x = 720
	_text(box, "%s, %s" % [_country(player), D.date_of(w.turn)], 16, PALE, true)
	_text(box, o["title"], 28, GOLD, true)
	_text(box, o["goal"], 15, PALE, true)
	_text(box, o["now"], 15, BLUE, true)
	_text(box, o["time"], 14, DIM, true)
	_text(box, "If our country falls, the campaign is lost. A government that goes into exile plays on and can still win. You may also go on playing after the end.", 14, DIM, true)
	var row := _h(box, 14)
	Look.photo(row, _staff(), 128.0, -2.0).clip = true
	var says := _v(row, 5)
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(says, "The chief of staff's report", 15, GOLD)
	for x in _report():
		_text(says, x, 14, PALE)
	_wide(_foot, Tx.t("To the map"), _close, GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER

func _staff() -> Texture2D:
	return texture.call(campaign.photo_path(Faces.advisor(player))) if texture.is_valid() else null

func _report() -> Array:
	## Three sentences for this country: the land, the sea, the friends.
	var w = campaign.world
	var D = _d()
	var out := []
	var foes: Array = campaign.sim.outcome.wars(player)
	if not w.factions[player]["alive"] and campaign.sim.total.state(player) != "exile":
		return ["Our state has no land and no army now."]
	var by: String = campaign.sim.outcome.holder(player)
	if not w.factions[player]["alive"] and by != "":
		out.append("%s holds our homeland, and only its defeat can free it." % Say.up(D.the(by)))
	elif foes.is_empty():
		out.append("We are at peace. Use the time: build roads, choose a programme and keep the army ready.")
	else:
		out.append("We are at war with %s. An offensive takes several weeks to prepare, and troops without supplies do not advance." % D.several(foes, 4))
	var sea = campaign.sim.sea
	if not w.factions[player]["alive"]:
		out.append("Our government has no land and no army of its own now. The soldiers who got away fight under the flags of our friends.")
	elif sea.has_coast(player):
		var bad: Array = sea.waters(player).filter(func(x): return x["rule"] == "foe")
		out.append("Our fleet has a strength of %.0f. %s" % [sea.fleet(player), "The enemy rules these waters: %s." % ", ".join(bad.map(func(x): return x["name"])) if not bad.is_empty() else "Our convoys can sail."])
	else:
		out.append("We have no coast. Everything we need comes over land.")
	var al: String = w.alliance_of(player)
	var friends: Array = campaign.sim.total.members(al).filter(func(f): return f != player) if al != "" else []
	out.append("On our side stand %s." % D.several(friends, 6) if not friends.is_empty() else ("We belong to no bloc. Under DIPLOMACY you see who would take us in." if al == "" else "We stand alone in our bloc."))
	return out

func open_verdict(d: Dictionary, again: Callable) -> void:
	var a: Dictionary = campaign.sim.outcome.aim(player)
	var D = _d()
	var v: String = d["verdict"]
	var box := _card()
	_plate.custom_minimum_size.x = 740
	_text(box, "%s, %s" % [_country(player), D.date_of(int(d["turn"]))], 16, PALE, true)
	_text(box, title_of(a), 34, {"victory": GOLD, "stood": GOOD, "peace": BLUE}.get(v, BAD), true)
	_text(box, NEUTRAL_VICTORY[1] if v == "victory" and str(a["kind"]) == "endure" else VERDICTS[v][1], 15, PALE, true)
	_bar(box, "The homeland in the hands of our side", float(d.get("home", 0.0)), "%d%%" % roundi(100.0 * float(d.get("home", 0.0))), GOOD if float(d.get("home", 0.0)) >= 0.8 else BAD)
	for x in [["beaten", "Fallen: %s.", GOOD], ["standing", "Still standing against us: %s.", BAD], ["left", "Out of the war by a peace with us: %s.", BLUE]]:
		if not d.get(x[0], []).is_empty():
			_text(box, x[1] % D.several(d[x[0]], 8), 15, x[2])
	var w = campaign.world
	var great: Array = campaign.sim.total.GREAT.filter(func(g): return g != player and w.factions.has(g) and w.factions[g]["alive"] and w.allied(player, g))
	if not great.is_empty():
		_text(box, "At our side: %s." % D.several(great, 8), 15, PALE)
	var n := 0
	var won := 0
	for g in a["fights"]:
		n += int(a["fights"][g])
		if bool(campaign.sim.showdown.GRADES.get(g, {}).get("good", false)):
			won += int(a["fights"][g])
	if n > 0:
		_text(box, "Battles under your command: %d, won: %d." % [n, won], 14, GOOD if won * 2 >= n else PALE)
	for s in [["ours", "Our losses in the war: %s men.", BAD], ["theirs", "Losses of the countries we fought against: %s men.", GOOD]]:
		if float(d[s[0]].get("infantry", 0.0)) >= 1.0:
			_text(box, s[1] % Say.men(float(d[s[0]]["infantry"])), 14, s[2])
	_wide(_foot, Tx.t("Play on from here"), _close).alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wide(_foot, Tx.t("New campaign"), func():
		_close()
		again.call_deferred(), GOLD).alignment = HORIZONTAL_ALIGNMENT_CENTER
