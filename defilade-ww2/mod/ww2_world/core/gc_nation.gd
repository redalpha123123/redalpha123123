extends RefCounted
## Countries as states: economy posture, debt, stability, war support, governments and generals.
## Follows docs/design/world2026-MODEL.md (a deliberately small take on Millennium Dawn): four numbers per
## country (supply, debt, stability, war support) and one switch (economy posture).
##
## Everything here is active only for factions that carry country data ("base_supply" etc., merged from
## data/world2026/world2026.json). The old two-bloc scenario keeps the region-based economy of gc_sim.
##
## State per faction (in world.factions[f], saved with the world):
##   base_supply, base_manpower   income at the starting posture, whole country, fully supplied
##   posture, posture0            "peace" | "mobilised" | "war"; posture0 = the one base_supply was measured in
##   posture_since                turn of the last change (changes at most every POSTURE_LOCK turns)
##   stability, war_support       0..100
##   debt                         % of GDP
##   leader                       {"name": ..., "title": ...}; replaced by a caretaker when the government falls
##   generals                     [{id, name, level, trait, wins, army}]
## State per region: base_supply / base_manpower = its share of its country's income (by industry / population).

const Tx := preload("gc_text.gd")
const Lang := preload("gc_lang.gd")
const Politics := preload("gc_politics.gd")
const Difficulty := preload("gc_difficulty.gd")
const Words := preload("gc_staff_words.gd")
const POSTURE := {
	"peace": {"supply": 1.0, "stability": 0.5, "stability_cap": 70.0, "debt": -0.02},
	"mobilised": {"supply": 1.5, "stability": 0.0, "stability_cap": 100.0, "debt": 0.05},
	"war": {"supply": 2.0, "stability": -0.5, "stability_floor": 40.0, "debt": 0.15},
}
const POSTURE_LOCK := 8
const OCCUPIED_YIELD := 0.5        # foreign land yields half of what it gave its own country
const CUT_OFF_YIELD := 0.3
const UNREST_YIELD := 0.2
const BATTLE_NEWS_CAP := 2.0      # our deviation from MODEL.md: per turn, not per battle
const WAR_SUPPORT_RECOVERY := 0.5
const AUTOCRAT_LOSS := 0.5         # our addition: authoritarian regimes lose war support at half the rate
const COLLAPSE_STABILITY := 25.0
const SUE_FOR_PEACE := 15.0
const ACCEPT_PEACE := 50.0         # an enemy with war support at or above this refuses a peace offer
const PEACE_OFFER_EVERY := 4
const ELECTION_TURNS := 208
const DEMOCRACIES := ["full_democracy", "flawed_democracy", "hybrid"]
const AID_MAX := 0.20              # MODEL.md: an ally may give up to 20% of its supply a turn
const AID_LEVELS := [0.0, 0.06, 0.12, 0.20]
const AID_MANPOWER := 4.0          # our addition: each 4 supply of aid also bring a man (training, volunteers)
const MEN := 10.0                  # men of the map in one manpower of the country data
const AID_DEFAULT := 0.06          # AI donors; tuned so Western aid to Ukraine starts near half its own supply
const GENERAL_STEP := 0.03         # +3% power per level
const TRAIT_BONUS := 0.10
const WINS_PER_LEVEL := 3
const MAX_LEVEL := 5
const GENERAL_LOST := 0.25
## Invented generals for armies without a real one, with their Russian spelling; some countries have names of their own.
const FICTIONAL := {"Adler": "Адлер", "Costa": "Коста", "Dumitru": "Думитру", "Eriksen": "Эриксен", "Fischer": "Фишер", "Gallo": "Галло",
	"Horvat": "Хорват", "Jansen": "Янсен", "Kowalski": "Ковальский", "Laurent": "Лоран", "Moreau": "Моро", "Novak": "Новак", "Quinn": "Куинн",
	"Rossi": "Росси", "Taylor": "Тейлор", "Urban": "Урбан", "Varga": "Варга", "Weber": "Вебер", "Yilmaz": "Йылмаз", "Zielinski": "Зелиньский",
	"Haddad": "Хаддад", "Mansour": "Мансур", "Karimi": "Карими", "Levi": "Леви", "Aziz": "Азиз",
	"Khalil": "Халиль", "Saleh": "Салех", "Rahman": "Рахман", "Farouk": "Фарук", "Demir": "Демир", "Kaya": "Кая", "Aydin": "Айдын", "Arslan": "Арслан",
	"Hosseini": "Хосейни", "Moradi": "Моради", "Rezaei": "Резаи", "Cohen": "Коэн", "Barak": "Барак", "Mizrahi": "Мизрахи",
	"Baranov": "Баранов", "Ivanov": "Иванов", "Orlov": "Орлов", "Petrov": "Петров", "Sokolov": "Соколов", "Volkov": "Волков", "Zaitsev": "Зайцев",
	"Bondar": "Бондарь", "Kravchuk": "Кравчук", "Lysenko": "Лысенко", "Melnyk": "Мельник", "Moroz": "Мороз", "Savchenko": "Савченко", "Tkachenko": "Ткаченко"}
