extends Control
## Strategic map of the whole world in Mercator. geometry.json + geometry.bin (tools/build_map.py) hold ready triangles, borders and
## coasts in two degrees of detail. The world goes round: the map is drawn again a turn (360 degrees) to the left and to the right, and
## every place is shown at its copy nearest to the middle of the view, so the Pacific is as whole as the Atlantic.
## Borders between owners are drawn as the front; armies as counters with their men, every army of the player by itself.
## Left click: a counter (Shift adds another one) or a region. Right click: an order to go there. Right drag and wheel: the view.

signal region_clicked(id: String)
signal region_hovered(id: String)
signal army_clicked(id: String, more: bool)
signal region_ordered(id: String)

const Tx := preload("../core/gc_text.gd")
const Say := preload("gc_say.gd")
const LON_SQUASH := 1.0          # Mercator: x = longitude, y = merc(latitude), both in degrees
const TURN := 360.0
const TOP := 128.0               # the northern and southern edge of the view (78 N, 56 S)
const BOTTOM := -69.0
const ZOOM_MAX := 26.0
const FINE := 13.0               # pixels a degree from which the fine borders are drawn
const NEUTRAL := Color(0.42, 0.42, 0.38)

var campaign = null              # gc_campaign.gd
var selected := ""
var hovered := ""
var picked := []                 # ids of the armies in hand
var preview := {}                # where they would go: {to, path, zones, attack, text}, while the mouse is over a region
var front := []                  # districts of the front that is shown in blue
var font: Font = null
var show_links := false          # debug: draw the adjacency graph
var zoom := 1.0                  # 1 = whole map; mouse wheel zooms around the cursor
var center := Vector2.INF        # map place (x, y) at the middle of the view (INF = Europe and the Atlantic)
var _drag_from := Vector2.INF
var _press_at := Vector2.INF       # where the right button went down: a click there is an order, a drag moves the view
var fill_alpha := 0.45           # country colours over the terrain basemap (COLOURS button cycles it)
const FILL_LEVELS := [0.25, 0.45, 0.65, 1.0]
var _basemap: Texture2D = null
var _basemap_bounds := Rect2()     # lon/lat: position = (lon0, lat0), size = (dlon, dlat)
var show_roads := true            # Roads button: railways, highways and ports (data/world2026/infra.json)
var _infra := {}                   # "rail" -> PackedVector2Array of segment pairs; "ports" -> Array
var legend_open := false        # the legend folds into a small button (bottom left)
var _geo := {}                   # {lods: [{meshes, boxes, edges, coast, lakes}], rings}
var _geo_path := ""

func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)

# ------------------------------------------------------------------ geometry

static func merc(lat: float) -> float:
	return rad_to_deg(log(tan(deg_to_rad(45.0 + clampf(lat, -84.0, 84.5) * 0.5))))

static func place(lon: float, lat: float) -> Vector2:
	return Vector2(lon, merc(lat))

func _scale() -> float:
	## Pixels a degree of longitude. At zoom 1 the world fills the window from edge to edge.
	return maxf(size.x / TURN, size.y / (TOP - BOTTOM)) * zoom

func _centre() -> Vector2:
	var c := Vector2(20.0, 38.0) if center == Vector2.INF else center
	var half := size.y * 0.5 / _scale()
	return Vector2(wrapf(c.x, -180.0, 180.0), clampf(c.y, minf(BOTTOM + half, 0.5 * (TOP + BOTTOM)), maxf(TOP - half, 0.5 * (TOP + BOTTOM))))

var _places := {}                # region id -> Vector2 on the map

var _spots_key := ""
var _seen := {}                  # region -> its place in the window (_spots)

func place_of(id: String) -> Vector2:
	if not _places.has(id):
		var ll: Array = campaign.world.regions[id].get("lonlat", [0, 50])
		_places[id] = place(float(ll[0]), float(ll[1]))
	return _places[id]

func pos_of(id: String) -> Vector2:
	return _to_px(place_of(id))

func _to_px(p: Vector2) -> Vector2:
	## The copy of a place nearest to the middle of the view.
	var k := _scale()
	var c := _centre()
	return size * 0.5 + Vector2(wrapf(p.x - c.x, -180.0, 180.0) * k, (c.y - p.y) * k)

func _spots() -> Dictionary:
	## Where the regions in the window lie on it, with a margin for what is drawn around them. Counted once a frame for each view.
	var key := "%d|%s|%s|%s" % [Engine.get_process_frames(), zoom, center, size]
	if key == _spots_key:
		return _seen
	_spots_key = key
	_seen = {}
	var k := _scale()
	var c := _centre()
	var half := size * 0.5
	var far := half + Vector2(160, 90)
	for id in campaign.world.regions:
		var p: Vector2 = place_of(id)
		var x := wrapf(p.x - c.x, -180.0, 180.0) * k
		var y := (c.y - p.y) * k
		if absf(x) < far.x and absf(y) < far.y:
			_seen[id] = half + Vector2(x, y)
	return _seen

func _ll_to_px(lon: float, lat: float) -> Vector2:
	return _to_px(place(lon, lat))

func _px_to_map(p: Vector2) -> Vector2:
	var d := (p - size * 0.5) / _scale()
	var c := _centre()
	return Vector2(c.x + d.x, c.y - d.y)

func _xform(turn := 0.0) -> Transform2D:
	## Map -> screen, for the copy of the world `turn` degrees to the right.
	var k := _scale()
	var c := _centre()
	return Transform2D(Vector2(k, 0), Vector2(0, -k), size * 0.5 + Vector2((turn - c.x) * k, c.y * k))

func _view() -> Rect2:
	return Rect2(_px_to_map(Vector2(0, size.y)), Vector2.ZERO).expand(_px_to_map(Vector2(size.x, 0)))

func _turns() -> Array:
	## Which copies of the world reach into the window. The data goes from -188 to 192.
	var v := _view()
	return [-TURN, 0.0, TURN].filter(func(t): return v.position.x < 192.0 + t and v.end.x > -188.0 + t)

func _box_of(spots: Array) -> Rect2:
	## The box around some regions, over the date line when that is shorter.
	var b := Rect2()
	var first := Vector2.ZERO
	for i in spots.size():
		var p := place_of(spots[i])
		if i == 0:
			first = p
			b = Rect2(p, Vector2.ZERO)
		else:
			b = b.expand(Vector2(first.x + wrapf(p.x - first.x, -180.0, 180.0), p.y))
	return b

