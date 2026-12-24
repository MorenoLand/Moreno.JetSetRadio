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
	print("camera_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _put(one: Skater, camera: ChaseCamera, at: Vector3, heading: float) -> void:
	var hit := one.probe.ground(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0)
	one.place(hit["position"], heading)
	one._surface = one._hit_type(hit)
	one.ground_y = one.global_position.y
	camera.snap()
