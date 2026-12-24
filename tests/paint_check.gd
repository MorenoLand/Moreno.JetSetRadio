extends SceneTree
# Makes a graffiti by hand: the size, strokes on both layers, taking one back, erasing, clearing, storing it and choosing it from the
# list. What it stores goes to a folder of its own. With -- --shots=FOLDER it saves pictures (needs a window, not --headless).

const FOLDER := "user://graffiti_check"
var _failed := 0
var _shots := ""
var _page := GarageGraffiti.new()


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _press(actions: Array) -> void:
	for action: String in actions:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		_page.press(event)


func _hold(keys: Array, ticks: int) -> void:
	for down in [true, false]:
		for key: Key in keys:
			var event := InputEventKey.new()
			event.physical_keycode = key
			event.pressed = down
			Input.parse_input_event(event)
		Input.flush_buffered_events()
		if down:
			for i in ticks:
				_page.tick()
	_page.tick()


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _points(layer: int) -> int:
	var picture := _page.painter.layers[layer]
	var count := 0
	for y in picture.get_height():
		for x in picture.get_width():
			count += int(picture.get_pixel(x, y).a > 0.0)
	return count


func _forget() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func _type() -> void:
	var page := _page.letters
	_expect("the letters come first", [_page._types, page.mode, page.choice], [true, GraffitiLetters.TYPE, 0])
	_press(["down", "down", "right"])
	_expect("a key", GraffitiLetters.LATIN[page.choice], "B")
	_press(["left", "confirm", "down", "confirm", "right", "confirm"])
	_expect("three letters", page.letters.map(func(one: Dictionary) -> String: return one["name"]), ["A", "K", "L"])
	_expect("side by side", page.letters[0]["shift"].x < page.letters[1]["shift"].x and page.letters[1]["shift"].x < page.letters[2]["shift"].x, true)
	await _shot("letters_keys")
	_press(["up", "up", "up"])
	_expect("a wide key", page.choice, 0)
	_press(["right", "right", "confirm", "confirm", "right", "right", "confirm"])
	_expect("the second one is cut out", page.letters.map(func(one: Dictionary) -> String: return one["name"]), ["A", "L"])
	_press(["left", "left", "left"])
	_expect("the katakana", [page.choice, page._kana], [3, false])
	_press(["confirm", "down"])
	await _shot("letters_kana")
	_press(["up", "left", "confirm", "back"])
	_expect("to the way out", [page.choice, page._kana], [GraffitiLetters.OUT, false])
	_press(["down", "confirm"])
	_expect("their shape", [page.mode, page.choice, page.chosen], [GraffitiLetters.SHAPE, 0, 2])
	await _shot("letters_shape")
	_press(["confirm"])
	_hold([KEY_D], 10)
	_expect("ten ticks to the right", page.letters.map(func(one: Dictionary) -> Vector2: return one["to"]), [Vector2(0.5, 0.0), Vector2(0.5, 0.0)])
	_expect("half of that shape", Array(page.letters[0]["shares"]).map(func(share: float) -> float: return snappedf(share, 0.001)), [0.5, 0.0, 0.0, 0.5, 0.0])
	_press(["right"])
	_hold([KEY_W], 20)
	_expect("only the first", [page.chosen, page.letters[1]["to"], page.letters[0]["to"].length() > 0.99], [0, Vector2(0.5, 0.0), true])
	await _shot("letters_bent")
	_press(["back", "back", "right", "confirm"])
	_expect("the tools", [page.mode, page.choice], [GraffitiLetters.TOOLS, 0])
	await _shot("letters_tools")
	_press(["confirm", "right"])
	var was: Vector3 = page.letters[0]["shift"]
	_hold([KEY_W], 6)
	_expect("the first one goes up", page.letters[0]["shift"].y > was.y, true)
	_press(["map"])
	_expect("and back", page.letters[0]["shift"], was)
	_press(["back", "right", "right", "confirm"])
	_hold([KEY_D], 30)
	_expect("all turn by thirty degrees", page._whole["turn"], Vector3(0.0, 30.0 * 182.0, 0.0))
	await _shot("letters_turn")
	_press(["back", "right", "confirm", "right", "right"])
	_expect("a wider lens", [page.mode, page.lens], [GraffitiLetters.LENS, 2])
	await _shot("letters_lens")
	_press(["confirm", "right", "confirm", "right", "right", "right", "right"])
	_expect("a pattern", [page.mode, page.pattern], [GraffitiLetters.PATTERN, 4])
	await _shot("letters_pattern")
	_press(["confirm", "right", "confirm"])
	while page._busy:
		await process_frame
	_expect("on to painting", [_page._types, _page.painter.mode], [false, GraffitiPainter.TOOLS])
	if DisplayServer.get_name() != "headless":
		_expect("the letters are there", _points(GraffitiPainter.LETTERS) > 100, true)
	await _shot("letters_painter")
	_press(["right", "right", "right", "right", "right", "confirm"])
	_expect("back at the letters", [_page._types, page.mode, page.choice], [true, GraffitiLetters.TOOLS, GraffitiLetters.TO_PAINT])
	_press(["right", "right", "confirm"])
	while page._busy:
		await process_frame
	_expect("storing them asks", [_page._types, _page.painter.mode], [false, GraffitiPainter.SAVE])
	_press(["right", "confirm"])
	_expect("no leads back", [_page._types, page.mode], [true, GraffitiLetters.TOOLS])
	_press(["left", "left", "confirm"])
	while page._busy:
		await process_frame
	_press(["left", "left", "left", "left", "left"])


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.trim_prefix("--shots=")
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	Progress.game = Progress.new()
	Graffiti.folder = FOLDER
	_forget()
	root.add_child(_page)
	_page.scale = Vector2.ONE * root.size.y / 480.0
	_page.setup(0.0)
	_press(["right", "right", "confirm"])
	_expect("the size of a new one", [_page.state, _page.new_size], [GarageGraffiti.NEW_SIZE, 0])
	_press(["right"])
	await _shot("paint_size")
	_press(["confirm"])
	await _type()
	var painter := _page.painter
	_expect("the painter", [_page.state, painter.picture_size, painter.mode], [GarageGraffiti.PAINTING, Vector2(256, 128), GraffitiPainter.TOOLS])
	await _shot("paint_tools")
	_press(["confirm"])
	_expect("the first colour", [painter.mode, painter.choice, GraffitiPainter.color_of(painter.choice).to_html(false)], [GraffitiPainter.PAINT, 7, "101010"])
	_press(["up", "right"])
	_expect("a red one", [painter.choice, GraffitiPainter.color_of(painter.choice).to_html(false)], [108, "f01038"])
	_press(["left", "left"])
	_expect("the greys", [painter.choice, GraffitiPainter.color_of(painter.choice).to_html(false)], [0x88, "101010"])
	_press(["up", "right"])
	_expect("and back to the colours", painter.choice, 82)
	_press(["down", "right", "right"])
	_hold([KEY_C, KEY_D], 10)
	_expect("ten ticks to the right", painter.at, Vector2(188, 64))
	_expect("the stroke has its colour", painter.layers[2].get_pixel(150, 64).to_html(), "ff1177ff")
	var first := _points(2)
	_expect("and lies on the working layer", [first > 400, _points(0)], [true, 0])
	_press(["map"])
	_expect("a stroke is taken back", _points(2), 0)
	_hold([KEY_C, KEY_A, KEY_W], 12)
	var second := _points(2)
	_hold([KEY_Z, KEY_A], 8)
	_expect("the next one lays it down", [_points(0), _points(2) > 0, _points(2) < second], [second, true, true])
	await _shot("paint_strokes")
	_press(["back"])
	_expect("back at the tools", [painter.mode, painter.choice, _points(2)], [GraffitiPainter.TOOLS, 0, 0])
	var bottom := _points(0)
	_press(["right", "right", "right", "confirm", "right", "right"])
	_expect("four times as large", [painter.mode, painter._zoom], [GraffitiPainter.ZOOM, 2])
	await _shot("paint_zoom")
	_press(["left", "left", "confirm", "right", "confirm"])
	_expect("the upper layer", [painter.mode, painter.layer, painter.choice], [GraffitiPainter.TOOLS, 1, GraffitiPainter.DO_LAYER])
	_press(["left", "left", "left", "left", "confirm"])
	_hold([KEY_C, KEY_S], 5)
	_press(["boost"])
	_expect("erasing begins with what is there", [painter.mode, _points(1) == _points(2), _points(1) > 0, _points(0)], [GraffitiPainter.ERASE, true, true, bottom])
	var top := _points(1)
	_hold([KEY_C, KEY_W], 3)
	await _shot("paint_erase")
	_expect("something is gone", _points(2) < top, true)
	_press(["map"])
	_expect("and comes back", _points(2), top)
	_press(["back", "right", "confirm"])
	_expect("clearing asks", [painter.mode, painter.choice], [GraffitiPainter.CLEAR, GraffitiPainter.NO])
	await _shot("paint_clear")
	_press(["left", "confirm"])
	_expect("only this layer is empty", [_points(1), _points(0)], [0, bottom])
	_press(["back"])
	await _shot("paint_leave")
	_expect("leaving asks", [painter.mode, painter._yes], [GraffitiPainter.LEAVE, false])
	_press(["confirm", "right", "right", "right", "right", "confirm"])
	_expect("storing asks", [painter.mode, painter._yes], [GraffitiPainter.SAVE, true])
	await _shot("paint_save")
	_press(["confirm"])
	_expect("stored, and at the start again", [_page.state, _page.painter, Graffiti.own_count(1), Graffiti.own_count(0)], [GarageGraffiti.START, null, 1, 0])
	_press(["left", "confirm", "down", "confirm", "down", "down", "down", "right", "right", "right", "right", "right", "right", "confirm"])
	_expect("it is chosen", [_page.marks[1], Progress.game.chosen, Graffiti.picture(1).get_size()], [35, [0, 35, 0], Vector2(256, 128)])
	Graffiti.used(1)
	_expect("no other picture counts as sprayed", Progress.game.sprayed.count(true), 0)
	await _shot("paint_chosen")
	_forget()
	print("paint_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(int(_failed > 0))
