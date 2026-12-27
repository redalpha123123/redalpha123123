extends RefCounted
## What makes a target look like one: aircraft beside a landing strip, crates and drums of a dump, tents of a staff, sandbags of an outpost.
## Plain shapes built here, nothing of Defilade's own; they stop no bullet and nobody walks around them. A target that has fallen smokes.
## The men, the guns and the trucks at a target are real ones of the game (gc_targets.gd), and only they decide whether it stands.

const OLIVE := Color(0.27, 0.28, 0.19)
const GREY := Color(0.33, 0.35, 0.36)
const WOOD := Color(0.40, 0.32, 0.21)
const CLOTH := Color(0.36, 0.35, 0.25)
const SAND := Color(0.50, 0.45, 0.33)
const EARTH := Color(0.38, 0.34, 0.25)
const CHAR := Color(0.06, 0.055, 0.05)
const SMOKES := ["airfield", "depot", "hq", "battery"]      # the others are only shot empty

static func put(field: Node, kind: String, at: Vector2, ground: Callable) -> Node3D:
	## The things of one target, as a child of the field: they go away with the match.
	var root := Node3D.new()
	root.name = "GcTarget_" + kind
	root.set_meta("kind", kind)
	field.add_child(root)
	root.global_position = ground.call(at)
	match kind:
		"airfield":
			_box(root, Vector3(0, 0.03, 14), Vector3(112, 0.04, 15), EARTH)
			for p in [[-34.0, -12.0, 0.5], [-4.0, -20.0, 0.2], [28.0, -13.0, -0.4]]:
				_plane(root, Vector3(p[0], 0, p[1]), p[2])
			_drums(root, Vector3(-18, 0, -30), 6)
			_pole(root, Vector3(48, 0, -6), 6.0)
			_box(root, Vector3(48.9, 5.6, -6), Vector3(1.8, 0.45, 0.45), Color(0.75, 0.32, 0.16))        # the windsock
		"depot":
			for p in [[-6.0, 5.0], [4.5, 7.0], [9.0, -5.0]]:
				_crates(root, Vector3(p[0], 0, p[1]))
			_drums(root, Vector3(-9, 0, -7), 8)
		"hq":
			_tent(root, Vector3(-5, 0, 3), 0.2)
			_tent(root, Vector3(6, 0, 5), -0.3)
			_pole(root, Vector3(1, 0, 8), 9.0)
			_crates(root, Vector3(9, 0, -3))
		"outpost", "post":
			_bags(root, 5.0)
			_crates(root, Vector3(2.5, 0, 2.0), 1)
		"mg", "at":
			_bags(root, 2.6)
		"battery", "park":
			_crates(root, Vector3(14, 0, 10))
			_drums(root, Vector3(-15, 0, 9), 4)
	return root

static func burn(root) -> void:
	if not is_instance_valid(root) or not str(root.get_meta("kind", "")) in SMOKES or root.has_meta("burnt"):
		return
	root.set_meta("burnt", true)
	for m in root.find_children("*", "MeshInstance3D", true, false):
		if m.position.y > 0.1 or m.get_parent() != root:
			m.material_override = _paint(CHAR)
	for p in {"airfield": [[-34.0, -12.0], [28.0, -13.0]], "depot": [[4.5, 7.0], [-9.0, -7.0]], "hq": [[-5.0, 3.0]], "battery": [[14.0, 10.0]]}[root.get_meta("kind")]:
		root.add_child(_smoke(Vector3(p[0], 1.0, p[1])))

# ------------------------------------------------------------------ the parts

