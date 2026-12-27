extends RefCounted
## What the strategic map does to the troops on the Defilade battlefield, and what the battle gives back.
## The one place where supply (and later politics) reaches the played battle; gc_bridge builds the order from it.
##   condition(world, army_ids, faction) -> {sup, squads, armour, guns, dug}
##   lines(condition) -> short texts for the player before the battle
##   trophies(world, battle) -> the winner refills its stores from what the enemy left behind
## Politics adds its b_squads, b_armour, b_guns to the shares below: more than a full force is possible.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Politics := preload("gc_politics.gd")
const ENOUGH := preload("gc_logistics.gd").ENOUGH      # stores from which nothing is missing
const SQUADS_MIN := 0.6     # share of the squads an army without stores can still field
const FUEL_MIN := 0.2       # below this no vehicle moves
const AMMO := 0.12           # stores an ordinary battle shoots away; one fought in Defilade by its length, up to 0.2
const TROPHY := 0.3         # stores won with a destroyed enemy of equal size

const Machines := preload("gc_machines.gd")                 # LIMIT: what one side can bring to one battle, men and machines
const PER_SQUAD := {"tank": 1, "ifv": 1, "artillery": 2}    # machines in one squad of Defilade (units.json "hulls")

const SQUAD := Machines.SQUAD                               # men in one squad of Defilade

static func men_of(w, army_ids: Array, kind: String) -> int:
	## Men of one arm: the army's foot (Machines.men_of) shared out by its establishment. The crews belong to the machines and are not counted.
	var n := 0.0
	for id in army_ids:
		if w.armies.has(id):
			var a: Dictionary = w.armies[id]
			var all := 0.0
			for k in SQUAD:
				all += float(a["units"].get(k, 0)) * float(w.units[k]["men"])
			if all > 0.0:
				n += float(Machines.men_of(a)) * float(a["units"].get(kind, 0)) * float(w.units[kind]["men"]) / all
	return int(floor(n + 0.001))

static func limits(cond: Dictionary, share := 1.0) -> Dictionary:
	## The most one side can put on the field: {men, tank, ifv, artillery}; the battle around it is Machines.SCALE times bigger. An army without stores, or a badly prepared attack, sends less;
	## a country that called up its reserves or put its works on war production can send somewhat more than Machines.LIMIT.
	var out := {"men": int(round(Machines.to_field("people", int(Machines.LIMIT["people"])) * clampf(share * float(cond.get("squads", 1.0)), 0.0, 1.5)))}
	for k in PER_SQUAD:
		out[k] = int(round(Machines.to_field(k, int(Machines.LIMIT[k])) * clampf(share, 0.0, 1.0) * share_of(cond, k)))
	return out

static func available(w, army_ids: Array) -> Dictionary:
	## Whole squads and machines the armies on the spot can put on the field: {rifles: squads ..., tank: machines ...}.
	var out := {}
	for k in SQUAD:
		var n := men_of(w, army_ids, k) / Machines.men_in(k)
		if n > 0:
			out[k] = n
	for k in PER_SQUAD:
		var n := 0
		for id in army_ids:
			if w.armies.has(id):
				n += int(Machines.of(w.armies[id]).get(k, 0))
		if n > 0:
			out[k] = Machines.to_field(k, n)
	return out

static func in_battle(w, army_ids: Array, who: Dictionary) -> Dictionary:
	## Those on the field stand for the whole battle: {people, tank, ifv, artillery} of the map, never more than the armies have.
	var out := {"people": men_in(who) * int(Machines.SCALE["people"])}
	for k in PER_SQUAD:
		var n := 0
		for id in army_ids:
			if w.armies.has(id):
				n += int(Machines.of(w.armies[id]).get(k, 0))
		if int(who.get(k, 0)) > 0:
			out[k] = mini(n, int(who[k]) * int(Machines.SCALE[k]))
	return out

static func thin(factor: float) -> float:
	## Share of the defenders who stand where the player strikes: he picks the place, they have the whole front to hold. The better the
	## operation is prepared (gc_offensive factor, 0.8 to 1.5), the fewer. Before this a staff estimate of 97% led to a field with as many
	## men as ours and twice the armour, dug in.
	return clampf(1.1 - 0.45 * factor, 0.5, 0.8)

static func part_of(have: Dictionary, most: Dictionary, share: float) -> Dictionary:
	## The limit for a side that sends only a part of those it could send.
	if share >= 1.0:
		return most
	var out := {"men": int(ceil(mini(men_in(have), int(most["men"])) * share))}
	for k in PER_SQUAD:
		out[k] = int(ceil(mini(int(have.get(k, 0)), int(most[k])) * share))
	return out

