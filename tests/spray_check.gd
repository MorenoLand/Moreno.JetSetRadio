extends SceneTree
# The camera of the large spots: a motion the spot allows for every step, about the skater, and the view of somebody who stands near.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/spray_check.gd [-- --shots=DIR]
var _stage: Node
var _failed := 0
var _shots := ""


func _initialize() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	_failed += 0 if str(got) == str(wanted) else 1
	print("%s %s: %s%s" % ["ok  " if str(got) == str(wanted) else "FAIL", what, got, "" if str(got) == str(wanted) else " instead of %s" % str(wanted)])


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	for a in OS.get_cmdline_user_args():
		_shots = a.substr(8) if a.begins_with("--shots=") else _shots
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(_stage)
	while not _stage._started or not _stage._path.is_empty():
		await physics_frame
	var tagger: Tagger = _stage._tagger
	var list: Array = _stage._spots.list
	tagger.cans = 20
	var large := range(list.size()).filter(func(i: int) -> bool: return not (list[i]["data"]["points"] as Array).is_empty() and not (list[i]["data"]["watch"] as Array).is_empty())
	var sp: Dictionary = list[large[0]]
	var seen := {}
	tagger.camera.others = func() -> Array: return []
	tagger.start(large[0])
	for step in 5:
		await _ticks(20)
		var view := tagger.camera
		seen[view._number] = true
		_expect("motion %d is allowed" % view._number, int(sp["data"]["mask"]) >> view._number & 1, 1)
		_expect("the camera is there", [_stage._camera.global_position.is_equal_approx(view.eye), view.eye.distance_to(_stage._skater.global_position) < 130.0], [true, true])
		await _shot("step%d" % step)
		tagger._place_at_point()
	_expect("the motions take turns", seen.size() > 1, true)
	var inside := Vector3.ZERO
	for v: Array in sp["data"]["watch"][0]["volume"]:
		inside += Vector3(v[0], v[1], v[2]) / 6.0
	tagger.camera.others = func() -> Array: return [inside]
	await _ticks(2)
	tagger._place_at_point()
	await _ticks(1)
	var eye: Array = sp["data"]["watch"][0]["eye"]
	_expect("the eye of the volume", _stage._camera.global_position.distance_to(Vector3(eye[0], eye[1], eye[2])) < 0.01, true)
	_expect("looks at the one who stands there", tagger.camera._seen["target"], inside)
	await _shot("seen")
	await _ticks(int(float(sp["data"]["watch"][0]["seconds"]) * 30.0) + 2)
	var chest: Vector3 = _stage._skater.global_position + _stage._skater.basis.y * ChaseCamera.CHEST
	_expect("and swings to the skater", tagger.camera.look.distance_to(chest) < 0.01, true)
	await _shot("swung")
	Input.action_press("jump")
	await _ticks(2)
	Input.action_release("jump")
	_expect("the camera stands behind the skater again", [tagger.tag.is_empty(), _stage._chase.eye_shown.distance_to(_stage._skater.global_position) < 60.0], [true, true])
	print("spray_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _shot(name: String) -> void:
	if _shots.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/spray_%s.png" % [_shots, name])