const ARAB := ["Haddad", "Mansour", "Aziz", "Khalil", "Saleh", "Rahman", "Farouk"]
const OWN_NAMES := {"TUR": ["Yilmaz", "Demir", "Kaya", "Aydin", "Arslan"], "AZE": ["Yilmaz", "Demir", "Kaya", "Aydin", "Arslan"],
	"IRN": ["Karimi", "Hosseini", "Moradi", "Rezaei"], "ISR": ["Levi", "Cohen", "Barak", "Mizrahi"],
	"PSE": ARAB, "LBN": ARAB, "SYR": ARAB, "JOR": ARAB, "IRQ": ARAB, "SAU": ARAB, "EGY": ARAB, "LBY": ARAB, "TUN": ARAB, "DZA": ARAB, "MAR": ARAB,
	"RUS": ["Baranov", "Ivanov", "Orlov", "Petrov", "Sokolov", "Volkov", "Zaitsev"],
	"BLR": ["Baranov", "Ivanov", "Orlov", "Kravchuk", "Moroz"],
	"UKR": ["Bondar", "Kravchuk", "Lysenko", "Melnyk", "Moroz", "Savchenko", "Tkachenko"]}

var w = null

func _init(world) -> void:
	w = world

func active(f: String) -> bool:
	return w.factions.has(f) and w.factions[f].has("base_supply")

# ------------------------------------------------------------------ setup from data

func load_data(data: Dictionary) -> int:
	## Applies world2026.json: per-country game numbers, leaders, alliances, commanders. Returns countries set.
	var countries: Dictionary = data.get("countries", {})
	var pacts := {}
	for a in data.get("alliances", {}):
		if bool(data["alliances"][a].get("defence_pact", false)):
			pacts[a] = true
	var n := 0
	for id in countries:
		if not w.factions.has(id) or not (countries[id] is Dictionary):
			continue
		var c: Dictionary = countries[id]
		var fd: Dictionary = w.factions[id]
		fd["info"] = c
		var g: Dictionary = c.get("game", {})
		if g.has("supply_per_turn"):
			fd["base_supply"] = _num(g["supply_per_turn"], 50.0)
			fd["base_manpower"] = _num(g.get("manpower_per_turn"), 5.0) * MEN
			fd["posture"] = str(g.get("posture", "peace"))
			fd["posture0"] = fd["posture"]
			fd["posture_since"] = -POSTURE_LOCK
			fd["stability"] = _num(g.get("stability"), 60.0)
			fd["war_support"] = _num(g.get("war_support"), 30.0)
			fd["war_support0"] = fd["war_support"]
			fd["army_units0"] = int(_num(g.get("army_units"), 0.0))
		var eco = c.get("economy", {})
		fd["debt"] = _num(eco.get("debt_pct_gdp_2025") if eco is Dictionary else null, 50.0)
		fd["leader"] = _leader_of(c)
		# Our core knows one alliance per country: the first defence pact it belongs to (NATO, CSTO...).
		var pact := ""
		for a in c.get("alliances", []):
			if pacts.has(a) and pact == "":
				pact = a
		if pact == "UNION_STATE":
			pact = "CSTO"  # Russia and Belarus are both in CSTO; one bloc in our model
		fd["alliance"] = pact
		fd["blocs"] = c.get("alliances", []).duplicate()
		n += 1
	for id in w.regions:
		if not w.regions[id].has("infra0"):
			w.regions[id]["infra0"] = int(w.regions[id].get("infra", 3))
	_spread_income()
	_load_generals(data.get("commanders", []))
	return n

