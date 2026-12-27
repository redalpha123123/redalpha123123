extends RefCounted
## A battle that waits. The player saves in the middle of it (Defilade: Esc > SAVE GAME), leaves, and loads it another day from Defilade's own
## list. That save keeps the field; what the campaign knows of the battle is kept here, one file for every battle that has begun:
## user://gc_campaign/held/<mission>.held, a head and then a line for every few seconds of the battle: who came to the field, who gave
## himself up, the purse, the targets, the officers' plan. A save is older than the moment the player left, so the state is looked up by the
## clock of the battle. The lines are only ever added: a game that falls in the middle of a battle costs the last few seconds.
## The mission has a name of its own for every attempt, so an old save can never be taken for the battle that is fought now.

const VERSION := 1
const MARKS := ["ww2_t", "gc_t"]        # how the names of our missions begin (gc_bridge.gd)
const EXT := ".held"
const EVERY := 10.0             # seconds of the battle between two lines
const PACKS := 20               # so many missions stay on the disk besides those of the waiting battles: a save of a decided battle opens too
const SOON := 1.5               # the clocks of the save and of the line may differ by a tick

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

static func note(dir: String, name: String, t: float, state: Dictionary) -> bool:
	## One more line. Only for a battle that has begun: a decided one is not brought back by a late line.
	if not FileAccess.file_exists(_path(dir, name)):
		return false
	var f := FileAccess.open(_path(dir, name), FileAccess.READ_WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_line(_line(t, state))
	return true

static func _line(t: float, what: Dictionary) -> String:
	## The clock, the length, the thing itself: a line that was cut off is known by its length.
	var data := Marshalls.variant_to_base64(what)
	return "%.1f %d %s" % [t, data.length(), data]

static func drop(dir: String, name: String) -> void:
	if FileAccess.file_exists(_path(dir, name)):
		DirAccess.remove_absolute(_path(dir, name))

# ------------------------------------------------------------------ reading

static func read(dir: String, name: String, t := INF) -> Dictionary:
	## {version, seed, turn, region, sortie, order, mission, "t", "state"}: the battle as it stood at `t` or the last time before it. {} when there is
	## none. With "state" == {} the battle had only just begun. Of two lines of one second (the player loaded and fought on) the later one counts.
	var f := FileAccess.open(_path(dir, name), FileAccess.READ) if FileAccess.file_exists(_path(dir, name)) else null
	var head := _head(f) if f != null else {}
	if head.is_empty():
		return {}
	var best := ""
	var at := -1.0
	while not f.eof_reached():
		var l := _parts(f.get_line())
		if not l.is_empty() and l[0] <= t + SOON and l[0] >= at:
			best = l[1]
			at = l[0]
	head["t"] = maxf(at, 0.0)
	head["state"] = Marshalls.base64_to_variant(best) if best != "" else {}
	return head

static func _head(f: FileAccess) -> Dictionary:
	var first := _parts(f.get_line())
	var head = Marshalls.base64_to_variant(first[1]) if not first.is_empty() else null
	return head if head is Dictionary and int(head.get("version", 0)) == VERSION else {}

static func _parts(line: String) -> Array:
	## [clock, data], [] for a line that was cut off.
	var p := line.split(" ")
	return [float(p[0]), p[2]] if p.size() == 3 and p[1].is_valid_int() and p[2].length() == int(p[1]) else []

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
			out[-1 - out.size()] = {"side": k[0], "kind": k[1], "who": {}, "men": maxi(0, gone[k][0]), "hulls": maxi(0, gone[k][1])}
	return out
