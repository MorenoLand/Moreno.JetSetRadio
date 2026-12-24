extends SceneTree
# The faces: which motion plays when, and that everybody who has one carries it on the head. With -- --shots=FOLDER it saves pictures
# (needs a window, not --headless).
const MASKED := [14, 15]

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
	await _everybody()
	await _rivals()
	await _player()
	print("face_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _everybody() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.4, 0.5)
	world.add_child(env)
	for id in Assets.json("skaters")["skaters"].size():
		var body := Assets.model(str(Assets.json("skaters")["skaters"][id]["file"]))
		world.add_child(body)
		var anim := SkaterAnimator.new()
		anim.setup(body)
		anim.wear(id)
		anim.show(anim.pose(anim.slot_of(0x70), 0))
		_expect("%d has a face" % id, anim.face != null, id not in MASKED)
		if anim.face == null:
			body.free()
			continue
		var head: BoneAttachment3D = anim.skeleton().find_children("*", "BoneAttachment3D", true, false)[0]
		for look in [[Face.EVERYDAY, 0], [Face.HURT, 5], [Face.SPEAKS, 5], [Face.SPEAKS, 135]] if _shots != "" else []:
			anim.face._motion = look[0]
			anim.face._frame = look[1]
			anim.face._show()
			await physics_frame
			var at := head.global_position
			camera.look_at_from_position(at + head.global_basis.orthonormalized() * Vector3(0.0, 1.0, 9.0), at + head.global_basis.orthonormalized() * Vector3(0.0, 1.0, 0.0), Vector3.UP)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/face_%02d_%d_%d.png" % [_shots, id, look[0], look[1]])
		body.free()
	world.free()


func _rivals() -> void:
	# three of a gang look different
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.4, 0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	world.add_child(env)
	for id: int in [10, 11, 12, 13]:
		var bodies: Array[Node3D] = []
		var seen := {}
		for slot in 3:
			var body := Assets.model(str(Assets.json("skaters")["skaters"][id]["file"]))
			world.add_child(body)
			bodies.append(body)
			body.position.x = (slot - 1) * 8.0
			var anim := SkaterAnimator.new()
			anim.setup(body)
			anim.wear(id)
			anim.look(id, slot)
			anim.show(anim.pose(anim.slot_of(0x70), 0))
			for mesh: MeshInstance3D in anim.skeleton().find_children("*", "MeshInstance3D", false, false):
				for i in mesh.mesh.get_surface_count():
					var paint := mesh.mesh.surface_get_material(i) as BaseMaterial3D
					if paint.albedo_texture and paint.albedo_texture.get_width() == 256:
						seen[hash(paint.albedo_texture.get_image().get_data())] = slot
		_expect("%d comes in" % id, seen.size(), 3)
		if _shots != "":
			camera.look_at_from_position(Vector3(0.0, 9.0, 26.0), Vector3(0.0, 7.0, 0.0), Vector3.UP)
			for i in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/gang_%d.png" % [_shots, id])
		for body in bodies:
			body.free()
	world.free()


func _player() -> void:
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0, "mission": 6, "block": 0}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 8:
		await physics_frame
	var skater: Skater = stage._skater
	var face: Face = skater.anim.face
	_expect("in good health", face._motion, Face.EVERYDAY)
	_expect("and its motions", skater.anim.weak, false)
	stage._health = stage._hud_view.health_low
	await _ticks(3)
	_expect("at the mark", [face._motion, skater.anim.weak], [Face.EVERYDAY, false])
	stage._health -= 1
	await _ticks(3)
	_expect("below it", [face._motion, skater.anim.weak], [Face.HURT, true])
	_expect("the way he stands", skater.anim.slot_of(0), 96)
	stage._health = stage._hud_view.health_full
	skater.safe = 5
	await _ticks(3)
	_expect("after a hit", [face._motion, skater.anim.weak], [Face.HURT, false])
	await _ticks(5)
	_expect("and later", face._motion, Face.EVERYDAY)
	skater.ending = 1
	await _ticks(200)
	_expect("won", [face._motion, face._frame], [Face.SPEAKS, 159])
	stage.free()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
