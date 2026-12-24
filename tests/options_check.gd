extends SceneTree
# HELP & OPTIONS: the way through its pages, the switches and the volume, and that they are kept. With -- --shots=FOLDER it saves pictures.

const KEPT := "user://settings_check.json"

var _failed := 0
var _shots := ""
var _page: Node
var _left: Array = []


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_page._unhandled_input(event)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _calm() -> void:
	await process_frame
	while _page._options.busy():
		await process_frame


func _shot(name: String) -> void:
	if _shots == "":
		return
	await _wait(0.5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _to(choice: int) -> void:
	while _page._options.choice != choice:
		_press("down")
	_press("confirm")
	await _calm()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	Settings.path = KEPT
	Settings.forget()
	root.add_child(Sound.new())
	_page = load("res://scripts/screens/pages.gd").new()
	_page.data = {"page": "options", "back": "garage", "back_data": {"list": 6}}
	_page.finished.connect(func(next: String, info: Dictionary) -> void: _left = [next, info])
	root.add_child(_page)
	var options: OptionsPage = _page._options
	_expect("four entries", options._entries.map(func(entry: Control) -> String: return entry.get_child(0).text), ["HOW TO PLAY", "CONTROLS", "SETTINGS", "CREDITS"])
	await _shot("options")
	_press("up")
	_expect("the list goes around", options.choice, 3)
	await _to(0)
	_expect("how to play", [options.page, options._text.get_child(0).text, options._text.get_child_count() > 20], [OptionsPage.HOW_TO_PLAY, "Intro", true])
	await _shot("how_to_play")
	Input.action_press("down")
	await _wait(0.5)
	_expect("it rolls", options._text.position.y < -100.0, true)
	await _shot("how_to_play_down")
	await _wait(8.0)
	Input.action_release("down")
	_expect("as far as the text goes", options._text.position.y, 520.0 - options._pen.y)
	_press("back")
	_expect("back in the list", [options.page, options.choice], [OptionsPage.MAIN, 0])
	await _to(1)
	_expect("the controls", options.page, OptionsPage.CONTROLS)
	await _shot("controls")
	_press("back")
	await _calm()
	await _to(2)
	_expect("what is set at first", options._answers.map(func(line: BitmapText) -> String: return line.text), ["Yes", "No", "No", "No"])
	for k in 4:
		_press("down")
		_press("confirm")
	_expect("all of it changed", [options._answers.map(func(line: BitmapText) -> String: return line.text), range(4).map(func(i: int) -> int: return Settings.value(i))], [["No", "Yes", "Yes", "Yes"], [0, 1, 1, 1]])
	_press("down")
	await _shot("settings")
	for way: Array in [["left", 0, true, 0.0], ["right", 100, false, 0.0]]:
		Input.action_press(way[0])
		await _wait(1.2)
		Input.action_release(way[0])
		await process_frame
		var music := AudioServer.get_bus_index(Sound.MUSIC_BUS)
		_expect("the volume to its end", [Settings.value(Settings.VOLUME), AudioServer.is_bus_mute(music), AudioServer.is_bus_mute(AudioServer.get_bus_index(Sound.EFFECTS_BUS)), AudioServer.get_bus_volume_db(music) if way[1] else 0.0], [way[1], way[2], not way[2], way[3]])
	_press("back")
	Settings.forget()
	_expect("it is kept", range(5).map(func(i: int) -> int: return Settings.value(i)), [0, 1, 1, 1, 100])
	await _calm()
	await _to(3)
	await _wait(5.0)
	_expect("the credits roll", [options.page, options._text.get_child_count() > 8], [OptionsPage.CREDITS, true])
	await _shot("credits")
	_press("back")
	await _calm()
	_expect("at the entry they came from", options.choice, 3)
	_press("back")
	await _calm()
	await process_frame
	_expect("back to where it was opened", _left, ["garage", {"list": 6}])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(KEPT))
	print("options_check: ok" if _failed == 0 else "options_check: %d failed" % _failed)
	quit(int(_failed > 0))
