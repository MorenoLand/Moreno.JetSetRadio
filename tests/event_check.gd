extends SceneTree
# The scenes inside the stages: every one plays to its end in its time, with its figures where their ways lead and the camera on its own, and
# the mission waits for it and goes on after.
const SAMPLES := {8: 197, 24: 137, 60: 487, 98: 147}

var _failed := 0
var _stage: Node


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL ", what, ": ", got, " instead of ", wanted)


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	seed(1)
	_scenes()
	_put_up()
	await _mission()
	print("event_check: ok" if _failed == 0 else "event_check: %d failed" % _failed)
	quit(1 if _failed else 0)


# What scene 60 puts up in stage 3 is neither seen nor solid before, and is gone again with its block.
func _put_up() -> void:
	var props := StageProps.new()
	root.add_child(props)
	var template := Node3D.new()
	template.add_child(MeshInstance3D.new())
	props.setup("3", {0: template})
	var block := int(props._places.filter(func(place: Array) -> bool: return int(place[0]) == 0)[0][11])
	var there := func() -> Array:
		return props._live.values().filter(func(p: Dictionary) -> bool: return p["kind"]["do"] == "unseen").map(func(p: Dictionary) -> Array:
			return [p["node"].visible, not p["solid"].is_empty() and p["solid"].all(func(shape: CollisionShape3D) -> bool: return not shape.disabled)])
	props._turn_on(block)
	_expect("nothing stands there at first", there.call(), [[false, false]])
	var asked := [0]
	var scene := EventScene.new()
	root.add_child(scene)
	scene.appears.connect(func() -> void:
		asked[0] += 1
		props.appear())
	var camera := Camera3D.new()
	root.add_child(camera)
	scene.setup(Assets.json("events")["60"], camera)
	scene.skip()
	for i in 200:
		scene.tick()
	_expect("scene 60 puts it up once", asked[0], 1)
	_expect("it stands there after the scene", there.call(), [[true, true]])
	props._turn_on(0)
	props._turn_on(block)
	_expect("it is gone with its block", there.call(), [[false, false]])
	scene.finish()
	props.free()
	template.free()


func _scenes() -> void:
	var made: Dictionary = Assets.json("events")
	var camera := Camera3D.new()
	root.add_child(camera)
	var needed := {}
	for mission in Assets.json("missions")["data"]:
		for event in mission["events"] if mission else []:
			if int(event[0]) == Mission.SCENE:
				needed[int(event[1])] = true
	for number: int in needed:
		_expect("scene %d is there" % number, made.has(str(number)), true)
		var scene := EventScene.new()
		root.add_child(scene)
		scene.setup(made[str(number)], camera)
		for bar in scene.bars:
			root.add_child(bar)
		var ticks := 0
		var seen := {}
		var far := 0.0
		while not scene.done and ticks < 2000:
			scene.tick()
			ticks += 1
			for place in scene._figures:
				seen[place] = true
				far = maxf(far, scene._figures[place]["node"].position.length())
		var last: Array = made[str(number)]["steps"][EventScene.SCENE].filter(func(s: Array) -> bool: return int(s[0]) in [EventScene.WAIT, EventScene.UNTIL])
		print("scene ", number, ": ", ticks, " ticks, ", seen.size(), " figures, eye ", camera.position.snapped(Vector3.ONE))
		_expect("scene %d ends" % number, scene.done and not last.is_empty(), true)
		_expect("the figures of scene %d stand in the stage" % number, not seen.is_empty() and far > 1.0 and far < 6000.0, true)
		if SAMPLES.has(number):
			_expect("how long scene %d lasts" % number, ticks, SAMPLES[number])
		scene.finish()


func _mission() -> void:
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"mission": 3, "stage_id": "1", "character": 0, "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"]))}
	root.add_child(_stage)
	for i in 60:
		await physics_frame
	_stage._skater.waiting = false
	_stage._mission.event.emit(Mission.SCENE, [1], 0)
	await physics_frame
	await physics_frame
	_expect("the scene has begun", _stage._scene != null, true)
	_expect("the skater is not there", _stage._skater.visible, false)
	var clock: int = _stage._mission.ticks_left
	var at: Vector3 = _stage._skater.global_position
	for i in 100:
		await physics_frame
	_expect("the clock stands", _stage._mission.ticks_left, clock)
	_expect("the skater stands", _stage._skater.global_position, at)
	_expect("it is not over", _stage._scene != null, true)
	for i in 80:
		await physics_frame
	_expect("it is over", _stage._scene == null, true)
	_expect("the skater is back", _stage._skater.visible, true)
	_expect("the clock goes on", _stage._mission.ticks_left < clock, true)