static func _num(v, default: float) -> float:
	## Data fields may be null where a value is unknown.
	return float(v) if (v is float or v is int) else default

func _leader_of(c: Dictionary) -> Dictionary:
	var role: String = str(c.get("leader", "head_of_state"))
	var p = c.get(role, {})
	if not (p is Dictionary):
		return {"name": "", "title": role}
	var photo = c.get("leader_photo", null)
	return {"name": str(p.get("name_en", "")), "name_ru": str(p.get("name_ru", "")),
		"title": role.replace("_", " "), "photo": photo if photo != null else ""}

func _spread_income() -> void:
	## Each region carries its share of its country's income: supply by industry, manpower by population.
	var ind := {}
	var pop := {}
	for id in w.regions:
		var c: String = w.regions[id].get("core", "")
		ind[c] = float(ind.get(c, 0.0)) + float(w.regions[id]["industry"])
		pop[c] = float(pop.get(c, 0.0)) + float(w.regions[id]["population"])
	for id in w.regions:
		var r: Dictionary = w.regions[id]
		var c: String = r.get("core", "")
		if not active(c):
			continue
		var fd: Dictionary = w.factions[c]
		r["base_supply"] = fd["base_supply"] * float(r["industry"]) / maxf(1.0, ind[c])
		r["base_manpower"] = fd["base_manpower"] * float(r["population"]) / maxf(1.0, pop[c])

func _load_generals(list: Array) -> void:
	for f in w.factions:
		if not w.factions[f].has("generals"):
			w.factions[f]["generals"] = []
	for cmd in list:
		var f: String = str(cmd.get("country", ""))
		if not w.factions.has(f):
			continue
		var g: Dictionary = cmd.get("game", {})
		w.factions[f]["generals"].append({"id": "%s-G%d" % [f, w.factions[f]["generals"].size() + 1],
			"name": str(cmd.get("name_en", "")), "name_ru": str(cmd.get("name_ru", "")),
			"post": str(cmd.get("post_ru", "")), "photo": cmd.get("photo", "") if cmd.get("photo") != null else "",
			"level": int(_num(g.get("level"), 2.0)), "trait": str(g.get("trait", "line")) if g.get("trait") != null else "line", "wins": 0, "army": ""})

# ------------------------------------------------------------------ economy

func posture_mult(f: String) -> float:
	var fd: Dictionary = w.factions[f]
	return float(POSTURE[fd["posture"]]["supply"]) / float(POSTURE[fd.get("posture0", fd["posture"])]["supply"])

func stability_mult(f: String) -> float:
	return 0.7 + 0.6 * float(w.factions[f]["stability"]) / 100.0

func debt_mult(f: String) -> float:
	var d: float = float(w.factions[f].get("debt", 0.0))
	return 0.75 if d > 150.0 else (0.9 if d > 100.0 else 1.0)

func income(f: String) -> Dictionary:
	var s := 0.0
	var m := 0.0
	for id in w.regions_of(f):
		var r: Dictionary = w.regions[id]
		var k := 1.0 if r["supplied"] else CUT_OFF_YIELD
		if int(r.get("unrest", 0)) > 0:
			k *= UNREST_YIELD
		if r.get("core", "") != f:
			k *= OCCUPIED_YIELD
		var ks := k * infra_mult(r)
		s += float(r.get("base_supply", 0.0)) * ks
		m += float(r.get("base_manpower", 0.0)) * k
	s *= posture_mult(f) * stability_mult(f) * debt_mult(f) * float(w.factions[f].get("bonus_supply", 1.0))
	m *= float(w.factions[f].get("bonus_manpower", 1.0)) * Politics.mult(w.factions[f], "men")
	s *= Politics.mult(w.factions[f], "works")
	# Call-up policy on top of the data (scenario "manpower_rate": Ukraine's general mobilisation, Russia's contracts).
	m *= float(w.factions[f].get("manpower_rate", 1.0))
	var level := Difficulty.income(w, f)
	return {"supply": s * level, "manpower": m * level}

