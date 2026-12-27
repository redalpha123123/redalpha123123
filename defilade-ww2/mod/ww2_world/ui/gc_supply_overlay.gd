extends Control
## Supply map: a layer over the campaign map while the supply desk is open. The flow from the sources to the
## troops (width = traffic, colour = what arrives), broken routes, front depots, gateways of allied aid.

const GOOD := Color(0.50, 0.85, 0.42)
const FAIR := Color(0.96, 0.80, 0.32)
const BAD := Color(0.95, 0.34, 0.22)
const RING := 27.0
const DARK := Color(0.03, 0.04, 0.04, 0.85)

var map = null                       # gc_map_view.gd
var campaign = null
var country := ""                    # whose supply is shown
var _t := 0.0
var _legs := {}                      # "from|to" -> the zones a leg over the sea crosses and their danger, for this week and country
var _legs_of := ""

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

static func colour(share: float) -> Color:
	return FAIR.lerp(GOOD, (share - 0.6) / 0.4) if share >= 0.6 else BAD.lerp(FAIR, clampf(share / 0.6, 0.0, 1.0))

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

func _draw() -> void:
	if map == null or campaign == null or not campaign.world.factions.has(country):
		return
	var w = campaign.world
	var L = campaign.sim.logistics
	L.ready()
	var font := get_theme_default_font()
	var land: Array = w.regions_of(country)
	for id in land:
		var from := str(L.parent.get(id, ""))
		if from != "" and float(L.traffic[id]) > 0.0 and not from in w.regions[id]["neighbors"]:
			_sea_leg(from, id, clampf(1.5 + float(L.traffic[id]) / 90.0, 1.5, 4.0), colour(L.share(float(L._way.get(id, 0.0)))))
	for id in land:
		var from := str(L.parent.get(id, ""))
		if from == "" or float(L.traffic[id]) <= 0.0 or not from in w.regions[id]["neighbors"]:
			continue
		var a: Vector2 = map.pos_of(from)
		var b: Vector2 = map.pos_of(id)
		var along := (b - a).normalized()
		if a.distance_to(b) > 70.0:      # leave the army counters readable
			a += along * (RING if float(L.demand.get(from, 0.0)) > 0.0 else 6.0)
			b -= along * (RING if float(L.demand.get(id, 0.0)) > 0.0 else 6.0)
		var wide := clampf(2.0 + float(L.traffic[id]) / 45.0, 2.5, 10.0)
		var c := colour(L.share(float(L._way.get(id, 0.0))))
		draw_line(a, b, DARK, wide + 3.0, true)
		draw_line(a, b, c, wide, true)
		# Convoys on the way: the emptier the route, the rarer they are.
		var gap := lerpf(70.0, 26.0, L.share(float(L._way.get(id, 0.0))))
		var way := a.distance_to(b)
		var x := fmod(_t * 22.0, gap)
		while x < way:
			draw_circle(a.lerp(b, x / way), wide * 0.36, DARK)
			x += gap
	for id in land:
		var p: Vector2 = map.pos_of(id)
		if str(L.parent.get(id, "x")) == "" and float(L.traffic[id]) > 0.0:
			var s0 := p + (Vector2(0, RING) if float(L.demand[id]) > 0.0 else Vector2.ZERO)
			draw_circle(s0, 8.0, DARK)
			draw_circle(s0, 6.0, GOOD)
			draw_circle(s0, 2.5, DARK)
		if float(L.demand.get(id, 0.0)) > 0.0:
			var s: float = L.region_share(id)
			draw_arc(p, RING, 0, TAU, 32, DARK, 6.0, true)
			draw_arc(p, RING, -PI / 2, -PI / 2 + TAU * maxf(0.04, s), 32, colour(s), 4.0, true)
		if L.cut(id) >= 0.1:
			var q := p + Vector2(-28, -24)
			draw_circle(q, 9.0, DARK)
			draw_line(q + Vector2(-5, -5), q + Vector2(5, 5), BAD, 3.0, true)
			draw_line(q + Vector2(-5, 5), q + Vector2(5, -5), BAD, 3.0, true)
		if L.guarded(id) and w.regions[id].has("guard_t"):
			var g := p + Vector2(28, -24)
			draw_colored_polygon(PackedVector2Array([g + Vector2(-7, -8), g + Vector2(7, -8), g + Vector2(7, 1), g + Vector2(0, 9), g + Vector2(-7, 1)]), Color(0.45, 0.70, 0.92))
		var d: Dictionary = L.depot(id)
		if not d.is_empty():
			var h := p + Vector2(-34, 20)
			draw_colored_polygon(PackedVector2Array([h + Vector2(-11, 9), h + Vector2(-11, -3), h + Vector2(0, -12), h + Vector2(11, -3), h + Vector2(11, 9)]), DARK)
			draw_colored_polygon(PackedVector2Array([h + Vector2(-9, 7), h + Vector2(-9, -2), h + Vector2(0, -9), h + Vector2(9, -2), h + Vector2(9, 7)]), FAIR)
			_label(font, h + Vector2(14, 7), str(int(d["store"])), FAIR)
	if float(w.factions[country].get("aid_last", 0.0)) > 0.5:
		for id in L.gateways(country):
			var p: Vector2 = map.pos_of(id) + Vector2(0, -34)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-10, -7), p + Vector2(10, -7), p + Vector2(0, 9)]), DARK)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -5), p + Vector2(7, -5), p + Vector2(0, 6)]), Color(0.45, 0.70, 0.92))
	var front := str(w.factions[country].get("supply_front", ""))
	if w.regions.has(front):
		draw_arc(map.pos_of(front), RING + 7.0, 0, TAU, 36, FAIR, 2.0, true)

func _sea_leg(from: String, to: String, wide: float, c: Color) -> void:
	## Supplies on ships: the line runs through the sea zones, with a steamer in the middle, red where the enemy is about.
	var now := "%s|%d" % [country, campaign.world.turn]
	if _legs_of != now:
		_legs_of = now
		_legs = {}
	var key := from + "|" + to
	if not _legs.has(key):
		_legs[key] = campaign.sim.sea.way(country, from, to)
	var line: PackedVector2Array = map.sea_line(from, to, _legs[key]["zones"])
	var seen := Rect2(Vector2.ZERO, size).grow(20.0)
	for turn in map._copies(line):
		var pts: PackedVector2Array = map._xform(turn) * line
		draw_polyline(pts, Color(DARK, 0.35), wide + 2.0, true)
		draw_polyline(pts, Color(c, 0.7), wide, true)
		var p := pts[pts.size() / 2]
		if seen.has_point(p):
			map.ship(self, p, 8.0, GOOD if float(_legs[key]["danger"]) < campaign.sim.sea.SAFE else (FAIR if float(_legs[key]["danger"]) < 0.5 else BAD))

func _label(font: Font, p: Vector2, s: String, c: Color) -> void:
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, DARK)
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
