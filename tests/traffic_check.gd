extends SceneTree
# The vehicles that drive: one throws the skater who stands in its way, after it has sounded its horn and its lamps have grown, and the two
# trains go by and are gone. With -- --shots=FOLDER it saves pictures (needs a window, not --headless).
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
	await _cars()
	await _trains()
	print("traffic_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _enter(member: int) -> Node:
	var stage: Node = load("res://scripts/game/stage.gd").new()
	var id: String = Progress.STAGES[int(Assets.json("missions")["data"][member]["blocks"][0]["slot"])]
	stage.data = {"stage_id": id, "stage": Assets.model("models/stage%s.glb" % id), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0, "mission": member}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 300:
		await physics_frame
		if stage._path.is_empty() and stage._scene == null and stage._scene_due < 0:
			break
	return stage


func _cars() -> void:
	var stage := await _enter(32)
	var me: Skater = stage._skater
	_expect("cars drive", stage._traffic.size() > 0, true)
	var car: Dictionary = stage._traffic.filter(func(one: Dictionary) -> bool: return one["touch"].lamps.size() == 2)[0]
	var count: int = stage._traffic.size()
	stage._drive([0, car["kind"], 0, 0, 100], car["event"])
	_expect("an event brings one", stage._traffic.size(), count)
	var touch: Vehicle = car["touch"]
	var hurts: Array[int] = []
	me.hurt.connect(func(amount: int) -> void: hurts.append(amount))
	var ahead: Transform3D = car["now"]
	me.global_position = ahead.origin + ahead.basis.z.normalized() * 95.0
	me.reset_motion()
	me.heading = atan2(-ahead.basis.z.x, -ahead.basis.z.z)
	var honked := false
	var widest := 0.0
	var seen := false
	for i in 90:
		await physics_frame
		honked = honked or stage._police.voices.speaks(touch)
		widest = maxf(widest, touch.lamps[0].scale.x)
		if widest > 2.9 and not seen:
			seen = true
			await _shot("traffic_horn")
		if not hurts.is_empty():
			break
	_expect("the horn", honked, true)
	_expect("the lamps grow", widest, Vehicle.BRIGHT)
	_expect("it hits him once", hurts.size(), 1)
	_expect("he is thrown", me._crash_air, true)
	await _shot("traffic_hit")
	stage._mission_event(Mission.TRAFFIC_GOES, [car["event"]], 0)
	_expect("one is gone", stage._traffic.size(), count - 1)
	stage._mission_event(Mission.NO_TRAFFIC, [], 0)
	_expect("all are gone", [stage._traffic.size(), stage._police.driving.size()], [0, 0])
	stage.free()


func _trains() -> void:
	var stage := await _enter(40)
	var me: Skater = stage._skater
	var before: int = stage._traffic.size()
	for n in 2:
		stage._mission_event(Mission.TRAINS, [n, 0, 100], 0)
		stage._mission_event(Mission.TRAINS, [n, 0, 100], 0)
	_expect("two trains", stage._traffic.size(), before + 2)
	var train: Dictionary = stage._traffic[-2]
	_expect("where it starts", train["now"].origin, Vector3(-136.0, 125.00009, 3343.984))
	_expect("four boxes", train["touch"]._boxes.size(), 4)
	train["frame"] = 300.0
	await physics_frame
	await physics_frame
	var at: Transform3D = train["now"]
	_expect("on its way", absf(at.origin.z - (3343.984 - 8333.1124 * 301.0 / 1559.0)) < 6.0, true)
	stage._replay = null
	if _shots != "":
		stage.set_physics_process(false)
		stage._camera.global_position = at.origin + Vector3(110.0, 60.0, 180.0)
		stage._camera.look_at(at.origin + at.basis.z * -200.0)
		await _shot("traffic_train")
		stage.set_physics_process(true)
	me.global_position = at.origin + at.basis.z.normalized() * 60.0
	me.reset_motion()
	var hurts: Array[int] = []
	me.hurt.connect(func(amount: int) -> void: hurts.append(amount))
	for i in 40:
		await physics_frame
		if not hurts.is_empty():
			break
	_expect("a train hits him", hurts.size(), 1)
	for one in stage._traffic.slice(-2):
		one["frame"] = 1555.0
	for i in 8:
		await physics_frame
	_expect("they are gone at the end", stage._traffic.size(), before)
	stage.set_physics_process(false)
	var other: Dictionary = stage._traffic.filter(func(one: Dictionary) -> bool: return one["kind"] != stage.TRAIN)[0]
	var node: MeshInstance3D = other["node"]
	for row: Array in [[80.0, true, 1.0], [50.0, true, 1.0 - 1100.0 / 2975.0], [20.0, false, 0.0], [80.0, true, 1.0]]:
		stage.get_viewport().get_camera_3d().look_at_from_position(node.global_position + Vector3(0.0, 0.6, 0.8) * row[0], node.global_position)
		stage._process(0.0)
		_expect("a car %d from the eye" % row[0], [node.visible, snappedf((node.get_active_material(0) as BaseMaterial3D).albedo_color.a, 0.01) if row[1] else 0.0], [row[1], snappedf(row[2], 0.01)])
		if row[1]:
			await _shot("traffic_eye_%d" % row[0])
	stage.free()


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
