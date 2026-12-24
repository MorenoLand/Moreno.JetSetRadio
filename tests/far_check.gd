extends SceneTree
# What a rival is drawn with by how far ahead of the eye he is: his face and the full body, the shadow, and the simpler body on the same bones.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/far_check.gd   (with --shots=<folder>, not headless: pictures)
var _failed := 0
var _shots := ""


func _initialize() -> void:
	for word in OS.get_cmdline_user_args():
		_shots = word.trim_prefix("--shots=") if word.begins_with("--shots=") else _shots
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	_failed += 0 if str(got) == str(wanted) else 1
	print("%s %s: %s%s" % ["ok  " if str(got) == str(wanted) else "FAIL", what, got, "" if str(got) == str(wanted) else " instead of %s" % str(wanted)])


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": "1", "mission": 2, "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 600:
		await physics_frame
		if stage._path.is_empty() and stage._scene == null and stage._scene_due < 0:
			break
	for i in 45:
		await physics_frame
	stage.set_physics_process(false)
	stage.data["stage"].visible = false
	for slot: int in stage._rivals:
		var rival: Rival = stage._rivals[slot]
		var skeleton := rival.skater.anim.skeleton()
		var bodies := skeleton.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and (str(n.name).ends_with("_skin") or n.name == "far"))
		_expect("two bodies on the bones of %d" % slot, [bodies.size(), bodies.all(func(b: MeshInstance3D) -> bool: return b.skin.get_bind_count() == skeleton.get_bone_count())], [2, true])
		var shadow: Node3D = skeleton.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.is_in_group(Shadows.GROUP)).front()
		var eye := Camera3D.new()
		eye.far = 5000.0
		stage.add_child(eye)
		eye.make_current()
		for row: Array in [[60.0, [true, false], true], [400.0, [true, false], false], [600.0, [false, true], false]]:
			eye.fov = rad_to_deg(2.0 * atan(18.0 / row[0]))
			eye.look_at_from_position(rival.skater.global_position + Vector3(0.0, 8.0, row[0]), rival.skater.global_position + Vector3(0.0, 8.0, 0.0))
			await process_frame
			await process_frame
			_expect("%d from %d away" % [slot, row[0]], [bodies.map(func(b: MeshInstance3D) -> bool: return b.visible), shadow.visible], [row[1], row[2]])
			if _shots != "":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(_shots.path_join("far_%d_%d.png" % [slot, row[0]]))
		eye.free()
	print("far_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)