func show_land(f: String) -> void:
	## The view on the side's armies and capital, so that a new player sees his own land and not the whole continent.
	## At war only the armies of the longest front count: the rear of Russia reaches the Urals.
	reset_view()
	var spots: Array = campaign.world.armies_of(f).map(func(a): return a["region"])
	var by_foe := {}             # enemy -> places of ours beside his land; a rising in the rear is a short front
	for r in spots:
		var foes := {}
		for n in campaign.world.regions[r]["neighbors"]:
			var o := str(campaign.world.regions[n]["owner"])
			if o != "" and campaign.world.at_war(o, f):
				foes[o] = true
		for o in foes:
			by_foe[o] = by_foe.get(o, []) + [r]
	var near := []
	for o in by_foe:
		if by_foe[o].size() > near.size():
			near = by_foe[o]
	if not near.is_empty():
		spots = near
	var cap := str(campaign.world.factions.get(f, {}).get("capital", ""))
	if campaign.world.regions.has(cap):
		spots.append(cap)
	if spots.is_empty():
		return
	show_spots(spots)

func show_spots(spots: Array) -> void:
	var b := _box_of(spots).grow(6.0)
	zoom = 1.0
	zoom = clampf(minf(size.x / maxf(1.0, b.size.x), size.y / maxf(1.0, b.size.y)) / _scale(), 1.0, 9.0)
	center = b.get_center()
	queue_redraw()

func look_at_region(id: String) -> void:
	zoom = maxf(zoom, 6.0)
	center = place_of(id)
	queue_redraw()

func look_at_army(id: String) -> void:
	## Where it stands, or its ships on their way.
	var a: Dictionary = campaign.world.armies.get(id, {})
	if a.is_empty():
		return
	if not a.has("voyage"):
		look_at_region(a["region"])
		return
	var t: Dictionary = campaign.sim.sea.voyage_track(a)
	var line := sea_line(a["region"], a["voyage"]["to"], t["zones"])
	zoom = clampf(zoom, 2.0, 4.0)
	center = line[roundi(float(t["done"]) * (line.size() - 1))]
	queue_redraw()

func reset_view() -> void:
	zoom = 1.0
	center = Vector2.INF
	queue_redraw()

# ------------------------------------------------------------------ drawing

# ------------------------------------------------------------------ real geometry

func _load_basemap(dir: String) -> void:
	## Natural Earth terrain raster in Mercator (basemap.json + basemap.jpg), drawn under semi-transparent countries.
	_basemap = null
	var meta_path := dir.path_join("basemap.json")
	if not FileAccess.file_exists(meta_path):
		return
	var m = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (m is Dictionary):
		return
	var img := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join(str(m.get("file", "basemap.jpg")))))
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	_basemap = ImageTexture.create_from_image(img)
	var b: Array = m["bounds"]
	_basemap_bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw_infra() -> void:
	## Railways and ports; zooming in brings them out.
	if not show_roads or _infra.is_empty():
		return
	var k := _scale()
	if k < 13.0:
		return
	var fade := clampf((k - 13.0) / 12.0, 0.0, 1.0)
	for turn in _turns():
		draw_set_transform_matrix(_xform(turn))
		draw_multiline(_infra["rail"], Color(0.16, 0.12, 0.10, 0.5 * fade), 1.1 / k)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if k > 24.0:
		for p in _infra["ports"]:
			var c := _to_px(Vector2(p[0], p[1]))
			if c.x > -5 and c.y > -5 and c.x < size.x + 5 and c.y < size.y + 5:
				draw_circle(c, 3.0, Color(0.1, 0.25, 0.6, 0.9 * fade))
				draw_circle(c, 1.5, Color(1, 1, 1, 0.9 * fade))

func has_basemap() -> bool:
	return _basemap != null

func cycle_fill() -> float:
	var i := FILL_LEVELS.find(fill_alpha)
	fill_alpha = FILL_LEVELS[(i + 1) % FILL_LEVELS.size()]
	queue_redraw()
	return fill_alpha

func _load_geo() -> bool:
	if campaign == null or campaign.world.data_dir == "":
		return false
	var path: String = campaign.world.data_dir.path_join("geometry.json")
	if path == _geo_path:
		return not _geo.is_empty()
	_geo_path = path
	_geo = {}
	_load_basemap(campaign.world.data_dir)
	if not FileAccess.file_exists(path):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	var raw := FileAccess.get_file_as_bytes(path.get_basename() + ".bin")
	if not (d is Dictionary) or raw.is_empty():
		return false
	var cutoff := int(d["vertices"]) * 8
	var V := raw.slice(0, cutoff).to_vector2_array()
	var I := raw.slice(cutoff).to_int32_array()
	var part := func(at: Array) -> PackedVector2Array: return V.slice(int(at[0]), int(at[0]) + int(at[1]))
	var mesh := func(at: Array) -> ArrayMesh:
		var m := ArrayMesh.new()
		if int(at[3]) > 0:
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = V.slice(int(at[0]), int(at[0]) + int(at[1]))
			arr[Mesh.ARRAY_INDEX] = I.slice(int(at[2]), int(at[2]) + int(at[3]))
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
	var lods := []
	for l in d["lods"]:
		var lod := {"meshes": {}, "boxes": {}, "edges": {}, "coast": {}, "lakes": mesh.call(l["lakes"])}
		for id in l["regions"]:
			var x: Array = l["regions"][id]
			lod["meshes"][id] = mesh.call(x)
			lod["boxes"][id] = Rect2(float(x[4]), float(x[5]), float(x[6]), float(x[7]))
		for k in l["edges"]:
			lod["edges"][k] = part.call(l["edges"][k])
		for k in l["coast"]:
			lod["coast"][k] = part.call(l["coast"][k])
		lods.append(lod)
	var rings := {}
	for id in d["lods"][0]["rings"]:
		rings[id] = d["lods"][0]["rings"][id].map(func(at): return part.call(at))
	_geo = {"lods": lods, "rings": rings}
	_flat(V, I, d["lods"][0])
	_infra = {"rail": part.call(d["rail"]), "ports": d["ports"]}
	return true

func _flat(V: PackedVector2Array, I: PackedInt32Array, lod: Dictionary) -> void:
	## The outlines once more in plain degrees, as the staff sketches of the operations windows draw them: polys, meshes, boxes.
	var degrees := func(at: Array) -> PackedVector2Array:
		var pts := V.slice(int(at[0]), int(at[0]) + int(at[1]))
		for i in pts.size():
			pts[i].y = rad_to_deg(2.0 * atan(exp(deg_to_rad(pts[i].y)))) - 90.0
		return pts
	_geo.merge({"polys": {}, "meshes": {}, "boxes": {}})
	for id in lod["regions"]:
		var x: Array = lod["regions"][id]
		var m := ArrayMesh.new()
		if int(x[3]) > 0:
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = degrees.call(x)
			arr[Mesh.ARRAY_INDEX] = I.slice(int(x[2]), int(x[2]) + int(x[3]))
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_geo["meshes"][id] = m
		_geo["polys"][id] = lod["rings"].get(id, []).map(degrees)
		var low := rad_to_deg(2.0 * atan(exp(deg_to_rad(float(x[5]))))) - 90.0
		_geo["boxes"][id] = Rect2(float(x[4]), low, float(x[6]), rad_to_deg(2.0 * atan(exp(deg_to_rad(float(x[5]) + float(x[7]))))) - 90.0 - low)

