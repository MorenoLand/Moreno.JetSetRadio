extends SceneTree
# The shadows of a stage: everybody who skates has a body that casts one, nobody sees that body, and the light looks at who is near. With
# -- --shots=FOLDER it saves pictures with and without them, and measures the sheet of black (needs a window, not --headless).
var _failed := 0
var _shots := ""


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		_shots = arg.trim_prefix("--shots=") if arg.begins_with("--shots=") else _shots
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	for one: Dictionary in Assets.json("skaters")["skaters"]:
		var body := Assets.model(str(one["file"]))
		var casts := body.find_children("*_shadow", "MeshInstance3D", true, false)
		_expect("%s casts a shadow" % one["name"], casts.size(), 1)
		_expect("which only the light sees", casts.all(func(m: MeshInstance3D) -> bool: return m.layers == Shadows.LAYER), true)
		body.free()
	for name: String in ["helicopter", "gunship", "tank"]:
		var body := Assets.model("models/enemies/%s.glb" % name)
		var casts := body.find_children("*_shadow", "MeshInstance3D", true, false)
		_expect("%s casts a shadow" % name, casts.size(), 1)
		_expect("which only the other light sees", casts.all(func(m: MeshInstance3D) -> bool: return m.layers == Shadows.LAYER_LARGE), true)
		body.free()
	_lights()
	_foes()
	for part: Array in [["1", 0], ["2", 2], ["3", 5]]:
		await _stage(part[0], part[1])
	print("cast_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _stage(id: String, character: int) -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][character]
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": id, "stage": Assets.model("models/stage%s.glb" % id), "skater": Assets.model(str(skater["file"])), "character": character}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 40:
		await physics_frame
	var shadows: Shadows = stage.find_children("*", "Shadows", true, false)[0]
	_expect("stage %s: the sheet is up" % id, shadows._sheet.visible, true)
	_expect("the light goes", shadows.light.way, {"1": Vector3(-1, -1, -1), "2": Vector3(-1, -0.45, 1), "3": Vector3(-0.5, -1, 0.5)}[id])
	_expect("there are shadows of buildings", shadows._stands, id != "3")
	_expect("and the light has the skater in the middle", (stage._skater.global_position + Vector3.UP * 8.0).distance_to(shadows._lights[0].global_position + shadows.light.way.normalized() * Shadows.REACH) < 12.0, true)
	_expect("nothing large is there", shadows._views[1].render_target_update_mode, SubViewport.UPDATE_DISABLED)
	var large := Assets.model("models/enemies/%s.glb" % {"1": "helicopter", "2": "tank", "3": "gunship"}[id])
	stage.add_child(large)
	large.global_position = stage._skater.global_position - Vector3(stage._camera.global_basis.z.x, 0.0, stage._camera.global_basis.z.z).normalized() * 90.0 + Vector3.UP * (0.0 if id == "2" else 50.0)
	await process_frame
	await process_frame
	_expect("the other light sees something large", shadows._views[1].render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	if _shots != "":
		stage.set_physics_process(false)
		await _picture("%s/cast_%s.png" % [_shots, id])
		_depths(shadows, large)
		var with := await _picture("%s/cast_%s.png" % [_shots, id])
		shadows.set_process(false)
		shadows._sheet.visible = false
		var without := await _picture("%s/cast_%s_none.png" % [_shots, id])
		var darker := 0
		var off := 0
		for y in range(0, with.get_height(), 2):
			for x in range(0, with.get_width(), 2):
				var a := with.get_pixel(x, y)
				var b := without.get_pixel(x, y)
				if b.g - a.g > 0.02:
					darker += 1
					off += int(absf(a.g - b.g * (1.0 - Shadows.DARK)) > 0.02)
		print("stage ", id, ": ", darker, " darker points, ", off, " not by 127/255")
		_expect("there is a shadow", darker > 1000, true)
	stage.free()



func _foes() -> void:
	for file: String in Assets.json("enemies")["drawn"]:
		var made: Dictionary = Assets.json("enemies")["drawn"][file]
		if made.has("faces"):
			_expect("%s: faces that fit" % file.get_file(), made["faces"].size() % 3 == 0 and made["faces"].size() <= Shadows.FACES * 3, true)
	var model := Assets.model("models/enemies/officer.glb")
	root.add_child(model)
	model.rotation.y = 1.0
	var shape: FoeShape = model.find_children("*", "FoeShape", true, false)[0]
	var corners := shape.faces(Vector3(-1.0, -1.0, -1.0), Basis.IDENTITY)
	var tip := Vector3(-30.0, -10.0, -30.0) / sqrt(3.0)
	_expect("the tip is where the light goes", Array(corners).any(func(c: Vector3) -> bool: return (c - shape._skeleton.get_bone_global_pose(0).origin).distance_to(tip) < 0.01), true)
	model.free()
	_distances()


func _distances() -> void:
	# solid up to one distance ahead of the eye and gone at the other, whatever hangs on it as well
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	for file: String in ["flyer", "chute", "chute_falls"]:
		var body := Assets.model("models/enemies/%s.glb" % file)
		var hung := Assets.model("models/enemies/flyer_flame.glb")
		root.add_child(body)
		root.add_child(hung)
		var shape: FoeShape = body.find_children("*", "FoeShape", true, false)[0]
		shape.also.append(hung)
		var near := float(shape.made["near"])
		var far := float(shape.made["far"])
		var seen := []
		for ahead: float in [near - 40.0, (near + far) * 0.5, far + 40.0, near - 40.0]:
			body.position = Vector3(0.0, 0.0, -ahead)
			shape._process(0.0)
			seen.append([snappedf(shape._clear, 0.1), hung.find_children("*", "MeshInstance3D", true, false).any(func(m: MeshInstance3D) -> bool: return m.has_meta(Fade.KEPT))])
		_expect("%s fades" % file, seen.map(func(s: Array) -> float: return s[0]), [0.0, 0.5, 1.0, 0.0])
		_expect("and what hangs on it", seen.map(func(s: Array) -> bool: return s[1]), [false, true, true, false])
		body.free()
		hung.free()
	camera.free()


func _lights() -> void:
	var light := StageLight.new("2", 6)
	_expect("the light of a block", light.color, Vector3(255, 255, 191))
	light.enter(4)
	for i in 5:
		light.tick()
	_expect("half way to another", light.shade.snapped(Vector3.ONE * 0.1), Vector3(73.5, 63.5, 79))
	for i in 9:
		light.tick()
	_expect("and there after ten ticks", light.way.snapped(Vector3.ONE * 0.001), Vector3(-1, -1, 1))
	_expect("the last stage has one of its own", StageLight.new("last", -1).way.snapped(Vector3.ONE * 0.001), Vector3(-0.01, -0.6, 0.04))


func _depths(shadows: Shadows, large: Node3D) -> void:
	# what the light has of the large body is as deep as the corners of the body are
	var body: MeshInstance3D = large.find_children("*_shadow", "MeshInstance3D", true, false)[0]
	var skeleton: Skeleton3D = body.get_node(body.skeleton)
	var bone := body.skin.get_bind_bone(0) if body.skin.get_bind_bone(0) >= 0 else skeleton.find_bone(body.skin.get_bind_name(0))
	var to_light := shadows._lights[1].global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(bone) * body.skin.get_bind_pose(0)
	var first := INF
	for corner: Vector3 in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		first = minf(first, -(to_light * corner).z)
	var picture := shadows._views[1].get_texture().get_image()
	var found := INF
	for y in range(0, Shadows.SIZE, 2):
		for x in range(0, Shadows.SIZE, 2):
			var point := picture.get_pixel(x, y)
			if point.r8 >= 128:
				found = minf(found, ((point.r8 - 128) << 14 | (point.g8 - 128) << 7 | point.b8 - 128) / 2097151.0 * Shadows.DEPTH)
	_expect("the light has the depth %.1f as %.1f" % [first, found], absf(first - found) < 1.0, true)


func _picture(file: String) -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.save_png(file)
	return picture