# ------------------------------------------------------------------ infrastructure

const INFRA_MAX := 5
const INFRA_COST := 120.0          # supply per level reached (level 4 costs 480)
const INFRA_EVERY := 8             # turns between two builds in one region
const AI_INFRA_EVERY := 8          # AI countries at peace build once in this many turns
const AI_INFRA_RESERVE := 1500.0   # ... if their supply stock stays above this after the build

static func infra_mult(r: Dictionary) -> float:
	## Regional output against the start: roads and rail move goods (level 3 = x1.0 when it started at 3).
	var lv := float(r.get("infra", 3))
	var lv0 := float(r.get("infra0", lv))
	return (0.7 + 0.1 * lv) / (0.7 + 0.1 * lv0)

func infra_cost(region: String) -> float:
	return roundf(INFRA_COST * (int(w.regions[region].get("infra", 3)) + 1) * w.span(region) / 5.0) * 5.0

func can_build(f: String, region: String) -> Dictionary:
	if not w.regions.has(region) or w.regions[region]["owner"] != f:
		return {"ok": false, "text": Tx.t("Not your region")}
	var r: Dictionary = w.regions[region]
	if int(r.get("infra", 3)) >= INFRA_MAX:
		return {"ok": false, "text": Tx.t("Infrastructure is at its best")}
	var left: int = int(r.get("built_turn", -99)) + INFRA_EVERY - w.turn
	if left > 0:
		return {"ok": false, "text": Tx.one(Tx.t("Works under way: %d turns") % left)}
	if float(w.factions[f]["stock"]["supply"]) < infra_cost(region):
		return {"ok": false, "text": Tx.t("Needs %.0f supply") % infra_cost(region)}
	return {"ok": true, "text": Tx.t("Build roads and rail: %.0f supply") % infra_cost(region)}

func build_infra(f: String, region: String) -> Dictionary:
	var c := can_build(f, region)
	if not c["ok"]:
		return c
	var r: Dictionary = w.regions[region]
	w.factions[f]["stock"]["supply"] = float(w.factions[f]["stock"]["supply"]) - infra_cost(region)
	r["infra"] = int(r.get("infra", 3)) + 1
	r["built_turn"] = w.turn
	w.note("infra", Tx.t("%s improves infrastructure in %s to %d") % [_n(f), r["name"], int(r["infra"])], {"faction": f, "region": region})
	return {"ok": true, "text": Tx.t("Infrastructure in %s: %d") % [r["name"], int(r["infra"])]}

func ai_build(f: String) -> void:
	## Peacetime AI: one project every AI_INFRA_EVERY turns in its most productive under-built home region.
	if not active(f) or not w.enemies_of(f).is_empty() or w.turn % AI_INFRA_EVERY != 0:
		return
	var best := ""
	var score := -1.0
	for id in w.regions_of(f):
		var r: Dictionary = w.regions[id]
		if r.get("core", "") != f or int(r.get("infra", 3)) >= INFRA_MAX:
			continue
		var sc := float(r["industry"]) / float(int(r.get("infra", 3)))
		if sc > score:
			score = sc
			best = id
	if best != "" and float(w.factions[f]["stock"]["supply"]) - infra_cost(best) >= AI_INFRA_RESERVE:
		build_infra(f, best)

func on_war_damage(region: String) -> void:
	## Fighting over a region wrecks bridges and rail: -1 level when it changes hands.
	var r: Dictionary = w.regions[region]
	r["infra"] = maxi(1, int(r.get("infra", 3)) - 1)

func set_posture(f: String, p: String) -> bool:
	## The player's or the AI's economy switch. Locked for POSTURE_LOCK turns after a change.
	if not active(f) or not POSTURE.has(p):
		return false
	var fd: Dictionary = w.factions[f]
	if fd["posture"] == p or w.turn - int(fd["posture_since"]) < POSTURE_LOCK:
		return false
	fd["posture"] = p
	fd["posture_since"] = w.turn
	w.note("posture", Tx.t("%s switches its economy to %s") % [_n(f), Tx.t(p)], {"faction": f, "posture": p})
	return true

# ------------------------------------------------------------------ allied aid (supply)