func _lod() -> Dictionary:
	return _geo["lods"][0 if _scale() >= FINE else 1]

var _lines_key := ""
var _lines := {}                 # what the borders look like now: {coast, land, country, state, front, revolt}, one array each

func _border_lines() -> Dictionary:
	## The borders sorted by what they part, put together once and kept until a region or a war changes.
	var w = campaign.world
	var lod := _lod()
	var key := "%d|%d|%d|%d|%d" % [w.turn, w.changes, w.wars.size(), hash(w.wars), 0 if _scale() >= FINE else 1]
	if key == _lines_key:
		return _lines
	_lines_key = key
	_lines = {"coast": PackedVector2Array(), "land": PackedVector2Array(), "country": PackedVector2Array(), "state": PackedVector2Array(), "front": PackedVector2Array()}
	for id in lod["coast"]:
		_lines["coast"].append_array(lod["coast"][id])
	for k in lod["edges"]:
		var ab: PackedStringArray = k.split("|")
		var a: Dictionary = w.regions[ab[0]]
		var b: Dictionary = w.regions[ab[1]]
		var what := "land"
		if a["owner"] != b["owner"]:
			what = "front" if w.at_war(a["owner"], b["owner"]) else "state"
		elif a.get("country", "") != b.get("country", ""):
			what = "country"
		_lines[what].append_array(lod["edges"][k])
	return _lines

func _draw_geo() -> void:
	var w = campaign.world
	var k := _scale()
	_layers(true)
	_bg.queue_redraw()
	_fills.queue_redraw()
	_group.self_modulate = Color(1, 1, 1, fill_alpha)
	_draw_infra()
	var lines := _border_lines()
	for turn in _turns():
		draw_set_transform_matrix(_xform(turn))
		draw_multiline(lines["coast"], Color(0.02, 0.03, 0.05, 0.5), 1.0 / k)
		if k > 8.0 and not lines["land"].is_empty():
			draw_multiline(lines["land"], Color(0, 0, 0, 0.32 * clampf((k - 8.0) / 8.0, 0.3, 1.0)), 1.0 / k)
		if not lines["country"].is_empty():
			draw_multiline(lines["country"], Color(0, 0, 0, 0.55), 1.2 / k)
		if not lines["state"].is_empty():
			draw_multiline(lines["state"], Color(0.02, 0.02, 0.02, 0.95), (1.3 if k < 9.0 else 2.2) / k)
		if not lines["front"].is_empty():
			draw_multiline(lines["front"], Color(1.0, 0.3, 0.12), (2.4 if k < 9.0 else 3.5) / k)
		if not front.is_empty():
			_outline(front, Color(0.35, 0.65, 1.0, 0.9), 3.0 / k)
		if selected != "":
			_outline([selected], Color.WHITE, 2.5 / k)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# Smouldering hotspots (underground, riots): a small warning mark in the region.
	if k > 13.0:
		for h in w.hotspots:
			var hr := str(h.get("region", ""))
			if int(h.get("level", 1)) >= 3 or not w.regions.has(hr) or _is_movement(w.regions[hr]["owner"]):
				continue
			var hp := pos_of(hr) + Vector2(18, -18)
			var hc := Color(1.0, 0.55, 0.1) if int(h["level"]) == 2 else Color(1.0, 0.85, 0.3)
			draw_colored_polygon(PackedVector2Array([hp + Vector2(0, -7), hp + Vector2(7, 5), hp + Vector2(-7, 5)]), Color(0, 0, 0, 0.7))
			draw_colored_polygon(PackedVector2Array([hp + Vector2(0, -5), hp + Vector2(5, 4), hp + Vector2(-5, 4)]), hc)

func _outline(ids: Array, col: Color, width: float) -> void:
	## The line around some regions together.
	var lod := _lod()
	for id in ids:
		if lod["coast"].has(id):
			draw_multiline(lod["coast"][id], col, width)
		if not campaign.world.regions.has(id):
			continue
		for n in campaign.world.regions[id]["neighbors"]:
			var e: String = id + "|" + n if id < n else n + "|" + id
			if not n in ids and lod["edges"].has(e):
				draw_multiline(lod["edges"][e], col, width)

func _is_movement(f: String) -> bool:
	var w = campaign.world
	return w.factions.has(f) and str(w.factions[f].get("movement", "")) != ""

func _region_colour(id: String) -> Color:
	var w = campaign.world
	var r: Dictionary = w.regions[id]
	var col := colour_of(r["owner"])
	if not r.get("supplied", true):
		col = col.darkened(0.5)
	if int(r.get("unrest", 0)) > 0:
		col = col.lerp(Color(1, 0.9, 0.5), 0.3)
	if r.get("core", "") != r["owner"] and r.get("core", "") != "":
		col = col.darkened(0.12)  # occupied land
	if id == hovered:
		col = col.lightened(0.18)
	if id in _reach():
		col = col.lightened(0.08)
	return col

var _reach_key := ""
var _reached := []

func _reach() -> Array:
	## Where the armies in hand can be in a week.
	if picked.is_empty() or not campaign.world.armies.has(picked[0]):
		return []
	var at: String = campaign.world.armies[picked[0]]["region"]
	var key := "%s|%d|%d|%s|%s" % [at, campaign.world.turn, campaign.world.changes, campaign.world.alliance_of(campaign.player), campaign.player]
	if key != _reach_key:
		_reach_key = key
		_reached = campaign.world.around(at, campaign.player)
	return _reached

func _draw_fill_meshes(ci: CanvasItem, view: Rect2) -> void:
	var lod := _lod()
	for id in lod["meshes"]:
		if view.intersects(lod["boxes"][id]):
			ci.draw_mesh(lod["meshes"][id], null, Transform2D.IDENTITY, _region_colour(id))

var _bg: Control = null
var _group: CanvasGroup = null
var _fills: Node2D = null

func _layers(on: bool) -> void:
	if _bg == null:
		_bg = Control.new()
		_bg.show_behind_parent = true
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		_bg.draw.connect(_draw_bg)
		add_child(_bg)
		_group = CanvasGroup.new()
		_group.show_behind_parent = true
		add_child(_group)
		_fills = Node2D.new()
		_fills.draw.connect(_draw_fills)
		_group.add_child(_fills)
	_bg.visible = on
	_group.visible = on

func _draw_bg() -> void:
	_bg.draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.6, 0.76))   # the raster's ocean beyond its edge
	if _basemap == null:
		return
	var b := _basemap_bounds
	for turn in _turns():
		var t := _xform(turn)
		var tl := t * Vector2(b.position.x, b.end.y)
		var br := t * Vector2(b.end.x, b.position.y)
		_bg.draw_texture_rect(_basemap, Rect2(tl, br - tl), false)

