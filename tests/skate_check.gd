extends SceneTree

# What the skater leaves behind: the streaks at the heels. Needs the exported assets; with -- --shots=FOLDER it saves pictures (needs a
# window, not --headless).
var _failed := 0
var _shots := ""
var _stage: Node
var _stands: Vector3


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
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(skater["file"])), "character": 0}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	for i in 30:
		await physics_frame
	_stage.set_physics_process(false)
	_stands = _stage._skater.global_position
	await _streaks()
	await _strokes()
	await _boosts()
	await _signs()
	await _marks()
	await _hits()
	await _mirrors()
	print("skate_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _streaks() -> void:
	var effects: SkateEffects = _stage._trails
	var streak: Streak = effects._streaks[0]
	var one: Skater = _stage._skater
	one.speed = 1.0 * Skater.TICK
	effects.tick()
	_expect("no streak when slow", streak._strip.get_surface_count(), 0)
	one.speed = 3.0 * Skater.TICK
	var sizes := []
	for i in 14:
		one.global_position += Vector3(sin(one.heading), 0.0, cos(one.heading)) * 1.5
		effects.tick()
		sizes.append(streak._parts[0]["places"].size())
	_expect("a streak grows to ten places", sizes, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 10, 10, 10, 10])
	await _picture("streak")
	one.speed = 0.0
	sizes = []
	for i in 9:
		effects.tick()
		sizes.append(streak._parts[0]["places"].size() if streak._parts else 0)
	_expect("and gets shorter when it is over", sizes, [9, 8, 7, 6, 5, 4, 3, 2, 0])


func _strokes() -> void:
	# black lines while a skate presses, which stay for 90 ticks and fade in the last 30
	var lines: SkateLines = _stage._trails._lines
	var one: Skater = _stage._skater
	one.speed = 1.5 * Skater.TICK
	one.global_position = _stands
	one.lean = 1.0
	one.anim.motion = 6
	var sizes := []
	for i in 28:
		one.anim.frame = float(i)
		one.global_position += Vector3(sin(one.heading), 0.0, cos(one.heading)) * 1.5
		_stage._trails.tick()
		sizes.append([lines._lines[0].size(), lines._lines[1].size()])
	_expect("the skates press by turns", [sizes[0], sizes[2], sizes[10], sizes[16], sizes[17], sizes[27]], [[0, 1], [2, 3], [10, 0], [16, 3], [17, 4], [0, 14]])
	one.show_orientation()
	_expect("what was pressed stays", lines._left.size(), 2)
	await _picture("lines")
	one.speed = 0.0
	for i in 91:
		_stage._trails.tick()
	_expect("for a while", [lines._left.size(), (lines.mesh as ArrayMesh).get_surface_count()], [0, 0])


func _boosts() -> void:
	var lines: SkateLines = _stage._trails._lines
	var one: Skater = _stage._skater
	var sizes := []
	one.global_position = _stands
	for i in 8:
		one.global_position += Vector3(sin(one.heading), 0.0, cos(one.heading)) * 2.5
		one.anim.marks = SkateLines.BOOST_MARK
		lines.tick(_stage._trails.point, i < 5, true)
		sizes.append([lines._boost, (lines._boosts.mesh as ArrayMesh).get_surface_count()])
		if i == 4:
			await _picture("boost")
	_expect("two strips while it boosts", sizes, [[1, 0], [2, 2], [3, 2], [3, 2], [3, 2], [2, 2], [1, 0], [0, 0]])


func _still() -> void:
	var one: Skater = _stage._skater
	one.global_position = _stands
	one.speed = 0.0
	one.anim.motion = 0
	one.anim.marks = 0
	one.show_orientation()
	for i in 120:
		_stage._trails.tick()


func _signs() -> void:
	# the picture that can be sprayed here grows over the head and goes away again
	_still()
	var effects: SkateEffects = _stage._trails
	var sizes := []
	for size in 3:
		effects.sign_wanted = func() -> int: return size
		for i in 14:
			effects.tick()
		sizes.append(effects._signs.map(func(m: SkateModel) -> bool: return m.visible))
		await _picture("sign%d" % size)
	_expect("one sign for each size", sizes, [[true, false, false], [false, true, false], [false, false, true]])
	effects.sign_wanted = func() -> int: return -1
	sizes = []
	for i in 7:
		effects.tick()
		sizes.append(snappedf(effects._sign_size, 0.01))
	_expect("which gets small again", sizes, [0.83, 0.67, 0.5, 0.33, 0.17, 0.0, 0.0])


