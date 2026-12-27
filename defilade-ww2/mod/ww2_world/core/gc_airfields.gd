extends RefCounted
## Where the airfields are and which of them are out of action.
##   data/world1939/airfields.json   the real ones by region (tools/world/airfields.txt), each with the month it was built
##   factions[f]["airfields_out"]    {region: the turn it works again}: every airfield lost to a ground attack brings fewer air strikes back (gc_strikes.refill)
## A big town or an industrial region without a named airfield has one of its own.

const Words := preload("gc_staff_words.gd")
const WEEKS := 4                # an airfield is out for so long
const SHARE := 0.75             # what one lost airfield leaves of the new strikes
const LEAST := 0.3              # ... and all of them together
const INDUSTRY := 4.0           # industry of an average region from which there is an airfield

static var _known := {}         # data folder -> {region: [[name, since]]}

static func _all(w) -> Dictionary:
	var dir := str(w.data_dir)
	if not _known.has(dir):
		var path := dir.path_join("airfields.json")
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if dir != "" and FileAccess.file_exists(path) else null
		_known[dir] = d.get("regions", {}) if d is Dictionary else {}
	return _known[dir]

static func named(w, region: String) -> String:
	## The real airfield of the region, "" when it has none yet.
	var now := "%04d-%02d" % [int(w.year), int(w.month)]
	for x in _all(w).get(region, []):
		if str(x[1]) <= now:
			return str(x[0])
	return ""

static func here(w, region: String) -> bool:
	if not w.regions.has(region):
		return false
	var r: Dictionary = w.regions[region]
	return named(w, region) != "" or bool(r.get("city", false)) or float(r.get("industry", 0)) / maxf(0.1, float(r.get("size", 1.0))) >= INDUSTRY

static func title(w, region: String) -> String:
	## "Carpiquet airfield", or "the airfield" where history left no name.
	var n := named(w, region)
	return Words.pick("аэродром " + n, n + " airfield") if n != "" else Words.pick("аэродром", "the airfield")

static func out(w, region: String) -> bool:
	return weeks_left(w, region) > 0

static func weeks_left(w, region: String) -> int:
	## A wrecked airfield is wrecked for whoever holds it: the book of the one who lost it counts for the one who took it too.
	var until := 0
	for f in w.factions:
		until = maxi(until, int(w.factions[f].get("airfields_out", {}).get(region, 0)))
	return maxi(0, until - int(w.turn))

static func lost(w, f: String) -> Array:
	## The airfields on the land of f that cannot be used.
	var out := []
	for x in w.factions:
		for id in w.factions[x].get("airfields_out", {}):
			if w.regions.has(id) and not id in out and str(w.regions[id]["owner"]) == f and weeks_left(w, id) > 0:
				out.append(id)
	return out

static func factor(w, f: String) -> float:
	return maxf(LEAST, pow(SHARE, lost(w, f).size()))

static func knock_out(w, sim, region: String, k := 1.0) -> bool:
	## Planes burn on the ground: one ready strike of the owner is gone at once, new ones come slowly. false: nobody flies from here.
	var f := str(w.regions[region]["owner"])
	if not w.factions.has(f) or not here(w, region) or not sim.strikes.armed(f):
		return false
	var box: Dictionary = w.factions[f].get_or_add("airfields_out", {})
	for id in box.keys():
		if int(box[id]) <= int(w.turn):
			box.erase(id)
	box[region] = maxi(int(box.get(region, 0)), int(w.turn) + maxi(1, int(round(WEEKS * k))))
	var c: Dictionary = sim.strikes.charges(f)
	var tier := "mid" if float(c["mid"]) >= float(c["deep"]) else "deep"
	c[tier] = maxf(0.0, float(c[tier]) - k)
	return true
