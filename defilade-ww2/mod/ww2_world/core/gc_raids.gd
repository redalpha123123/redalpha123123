extends RefCounted
## Raids with one task: take out an outpost, silence a battery, burn tanks where they stand, wreck an airfield. They are sorties like the raid on a
## camp (gc_sortie.gd) and are fought on the same mission (gc_mission.raid_mission) with another prize in the middle of it.
## The prize is a target of gc_targets.gd: the referee in the battle (gc_target_watch.gd) says whether it fell, also when the party did not come back.
## The guns and tanks on the field are the army's own, and every one that burns there stands for Machines.SCALE of them, as in a battle.

const Tx := preload("gc_text.gd")
const Words := preload("gc_staff_words.gd")
const Airfields := preload("gc_airfields.gd")
const Machines := preload("gc_machines.gd")
const Effects := preload("gc_target_effects.gd")
const Finish := preload("gc_finish.gd")
const State := preload("gc_battle_state.gd")

## party: squads of ours; prize: the target of gc_targets.gd; zone, r: where it lies; arm: the machine that has to be there; reserve: squads that come after five minutes
const SPECS := {
	"outpost": {"party": 5, "prize": "outpost", "zone": "OUTPOST", "r": 35, "reserve": ["rifles"]},
	"battery": {"party": 6, "prize": "battery", "zone": "GUN POSITIONS", "r": 50, "arm": "artillery", "unit": "artillery", "group": "THEIR BATTERY", "reserve": ["rifles", "rifles"]},
	"tanks": {"party": 6, "prize": "park", "zone": "TANK PARK", "r": 45, "arm": "tank", "unit": "tanks", "group": "THEIR TANKS", "reserve": ["rifles", "rifles"]},
	"airfield": {"party": 6, "prize": "airfield", "zone": "AIRFIELD", "r": 60, "reserve": ["rifles", "rifles"]}}
const MOST := 2                 # guns or tanks on the field; a squad of guns has two of them (State.PER_SQUAD)
const KILLERS := 3              # anti-tank squads in a party that hunts tanks: their crews sleep beside them and will fight
const FULL := 1.5               # a raid for one target hits it harder than a team on the side of a battle does
const TITLES := {"outpost": ["ВЗЯТЬ ПОСТ", "OUTPOST"], "battery": ["ПОДАВИТЬ БАТАРЕЮ", "BATTERY"], "tanks": ["ОХОТА НА ТАНКИ", "TANK HUNT"], "airfield": ["РЕЙД НА АЭРОДРОМ", "AIRFIELD RAID"]}
const ORDERS := {"outpost": "Take out the outpost, then straight back. Their reserve is minutes away.",
	"battery": "Get in among the guns and silence them, then straight back. Their reserve is minutes away.",
	"tanks": "Burn the tanks where they stand, then straight back. Their reserve is minutes away.",
	"airfield": "Get onto the airfield and wreck it, then straight back. Their reserve is minutes away."}
const NOTES := {"outpost": "Their outpost. Take it out and come home.", "battery": "Their guns. Silence them and come home.",
	"tanks": "Their tanks. Burn them and come home.", "airfield": "Their airfield. Wreck it and come home."}
const COVER := "The mortar waits for your order: put its fire on them, go in while they keep their heads down."

static func has(kind) -> bool:
	return SPECS.has(str(kind))

static func missing(w, sim, f: String, kind: String, region: String) -> String:
	## Why there is nothing to hit in this region, "" when there is.
	var here: Array = w.armies_in(region).filter(func(a): return w.at_war(f, a["faction"]))
	if kind == "airfield":
		if not w.factions.has(str(w.regions[region]["owner"])) or not w.at_war(f, str(w.regions[region]["owner"])):
			return Tx.t("This is not enemy land")
		if not Airfields.here(w, region):
			return Words.pick("Здесь нет аэродрома", "There is no airfield here")
		if Airfields.out(w, region):
			return Words.pick("Аэродром уже не работает", "The airfield is out of action already")
		return ""
	if here.is_empty():
		return Tx.t("There are no enemy troops in this region")
	var arm := str(SPECS[kind].get("arm", ""))
	if arm != "" and sim.machines.count(here.map(func(a): return a["id"]), arm) < int(Machines.SCALE[arm]):
		return Words.pick("У войск противника здесь нет танков", "The enemy troops here have no tanks") if arm == "tank" else Words.pick("У войск противника здесь нет орудий", "The enemy troops here have no guns")
	return ""

