extends SceneTree
# The camera goes up on a slope with a drop ahead, stays down facing up the slope, and comes down again on the flat.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/camera_check.gd

var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good: bool = str(got) == str(wanted)
	_failed += 0 if good else 1
	print("%s %s: %s%s" % ["ok  " if good else "FAIL", what, got, "" if good else " instead of %s" % wanted])


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": "2", "stage": Assets.model("models/stage2.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	stage.set_physics_process(false)
	var one: Skater = stage._skater
	var camera: ChaseCamera = stage._chase
	_put(one, camera, Vector3(110.0, -27.0, 247.0), PI / 2.0)
	_expect("the slope is one of the list", ChaseCamera.SLOPES.has(one._surface), true)
	var seen := []
	for i in 20:
		camera.tick()
		seen.append(camera.lift)
	print("down the slope: ", seen)
	_expect("up two a tick from the second on", seen.slice(0, 4), [0.0, 2.0, 4.0, 6.0])
	_expect("and no more than thirty", seen[-1], 30.0)
	one._surface = 0
	camera.tick()
	_expect("down again off the slope", camera.lift, 28.0)
	one.ground_y -= 5.0
	camera.tick()
	_expect("held in the air", camera.lift, 28.0)
	_put(one, camera, Vector3(110.0, -27.0, 247.0), -PI / 2.0)
	for i in 20:
		camera.tick()
	_expect("facing up the slope", camera.lift, 0.0)
	_stick(one, camera, stage)
	print("camera_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


# The right stick turns the eye round the point looked at by five a second at 255, between one and two from straight up, and lets go.
func _stick(one: Skater, camera: ChaseCamera, stage: Node) -> void:
	_put(one, camera, Vector3(110.0, -27.0, 247.0), -PI / 2.0)
	for i in 30:
		camera.tick()
	var angles := func() -> Vector2:
		var way := camera.look - camera.eye
		return Vector2(atan2(way.z, way.x), acos(way.y / way.length()))
	var before: Vector2 = angles.call()
	camera.tick(Vector2(127.0, 0.0))
	_expect("a tick to the right", snappedf(wrapf(angles.call().x - before.x, -PI, PI), 0.0001), snappedf(127.0 * 5.0 / 255.0 / 30.0, 0.0001))
	for i in 60:
		camera.tick(Vector2(0.0, 127.0))
	var low: float = angles.call().y
	_expect("held down it looks down to two", low > 1.85 and low <= 2.0001, true)
	for i in 60:
		camera.tick(Vector2(0.0, -128.0))
	var high: float = angles.call().y
	_expect("held up it looks up to one", high >= 0.9999 and high < 1.15, true)
	camera.tick()
	camera.tick()
	_expect("let go it is back at its height", snappedf(angles.call().y - before.y, 0.01), 0.0)
	for step: Array in [["look_right", 1.0, Vector2(127.0, 0.0)], ["look_up", 1.0, Vector2(0.0, -128.0)], ["look_left", 0.2, Vector2.ZERO], ["look_down", 0.5, Vector2(0.0, 64.0)]]:
		Input.action_press(step[0], step[1])
		_expect("%s %s" % [step[0], step[1]], stage._right_stick(), step[2])
		Input.action_release(step[0])
	for button: Array in [[MOUSE_BUTTON_LEFT, ["jump", "confirm"]], [MOUSE_BUTTON_RIGHT, ["boost"]], [MOUSE_BUTTON_MIDDLE, ["spray"]]]:
		var event := InputEventMouseButton.new()
		event.button_index = button[0]
		event.pressed = true
		_expect("mouse button %d" % button[0], button[1].all(func(action: String) -> bool: return event.is_action_pressed(action)), true)
	_expect("the mouse belongs to who skates", stage.plays(), true)
	_expect("the page names the buttons", Controls.rows().map(func(row: Array) -> String: return row[1]).slice(1, 5), ["SPACE / LEFT MOUSE", "SHIFT / RIGHT MOUSE", "C / Z / MIDDLE MOUSE", "Q E R F / MOUSE"])
	stage._mouse = Vector2(3.0, -4.0)
	_expect("the mouse", [stage._right_stick(), stage._right_stick()], [Vector2(6.0, -8.0), Vector2.ZERO])
	print("low ", low, " high ", high)


func _put(one: Skater, camera: ChaseCamera, at: Vector3, heading: float) -> void:
	var hit := one.probe.ground(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0)
	one.place(hit["position"], heading)
	one._surface = one._hit_type(hit)
	one.ground_y = one.global_position.y
	camera.snap()