static func force(have: Dictionary, most: Dictionary, wish = null, on_foot := false) -> Dictionary:
	## Who goes: the player's wish where there is one, else the army's own mix; never more than there is or than the limit allows.
	var out := {}
	var room := int(most["men"])
	if wish == null:
		var total := 0
		for k in SQUAD:
			total += int(have.get(k, 0)) * int(SQUAD[k])
		var part := minf(1.0, float(room) / maxf(1.0, total))
		wish = {}
		for k in SQUAD:
			wish[k] = int(ceil(int(have.get(k, 0)) * part)) if k != "rifles" else int(have.get(k, 0))
		for k in PER_SQUAD:
			wish[k] = int(most[k])
	for k in ["mg", "at", "recon", "mortar", "rifles"]:       # the rifles fill what is left
		var n := clampi(int(wish.get(k, 0)), 0, mini(int(have.get(k, 0)), room / int(SQUAD[k])))
		if n > 0:
			out[k] = n
			room -= n * int(SQUAD[k])
	for k in PER_SQUAD:
		var n := 0 if on_foot else clampi(int(wish.get(k, 0)), 0, mini(int(have.get(k, 0)), int(most[k])))
		n -= n % int(PER_SQUAD[k])
		if n > 0:
			out[k] = n
	return out

static func men_in(who: Dictionary) -> int:
	var n := 0
	for k in SQUAD:
		n += int(who.get(k, 0)) * int(SQUAD[k])
	return n

static func condition(w, army_ids: Array, faction: String) -> Dictionary:
	var sup := 0.0
	var total := 0.0
	for id in army_ids:
		if w.armies.has(id):
			var a: Dictionary = w.armies[id]
			var men := maxf(0.05, float(a["strength"]))
			sup += float(a.get("sup", 1.0)) * men
			total += men
	sup = sup / total if total > 0.0 else 1.0
	var full := clampf(sup / ENOUGH, 0.0, 1.0)
	var fd: Dictionary = w.factions.get(faction, {})
	var out := {"sup": sup,
		"squads": clampf(SQUADS_MIN + (1.0 - SQUADS_MIN) * full + Politics.sum(fd, "b_squads"), 0.4, 1.25),
		"armour": clampf((sup - FUEL_MIN) / (ENOUGH - FUEL_MIN) + (Politics.sum(fd, "b_armour") if sup > FUEL_MIN else 0.0), 0.0, 1.4),
		"guns": clampf(full + Politics.sum(fd, "b_guns"), 0.0, 1.4),
		"politics": {"b_squads": Politics.sum(fd, "b_squads"), "b_armour": Politics.sum(fd, "b_armour"), "b_guns": Politics.sum(fd, "b_guns")},
		"dug": 2 if sup >= 0.4 else 1}
	return out

static func share_of(cond: Dictionary, unit: String) -> float:
	if unit in ["tank", "ifv"]:
		return float(cond.get("armour", 1.0))
	if unit in ["artillery", "mortar"]:
		return float(cond.get("guns", 1.0))
	return 1.0

## What the government's decisions feel like on the field: [less ru, more ru, less en, more en].
const FELT := {
	"b_squads": ["отделений меньше", "отделений больше", "fewer squads", "more squads"],
	"b_armour": ["танков меньше", "танков больше", "fewer tanks", "more tanks"],
	"b_guns": ["артиллерия стреляет реже", "артиллерия стреляет чаще", "the artillery fires less often", "the artillery fires more often"]}

static func lines(cond: Dictionary, ours: bool) -> Array:
	var out := []
	var sup := float(cond["sup"])
	if ours:
		var said := []
		for k in cond.get("politics", {}):
			if absf(float(cond["politics"][k])) >= 0.01:
				said.append(Words.pick(FELT[k][0], FELT[k][2]) if float(cond["politics"][k]) < 0.0 else Words.pick(FELT[k][1], FELT[k][3]))
		if not said.is_empty():
			out.append(Tx.t("Politics") + ": " + ", ".join(said))
	if sup >= ENOUGH:
		return out
	out.append(Words.pick("Наши войска сидят на голодном пайке" if ours else "Врагу не хватает припасов", "Our troops are on short rations" if ours else "The enemy is short of supplies"))
	if float(cond["squads"]) < 0.95:
		out.append(Tx.t("fewer squads take the field"))
	if float(cond["armour"]) <= 0.01:
		out.append(Tx.t("no fuel: the armour stays behind"))
	elif float(cond["armour"]) < 0.9:
		out.append(Tx.t("fuel for a part of the armour only"))
	if float(cond["guns"]) < 0.8:
		out.append(Tx.t("few shells: less artillery and mortars"))
	return out

static func shoot(w, ids: Array, seconds := -1.0) -> void:
	## A battle eats the armies' own stores; the next battle feels it (condition), convoys bring them back (gc_logistics.feed).
	var used := AMMO if seconds < 0.0 else 0.06 + 0.14 * clampf(seconds / 480.0, 0.0, 1.0)
	for id in ids:
		if w.armies.has(id):
			w.armies[id]["sup"] = maxf(0.0, float(w.armies[id].get("sup", 1.0)) - used)

static func trophies(w, b: Dictionary) -> float:
	## The bigger the enemy's loss, the more is left on the field.
	var won_attack: bool = b["winner"] == b["attacker"]
	var loss := clampf(float(b.get("defender_loss" if won_attack else "attacker_loss", 0.0)), 0.0, 1.0)
	var gain := TROPHY * loss
	for id in b["attackers"] if won_attack else b["defenders"]:
		if w.armies.has(id):
			w.armies[id]["sup"] = minf(1.0, float(w.armies[id].get("sup", 1.0)) + gain)
	return gain
