extends SceneTree
## A picture of the targets on an empty field with the list of a battle over it, for the look of ui/gc_props.gd and ui/gc_aims.gd without Defilade:
## godot --path . --script res://tests/shot_targets.gd -- PATH.png KIND [done]     KIND: a target of gc_targets.gd

const Mission := preload("res://core/gc_mission.gd")
const Targets := preload("res://core/gc_targets.gd")
const Aims := preload("res://ui/gc_aims.gd")
const Game := preload("res://tests/fake/game.gd")
const Tx := preload("res://core/gc_text.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	Tx.lang = "en"
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var m := {}
	var x := {}
	for seed in 400:
		m = Mission.from_order({"name": "shot", "type": "take", "place": "Caen", "player": ["rifles", "rifles", "rifles", "rifles", "rifles", "rifles", "mg", "mg", "at", "at", "tanks", "tanks", "mortar", "artillery"],
			"enemy": ["rifles", "rifles", "rifles", "rifles", "mg", "mg", "at", "at", "tanks", "tanks", "mortar", "mortar"], "dug": 1,
			"field": {"dug": 1, "our_guns": true, "weather": "clear", "aims": Targets.facts(seed, true, "Carpiquet", true, true, true)}})
		var found: Array = Targets.list(m, "Carpiquet").filter(func(t): return t["kind"] == args[1])
		if not found.is_empty():
			x = found[0]
			break
	var game := Game.new()
	game.missions["shot"] = m
	game.cfg.mission = "shot"
	root.add_child(game)
	game._start_match(game.cfg)
	var sy = game.sys()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, 35, 0)
	light.shadow_enabled = true
	game.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.68, 0.72)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.65)
	game.add_child(env)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(1200, 1200)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color(0.36, 0.42, 0.24)
	game.add_child(ground)
	for u in sy.units:
		for i in u.men.size() if u.hulls.is_empty() else 1:
			var b := MeshInstance3D.new()
			b.mesh = CapsuleMesh.new() if u.hulls.is_empty() else BoxMesh.new()
			if u.hulls.is_empty():
				b.mesh.radius = 0.3
				b.mesh.height = 1.8
			else:
				b.mesh.size = Vector3(3.2, 2.4, 6.5)
			b.material_override = StandardMaterial3D.new()
			b.material_override.albedo_color = Color(0.25, 0.35, 0.6) if u.side == 0 else Color(0.6, 0.25, 0.2)
			b.position = Vector3(u.pos.x - 1400.0 + (i % 3) * 1.6, 1.0, u.pos.y - 1400.0 + i * 0.7)
			game.add_child(b)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var aims = Aims.start(layer, m, "Carpiquet", func(g, o, _own): sy.give(g, o), func(g): return sy.alive(g), func(_at): pass)
	aims.mark(game.campaign, func(p: Vector2): return Vector3(p.x - 1400.0, 0.0, p.y - 1400.0), ["CAEN"])
	aims.send(aims.watch.all[0])
	if args.size() > 2:
		aims.tick(sy.units.map(func(u): return {"id": u.id, "side": u.side, "kind": u.kind, "men": u.men.size(), "hulls": u.hulls.size(), "pos": u.pos}), 1.0, false, false)
		for u in sy.units:
			if u.group == x["group"]:
				u.men = []
				for h in u.hulls:
					h["hp"] = 0.0
		var raw: Array = sy.units.map(func(u): return {"id": u.id, "side": u.side, "kind": u.kind, "men": u.men.size(), "hulls": u.hulls.filter(func(h): return h["hp"] > 0.0).size(), "pos": u.pos})
		aims.tick(raw, 2.0, false, false)
	var cam := Camera3D.new()
	game.add_child(cam)
	var at := Vector3(x["at"][0] - 1400.0, 0, x["at"][1] - 1400.0) if not x["at"].is_empty() else Vector3.ZERO
	cam.position = at + Vector3(18, 30, 52)
	cam.look_at(at + Vector3(0, 0, 0))
	cam.make_current()
	for i in 6 if args.size() < 3 else 60:       # run with --fixed-fps 6: ten seconds of smoke
		await process_frame
	root.get_texture().get_image().save_png(args[0])
	print("shot of %s: %s" % [x["name"], args[0]])
	quit()
