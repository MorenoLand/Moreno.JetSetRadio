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


func _picture(name: String) -> void:
	if _shots != "":
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/skate_%s.png" % [_shots, name])
