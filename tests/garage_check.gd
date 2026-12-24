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


func _open(prepare: Callable, info := {}) -> void:
	if _garage:
		_garage.queue_free()
		await process_frame
	Progress.game = Progress.new()
	prepare.call(Progress.game)
	_left = []
	_garage = load("res://scripts/screens/garage.gd").new()
	_garage.data = info
	_garage.finished.connect(func(next: String, after: Dictionary) -> void: _left = [next, after])
	root.add_child(_garage)


func _to_stop(stop: int) -> void:
	await _calm()
	while _garage._stop != stop:
		_press("right")
		await _calm()
	_press("confirm")
	await _ticks(60)


func _lists() -> void:
	for wanted: Array in [[_garage.RECORDS, ["LEADERBOARDS", "ACHIEVEMENTS"], ["leaderboards", "achievements"]],
			[_garage.SETTINGS, ["HELP & OPTIONS", "STAGE SCORE", "BONUS", "RETURN TO TITLE"], ["options", "", "bonus", "title"]]]:
		await _open(func(game: Progress) -> void: game.done[1] = true)
		await _to_stop(wanted[0])
		_expect("a list", [_garage._mode, _garage._list._lines.map(func(line: BitmapText) -> String: return line.text)], [_garage.LISTS, wanted[1]])
		_press("up")
		_expect("nothing above the first", _garage._list.choice, 0)
		_expect("who is there casts a shadow", _garage._room.find_children("char*_shadow", "MeshInstance3D", true, false).map(func(m: MeshInstance3D) -> bool: return m.visible), range(10).map(func(n: int) -> bool: return _garage._joined(n)) + [_garage._joined(14)])
		await _shot("list_%d" % wanted[0])
		_press("back")
		await _calm()
		_expect("back to the stop", [_garage._mode, _garage._stop, _garage._list], [_garage.MAIN, wanted[0], null])
		for k in wanted[2].size():
			if wanted[2][k] == "":
				continue
			await _open(func(game: Progress) -> void: game.done[1] = true, {"list": wanted[0], "choice": 0})
			await _ticks(2)
			for i in k:
				_press("down")
			_press("confirm")
			_expect("the entry leads on", [_left[0], _left[1].get("page", "title"), _left[1].get("back_data", {}).get("choice", k)], ["title" if wanted[2][k] == "title" else "pages", wanted[2][k], k])


func _records() -> void:
	for whole in [false, true]:
		await _open(func(game: Progress) -> void:
			game.done[1] = true
			game.done[2] = whole
			game.done[3] = whole
			game.characters[3] = Progress.JOINED if whole else Progress.AWAY
			game.percent[0] = 15
			game.results[0][0][0] = [12500, 5, 0, 0]
			game.results[0][1][0] = [4512, 2, 1, 0])
		await _to_stop(_garage.SETTINGS)
		_press("down")
		_press("confirm")
		await _calm()
		var page: GarageRecords = _garage._records
		await _ticks(30)
		_expect("the records are open", [_garage._mode, page.tab, page._state], [_garage.LEAVES, 0, GarageRecords.OPEN])
		_expect("what stands there", _written(page), ["SHIBUYA", "15", "JET!", str(_garage._info["texts"][8]), "12500"] + ([str(_garage._info["texts"][9]), "0", str(_garage._info["texts"][10])] if whole else ["0"]) + ["0", "0"])
		_press("down")
		await _ticks(2)
		_expect("a race is a time", _written(page).slice(2, 7), ["ENGINE!", "1", "LAP  45.12", "2", "-"])
		await _shot("records_race_%d" % int(whole))
		_press("up")
		_press("up")
		await _calm()
		_expect("the last tab lies before the first", [page.tab, page._state], [19 if whole else 11, GarageRecords.SCROLLING if whole else GarageRecords.OPEN])
		await _ticks(30)
		_expect("the leaves in sight", [page._scroll, page._state], [float(page._info["scroll"][4]) if whole else 0.0, GarageRecords.OPEN])
		await _shot("records_last_%d" % int(whole))
		_press("back")
		await _calm()
		_expect("and back to the stop", [_garage._mode, _garage._stop, _garage._records], [_garage.MAIN, _garage.SETTINGS, null])


func _songs() -> void:
	await _open(func(game: Progress) -> void: game.done[1] = true)
	await _to_stop(_garage.TUNES)
	var radio: GarageTunes = _garage._songs
	for step in [["", 0], ["left", 26], ["right", 0], ["right", 1]]:
		if step[0] != "":
			_press(step[0])
		_expect("no name while the dial turns", [radio.song, radio._lines[0].text, radio.ready_to_leave()], [step[1], "", false])
		await _ticks(int(radio._info["frames"]) + 2)
		_expect("the song is found", [radio._lines[0].text, radio.ready_to_leave()], [radio._info["names"][step[1]][0], true])
	await _shot("songs")
	_press("back")
	await _calm()
	_expect("and back to its stop", [_garage._mode, _garage._stop, _garage._songs], [_garage.MAIN, _garage.TUNES, null])


func _paints() -> void:
	await _open(func(game: Progress) -> void:
		game.done[1] = true
		for number in [0x25 + 1, 0x25 + 12, 0x4A + 34]:
			game.graffiti[number] = true
		game.sprayed[0x25] = true)
	await _to_stop(_garage.GRAFFITI)
	var page: GarageGraffiti = _garage._paints
	await _shot("paints_start")
	_press("confirm")
	for step in [["down", 1], ["down", 2], ["down", 2], ["up", 1]]:
		_press(step[0])
		_expect("the size", [page.state, page.row], [GarageGraffiti.SIZE, step[1]])
	await _shot("paints_size")
	_press("confirm")
	for step in [["up", 0], ["left", 0], ["right", 1], ["down", 11], ["right", 12], ["down", 22], ["down", 32], ["down", 32], ["right", 33], ["right", 34], ["right", 34]]:
		_press(step[0])
		_expect("the mark after " + step[0], page.marks, [0, step[1], 0])
	_press("confirm")
	_expect("what was not found is not taken", Progress.game.chosen, [0, 0, 0])
	for way in ["up", "up", "left", "left"]:
		_press(way)
	_press("confirm")
	_expect("a found one is", [page.marks[1], Progress.game.chosen, Graffiti.picture(1) == Assets.texture(Assets.json("graffiti")["256x128"][12])], [12, [0, 12, 0], true])
	await _shot("paints_picture")
	Graffiti.used(1)
	_expect("sprayed for the first time", [Progress.game.sprayed[0x25 + 12], Progress.game.sprayed[0x25 + 1]], [true, false])
	await physics_frame
	Input.action_press("right")
	_press("right")
	for wanted in [[14, 13], [1, 14], [2, 14], [1, 15]]:
		await _ticks(wanted[0])
		_expect("a held key repeats", page.marks[1], wanted[1])
	Input.action_release("right")
	_press("back")
	_press("back")
	_expect("back to the start", page.state, GarageGraffiti.START)
	_press("back")
	await _calm()
	_expect("and back to its stop", [_garage._mode, _garage._stop, _garage._paints], [_garage.MAIN, _garage.GRAFFITI, null])


func _written(page: GarageRecords) -> Array:
	return page._letters.get_children().filter(func(line: Node) -> bool: return not line.is_queued_for_deletion() and line.tint != GarageRecords.SHADOW).map(func(line: Node) -> String: return line.text)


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
	await _lists()
	await _records()
	await _songs()
	await _paints()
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
