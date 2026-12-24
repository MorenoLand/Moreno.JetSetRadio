extends SceneTree
# Rides the rail beside the stairs of stage 5 up and down, past its three landings, where it turns back on itself, and stands on
# narrow tops of walls, which nobody stays on.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/rail_check.gd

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
	stage.data = {"stage_id": "5", "stage": Assets.model("models/stage5.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	stage.set_physics_process(false)
	var one: Skater = stage._skater
	one.waiting = false
	for turns: bool in [true, false]:
		one.stairs_rail = turns
		var up := await _ride(one, Vector3(166.0, 45.0, 111.0), 0.0, 1.0)
		var down := await _ride(one, Vector3(174.0, 157.0, 112.0), 0.0, 1.0)
		var back := await _ride(one, Vector3(174.0, 157.0, 112.0), PI, -1.0)
		print("with the turn: %s, up %s, down %s, backwards %s" % [turns, up, down, back])
		if turns:
			_expect("up all four flights", up[0], 4)
			_expect("down all four flights", down[0], 4)
			_expect("down them backwards", back[0], 4)
	for top: Array in [[Vector3(-181.0, 80.0, -950.0), 0.0], [Vector3(-181.0, 80.0, -950.0), PI / 2.0], [Vector3(-181.0, 48.0, -300.0), PI]]:
		var stood := await _stand(one, top[0], top[1])
		print("top of a wall: ", stood)
		_expect("nobody stays on a narrow top", [stood[0], stood[1] > 0 and stood[1] < 300], [Skater.NARROW_TYPE, true])
	print("rail_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


# The type of the surface the skater was put on, the ticks until it was off it, and where that was
func _stand(one: Skater, at: Vector3, heading: float) -> Array:
	var hit := one.probe.ground(at + Vector3.UP * 5.0, at + Vector3.DOWN * 5.0)
	if hit.is_empty():
		return [-1, 0]
	one.place(hit["position"], heading)
	one.waiting = false
	one.speed = 0.0
	one._step_way = heading
	one._step_pace = 0.0
	for i in 300:
		one.tick(0.0)
		await physics_frame
		if one.mode != Skater.MODE_GROUND or i > 2 and one._surface != Skater.NARROW_TYPE:
			return [one._hit_type(hit), i, one.global_position.round()]
	return [one._hit_type(hit), 300, one.global_position.round()]


# The number of flights the skater was on and where the ride ended
func _ride(one: Skater, from: Vector3, heading: float, way: float) -> Array:
	var hit := one.probe.ground(from + Vector3.UP * 12.0, from + Vector3.DOWN * 12.0, 4)
	if hit.is_empty():
		return [0, "no rail"]
	one.place(hit["position"], heading)
	one.waiting = false
	one.speed = 2.0 * way * Skater.TICK
	one._step_rise = 0.0
	one._step_way = heading
	one._step_pace = 2.0 * way
	one._start_grind(hit)
	var flights := {}
	var ticks := 0
	while one.mode == Skater.MODE_GRIND and ticks < 400:
		ticks += 1
		one.speed = 2.0 * way * Skater.TICK
		one.tick(0.0)
		var at := one.global_position
		if at.z > 97.0 and at.z < 143.0:
			flights[0 if at.y < 68.0 else 1 if at.y < 103.0 else 2 if at.y < 136.0 else 3] = true
		await physics_frame
	return [flights.size(), ticks, one.global_position.round()]