func _marks() -> void:
	# the marks of a motion say what is there: sparks on a rail, sparks and dust of a brake, paint
	var effects: SkateEffects = _stage._trails
	var one: Skater = _stage._skater
	for what: Array in [["paint", SkateEffects.SPRAYS], ["grind", SkateEffects.GRINDS], ["brake", SkateEffects.BRAKES], ["dust", SkateEffects.DUST_LEFT | SkateEffects.DUST_RIGHT]]:
		_still()
		one.speed = 3.0 * Skater.TICK
		var seen := []
		for i in 9:
			one.anim.marks = what[1] if i < 6 else 0
			one.global_position += Vector3(sin(one.heading), 0.0, cos(one.heading)) * 1.5
			effects.tick()
			seen.append([effects._spray.visible, effects._grinds.any(_shows), effects._brakes.any(_shows), effects._dust.any(func(d: Dictionary) -> bool: return d["shows"]), effects._once.size()])
			if i == 5:
				await _picture(what[0])
		var n: int = ["paint", "grind", "brake", "dust"].find(what[0])
		_expect(what[0] + " while it is marked", seen[5].slice(0, 4), range(4).map(func(k: int) -> bool: return k == n))
		_expect("and not after", [seen[8].slice(0, 4), seen[8][4]], [[false, false, false, false], 2 if n == 3 else 0])


func _shows(model: SkateModel) -> bool:
	return model.visible


func _hits() -> void:
	var effects: SkateEffects = _stage._trails
	for what: Array in [["heavy", 15, 1], ["star", 8, 1], ["shock", 90, 0], ["blast", 15, 1], ["gas", 6, 1]]:
		_still()
		_stage._skater._feel(what[0])
		var most := 0
		var last := 0
		for i in 130:
			effects.tick()
			most = maxi(most, effects._once.size())
			last = i + 1 if effects._once.size() or not effects._shock.is_empty() else last
			if i == 4:
				await _picture(what[0])
		_expect(what[0] + " shows and ends", [most, last > 0, last < 100], [what[2], true, true])
	_expect("a heavy blow makes the camera nod", _stage._skater.wobble, 9.0)


func _mirrors() -> void:
	# a floor of the second stage shows the skater upside down
	var mirror: SkateMirror = _stage._trails._mirror
	_stage._trails.tick()
	_expect("no mirror on a roof", mirror.visible, false)
	_stage.queue_free()
	await process_frame
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": "2", "stage": Assets.model("models/stage2.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage._skater.waiting = false
	_stage._skater.global_position = Vector3(5.0, -322.0, 556.0)
	_stage._chase.snap()
	for i in 45:
		await physics_frame
	_stage.set_physics_process(false)
	mirror = _stage._trails._mirror
	_expect("a mirror below the floor", [mirror.visible, snappedf(mirror.global_position.y + _stage._skater.global_position.y, 1.0), mirror.global_basis.determinant() < 0.0], [true, -645.0, true])
	var sheer: Array[BaseMaterial3D] = []
	for mesh: MeshInstance3D in _stage.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count() if mesh.mesh else 0:
			var under := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if under and under.resource_name.begins_with("sheer"):
				sheer.append(under)
	_expect("water takes shadows after it is drawn", [sheer.size() > 0, sheer.all(func(one: BaseMaterial3D) -> bool: return one.next_pass is ShaderMaterial and one.next_pass.render_priority > one.render_priority and one.next_pass.get_shader_parameter("picture") == one.albedo_texture)], [true, true])
	_stage._skater.global_position += Vector3(-9.0, 0.0, 10.0)
	_stage._trails.tick()
	var at: Vector3 = _stage._skater.global_position
	for i in 4:
		_stage._camera.look_at_from_position(at + Vector3(0.0, 9.0, 24.0).rotated(Vector3.UP, i * PI / 2.0), at + Vector3.UP * 2.0)
		await _picture("mirror%d" % i)
	var block := MeshInstance3D.new()
	block.mesh = BoxMesh.new()
	block.mesh.size = Vector3(8.0, 2.0, 8.0)
	_stage.add_child(block)
	Shadows.casts(block, true)
	block.global_position = at + Vector3(0.0, 40.0, 0.0) - Vector3(_stage._light.way.x, 0.0, _stage._light.way.z) / absf(_stage._light.way.y) * 40.0
	_stage._camera.look_at_from_position(at + Vector3(0.0, 30.0, 24.0), at)
	await _picture("water")


func _picture(name: String) -> void:
	if _shots != "":
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/skate_%s.png" % [_shots, name])