func _draw_fills() -> void:
	var view := _view()
	for turn in _turns():
		_fills.draw_set_transform_matrix(_xform(turn))
		_draw_fill_meshes(_fills, Rect2(view.position - Vector2(turn, 0), view.size))

func _counter_rects() -> Array:
	## Screen rectangles of army counters and capital stars, so labels can avoid them.
	var w = campaign.world
	var out := []
	var small: bool = not _geo.is_empty() and _scale() < 16.0
	if not small:                    # zoomed out, pips are tiny: labels may cover them
		out = _slots().map(func(s): return s["rect"])
	var spots := _spots()
	for id in spots:
		var p: Vector2 = spots[id]
		if w.factions.has(w.regions[id]["owner"]) and w.factions[w.regions[id]["owner"]]["capital"] == id:
			out.append(Rect2(p + Vector2(-7, -21), Vector2(14, 14)))
	return out

func _labels_geo() -> void:
	## Region names, biggest first.
	var w = campaign.world
	var items := []
	# Movement names first (once per name, at the capital), placed like the other labels so they never overlap.
	var named := {}
	var spots := _spots()
	for id in spots:
		var o: String = w.regions[id]["owner"]
		if _is_movement(o) and w.factions[o]["capital"] == id and not named.has(str(w.factions[o]["name"])):
			named[str(w.factions[o]["name"])] = true
			items.append([pos_of(id) + Vector2(0, -24), str(w.factions[o]["name"]), 1000.0 + w.regions_of(o).size(), colour_of(o).lightened(0.5)])
	for id in spots:
		if named.has(str(w.regions[id]["name"])):
			continue
		items.append([spots[id] + Vector2(0, 22), str(w.regions[id]["name"]),
			float(w.regions[id].get("share", 0)) * float(w.regions[id].get("vp", 1)) + float(w.regions[id].get("city", false)) + (0.5 if w.hub(id) else 0.0)])
	_place_labels(items, 11 if _scale() > 30.0 else 10)