static func _paint(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	return m

static func _add(parent: Node3D, mesh: Mesh, at: Vector3, col: Color, turn := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _paint(col)
	m.position = at
	m.rotation = turn
	parent.add_child(m)
	return m

static func _box(parent: Node3D, at: Vector3, size: Vector3, col: Color, turn := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, at, col, turn)

static func _tube(parent: Node3D, at: Vector3, thin: float, wide: float, long: float, col: Color, turn := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = thin
	c.bottom_radius = wide
	c.height = long
	c.radial_segments = 12
	return _add(parent, c, at, col, turn)

static func _pole(parent: Node3D, at: Vector3, high: float) -> void:
	_tube(parent, at + Vector3(0, high * 0.5, 0), 0.05, 0.08, high, GREY)

static func _plane(parent: Node3D, at: Vector3, yaw: float) -> void:
	## A single-engined fighter on its tail wheel, nine metres long and ten from tip to tip.
	var p := Node3D.new()
	p.position = at
	p.rotation = Vector3(0.0, yaw, 0.0)
	parent.add_child(p)
	var body := Node3D.new()
	body.position = Vector3(0, 1.45, 0)
	body.rotation = Vector3(0.18, 0, 0)         # nose up
	p.add_child(body)
	_tube(body, Vector3(0, 0, 1.9), 0.42, 0.62, 5.4, OLIVE, Vector3(PI * 0.5, 0, 0)).name = "Body"
	_tube(body, Vector3(0, 0, -1.6), 0.62, 0.55, 1.7, OLIVE, Vector3(PI * 0.5, 0, 0))
	_tube(body, Vector3(0, 0, -2.6), 0.30, 0.02, 0.5, GREY, Vector3(PI * 0.5, 0, 0))
	_box(body, Vector3(0, -0.28, -0.6), Vector3(10.0, 0.16, 1.9), OLIVE)
	_box(body, Vector3(0, 0.12, 4.2), Vector3(3.4, 0.1, 0.95), OLIVE)
	_box(body, Vector3(0, 0.75, 4.3), Vector3(0.1, 1.3, 1.0), OLIVE)
	_box(body, Vector3(0, 0.62, 0.2), Vector3(0.62, 0.5, 1.7), Color(0.55, 0.65, 0.68))
	_box(body, Vector3(0, 0, -2.72), Vector3(0.18, 3.0, 0.06), GREY, Vector3(0, 0, 0.6))
	for x in [-1.3, 1.3]:
		_box(p, Vector3(x, 0.65, -1.0), Vector3(0.12, 1.1, 0.12), GREY)
		_tube(p, Vector3(x, 0.32, -1.0), 0.32, 0.32, 0.2, CHAR, Vector3(0, 0, PI * 0.5))

static func _tent(parent: Node3D, at: Vector3, yaw: float) -> void:
	var t := PrismMesh.new()
	t.size = Vector3(4.6, 2.5, 6.4)
	_add(parent, t, at + Vector3(0, 1.25, 0), CLOTH, Vector3(0, yaw, 0))

static func _crates(parent: Node3D, at: Vector3, rows := 2) -> void:
	for i in 3:
		for j in rows:
			for h in 2 if i < 2 else 1:
				_box(parent, at + Vector3(i * 1.25, 0.35 + h * 0.68, j * 0.95), Vector3(1.15, 0.64, 0.8), WOOD.darkened(0.08 * ((i + j + h) % 3)), Vector3(0, 0.05 * (i - j), 0))

static func _drums(parent: Node3D, at: Vector3, n: int) -> void:
	for i in n:
		_tube(parent, at + Vector3((i % 4) * 0.75, 0.45, (i / 4) * 0.75), 0.29, 0.29, 0.88, OLIVE.lightened(0.05 * (i % 3)))

static func _bags(parent: Node3D, r: float) -> void:
	## Three quarters of a ring, two bags high; the way in is at the back.
	var n := int(r * TAU * 0.75 / 0.75)
	for i in n:
		var a := PI * 0.75 + (float(i) / n) * PI * 1.5
		for h in 2:
			_box(parent, Vector3(cos(a + h * 0.05) * r, 0.15 + h * 0.26, sin(a + h * 0.05) * r), Vector3(0.78, 0.26, 0.42), SAND.darkened(0.06 * ((i + h) % 3)), Vector3(0, -a - PI * 0.5, 0))

static func _smoke(at: Vector3) -> CPUParticles3D:
	var s := CPUParticles3D.new()
	s.position = at
	s.amount = 40
	s.lifetime = 7.0
	s.preprocess = 0.0
	s.direction = Vector3(0.15, 1, 0)
	s.spread = 9.0
	s.gravity = Vector3(0.25, 0.35, 0.1)
	s.initial_velocity_min = 1.6
	s.initial_velocity_max = 2.8
	s.scale_amount_min = 1.0
	s.scale_amount_max = 1.8
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	s.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.05, 0.045, 0.04, 0.0), Color(0.07, 0.065, 0.06, 0.6), Color(0.2, 0.2, 0.2, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	s.color_ramp = fade
	var puff := QuadMesh.new()
	puff.size = Vector2(4, 4)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff()
	puff.material = m
	s.mesh = puff
	return s

static var _round: Texture2D = null

static func _puff() -> Texture2D:
	if _round == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_round = t
	return _round
