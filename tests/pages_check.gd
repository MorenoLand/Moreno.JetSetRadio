extends SceneTree
# The achievements and what brings them, the bonus menu and the leaderboards. With -- --shots=FOLDER it saves pictures.
const KEPT := "user://achievements_check.json"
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


func _shot(name: String) -> void:
	if _shots == "":
		return
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join("pages_" + name + ".png"))


func _open(which: String) -> void:
	_left = []
	_page = load("res://scripts/screens/pages.gd").new()
	_page.data = {"page": which}
	_page.finished.connect(func(name: String, _data: Dictionary) -> void: _left.append(name))
	root.add_child(_page)
	await create_timer(1.1).timeout


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	Achievements.path = KEPT
	_forget()
	_rules()
	_forget()
	Achievements.give(Achievements.CREW)
	Achievements.give(Achievements.BEAT)
	await _open("achievements")
	_expect("pictures", _page._page._icons.size(), 30)
	_expect("tally", Achievements.count(), 2)
	_press("left")
	_expect("nothing before the first", _page._page.choice, 0)
	_press("down")
	_press("right")
	_expect("a row down and one on", [_page._page.choice, _page._page._name.text], [11, MenuPage.word(42)])
	await _shot("achievements")
	_press("back")
	_expect("back", _left, ["title"])
	_page.free()
	await _open("bonus")
	await _shot("bonus")
	_press("right")
	await create_timer(1.2).timeout
	_expect("the songs slide", [_page._page.choice, absf(_page._page._items[1].position.x - 640.0) < 1.0], [1, true])
	_press("right")
	await _shot("songs")
	_press("left")
	_press("left")
	_press("confirm")
	_expect("the film plays", _page._page.film != null and _page._page.film.is_playing(), true)
	_press("back")
	_expect("and ends", _page._page.film, null)
	_press("back")
	_expect("back", _left, ["title"])
	_page.free()
	await _open("leaderboards")
	await _shot("leaderboards")
	_expect("the question", _page.root_control.find_children("*", "MessageBox", true, false).size(), 1)
	_page.free()
	_forget()
	print("pages_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _forget() -> void:
	Achievements.forget()
	if FileAccess.file_exists(KEPT):
		DirAccess.remove_absolute(KEPT)


func _rules() -> void:
	Progress.game = Progress.new()
	var game := Progress.game
	for step in [[0, 0x15, Achievements.CREW], [3, 0, Achievements.FIRST_COAT], [0x1B, 0, Achievements.SECOND_COAT], [Progress.LAST, 0, Achievements.RED_TOWN]]:
		game.finish(0, {"chapter": step[0], "scene": step[1]})
		_expect("chapter %d" % step[0], Achievements.has(step[2]), true)
	_expect("nobody held on", Achievements.has(Achievements.DETACHED), true)
	for i in 4:
		Achievements.add("helicopters", Achievements.FIVE, Achievements.HELICOPTERS)
	_expect("four helicopters", Achievements.has(Achievements.HELICOPTERS), false)
	Achievements.add("helicopters", Achievements.FIVE, Achievements.HELICOPTERS)
	_expect("five", Achievements.has(Achievements.HELICOPTERS), true)
	game.graffiti.fill(true)
	game.finish(0, {"chapter": 1, "scene": 0})
	_expect("all graffiti", Achievements.has(Achievements.SOULS), true)
	for tune: Array in Achievements.TUNES:
		_expect("not every song yet", Achievements.has(Achievements.SONGS), false)
		Achievements.give(tune[0])
	_expect("every song", Achievements.has(Achievements.SONGS), true)
	Achievements.forget()
	_expect("they are kept", Achievements.has(Achievements.SONGS), true)
	Progress.game = Progress.new()