func aid_targets(donor: String) -> Array:
	## Countries at war that this donor backs: it shares a bloc in their "aid_from", is itself at peace,
	## and is not allied with any of their enemies.
	var out := []
	var dd: Dictionary = w.factions.get(donor, {})
	if not active(donor):
		return out
	var busy: Array = w.enemies_of(donor)
	var states: Array = busy.filter(func(e): return str(w.factions[e].get("movement", "")) == "")
	for f in w.factions:
		if f == donor or not w.factions[f]["alive"] or w.enemies_of(f).is_empty():
			continue
		# A rising at home stops the help; an ally the player deals with sends half (gc_allies).
		if not (states if w.factions[f].get("allies", {}).has(donor) else busy).is_empty():
			continue
		var backs := false
		for b in w.factions[f].get("aid_from", []):
			if dd.get("blocs", []).has(b):
				backs = true
		if not backs:
			continue
		var friend_of_enemy := false
		for e in w.enemies_of(f):
			if w.allied(donor, e):
				friend_of_enemy = true
		if not friend_of_enemy:
			out.append(f)
	return out

func aid_share(donor: String) -> float:
	return clampf(float(w.factions[donor].get("aid_share", AID_DEFAULT)), 0.0, AID_MAX)

func set_aid_share(donor: String, share: float) -> void:
	w.factions[donor]["aid_share"] = clampf(share, 0.0, AID_MAX)

func cycle_aid(donor: String) -> float:
	var cur := aid_share(donor)
	var nxt: float = AID_LEVELS[0]
	for i in AID_LEVELS.size():
		if absf(AID_LEVELS[i] - cur) < 0.001:
			nxt = AID_LEVELS[(i + 1) % AID_LEVELS.size()]
	set_aid_share(donor, nxt)
	return nxt

func aid_flows(supply_income: Dictionary) -> Dictionary:
	## supply_income: faction -> this turn's supply income. Returns faction -> change (donors negative).
	var out := {}
	for d in supply_income:
		var targets := aid_targets(d)
		var give := float(supply_income[d]) * aid_share(d)
		if targets.is_empty() or give <= 0.0:
			continue
		out[d] = float(out.get(d, 0.0)) - give
		for t in targets:
			out[t] = float(out.get(t, 0.0)) + give / targets.size()
	return out

func aid_received(f: String) -> float:
	return float(w.factions[f].get("aid_last", 0.0))

func can_change_posture(f: String) -> bool:
	return active(f) and w.turn - int(w.factions[f]["posture_since"]) >= POSTURE_LOCK

# ------------------------------------------------------------------ politics hooks (called by gc_sim)

func on_battle(b: Dictionary) -> void:
	var loser: String = b["defender"] if b["winner"] == b["attacker"] else b["attacker"]
	# Battle news moves war support at most BATTLE_NEWS_CAP per turn (weekly turns see many battles).
	_news(b["winner"], 1.0)
	_news(loser, -1.0)
	for side in [b["attackers"], b["defenders"]]:
		for id in side:
			if w.armies.has(id) and w.armies[id]["faction"] == b["winner"]:
				_general_win(w.armies[id])

func on_capture(region: String, old_owner: String, new_owner: String) -> void:
	if old_owner == "":
		return
	var capital: bool = w.factions.has(old_owner) and w.factions[old_owner]["capital"] == region
	# Losing one's own homeland hurts (-3, capital -15); losing occupied foreign land only -1.
	var home: bool = w.regions[region].get("core", "") == old_owner
	_support(old_owner, -15.0 if capital else (-3.0 if home else -1.0) * minf(1.0, w.size(region) * (1.5 if w.hub(region) else 0.8) if w.regions[region].has("area") else 1.0))
	on_war_damage(region)

func on_army_destroyed(a: Dictionary) -> void:
	var gid: String = a.get("general", "")
	if gid == "" or not w.factions.has(a["faction"]):
		return
	var pool: Array = w.factions[a["faction"]].get("generals", [])
	for g in pool:
		if g["id"] == gid:
			g["army"] = ""
			if w.rng.randf() < GENERAL_LOST:
				pool.erase(g)
				w.note("general", Tx.t("%s general %s is lost with his army") % [_n(a["faction"]), g["name"]], {"faction": a["faction"]})
			return

