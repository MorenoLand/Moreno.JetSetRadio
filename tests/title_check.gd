extends SceneTree
# The menu of the title and the ten slots: the way through them, what is remembered, and that nothing is stored over without a question.
# With -- --shots=FOLDER it saves pictures.
# Run: redot --headless --audio-driver Dummy --path . -s res://tests/title_check.gd

const SLOT := 7
var _failed := 0
var _shots := ""
var _left: Array = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
	var kept := ProjectSettings.globalize_path(Progress._path(SLOT))
	if FileAccess.file_exists(kept):
		print("title_check: slot %d is in use" % SLOT)
		quit(1)
		return
	Achievements.path = "user://title_check.json"
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	root.add_child(Sound.new())
	await process_frame
	var title := await _open("title", {"menu": 3})
	var menu: MainMenu = title._menu
	_expect("the menu is back at once", [title._phase, menu.choice, Sound.number()], [title.Phase.MENU, 3, title.MENU_TUNE])
	_press(title, "down")
	_expect("deaf while it fades in", menu.choice, 3)
	await _wait(1.0)
	_expect("bright and faint", [menu.modulate.a, snappedf(menu._lines[3].modulate.a, 0.01), snappedf(menu._lines[0].modulate.a, 0.01)], [1.0, 1.0, 0.65])
	await _shot("menu")
	_press(title, "down")
	_expect("down", menu.choice, 4)
	for i in 4:
		_press(title, "down")
	_expect("round the end", menu.choice, 0)
	_press(title, "confirm")
	_press(title, "back")
	_expect("it fades out first", [_left, title._phase], [[], title.Phase.MENU])
	await _wait(1.0)
	_expect("to the slots", _left, ["slots", {"mode": "new"}])
	await _close(title)
	var slots := await _open("slots", {"mode": "load"})
	_press(slots, "confirm")
	_expect("nothing to load", _left, [])
	_press(slots, "back")
	_expect("back to the entry", _left, ["title", {"menu": 1}])
	await _close(slots)
	Progress.begin(SLOT)
	Progress.game.store()
	slots = await _open("slots", {"mode": "new"})
	for i in 10 - SLOT:
		_press(slots, "up")
	_expect("up round the end", slots._choice, SLOT)
	_expect("the day of it", [slots._lines[SLOT].text.length(), slots._lines[SLOT].text.substr(6, 4)], [16, str(Time.get_datetime_dict_from_system()["year"])])
	await _wait(0.5)
	await _shot("slots")
	_press(slots, "confirm")
	var box: MessageBox = slots.root_control.get_child(-1)
	_expect("asks first, no is chosen", [_left, box.at], [[], 1])
	await _wait(0.5)
	await _shot("overwrite")
	box.chosen.emit(1)
	_expect("no", _left, [])
	box.chosen.emit(0)
	_expect("yes", _left[0], "cutscene")
	await _close(slots)
	DirAccess.remove_absolute(kept)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))
	print("title_check: ok" if _failed == 0 else "title_check: %d failed" % _failed)
	quit(int(_failed > 0))


func _open(name: String, given: Dictionary) -> Screen:
	var screen: Screen = load("res://scripts/screens/%s.gd" % name).new()
	screen.data = given
	screen.finished.connect(func(next: String, info: Dictionary) -> void: _left = [next, info])
	root.add_child(screen)
	await process_frame
	return screen


func _close(screen: Screen) -> void:
	screen.queue_free()
	_left = []
	await process_frame


func _press(screen: Screen, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	screen._unhandled_input(event)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL %s: %s instead of %s" % [what, got, wanted])
