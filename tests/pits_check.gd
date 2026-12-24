extends SceneTree
# A skater falls into the water of stage 1: it splashes for every tick he is in it, and he is put back. With -- --shots=FOLDER it saves a
# picture (needs a window, not --headless).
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
	root.add_child(Sound.new())
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 600:
		await physics_frame
		if stage._path.is_empty() and stage._scene == null and stage._scene_due < 0:
			break
	for i in 30:
		await physics_frame
	var me: Skater = stage._skater
	var pit: Dictionary = stage._pits._districts["0"]
	stage._props._turn_on(0)
	var here: int = stage._props.district()
	_expect("a district with water", here, 0)
	var middle := Vector3.ZERO
	for corner: Array in pit["boxes"][0]:
		middle += Vector3(corner[0], corner[1], corner[2]) / pit["boxes"][0].size()
	print("district ", here, ", pit at ", middle)
	me.global_position = middle
	me.reset_motion()
	me.mode = Skater.MODE_AIR
	stage._chase.snap()
	stage._camera.global_position = middle + Vector3(0.0, 60.0, 90.0)
	var inside := 0
	var most := 0
	var voiced := false
	var first: SkateModel = null
	var began := false
	var lived := 0
	for i in 90:
		stage.set_physics_process(false)
		stage._physics_process(1.0 / 30.0)
		inside += int(not stage._pits.splashes.is_empty() and stage._pits.splashes[-1].frame == Pits.RATE)
		most = maxi(most, stage._pits.splashes.size())
		if not began and most > 0:
			began = true
			first = stage._pits.splashes[0]
			_expect("at the water", [first.global_position.y, first.global_basis.get_scale()], [Pits.LEVELS.get(here, Pits.LEVEL), Vector3.ONE * 2.0])
			_expect("the bank of the stage ends before its sound", stage._police.voices.speaks(first), false)
		lived += int(is_instance_valid(first) and first in stage._pits.splashes)
		if i == 14 and _shots != "":
			stage._camera.look_at_from_position(first.global_position + Vector3(60.0, 40.0, 60.0), first.global_position)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_shots.path_join("pit_splash.png"))
		await process_frame
	_expect("it splashes", most > 0, true)
	_expect("for so long", lived, 34)
	_expect("all are gone", stage._pits.splashes.size(), 0)
	_expect("he is back", me.global_position.distance_to(Vector3(pit["place"][0], pit["place"][1], pit["place"][2])) < 20.0, true)
	print("ticks in the water: ", inside, ", at once: ", most)
	print("pits_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)
