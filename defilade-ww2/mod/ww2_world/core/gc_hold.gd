extends RefCounted
## A battle that waits. The player saves in the middle of it (Defilade: Esc > SAVE GAME), leaves, and loads it another day from Defilade's own
## list. That save keeps the field; what the campaign knows of the battle is kept here, one file for every battle that has begun:
## user://gc_campaign/held/<mission>.held, a head and then a line for every few seconds of the battle: who came to the field, who gave
## himself up, the purse, the targets, the officers' plan. A save is older than the moment the player left, so the state is looked up by the
## clock of the battle. The lines are only ever added: a game that falls in the middle of a battle costs the last few seconds.
## Whoever loads an earlier moment fights on from there, and the clock runs through the same minutes again: that is another run. Every line has
## the number of its run, and of the runs that were there at the moment of the save the one counts whose units are those of the save.
## The mission has a name of its own for every attempt, so an old save can never be taken for the battle that is fought now.

const VERSION := 2
const MARKS := ["ww2_t", "gc_t"]        # how the names of our missions begin (gc_bridge.gd)
const EXT := ".held"
const EVERY := 10.0             # seconds of the battle between two lines
const PACKS := 20               # so many missions stay on the disk besides those of the waiting battles: a save of a decided battle opens too
const SOON := 0.06              # a line of this much after the save is still the same moment: a save may round its clock
const MOMENT := 0.3            # and one of this much before it: the first frame after the loading has passed already

static func fresh_name(name: String, now: int) -> String:
	## The name of the mission for this attempt: ww2_t3_DE-05 -> ww2_t3_DE-05_xqz4k1.
	return base_name(name) + "_x" + String.num_int64(now, 36)

static func base_name(name: String) -> String:
	var at := name.rfind("_x")
	return name.left(at) if at > 0 and not name.substr(at + 2).contains("_") else name

static func ours(name: String) -> bool:
	return MARKS.any(func(m): return name.begins_with(m))

static func _path(dir: String, name: String) -> String:
	return dir.path_join(name + EXT)

# ------------------------------------------------------------------ writing