func _place_labels(items: Array, fs: int) -> void:
	## items: [position, text, priority]. Higher priority first; a label that would overlap one already
	## placed is skipped.
	items.sort_custom(func(a, b): return a[2] > b[2])
	var taken := _counter_rects()
	taken.append(_legend_rect())
	taken.append(_fill_button())
	taken.append(_roads_button())
	for it in items:
		var p: Vector2 = it[0]
		if p.x < -50 or p.y < -20 or p.x > size.x + 50 or p.y > size.y + 20:
			continue
		var text: String = it[1]
		var wd := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		# Keep the label on screen, then step it down or up if it hits something.
		var x := clampf(p.x - wd * 0.5, 3.0, size.x - wd - 3.0)
		var rect := Rect2(Vector2(x, p.y - fs), Vector2(wd, fs + 2)).grow(1.0)
		for dy in [0.0, 12.0, -30.0]:
			var r2 := rect
			r2.position.y += dy
			var hit := false
			for o in taken:
				if o.intersects(r2):
					hit = true
					break
			if not hit:
				rect = r2
				break
		var clash := false
		for o in taken:
			if o.intersects(rect):
				clash = true
				break
		if clash:
			continue
		taken.append(rect.grow(2.0))
		if it.size() > 3:   # a movement: dark plate in its colour
			draw_rect(rect.grow(2.0), Color(0, 0, 0, 0.7))
			draw_string(font, rect.position + Vector2(1, fs + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, it[3])
			continue
		draw_string_outline(font, rect.position + Vector2(1, fs + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.75))
		draw_string(font, rect.position + Vector2(1, fs + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.92))

func colour_of(owner: String) -> Color:
	if owner == "" or not campaign.world.factions.has(owner):
		return NEUTRAL
	return Color.html(campaign.world.factions[owner].get("color", "#888888"))

func _draw() -> void:
	if campaign == null:
		return
	if _load_geo():
		_draw_geo()
		_draw_marks(true)

func _draw_marks(geo: bool) -> void:
	## Everything on top of the territories: moves, cities, capitals, sieges, names, counters, legend.
	var w = campaign.world
	if show_links:
		for id in w.regions:
			for n in w.regions[id]["neighbors"]:
				if id < n:
					draw_line(pos_of(id), pos_of(n), Color(1, 1, 1, 0.35), 1.0)
	_draw_routes()
	# Names, cities, sieges
	var spots := _spots()
	for id in spots:
		var r: Dictionary = w.regions[id]
		var p: Vector2 = spots[id]
		if r.get("city", false) or (r.has("area") and w.hub(id) and _scale() > 14.0):
			draw_circle(p + Vector2(0, -14), 3.5, Color(0.95, 0.95, 0.9))
		if w.factions.has(r["owner"]) and w.factions[r["owner"]]["capital"] == id:
			_star(p + Vector2(0, -14), 7.0, Color(1, 0.85, 0.2))
		if r.has("siege"):
			draw_arc(p, 20.0, 0, TAU, 24, Color(1, 0.6, 0.1), 2.0)
		if _scale() > 26.0 and not geo:
			draw_string(font, p + Vector2(-70, 26), str(r["name"]), HORIZONTAL_ALIGNMENT_CENTER, 140, 11, Color(1, 1, 1, 0.85))
	_draw_offensives()
	_draw_strikes()
	# Army counters
	for s in _slots():
		_counter(s)
	if geo and _scale() > 18.0:
		_labels_geo()
	elif _scale() <= 26.0:
		if geo:
			# Country names at the capital, largest countries first, without overlaps.
			var items := []
			var seen := {}
			for f in w.factions:
				var cap: String = w.factions[f].get("capital", "")
				var nm := str(w.factions[f].get("name", f))
				if w.regions.has(cap) and w.regions[cap]["owner"] == f and not seen.has(nm):
					seen[nm] = true
					if _is_movement(f):
						items.append([pos_of(cap) + Vector2(0, -24), nm, float(w.regions_of(f).size()) - 0.5, colour_of(f).lightened(0.5)])
					else:
						items.append([pos_of(cap) + Vector2(0, 20), nm, float(w.regions_of(f).size())])
			_place_labels(items, 11)
		else:
			for f in w.factions:
				var cap: String = w.factions[f].get("capital", "")
				if w.regions.has(cap) and w.regions[cap]["owner"] == f:
					draw_string(font, pos_of(cap) + Vector2(-60, 24), str(w.factions[f].get("name", f)), HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color(1, 1, 1, 0.9))
	_draw_tags()
	_legend()

func _draw_offensives() -> void:
	## Military operations: our own plans in gold, uncovered enemy ones in red; dashed while they are prepared.
	var ops = campaign.sim.offensives
	var me: String = campaign.player
	if me == "" or not campaign.world.factions.has(me):
		return
	for op in ops.ops_of(me):
		if op["plan"] == ops.HASTY:
			var from := {}
			for id in op["armies"]:
				if campaign.world.armies.has(id) and campaign.world.armies[id]["region"] != op["target"]:
					from[campaign.world.armies[id]["region"]] = true
			for r in from:
				_arrow(pos_of(r), pos_of(op["target"]), Color(1.0, 0.82, 0.3))
			continue
		_plan_arrow(op["staging"], op["target"], op["stage"] == "assault", Color(1.0, 0.82, 0.3), "%s, %s" % [Tx.t(op["name"]), Say.ready(ops.readiness(op))])
	for v in ops.known(me):
		var red := Color(1.0, 0.25, 0.15)
		if v["target"] != "":
			_plan_arrow(v["staging"], v["target"], v["assault"], red, "")
		draw_arc(pos_of(v["staging"]), 17.0, 0, TAU, 24, red, 2.0, true)
		if v["target"] == "":
			draw_string_outline(font, pos_of(v["staging"]) + Vector2(16, 18), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 4, Color.BLACK)
			draw_string(font, pos_of(v["staging"]) + Vector2(16, 18), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, red)
		if v["depot"] != "":
			var d := pos_of(v["depot"]) + Vector2(-20, -10)
			draw_colored_polygon(PackedVector2Array([d + Vector2(-6, 5), d + Vector2(-6, -1), d + Vector2(0, -6), d + Vector2(6, -1), d + Vector2(6, 5)]), red)

func _plan_arrow(from: String, to: String, solid: bool, col: Color, label: String) -> void:
	var a := pos_of(from)
	var b := pos_of(to)
	if solid:
		_arrow(a, b, col)
	else:
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		var e := a.lerp(b, 0.8)
		draw_dashed_line(a, e, col, 3.0, 7.0, true, true)
		draw_polyline(PackedVector2Array([e - d * 8 + n * 7, e + d * 3, e - d * 8 - n * 7]), col, 3.0, true)
	if label != "" and _scale() > 18.0:
		draw_string_outline(font, a.lerp(b, 0.4) + Vector2(8, -8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.8))
		draw_string(font, a.lerp(b, 0.4) + Vector2(8, -8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

func _draw_strikes() -> void:
	## Last turn's strikes: a burst where one landed, a ring where air defence stopped it.
	var w = campaign.world
	for i in range(w.log.size() - 1, -1, -1):
		var e: Dictionary = w.log[i]
		if int(e["turn"]) < w.turn - 1:
			break
		if str(e.get("kind", "")) != "strike" or not w.regions.has(str(e.get("region", ""))):
			continue
		var p := pos_of(str(e["region"])) + Vector2(20, -12)
		if e.get("stopped", false):
			draw_arc(p, 5.0, 0, TAU, 16, Color(0.6, 0.85, 1.0, 0.9), 1.5)
			continue
		var pts := PackedVector2Array()
		for k in 16:
			pts.append(p + Vector2.from_angle(TAU * k / 16.0) * (10.0 if k % 2 == 0 else 4.5))
		draw_colored_polygon(pts, Color(1.0, 0.42, 0.08))
		draw_circle(p, 3.0, Color(1.0, 0.9, 0.5))

func _stripes(cell: PackedVector2Array, col: Color) -> void:
	var box := Rect2(cell[0], Vector2.ZERO)
	for p in cell:
		box = box.expand(p)
	var step := 9.0
	var x := box.position.x - box.size.y
	while x < box.end.x:
		var line := PackedVector2Array([Vector2(x, box.end.y), Vector2(x + box.size.y, box.position.y)])
		for seg in Geometry2D.intersect_polyline_with_polygon(line, cell):
			draw_polyline(seg, col, 1.5)
		x += step

func _roads_button() -> Rect2:
	return Rect2(Vector2(210, size.y - 30), Vector2(84, 22))

func _fill_button() -> Rect2:
	return Rect2(Vector2(100, size.y - 30), Vector2(104, 22))

func _legend_width(rows: Array) -> float:
	## Wide enough for the longest row in the current language.
	var wd := 160.0
	for r in rows:
		wd = maxf(wd, font.get_string_size(str(r[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 44.0)
	return wd

func _legend_rect() -> Rect2:
	return Rect2(Vector2(8, size.y - 30), Vector2(86, 22)) if not legend_open else Rect2(Vector2(8, size.y - 30 - 18 * _legend_rows().size() - 8), Vector2(_legend_width(_legend_rows()), 18 * _legend_rows().size() + 38))

func _legend() -> void:
	var btn := Rect2(Vector2(8, size.y - 30), Vector2(86, 22))
	draw_rect(btn, Color(0, 0, 0, 0.6))
	draw_rect(btn, Color(1, 1, 1, 0.35), false, 1.0)
	draw_string(font, btn.position + Vector2(8, 16), (Tx.t("Legend ▾") if legend_open else Tx.t("Legend ▸")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.9))
	if _basemap != null:
		var fb := _fill_button()
		draw_rect(fb, Color(0, 0, 0, 0.6))
		draw_rect(fb, Color(1, 1, 1, 0.35), false, 1.0)
		draw_string(font, fb.position + Vector2(8, 16), Tx.t("Colours %d%%") % int(round(fill_alpha * 100)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.9))
	if not _infra.is_empty():
		var rb := _roads_button()
		draw_rect(rb, Color(0, 0, 0, 0.6))
		draw_rect(rb, Color(1, 1, 1, 0.35), false, 1.0)
		draw_string(font, rb.position + Vector2(8, 16), Tx.t("Rail ") + (Tx.t("on") if show_roads else Tx.t("off")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.9))
	if not legend_open:
		return
	var rows := _legend_rows()
	var p := Vector2(14, size.y - 38 - 18 * rows.size())
	draw_rect(Rect2(p - Vector2(6, 6), Vector2(_legend_width(rows), 18 * rows.size() + 4)), Color(0, 0, 0, 0.6))
	_legend_draw(rows, p)

func _legend_rows() -> Array:
	var w = campaign.world
	var rows := []
	if w.factions.size() <= 4:
		for f in w.factions:
			rows.append(["box", colour_of(f), w.factions[f].get("name", f)])
		rows.append(["box", NEUTRAL, Tx.t("Neutral")])
	rows.append(["box", Color(0.6, 0.6, 0.6).darkened(0.5), Tx.t("Cut off from capital")])
	rows.append(["stripes", Color(1, 0.9, 0.5), Tx.t("Unrest after capture")])
	if not _geo.is_empty():
		rows.append(["box", Color(0.6, 0.6, 0.6).darkened(0.12), Tx.t("Occupied (core of another)")])
	rows.append(["line", Color(1.0, 0.3, 0.12), Tx.t("Front line (at war)")])
	rows.append(["line", Color(0.05, 0.05, 0.05), Tx.t("Border")])
	if not _infra.is_empty():
		rows.append(["line", Color(0.18, 0.16, 0.16), Tx.t("Railway (zoom in)")])
	rows.append(["line", Color(0.6, 0.85, 0.4), Tx.t("Rising / movement (outlined)")])
	if not campaign.world.hotspots.is_empty():
		rows.append(["hotspot", Color(1.0, 0.55, 0.1), Tx.t("Hotspot: riots or underground")])
	rows.append(["box", Color(1.0, 0.42, 0.08), Tx.t("Strike last turn (ring: shot down)")])
	rows.append(["line", Color(1.0, 0.82, 0.3), Tx.t("Our operation (dashed: being prepared)")])
	rows.append(["line", Color(1.0, 0.25, 0.15), Tx.t("Enemy operation we have uncovered")])
	rows.append(["star", Color(1, 0.85, 0.2), Tx.t("Capital")])
	rows.append(["counter", Color(0.8, 0.8, 0.8), Say.pick("Армия и число её солдат", "An army and the number of its men")])
	rows.append(["line", Color(1, 0.95, 0.3), Say.pick("Путь нашей армии", "The road of our army")])
	rows.append(["ship", SEA_INK, "Our armies at sea"])
	return rows

func _legend_draw(rows: Array, p: Vector2) -> void:
	for row in rows:
		match row[0]:
			"box":
				draw_rect(Rect2(p, Vector2(22, 12)), row[1])
			"stripes":
				draw_rect(Rect2(p, Vector2(22, 12)), NEUTRAL)
				for i in 4:
					draw_line(p + Vector2(i * 6, 12), p + Vector2(i * 6 + 8, 0), row[1], 1.5)
			"line":
				draw_line(p + Vector2(0, 6), p + Vector2(22, 6), row[1], 3.0)
			"star":
				_star(p + Vector2(11, 6), 7.0, row[1])
			"ship":
				ship(self, p + Vector2(11, 6), 7.0, row[1])
			"hotspot":
				draw_colored_polygon(PackedVector2Array([p + Vector2(11, 0), p + Vector2(17, 12), p + Vector2(5, 12)]), row[1])
			"counter":
				draw_rect(Rect2(p, Vector2(22, 12)), row[1])
				draw_rect(Rect2(p, Vector2(22, 12)), Color.BLACK, false, 1.0)
				draw_line(p, p + Vector2(22, 12), Color(0, 0, 0, 0.4), 1.0)
				draw_line(p + Vector2(0, 12), p + Vector2(22, 0), Color(0, 0, 0, 0.4), 1.0)
		draw_string(font, p + Vector2(30, 11), row[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))
		p.y += 18

const STACK := 8                 # counters of the player in one region

func _slots() -> Array:
	## The counters on the map: one for every army of the player, one for all the troops of another country in a region.
	## [{rect, faction, men, army: id or "", tanks, guns}]
	var w = campaign.world
	var small: bool = not _geo.is_empty() and _scale() < 16.0
	var M = campaign.sim.machines
	var spots := _spots()            # only what lies in the window
	var by := {}                     # region -> {who stands there -> slot}
	for id in w.armies:
		var a: Dictionary = w.armies[id]
		if not spots.has(a["region"]) or a.has("voyage"):      # at sea: a ship on its way (_draw_ships), no counter in the port it has left
			continue
		var mine: bool = a["faction"] == campaign.player and not small
		var here: Dictionary = by.get_or_add(a["region"], {})
		var s: Dictionary = here.get_or_add(id if mine else a["faction"], {"faction": a["faction"], "army": id if mine else "", "men": 0, "tanks": 0, "guns": 0})
		s["men"] += M.men_of(a)
		s["tanks"] += int(M.of(a).get("tank", 0))
		s["guns"] += int(M.of(a).get("artillery", 0))
	var box := Vector2(10, 8) if small else Vector2(44, 19)
	var out := []
	for r in by:
		var here: Array = _few(by[r].values())
		var wide := mini(here.size(), 3)
		for i in here.size():        # three in a row, the next row above
			var row := i / 3
			var in_row := mini(wide, here.size() - row * 3)
			here[i]["rect"] = Rect2(spots[r] + Vector2((i % 3 - in_row * 0.5) * (box.x + 2), 1 - box.y * 0.5 - row * (box.y + 2)), box)
			out.append(here[i])
	return out

func _few(here: Array) -> Array:
	## A great many armies of the player in one region do not cover half the map: STACK of them, those in hand first, and one counter that
	## says how many more there are. The bar below the map shows them all.
	var own := here.filter(func(s): return s["army"] != "")
	if own.size() <= STACK + 1:
		return here
	var first := own.filter(func(s): return s["army"] in picked) + own.filter(func(s): return not s["army"] in picked)
	return first.slice(0, STACK) + [{"faction": own[0]["faction"], "army": "", "men": 0, "tanks": 0, "guns": 0, "more": own.size() - STACK}] \
		+ here.filter(func(s): return s["army"] == "")

func _counter(s: Dictionary) -> void:
	var rect: Rect2 = s["rect"]
	var col := colour_of(s["faction"]).lightened(0.35)
	draw_rect(rect, col)
	if rect.size.x < 20.0:           # zoomed out: a pip for all the troops of a country
		draw_rect(rect, Color.BLACK, false, 1.0)
		return
	draw_line(rect.position, rect.end, Color(0, 0, 0, 0.22), 1.0)   # infantry cross, NATO-style
	draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y), Color(0, 0, 0, 0.22), 1.0)
	if int(s["tanks"]) >= 10:
		draw_arc(rect.get_center(), 7.0, 0, TAU, 20, Color(0, 0, 0, 0.3), 1.0)
	var men := int(s["men"])
	var words: String = "+%d" % int(s["more"]) if s.has("more") else Say.men(men if s["army"] != "" else Say.about(men))
	var fs := 13
	while fs > 9 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rect.size.x - 2.0:
		fs -= 1
	draw_string(font, rect.position + Vector2(0, 14), words, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, Color.BLACK)
	if s["army"] == "":
		draw_rect(rect, Color.BLACK, false, 1.5)
		return
	var d: String = campaign.sim.command.duty(campaign.world.armies[s["army"]])["kind"]
	var strip: Color = {"operation": Color(0.9, 0.65, 0.05), "attack": Color(0.85, 0.15, 0.1), "siege": Color(0.85, 0.15, 0.1), "front": Color(0.2, 0.45, 0.9)}.get(d, Color.TRANSPARENT)
	if strip.a > 0.0:
		draw_rect(Rect2(rect.position + Vector2(1, rect.size.y - 4), Vector2(rect.size.x - 2, 3)), strip)
	draw_rect(rect, Color.BLACK, false, 1.5)
	if s["army"] in picked:
		draw_rect(rect.grow(4.0), Color.WHITE, false, 2.0)
		draw_rect(rect.grow(2.0), Color(0.8, 0.08, 0.05), false, 3.0)

func army_at(p: Vector2) -> String:
	for x in _ships:
		if x["at"].distance_to(p) < SHIP + 2.0:
			return x["army"]
	var all := _slots()
	all.reverse()                    # the one drawn last lies on top
	for s in all:
		if s["army"] != "" and s["rect"].grow(2.0).has_point(p):
			return s["army"]
	return ""

func _road(path: Array, col: Color, width: float, dashed: bool) -> void:
	var pts := PackedVector2Array()
	for id in path:
		pts.append(pos_of(id))
	for i in range(1, pts.size()):
		var end := pts[i] if i < pts.size() - 1 else pts[i - 1].lerp(pts[i], 0.8)
		if dashed:
			draw_dashed_line(pts[i - 1], end, col, width, 8.0, true, true)
		else:
			draw_line(pts[i - 1], end, col, width, true)
	if pts.size() > 1:
		var d := (pts[-1] - pts[-2]).normalized()
		var n := Vector2(-d.y, d.x)
		var e := pts[-2].lerp(pts[-1], 0.8)
		draw_colored_polygon(PackedVector2Array([e + d * 10, e - d * 4 + n * 8, e - d * 4 - n * 8]), col)

var _tags := []                  # [place, words, colour] of the roads, written over everything else

func _draw_tags() -> void:
	var seen := Rect2(Vector2.ZERO, size)
	var last := Vector2.INF              # the armies of one convoy share one ship
	for x in _ships:
		if x["at"] == last or not seen.grow(SHIP).has_point(x["at"]):
			continue
		last = x["at"]
		ship(self, last, SHIP, x["colour"])
		if x["mine"]:
			draw_arc(last, SHIP + 3.0, 0, TAU, 28, Color(0.8, 0.08, 0.05), 2.5, true)
	for x in _tags:
		if not seen.has_point(x[0]):
			continue
		var wide := font.get_string_size(x[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var box := Rect2(x[0] + Vector2(-wide * 0.5 - 6, -44), Vector2(wide + 12, 20))
		box.position = box.position.clamp(Vector2.ZERO, (size - box.size).max(Vector2.ZERO))
		draw_rect(box, Color(0, 0, 0, 0.8))
		draw_string(font, box.position + Vector2(6, 15), x[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(x[2], 1.0))
	_tags.clear()

func _draw_routes() -> void:
	## Where the player's armies are going, and where those in hand would go.
	var K = campaign.sim.command
	var sea = campaign.sim.sea
	var afloat := {}                 # "from|to|weeks left" -> the armies of one convoy
	_ships = []
	for a in campaign.world.armies_of(campaign.player):
		if a.has("voyage"):
			var v: Dictionary = a["voyage"]
			if campaign.world.regions.has(v["to"]):
				afloat.get_or_add("%s|%s|%d" % [a["region"], v["to"], int(v["left"])], []).append(a)
			continue
		var goal: Dictionary = a.get("goal", {})
		if goal.is_empty() or not campaign.world.regions.has(goal["to"]):
			continue
		var mine: bool = a["id"] in picked
		var col := Color(1, 0.95, 0.3, 1.0 if mine else 0.6)
		if goal["by"] == "sail":
			_sea_road(sea_line(a["region"], goal["to"], sea.way(a["faction"], a["region"], goal["to"])["zones"]), col, 4.0 if mine else 3.0, 0.0)
		else:
			var path: Array = K.route(a, goal["to"])["path"]
			_road(path if path.size() > 1 else [a["region"], goal["to"]], col, 4.0 if mine else 3.0, false)
		if mine or _scale() > 18.0:
			_tags.append([pos_of(goal["to"]), Say.weeks(maxi(1, int(K.duty(a)["weeks"]))), col])
	for key in afloat:
		_convoy(afloat[key], K, sea)
	if not preview.is_empty():
		var col := Color(1.0, 0.45, 0.3) if preview["attack"] else Color(1, 1, 1, 0.9)
		if preview.get("zones", []).is_empty():
			_road(preview["path"], col, 3.0, true)
		else:
			_sea_road(sea_line(preview["path"][0], preview["to"], preview["zones"]), col, 3.0, 0.0)
		_tags.append([pos_of(preview["to"]), preview["text"], col])

# ------------------------------------------------------------------ over the sea

const SHIP := 10.0               # radius of the marker of a convoy
const SEA_INK := Color(0.78, 0.95, 1.0)
const BENDS := 6                 # pieces a leg between two zones is bent in
var _ships := []                 # [{at: on the screen, army, mine, colour}] the markers, drawn over the counters
var _sea_lines := {}             # "from|to|zones" -> the line on the map
var _sea_turn := -1

func sea_line(from: String, to: String, through: Array) -> PackedVector2Array:
	## The way of a convoy on the map (longitude, Mercator), bent smoothly through the zones. Over the date line it simply runs on past 180.
	if _sea_turn != campaign.world.turn:
		_sea_turn = campaign.world.turn
		_sea_lines = {}
	var key := "%s|%s|%s" % [from, to, ",".join(through)]
	if not _sea_lines.has(key):
		var stops: Array = campaign.sim.sea.track(from, to, through).map(func(p): return Vector2(p.x, merc(p.y)))
		var out := PackedVector2Array([stops[0]])
		for i in stops.size() - 1:
			var a: Vector2 = stops[maxi(0, i - 1)]
			var b: Vector2 = stops[mini(stops.size() - 1, i + 2)]
			for k in range(1, BENDS + 1):
				out.append(stops[i].cubic_interpolate(stops[i + 1], a, b, k / float(BENDS)))
		_sea_lines[key] = _even(out)
	return _sea_lines[key]

func _even(line: PackedVector2Array) -> PackedVector2Array:
	## The same line with its points at equal distances, so that half of the points is half of the way.
	var long := 0.0
	for i in line.size() - 1:
		long += line[i].distance_to(line[i + 1])
	var step := long / line.size()
	var out := PackedVector2Array([line[0]])
	var next := step
	var gone := 0.0
	for i in line.size() - 1:
		var piece := line[i].distance_to(line[i + 1])
		while step > 0.0 and next <= gone + piece and out.size() < line.size():
			out.append(line[i].lerp(line[i + 1], (next - gone) / piece))
			next += step
		gone += piece
	out.append(line[-1])
	return out

func _copies(line: PackedVector2Array) -> Array:
	## How many degrees to the side the copies of a line lie that reach into the window: it is drawn whole on both edges of the map.
	var lo := INF
	var hi := -INF
	for p in line:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	var v := _view()
	return range(ceili((v.position.x - hi) / TURN), floori((v.end.x - lo) / TURN) + 1).map(func(i): return i * TURN)

func _sea_road(line: PackedVector2Array, col: Color, width: float, done: float) -> void:
	## A way over the sea: dashed, with an arrow at its end; the part that is behind the ships (0..1) is faint.
	var middle := size * 0.5         # only what lies in the window is drawn: close up a leg is many windows long
	var reach := middle.length() + 20.0
	for turn in _copies(line):
		var pts: PackedVector2Array = _xform(turn) * line
		var passed := int(done * (pts.size() - 1))
		var left := 0.0                 # the dashes run on over the bends
		for i in pts.size() - 1:
			var c := col if i >= passed else Color(col, col.a * 0.35)
			var a := pts[i]
			var long := a.distance_to(pts[i + 1])
			if long < 0.01:
				continue
			var d := (pts[i + 1] - a) / long
			var lo := maxf(0.0, (middle - a).dot(d) - reach)
			var hi := minf(long, (middle - a).dot(d) + reach)
			var x := -left + 15.0 * floorf(maxf(0.0, lo + left) / 15.0)
			while x < hi:
				var from := maxf(x, 0.0)
				var to := minf(x + 9.0, long)
				if to > from:
					draw_line(a + d * from, a + d * to, Color(0, 0, 0, 0.45 * c.a), width + 2.0, true)
					draw_line(a + d * from, a + d * to, c, width, true)
				x += 15.0
			left = fposmod(long + left, 15.0)
		var end := pts[-1]
		var dir := (end - pts[maxi(0, pts.size() - 4)]).normalized()
		var n := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([end, end - dir * 13 + n * 7, end - dir * 13 - n * 7]), col)

func _convoy(list: Array, K, sea) -> void:
	## Armies at sea: their way, a ship where they are now, and when they land.
	var a: Dictionary = list[0]
	var t: Dictionary = sea.voyage_track(a)
	var line := sea_line(a["region"], a["voyage"]["to"], t["zones"])
	var mine: bool = list.any(func(x): return x["id"] in picked)
	_sea_road(line, Color(SEA_INK, 1.0 if mine else 0.85), 4.0 if mine else 3.0, float(t["done"]))
	var p := line[clampi(roundi(float(t["done"]) * (line.size() - 1)), 0, line.size() - 1)]
	var at := _to_px(p)
	for x in list:
		_ships.append({"at": at, "army": x["id"], "mine": mine, "colour": colour_of(a["faction"]).lightened(0.55)})
	if mine or _scale() > 7.0:
		var who: String = K.title(a) if list.size() == 1 else "%d armies" % list.size()
		_tags.append([at + Vector2(0, 14), "%s, lands in %s" % [who, Say.weeks(int(K.duty(a)["weeks"]))] if mine or _scale() > 14.0 else Say.weeks(int(K.duty(a)["weeks"])), SEA_INK])

static func ship(ci: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	## A steamer in a disc.
	ci.draw_circle(p, r + 1.5, Color(0.02, 0.04, 0.08, 0.9))
	ci.draw_circle(p, r, col)
	var k := r / 10.0
	var hull := PackedVector2Array([Vector2(-7, 1.5), Vector2(7, 1.5), Vector2(4.5, 5.5), Vector2(-5, 5.5)])
	var deck := PackedVector2Array([Vector2(-3.5, -1.5), Vector2(3, -1.5), Vector2(3, 1.5), Vector2(-3.5, 1.5)])
	var funnel := PackedVector2Array([Vector2(-1.2, -6), Vector2(1.2, -6), Vector2(1.2, -1.5), Vector2(-1.2, -1.5)])
	for shape in [hull, deck, funnel]:
		var out := PackedVector2Array()
		for v in shape:
			out.append(p + v * k)
		ci.draw_colored_polygon(out, Color(0.05, 0.07, 0.1))

func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI / 2 + TAU * i / 10) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)

func _arrow(a: Vector2, b: Vector2, col: Color) -> void:
	var end := a.lerp(b, 0.78)
	draw_line(a, end, col, 4.0, true)
	var d := (end - a).normalized()
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([end + d * 10, end - d * 4 + n * 8, end - d * 4 - n * 8]), col)

# ------------------------------------------------------------------ input

func region_at(p: Vector2) -> String:
	if not _load_geo():
		return ""
	var at := _px_to_map(p)
	var boxes: Dictionary = _geo["lods"][0]["boxes"]
	var near := ""                   # small islands are hard to hit: the nearest within a few pixels will do
	var reach := 9.0
	for turn in [0.0, -TURN, TURN]:
		var q := at - Vector2(turn, 0)
		for id in _geo["rings"]:
			if boxes[id].has_point(q):
				for poly in _geo["rings"][id]:
					if Geometry2D.is_point_in_polygon(q, poly):
						return id
	for id in _geo["rings"]:
		if boxes[id].get_area() < 9.0:
			var d := pos_of(id).distance_to(p)
			if d < reach:
				reach = d
				near = id
	return near

func _gui_input(e: InputEvent) -> void:
	if campaign == null:
		return
	if e is InputEventMouseMotion:
		var id := region_at(e.position)
		if id != hovered:
			hovered = id
			region_hovered.emit(id)
			queue_redraw()
		if _drag_from != Vector2.INF:
			var c := _centre()
			var k := _scale()
			var d: Vector2 = (e.position - _drag_from) / k
			center = Vector2(c.x - d.x, c.y + d.y)
			_drag_from = e.position
			queue_redraw()
	elif e is InputEventMouseButton and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN) and e.pressed:
		var before := _px_to_map(e.position)
		zoom = clampf(zoom * (1.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.25), 1.0, ZOOM_MAX)
		var after := _px_to_map(e.position)
		center = _centre() + (before - after)
		queue_redraw()
		accept_event()
	elif e is InputEventMouseButton and (e.button_index == MOUSE_BUTTON_RIGHT or e.button_index == MOUSE_BUTTON_MIDDLE):
		_drag_from = e.position if e.pressed else Vector2.INF
		if e.pressed:
			_press_at = e.position
		elif e.button_index == MOUSE_BUTTON_RIGHT and _press_at.distance_to(e.position) < 6.0:
			var to := region_at(e.position)
			if to != "":
				region_ordered.emit(to)
		accept_event()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if Rect2(Vector2(8, size.y - 30), Vector2(86, 22)).has_point(e.position):
			legend_open = not legend_open
			queue_redraw()
			accept_event()
			return
		if not _infra.is_empty() and _roads_button().has_point(e.position):
			show_roads = not show_roads
			queue_redraw()
			accept_event()
			return
		if _basemap != null and _fill_button().has_point(e.position):
			cycle_fill()
			accept_event()
			return
		var army := army_at(e.position)
		if army != "":
			army_clicked.emit(army, e.shift_pressed)
			accept_event()
			return
		var id := region_at(e.position)
		if id != "":
			region_clicked.emit(id)
		accept_event()