static func order(bridge, b: Dictionary) -> Dictionary:
	## The part of the order that differs from a raid on a camp (gc_bridge.sortie_order).
	var kind := str(b["sortie"])
	var s: Dictionary = SPECS[kind]
	var guards: Array = bridge._party(b["defenders"], 2, {}).filter(func(u): return u != "mortar")
	while guards.size() < 2:
		guards.append("mg" if not "mg" in guards else "rifles")        # an airfield without an army next to it has guards of its own
	if kind in ["outpost", "airfield"] and not "mg" in guards:
		guards[-1] = "mg"
	var prize := []
	if s.has("arm"):
		var there: int = b["defenders"].reduce(func(n, id): return n + (int(Machines.of(bridge.w.armies[id]).get(s["arm"], 0)) if bridge.w.armies.has(id) else 0), 0)
		for i in maxi(1, clampi(Machines.to_field(s["arm"], there), 1, MOST) / int(State.PER_SQUAD.get(s["arm"], 1))):
			prize.append(s["unit"])
		guards = guards.slice(0, 1 if kind == "tanks" else 2)
	return {"aim": kind, "enemy": guards, "prize": prize, "late": s["reserve"].duplicate(), "airfield": Airfields.named(bridge.w, b["region"]) if kind == "airfield" else ""}

static func mission(m: Dictionary, order: Dictionary) -> Dictionary:
	## The raid on a camp with this prize in the camp. `m` changes its names before the field is turned.
	var kind := str(order["aim"])
	var s: Dictionary = SPECS[kind]
	var place: String = s["zone"]
	var job := "RAID THE " + place
	m = _renamed(_renamed(m, "CAMP", place), "RAID THE CAMP", job)
	m["names"][place]["r"] = s["r"]
	for g in m["groups"]:
		if g["name"] == "GUARDS" and not s.has("group"):
			g["target"] = s["prize"]
			g["dug"] = 1
	if s.has("group") and not order.get("prize", []).is_empty():
		m["groups"].append({"name": s["group"], "side": "ENEMY", "units": order["prize"], "at": place, "order": {"do": "HOLD", "place": place}, "target": s["prize"]})
		m["objectives"][0]["groups"].append(s["group"])         # else the raid is won with the last guard, and the guns still stand
	for t in m["triggers"]:
		for x in t["then"]:
			if x.has("radio") and t["name"] == "THE ORDER":
				x["radio"] = ORDERS[kind]
			elif x.has("radio") and t["name"] == "OUR MORTAR IS READY":
				x["radio"] = COVER
	for x in m["briefing"]:
		if x.has("note"):
			x["note"] = NOTES[kind]
	return m

static func _renamed(x, from: String, to: String):
	if x is Dictionary:
		var out := {}
		for k in x:
			out[to if k is String and k == from else k] = _renamed(x[k], from, to)
		return out
	if x is Array:
		return x.map(func(v): return _renamed(v, from, to))
	return to if x is String and x == from else x

static func over(mission: Dictionary, units: Array, fallen: bool) -> bool:
	## The target has fallen and most of those who are left are back at the meeting point: the raid is over, whoever still sits in a hole there.
	if not fallen or not mission["names"].has("HOME"):
		return false
	var home: Dictionary = mission["names"]["HOME"]
	var men := [0, 0]
	for u in units:
		if int(u["side"]) == 0 and int(u["men"]) > 0 and not int(u["kind"]) in Finish.GUNS and u.get("pos") is Vector2:
			men[0] += int(u["men"])
			men[1] += int(u["men"]) if Vector2(home["zone"][0], home["zone"][1]).distance_to(u["pos"]) <= float(home["r"]) + 10.0 else 0
	return men[0] > 0 and men[1] * 2 >= men[0]

static func hit(b: Dictionary) -> bool:
	## Did they get what they came for? The referee knows; without a battle in Defilade the winner has it.
	var seen: Array = b.get("result", {}).get("targets", [])
	return seen.any(func(x): return x["state"] == "done") if not seen.is_empty() else b["winner"] == b["attacker"]

static func reward(w, sim, b: Dictionary, k: float) -> Array:
	## What the fallen target changes on the map; k: 1 for the player, less for a commander. Returns the lines for the card.
	return Effects.apply(w, sim, b, b["attacker"], [{"kind": SPECS[str(b["sortie"])]["prize"], "state": "done"}], k * FULL)

static func burnt(sim, b: Dictionary, k: float) -> Array:
	## The guns and tanks lost there are missing from their army, also when only one of two burnt and the raid failed.
	var arm := str(SPECS[str(b["sortie"])].get("arm", ""))
	if arm == "":
		return []
	var n := int(b["defender_machines_lost"].get(arm, 0)) if b.has("defender_machines_lost") else (maxi(1, int(round(MOST * k))) if hit(b) else 0)
	if arm == "artillery" and b.has("defender_machines_lost") and hit(b):
		n = maxi(n, b.get("order", {}).get("prize", []).size() * int(State.PER_SQUAD[arm]))       # a gun whose crew is dead still stands; the party blows it up
	var gone: int = sim.machines.write_off(b["defenders"], arm, n * int(Machines.SCALE[arm]), false)
	if gone <= 0:
		return []
	return [(Words.pick("Сожжено танков: %d", "Tanks burnt: %d") if arm == "tank" else Words.pick("Уничтожено орудий: %d", "Guns destroyed: %d")) % gone]
