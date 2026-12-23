extends SceneTree
# Walks through the garage the way a player does: the stops, the two maps, the choice of the skater, a race against a friend and somebody
# who asks to join. With -- --shots=FOLDER it saves a picture of every step (needs a window, not --headless).

var _failed := 0
var _shots := ""
var _garage: Node
var _left: Array = []


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_garage._unhandled_input(event)


func _calm(limit := 400) -> void:
	# until nothing fades or moves
	await _ticks(2)
	for i in limit:
		if _left.size() > 0 or not _garage._busy() and _garage._bars == _garage.BAR_STEPS and _garage._heading == 0:
			return
		await physics_frame
	_expect("the garage comes to rest", false, true)


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _open(prepare: Callable) -> void:
	if _garage:
		_garage.queue_free()
		await process_frame
	Progress.game = Progress.new()
	prepare.call(Progress.game)
	_left = []
	_garage = load("res://scripts/screens/garage.gd").new()
	_garage.finished.connect(func(next: String, info: Dictionary) -> void: _left = [next, info])
	root.add_child(_garage)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.trim_prefix("--shots=")
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	await _open(func(_game: Progress) -> void: pass)
	_expect("a new game names the chapter", _garage._mode, _garage.CHAPTER)
	await _ticks(40)
	await _shot("chapter")
	await _ticks(100)
	await _calm()
	_expect("then shows the stop of the town", [_garage._mode, _garage._stop], [_garage.MAIN, _garage.TOWN])
	for stop in [_garage.TOWN, _garage.RECORDS, _garage.TUNES, _garage.SETTINGS, _garage.GRAFFITI]:
		_expect("stop", _garage._stop, stop)
		await _shot("stop_%d" % stop)
		_press("right")
		await _calm()
	_expect("and around again", _garage._stop, _garage.TOWN)
	_press("confirm")
	await _calm()
	_expect("the map offers the first mission", [_garage._mode, _garage._map.open.count(true), _garage._map.choice], [_garage.MAP, 1, 0])
	await _shot("map_first")
	_press("confirm")
	await _calm()
	_expect("the only skater", [_garage._mode, _garage._who, _garage._step(0, 1)], [_garage.SELECT, 0, 0])
	await _shot("select_first")
	_press("confirm")
	await _ticks(60)
	await _shot("greeting")
	for i in 300:
		await physics_frame
		if _left.size() > 0:
			break
	_expect("into the first mission", _left, ["loading", {"character": 0, "stage": "1", "mission": 0, "rival": -1}])
	await _open(func(game: Progress) -> void:
		game.done.fill(true)
		game.round_number = 1
		game.characters.fill(Progress.JOINED))
	await _calm()
	_press("confirm")
	await _calm()
	_expect("a later round offers races, tags and the way across", _garage._map.open.count(true), 10)
	await _shot("map_later")
	_garage._map.choice = 16
	_garage._map._show_choice()
	await _ticks(20)
	await _shot("map_race")
	_press("confirm")
	await _calm()
	_expect("nobody races against themselves", [_garage._who != 0, _garage._can_pick(0)], [true, false])
	for i in 13:
		_press("right")
		await _calm()
		await _ticks(20)
		await _shot("select_%02d" % _garage._who)
	_press("confirm")
	for i in 600:
		await physics_frame
		if _garage._picking_rival and _garage._bars == _garage.BAR_STEPS and not _garage._busy():
			break
	_expect("then the rival is shown", [_garage._picking_rival, _garage._who], [true, 0])
	await _shot("rival")
	await _open(func(game: Progress) -> void:
		game.done.fill(true)
		game.done[0x1B] = false
		game.done[0x16] = true
		game.characters.fill(Progress.JOINED))
	await _calm()
	_expect("the uptown is the first stop while it is new", _garage._stop, _garage.NEW_TOWN)
	await _shot("stop_uptown")
	_press("confirm")
	await _calm()
	_expect("with one mission", [_garage._map.town, _garage._map.choice], [false, 1])
	await _shot("map_uptown")
	for who in [5, 3]:
		await _open(func(game: Progress) -> void:
			game.done[1] = true
			game.characters[who] = Progress.CHALLENGE)
		await _calm()
		_press("confirm")
		await _ticks(50)
		await _shot("waiting")
		for i in 400:
			await physics_frame
			if _garage._mode == _garage.ASK and not _garage._busy() and _garage._bars == _garage.BAR_STEPS:
				break
		_expect("somebody asks to join", [_garage._mode, _garage._asks[0]], [_garage.ASK, who])
		await _shot("ask_%d" % who)
		_press("confirm")
		await _ticks(5)
		await _shot("ask_box_%d" % who)
		if who == 5:
			_press("confirm")
			await _calm()
			_expect("then the skater is picked", [_garage._mode, _garage._area, _garage._mission], [_garage.SELECT, 0, 5])
		else:
			await _ticks(60)
			_expect("the pair takes it on itself", _left, ["loading", {"character": 6, "stage": "1", "mission": 6, "rival": 0}])
	print("garage_check: ", "ok" if _failed == 0 else str(_failed) + " failed")
	quit(int(_failed > 0))
