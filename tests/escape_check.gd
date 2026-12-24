extends SceneTree
# The ways out after a chase: the way found from every place is the shortest one to an exit, somebody who reports the skater starts it, and
# once he is through an exit the mission goes on and he is left alone.
var _failed := 0
var _stage: Node


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL ", what, ": ", got, " instead of ", wanted)


func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


func _middle(corners: Array) -> Vector3:
	return (_vector(corners[0]) + _vector(corners[1]) + _vector(corners[2])) / 3.0


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	seed(1)
	_ways()
	await _mission()
	print("escape_check: ok" if _failed == 0 else "escape_check: %d failed" % _failed)
	quit(1 if _failed else 0)


func _shortest(route: Dictionary, start: int) -> float:
	# all the lengths to the exits, over and over until none gets shorter
	var far := {start: 0.0}
	var shorter := true
	while shorter:
		shorter = false
		for n in far.keys():
			# one of the ways names a place it does not have: it is an exit, where every way ends
			for link in route["places"][n]["links"] if n < route["places"].size() else []:
				var length: float = far[n] + float(link[1])
				if not far.has(int(link[0])) or length < far[int(link[0])] - 0.001:
					far[int(link[0])] = length
					shorter = true
	return route["exits"].map(func(e: Dictionary) -> float: return far.get(int(e["place"]), INF)).min()


func _ways() -> void:
	var tried := 0
	var between := 0
	for places in Assets.json("missions")["sets"]:
		for block in places:
			for route in block["escapes"]:
				var way := Escape.new()
				way._route = route
				for n in route["places"].size():
					way._find(n)
					var length := 0.0
					for i in way._path.size() - 1:
						length += route["places"][way._path[i + 1]]["links"].filter(func(l: Array) -> bool: return int(l[0]) == way._path[i]).map(func(l: Array) -> float: return float(l[1])).min()
					_expect("from place %d" % n, way._path[-1], n)
					_expect("the shortest way from %d" % n, absf(length - _shortest(route, n)) < 1.0, true)
					tried += 1
				for part in route["between"]:
					way._now = _middle(part["corners"])
					way._now.y = (float(part["corners"][0][1]) + float(part["corners"][1][1])) * 0.5
					var around := way._around()
					_expect("places of the route", around.all(func(n: int) -> bool: return n >= 0 and n < route["places"].size()), true)
					way._find(-1)
					_expect("a way from there", way._path.size() > 0 and way._path[0] >= 0, true)
					between += 1
				way.free()
	print("ways ", tried, ", between two ", between)


func _mission() -> void:
	_stage = load("res://scripts/game/stage.gd").new()
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(skater["file"])), "character": 0, "mission": 3}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage.set_physics_process(false)
	var police: Police = _stage._police
	var way := police.escape
	var signs: WaySign = _stage._sign
	var mission: Mission = _stage._mission
	var player: Skater = _stage._skater
	for event: int in police._groups.keys():
		police.remove(event)
	police.tick(-1)
	var row: Array = mission.rules["routes"][0]
	mission.run([int(row[0])])
	_expect("a way out is given", way._route.is_empty(), false)
	signs.say(WaySign.GONE)
	var route: Dictionary = way._route
	player.global_position = _vector(route["places"][0]["at"])
	way.tick(player.global_position, signs, _stage._camera)
	_expect("nobody is after him", [way.runs, signs.state], [false, WaySign.GONE])
	way.chased_by(0, 3, 50.0)
	way.chased_by(1, 5, 60.0)
	way.tick(player.global_position, signs, _stage._camera)
	_expect("somebody is", [way.runs, way.kind, way.count, signs.state, way._arrows.visible], [true, 0, 3, WaySign.ESCAPE, true])
	for i in 200:
		way.tick(player.global_position, signs, _stage._camera)
		signs.tick(player.global_position, Vector3.FORWARD)
		if i == 100:
			_expect("the text stays", signs.state, WaySign.ESCAPE)
	_expect("only the arrow", signs.state, WaySign.POINTS)
	# along the places to the exit
	var steps := 0
	while way._path.size() > 1 and steps < 40:
		player.global_position = _vector(route["places"][way._path[-2]]["at"])
		way.tick(player.global_position, signs, _stage._camera)
		steps += 1
	_expect("the exit is next", way._at_exit, true)
	print("way of ", steps, " places to exit ", way.exit, " at ", signs.target)
	var exit: Dictionary = route["exits"][way.exit]
	var inside := _middle(exit["corners"])
	inside.y = (float(exit["corners"][0][1]) + float(exit["corners"][1][1])) * 0.5
	player.global_position = inside
	way.tick(inside, signs, _stage._camera)
	_expect("he got away", [way.over, way.runs, signs.state], [true, false, WaySign.ESCAPED])
	mission._open = true
	mission._routes()
	_expect("the trigger ran and gave the next way out", mission._given, [217])
	_expect("the way out is shown", _stage._closing != null, true)
	_expect("only the picture is drawn", [_stage._hud_view.visible, _stage._skater.visible, _stage._police.visible], [false, false, false])
	for unlit: Array in [[13, false], [15, false], [10, true]]:
		var shown := Closing.new()
		_stage.add_child(shown)
		shown.setup(unlit[0], _stage._placed()["closings"][0].filter(func(shot: Variant) -> bool: return shot is Dictionary and not shot.is_empty()).front(), 1)
		var bodies := shown.find_children("*_shadow", "MeshInstance3D", true, false)
		_expect("kind %d has a shadow in the picture" % unlit[0], [bodies.size() > 0, bodies.any(func(body: MeshInstance3D) -> bool: return body.visible)], [true, unlit[1]])
		shown.finish()
	if _stage._closing:
		var ticks := 0
		var heard: Array = []
		var shout: int = Closing.SHOUTS.get(_stage._closing._kind, -1)
		while _stage._closing:
			_stage._physics_process(1.0 / 30.0)
			ticks += 1
			if _stage._closing and _stage._closing.voices.speaks(_stage._closing._first):
				heard.append(ticks)
		_expect("they are heard from tick", heard.slice(0, 1), [Closing.SHOUTS_AT] if shout < 0 and shout != -1 or shout >= 0 and _stage._police.voices.brought.has(shout >> 16) else [])
		_expect("for so long", ticks, 61)
		_expect("all is back", [_stage._hud_view.visible, _stage._skater.visible, _stage._police.visible], [true, true, true])
	# what goes on is silent while a scene plays and comes back, a shout is over
	var voices := EnemyVoices.new()
	_stage.add_child(voices)
	voices.camera = _stage._camera
	voices.feed(0, _stage._camera.global_position)
	voices.say(_stage._skater, EnemyVoices.SHARED + 9)
	voices.tick()
	var sounds := func() -> Array: return [voices._loops[0]["player"].playing, voices.speaks(_stage._skater)]
	_expect("a loop and a shout", sounds.call(), [true, true])
	voices.cut()
	_expect("cut by a scene", sounds.call(), [false, false])
	voices.feed(0, _stage._camera.global_position)
	voices.tick()
	_expect("the loop goes on after it", sounds.call(), [true, false])
	voices.queue_free()
	way.chased_by(0, 3, 5.0)
	_expect("nobody goes for him", way._chased, false)
	for i in 160:
		way.tick(inside, signs, _stage._camera)
	_expect("he is still there", way.over, true)
	way.tick(inside + Vector3(0.0, 1000.0, 0.0), signs, _stage._camera)
	_expect("he left", way.over, false)
	_expect("no sign", signs.state, WaySign.GONE)
	_stage.free()