func _news(f: String, d: float) -> void:
	if active(f):
		w.factions[f]["news"] = float(w.factions[f].get("news", 0.0)) + d

func _support(f: String, d: float) -> void:
	if active(f):
		if d < 0.0 and str(w.factions[f].get("info", {}).get("government", {}).get("regime", "")) == "authoritarian":
			d *= AUTOCRAT_LOSS   # controlled press: bad news reaches people slower
		if d < 0.0:
			d *= Politics.mult(w.factions[f], "grief")
		w.factions[f]["war_support"] = clampf(float(w.factions[f]["war_support"]) + d, 0.0, 100.0)

# ------------------------------------------------------------------ end of turn

func end_turn() -> void:
	for f in w.factions:
		if not w.factions[f]["alive"]:
			continue
		if active(f):
			var fd: Dictionary = w.factions[f]
			_support(f, clampf(float(fd.get("news", 0.0)), -BATTLE_NEWS_CAP, BATTLE_NEWS_CAP))
			fd["news"] = 0.0
			# People get used to a long war: support creeps back toward where it started.
			var ws0: float = float(fd.get("war_support0", fd["war_support"]))
			if float(fd["war_support"]) < ws0:
				_support(f, WAR_SUPPORT_RECOVERY)
			_drift(f)
			_crises(f)
		assign_generals(f)