static func begin(dir: String, world, battle: Dictionary, order: Dictionary, mission: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(_path(dir, str(order["name"])), FileAccess.WRITE)
	if f == null:
		return false
	f.store_line(_line(-1.0, {"version": VERSION, "seed": int(world.seed), "turn": int(battle["turn"]), "region": str(battle["region"]),
		"sortie": str(battle.get("sortie", "")), "order": order, "mission": mission}))
	return true

static func note(dir: String, name: String, t: float, state: Dictionary, run := 1) -> bool:
	## One more line. Only for a battle that has begun: a decided one is not brought back by a late line.
	if not FileAccess.file_exists(_path(dir, name)):
		return false
	var f := FileAccess.open(_path(dir, name), FileAccess.READ_WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_line(_line(t, state, run))
	return true

static func field(units: Array) -> Dictionary:
	## Who stands on the field, for the choice between two runs: {unit id: [side and kind, men, machines]}.
	var out := {}
	for u in units:
		var men = u.get("men")
		var hulls = u.get("hulls")
		out[int(u.get("id"))] = [int(u.get("side")) * 100 + int(u.get("kind")), men.size() if men is Array else 0,
			hulls.filter(func(h): return not (h is Dictionary) or float(h.get("hp", 1.0)) > 0.0).size() if hulls is Array else 0]
	return out

static func _line(t: float, what: Dictionary, run := 0) -> String:
	## The clock, the run, the length, the thing itself: a line that was cut off is known by its length.
	var data := Marshalls.variant_to_base64(what)
	return "%.2f %d %d %s" % [t, run, data.length(), data]

static func drop(dir: String, name: String) -> void:
	if FileAccess.file_exists(_path(dir, name)):
		DirAccess.remove_absolute(_path(dir, name))

# ------------------------------------------------------------------ reading

static func read(dir: String, name: String, t := INF, now := {}) -> Dictionary:
	## {version, seed, turn, region, sortie, order, mission, "runs", "t", "state"}: the battle as it stood at `t` or the last time before it. {} when
	## there is none. With "state" == {} the battle had only just begun. now: field() of the save. Of several runs that were there at `t` it
	## tells whose save it is; where it does not, the run counts that has a line of that very moment (the player saves while the clock stands),
	## and then the latest.
	var f := FileAccess.open(_path(dir, name), FileAccess.READ) if FileAccess.file_exists(_path(dir, name)) else null
	var head := _head(f) if f != null else {}
	if head.is_empty():
		return {}
	var runs := {}                  # number -> [the last line up to t, the first one after it, the clock of the last one of all]
	while not f.eof_reached():
		var l := _parts(f.get_line())
		if l.is_empty():
			continue
		var r: Array = runs.get_or_add(l[1], [[], [], 0.0])
		if l[0] <= t + SOON:
			r[0] = l
		elif r[1].is_empty():
			r[1] = l
		r[2] = l[0]
	var numbers := runs.keys()
	numbers.sort()
	numbers.reverse()
	head["runs"] = numbers[0] if not numbers.is_empty() else 0
	head["t"] = 0.0
	head["state"] = {}
	var least := INF
	for k in numbers:
		var r: Array = runs[k]
		if r[0].is_empty():
			continue
		var there: bool = is_inf(t) or r[2] >= t - EVERY - 2.0
		var off: float = _strays(now, r[0], r[1]) + (0.0 if is_inf(t) or t - r[0][0] <= MOMENT else 0.5) if there else 1e9 + t - r[0][0]
		if off < least:
			least = off
			head["t"] = r[0][0]
			head["state"] = Marshalls.base64_to_variant(r[0][2])
	return head

static func _strays(now: Dictionary, line: Array, next: Array) -> int:
	## How many men and machines speak against the save being of this run: who fell before the save does not stand on it, and who stands in the run
	## after it had not fallen yet.
	if now.is_empty():
		return 0
	var a: Dictionary = Marshalls.base64_to_variant(line[2]).get("field", {})
	var b: Dictionary = Marshalls.base64_to_variant(next[2]).get("field", {}) if not next.is_empty() else {}
	if not now.keys().any(func(id): return a.has(id) and a[id][0] == now[id][0]):
		return 0                    # the save counts its units anew
	var n := 0
	for id in now:
		var u: Array = now[id]
		if a.has(id):
			n += maxi(0, u[1] - a[id][1]) + maxi(0, u[2] - a[id][2]) if a[id][0] == u[0] else u[1] + u[2]
		elif not b.is_empty() and not b.has(id):
			n += u[1] + u[2]        # came to this field, but not in this run
		if b.has(id) and b[id][0] == u[0]:
			n += maxi(0, b[id][1] - u[1]) + maxi(0, b[id][2] - u[2])
	for id in a:
		if not now.has(id):
			n += a[id][1] + a[id][2]
	return n

static func _head(f: FileAccess) -> Dictionary:
	var first := _parts(f.get_line())
	var head = Marshalls.base64_to_variant(first[2]) if not first.is_empty() else null
	return head if head is Dictionary and int(head.get("version", 0)) == VERSION else {}

static func _parts(line: String) -> Array:
	## [clock, run, data], [] for a line that was cut off.
	var p := line.split(" ")
	return [float(p[0]), int(p[1]), p[3]] if p.size() == 4 and p[2].is_valid_int() and p[3].length() == int(p[2]) else []

static func waits_for(world, held: Dictionary) -> Dictionary:
	## The battle on the map this one belongs to, or {} when it has been decided already or belongs to another campaign.
	if held.is_empty() or int(held["seed"]) != int(world.seed):
		return {}
	for b in world.pending_battles:
		if int(b["turn"]) == int(held["turn"]) and str(b["region"]) == str(held["region"]) and str(b.get("sortie", "")) == str(held["sortie"]):
			return b
	return {}

static func names(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(EXT)).map(func(f): return f.trim_suffix(EXT)) if DirAccess.dir_exists_absolute(dir) else []

static func sweep(dir: String, world) -> Array:
	## Throws away what nobody waits for any more. Returns the names of those that stay.
	var out := []
	for n in names(dir):
		var f := FileAccess.open(_path(dir, n), FileAccess.READ)
		var head := _head(f) if f != null else {}
		f = null                # Windows does not let go of a file that is open
		if waits_for(world, head).is_empty():
			drop(dir, n)
		else:
			out.append(n)
	return out

static func packs_to_keep(dir: String, held: Array) -> Array:
	## The mission files that stay, the oldest first.
	var all := Array(DirAccess.get_files_at(dir)).filter(func(f): return ours(f) and f.ends_with(".zip"))
	all.sort_custom(func(a, b): return FileAccess.get_modified_time(dir.path_join(a)) < FileAccess.get_modified_time(dir.path_join(b)))
	var late := all.slice(-PACKS)
	return all.filter(func(f): return f in late or f.trim_suffix(".zip") in held)

# ------------------------------------------------------------------ the men

static func same_units(roster: Dictionary, units: Array) -> bool:
	## Does the loaded field count its units as the saved one did? A number that means another kind of unit now, or mostly unknown numbers, say no.
	var known := 0
	for u in units:
		var x: Dictionary = roster.get(int(u["id"]), {})
		if x.is_empty():
			continue
		if int(x["side"]) != int(u["side"]) or int(x["kind"]) != int(u["kind"]):
			return false
		known += 1
	return units.is_empty() or roster.is_empty() or known * 2 >= units.size()

static func recount(roster: Dictionary, units: Array) -> Dictionary:
	## The roster when the numbers are new: whoever was there and is not on the field now has fallen; he stays on it under a number nobody has.
	var gone := {}
	for x in roster.values():
		var k := [int(x["side"]), int(x["kind"])]
		var n: Array = gone.get_or_add(k, [0, 0])
		n[0] += int(x["men"])
		n[1] += int(x["hulls"])
	for u in units:
		var n: Array = gone.get([int(u["side"]), int(u["kind"])], [0, 0])
		n[0] -= int(u["men"])
		n[1] -= int(u["hulls"])
	var out := {}
	for k in gone:
		if gone[k][0] > 0 or gone[k][1] > 0:
			# A crewman dead in a machine that still stands is no machine lost (gc_mission.gd, gear()): he counts as a man of no machine.
			var crew: bool = gone[k][1] <= 0 and roster.values().any(func(x): return int(x["side"]) == k[0] and int(x["kind"]) == k[1] and int(x["hulls"]) > 0)
			out[-1 - out.size()] = {"side": k[0], "kind": 0 if crew else k[1], "who": {}, "men": maxi(0, gone[k][0]), "hulls": maxi(0, gone[k][1])}
	return out
