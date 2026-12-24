extends SceneTree
# What the parked cars of two missions do: they rock under the skater, a blast throws one up and leaves a wreck, a tank flattens one, and
# fire spreads over one and burns it out.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/cars_check.gd   (with --shots=<folder>, not headless: pictures)

const CASES := [["1", 5], ["3", 27]]
var _failed := 0
var _shots := ""
var _stage: Node


func _initialize() -> void:
	for word in OS.get_cmdline_user_args():
		_shots = word.trim_prefix("--shots=") if word.begins_with("--shots=") else _shots
	_run.call_deferred()


func _expect(what: String, good: bool, got: Variant = "") -> void:
	_failed += 0 if good else 1
	print("%s %s %s" % ["ok  " if good else "FAIL", what, got])


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	for row: Array in CASES:
		_stage = load("res://scripts/game/stage.gd").new()
		_stage.data = {"stage_id": row[0], "mission": row[1], "stage": Assets.model("models/stage%s.glb" % row[0]),
				"skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
		root.add_child(_stage)
		while not _stage._started:
			await physics_frame
		await _look(row[0])
		_stage.queue_free()
		await process_frame
		await process_frame
	print("cars_check: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	quit(1 if _failed else 0)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _one(what: String, but: Array) -> ParkedCar:
	for car: ParkedCar in _stage._parked.cars:
		if car._how.get(what, false) and not but.has(car):
			return car
	return null


func _picture(name: String, car: ParkedCar) -> void:
	if _shots == "":
		return
	var seen := Camera3D.new()
	_stage.add_child(seen)
	seen.fov = 50.0
	seen.look_at_from_position(car._place.origin + Vector3(45.0, 40.0, 60.0), car._place.origin + Vector3.UP * 12.0)
	seen.make_current()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join("cars_%s.png" % name))
	seen.queue_free()
	await process_frame


func _solid_at(car: ParkedCar) -> Node:
	var hit: Dictionary = _stage._skater.probe.ground(car._place.origin + Vector3.UP * Blast.ABOVE, car._place.origin, 3)
	return hit.get("collider") as Node


func _look(name: String) -> void:
	var cars: ParkedCars = _stage._parked
	var skater: Skater = _stage._skater
	print("stage %s: %d cars" % [name, cars.cars.size()])
	_expect("every kind with a model is drawn", cars.cars.all(func(car: ParkedCar) -> bool: return car._shown != null or not _stage._car_templates.has("car_%d" % car.get_meta("kind"))))
	var used: Array = []
	# the skater comes down on a car
	var car := _one("rocks", used)
	used.append(car)
	await _picture(name + "_before", car)
	skater.global_position = car._place * Vector3(4.0, 40.0, 8.0)
	skater.reset_physics_interpolation()
	var most := 0
	for i in 300:      # some missions hold the skater for a while first
		await physics_frame
		if most > 0:
			break
		most = maxi(most, absi(car._angle.x) + absi(car._angle.y))
	_expect("it rocks under the skater", most > 0, most)
	skater.global_position = car._place.origin + Vector3(300.0, 60.0, 300.0)
	await _ticks(200)
	_expect("and comes to rest where it was", absi(car._angle.x) + absi(car._angle.y) <= 10, car._angle)
	# a blast beside it
	car = _one("blast", used)
	used.append(car)
	var before := car._shown
	_stage._police.burst(car._place.origin)
	await _ticks(5)
	_expect("a blast throws it up", car.state == ParkedCar.JUMPS, car.state)
	await _ticks(4)
	_expect("nothing is solid while it flies", _solid_at(car) == null or _solid_at(car).get_parent() != car)
	await _picture(name + "_blast", car)
	var high: float = car._parts[1].position.y
	await _ticks(50)
	_expect("and a wreck comes down", car.state == ParkedCar.STANDS and car._shown != before and high > 0.0 and is_zero_approx(car._parts[2].position.y), [car.state, high])
	_expect("that is solid", _solid_at(car) != null and _solid_at(car).get_parent() == car)
	await _picture(name + "_wreck", car)
	_stage._police.burst(car._place.origin)
	await _ticks(20)
	_expect("a second blast does nothing to it", car.state == ParkedCar.STANDS)
	await _ticks(60)
	_expect("the effects are over", cars._effects.is_empty(), cars._effects.size())
	# a tank
	car = _one("tank", used)
	if car:
		used.append(car)
		ParkedCar.feels({"collider": _solid_at(car)}, ParkedCar.TANK)
		await _ticks(4)
		_expect("a tank flattens one", car._solid == car._flat and not car._how["blast"] and not car._flat.is_empty())
		_expect("the flat one is solid", _solid_at(car) != null and str(_solid_at(car).get_meta("what")).begins_with("flat"))
		await _picture(name + "_flat", car)
	# fire
	car = _one("fire", used)
	if car:
		ParkedCar.feels({"collider": _solid_at(car)}, ParkedCar.FIRE)
		var flames := 0
		for i in 60:
			await physics_frame
			flames = maxi(flames, cars.flames.size())
		_expect("fire burns on one", flames >= 1 and flames <= ParkedCars.FLAMES, flames)
		var roof: Vector3 = _stage._skater.probe.ground(car._place.origin + Vector3.UP * Blast.ABOVE, car._place.origin, 1).get("position", Vector3.INF)
		_expect("and finds where to spread", ParkedCars._finds(car, roof + Vector3.UP).distance_to(roof) < 1.5 and ParkedCars._finds(car, roof + Vector3.UP * 5.0) == Vector3.INF, roof)
		await _picture(name + "_fire", car)
		before = car._shown
		await _ticks(75)
		_expect("and burns it out", car._shown != before and cars.flames.is_empty(), cars.flames.size())