func _drift(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	var p: Dictionary = POSTURE[fd["posture"]]
	var s: float = float(fd["stability"]) + float(p["stability"])
	if p.has("stability_cap") and float(p["stability"]) > 0.0:
		s = minf(s, maxf(float(fd["stability"]), float(p["stability_cap"])))
	if p.has("stability_floor"):
		s = maxf(s, minf(float(fd["stability"]), float(p["stability_floor"])))
	fd["stability"] = clampf(s, 0.0, 100.0)
	fd["debt"] = maxf(0.0, float(fd["debt"]) + float(p["debt"]))

func _crises(f: String) -> void:
	var fd: Dictionary = w.factions[f]
	if float(fd["stability"]) < COLLAPSE_STABILITY and fd.get("staff", {}).get("ending", "x") == "":
		fd["staff"]["riots"] = true       # the General Staff puts the riots down and answers for them (gc_staff)
		fd["stability"] = 40.0
	elif float(fd["stability"]) < COLLAPSE_STABILITY and fd.get("giant", {}).get("fate", "x") in ["", "stood"]:
		fd["giant"]["riots"] = true       # a blow to the giant, its end comes otherwise (gc_giant)
		fd["stability"] = 40.0
	elif float(fd["stability"]) < COLLAPSE_STABILITY:
		fd["leader"] = {"name": "New government", "name_ru": "Новое правительство", "title": "caretaker", "photo": ""}
		fd["stability"] = 40.0
		fd["falls"] = int(fd.get("falls", 0)) + 1
		w.note("government", Tx.t("The government of %s falls") % _n(f), {"faction": f})
	var foes: Array = w.enemies_of(f)
	if not foes.is_empty() and float(fd["war_support"]) < SUE_FOR_PEACE and int(fd.get("peace_offer", -99)) + PEACE_OFFER_EVERY <= w.turn:
		# Peace takes two: each enemy accepts unless its own people still back the war.
		fd["peace_offer"] = w.turn
		for e in foes:
			if fd.get("giant", {}).get("fate", "x") in ["", "stood"] and not w.factions[e].get("ai", true):
				fd["giant"]["sues"] = true        # gc_giant tells what comes of it
			elif not active(e) or float(w.factions[e]["war_support"]) < ACCEPT_PEACE:
				w.make_peace(f, e)
				w.note("peace", Tx.t("%s sues for peace; %s accepts") % [_n(f), _n(e)], {"faction": f, "with": e})
			else:
				w.note("peace", Tx.t("%s offers peace; %s refuses") % [_n(f), _n(e)], {"faction": f, "with": e})
		if w.enemies_of(f).is_empty():
			fd["war_support"] = 30.0
	var regime: String = str(fd.get("info", {}).get("government", {}).get("regime", ""))
	if regime in DEMOCRACIES and w.turn > 0 and w.turn % ELECTION_TURNS == 0 and foes.is_empty():
		if float(fd["stability"]) < 40.0:
			fd["leader"] = {"name": "Opposition leader", "name_ru": "Лидер оппозиции", "title": "elected", "photo": ""}
			fd["stability"] = 55.0
			w.note("election", Tx.t("Elections in %s: the ruling party loses") % _n(f), {"faction": f})
		else:
			w.note("election", Tx.t("Elections in %s: the ruling party stays") % _n(f), {"faction": f})

# ------------------------------------------------------------------ generals

func assign_generals(f: String) -> void:
	## Every army gets a general: free real ones first (best level to the biggest army), then fictional ones.
	var pool: Array = w.factions[f].get("generals", [])
	var by_id := {}
	for g in pool:
		by_id[g["id"]] = g
		if g["army"] != "" and (not w.armies.has(g["army"]) or w.armies[g["army"]].get("general", "") != g["id"]):
			g["army"] = ""
	var armies: Array = w.armies_of(f)
	armies.sort_custom(func(a, b): return w.army_power(a) > w.army_power(b))
	for a in armies:
		if by_id.has(a.get("general", "")) and by_id[a["general"]]["army"] == a["id"]:
			continue
		var best = null
		for g in pool:
			if g["army"] == "" and (best == null or int(g["level"]) > int(best["level"])):
				best = g
		if best == null:
			best = _fictional(f)
			pool.append(best)
		best["army"] = a["id"]
		a["general"] = best["id"]
	w.factions[f]["generals"] = pool

func _fictional(f: String) -> Dictionary:
	var traits := ["assault", "line", "armor", "line", "assault"]
	var n: int = w.factions[f].get("generals", []).size() + 1
	var names: Array = OWN_NAMES.get(f, FICTIONAL.keys().slice(0, 20))
	var taken: Array = w.factions[f].get("generals", []).map(func(g): return g["name"])
	var free: Array = names.filter(func(x): return not x in taken)
	if not free.is_empty():
		names = free
	var gname: String = names[w.rng.randi() % names.size()]
	return {"id": "%s-G%d" % [f, n], "name": gname, "name_ru": FICTIONAL[gname],
		"post": "", "photo": "", "level": 1 + w.rng.randi() % 2, "trait": traits[w.rng.randi() % traits.size()],
		"wins": 0, "army": "", "fictional": true}

func general_of(a: Dictionary) -> Variant:
	var gid: String = a.get("general", "")
	if gid == "" or not w.factions.has(a["faction"]):
		return null
	for g in w.factions[a["faction"]].get("generals", []):
		if g["id"] == gid:
			return g
	return null

func general_factor(a: Dictionary, attacking: bool) -> float:
	## Multiplier on an army's battle power from its general.
	var g = general_of(a)
	if g == null:
		return 1.0
	var k := 1.0 + GENERAL_STEP * int(g["level"])
	match str(g["trait"]):
		"assault":
			if attacking:
				k += TRAIT_BONUS
		"line":
			if not attacking:
				k += TRAIT_BONUS
		"armor":
			var tanks := 0.0
			var total := 0.0
			for u in a["units"]:
				var p: float = float(w.units[u]["power"]) * int(a["units"][u])
				total += p
				if u == "tank" or u == "ifv":
					tanks += p
			k += TRAIT_BONUS * tanks / maxf(total, 0.001)
		"air":
			k += TRAIT_BONUS * 0.5
	return k

func staff_bonus(f: String) -> float:
	## Organisation recovery bonus for the whole country when one of its generals is a staff officer.
	for g in w.factions.get(f, {}).get("generals", []):
		if str(g["trait"]) == "staff" and g["army"] != "":
			return 0.05
	return 0.0

func _general_win(a: Dictionary) -> void:
	var g = general_of(a)
	if g == null:
		return
	g["wins"] = int(g["wins"]) + 1
	if int(g["wins"]) % WINS_PER_LEVEL == 0 and int(g["level"]) < MAX_LEVEL:
		g["level"] = int(g["level"]) + 1
		w.note("general", Words.pick("%s: генерал %s повышен после успешных боёв", "%s: general %s has been promoted after successful battles") % [_n(a["faction"]), Lang.person(g)], {"faction": a["faction"]})

func _n(f: String) -> String:
	return str(w.factions.get(f, {}).get("name", f))
