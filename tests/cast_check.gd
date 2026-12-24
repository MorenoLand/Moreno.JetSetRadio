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
	_expect("and the light has the skater in the middle", (stage._skater.global_position + Vector3.UP * 8.0).distance_to(shadows._light.global_position + shadows.way * Shadows.REACH) < 12.0, true)
	if _shots != "":
		stage.set_physics_process(false)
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


func _picture(file: String) -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.save_png(file)
	return picture
