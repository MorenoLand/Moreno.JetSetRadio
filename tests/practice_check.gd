extends SceneTree
# The practice: every task is told in its order, only its own move makes it, what was done early is left out, and the end brings the
# achievement; then the mission itself, with the first tasks played. With -- --shots=FOLDER it saves pictures (needs a window, not --headless).
var _failed := 0
var _shots := ""
var _said: Array = []


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	if not good or what.length() < 40:
		print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		_shots = arg.trim_prefix("--shots=") if arg.begins_with("--shots=") else _shots
	Achievements.path = "user://practice_check.json"
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_list()
	_early()
	await _play()
	if FileAccess.file_exists(Achievements.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))
	print("practice_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _new() -> Practice:
	var practice := Practice.new(Assets.json("missions")["data"][4]["blocks"][0]["practice"])
	_said.clear()
	practice.told.connect(func(text: String, stays: bool) -> void: _said.append([text, stays]))
	return practice


func _until_asked(practice: Practice) -> void:
	for i in 200:
		if practice.state in [Practice.ASKS, Practice.OVER]:
			return
		practice.tick(Practice.NOTHING, 0.0, false, 0)


func _make(practice: Practice, task: int) -> void:
	match task:
		0:
			for i in 60:
				practice.tick(Practice.STRAIGHT, 2.0, false, 0)
				if practice.asked() != 0:
					return
		1:
			for i in 610:
				practice.tick(Practice.SKATES, 1.0, false, 0)
				if practice.asked() != 1:
					return
		Practice.LOOK: practice.tick(Practice.NOTHING, 0.0, true, 0)
		Practice.CANS, Practice.SMALL, Practice.LARGE:
			practice.got(task)
			practice.tick(Practice.NOTHING, 0.0, false, 0)
		_: practice.tick(Practice.MOVES[task][0] if Practice.MOVES.has(task) else Practice.NOTHING, 0.0, false, Practice.TRICKS.get(task, 0))


func _list() -> void:
	var practice := _new()
	for task in 23:
		_until_asked(practice)
		_expect("task %d is asked for" % task + " ".repeat(40), practice.asked(), task)
		for i in 5:
			practice.tick(Practice.NOTHING, 0.0, false, 9)
		_expect("task %d waits for its move" % task + " ".repeat(40), practice.asked(), task)
		_make(practice, task)
		_expect("task %d is made" % task + " ".repeat(40), practice.asked(), -1)
	_until_asked(practice)
	_expect("told", _said.size(), 24)
	_expect("the last one goes away", _said.map(func(one: Array) -> bool: return one[1]).count(false), 1)
	_expect("the end is an achievement", Achievements.has(Achievements.TRAINING), true)


func _early() -> void:
	var practice := _new()
	_until_asked(practice)
	practice.got(Practice.SMALL)
	for task in 16:
		_until_asked(practice)
		_make(practice, task)
	_until_asked(practice)
	_expect("after 15 with a small one done", practice.asked(), Practice.LARGE)


func _play() -> void:
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0, "mission": 4}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	var me: Skater = stage._skater
	for i in 900:
		await physics_frame
		if stage._practice_view.visible and stage._practice_view._frame in [6, 15, 29] and stage._practice_view._left > 58:
			await _shot("practice_%02d" % stage._practice_view._frame)
		if stage._practice != null and stage._practice.asked() == 0:
			break
	_expect("the mission asks", stage._practice != null and stage._practice.asked() == 0, true)
	_expect("without marks of controls", stage._hud_view._message.text.contains("$b"), false)
	_expect("the text", stage._hud_view._message.text, "Skate forward by pushing W A S D forward.")
	await _shot("practice_text")
	var view: Hud = stage._hud_view
	Controls.pad_shown = true
	for line: Array in [["$bj", 1], ["$b1", 1], ["$bl", 1], ["$br", 1]]:
		view.say(-1, Controls.spelled("Press %s now" % line[0]), true)
		_expect("the picture of %s" % line[0], [view._signs != null, view._message.visible, view._signs.find_children("*", "TextureRect", false, false).size(), PadText.width_of(view._message.text)], [true, false, line[1], 144.0])
	view.say(-1, Controls.spelled("If you press $bj, you can jump."), true)
	for i in 160:
		await physics_frame
	await _shot("practice_pad")
	Controls.pad_shown = false
	view.say(-1, Controls.spelled("If you press $bj, you can jump."), true)
	_expect("the key without a pad", [view._signs == null, view._message.text], [true, "If you press SPACE, you can jump."])
	me.pad = Forward.new()
	for i in 300:
		await physics_frame
		if stage._practice.asked() != 0:
			break
	_expect("skating forward makes it", stage._practice._at, 1)
	for i in 12:
		await physics_frame
	await _shot("practice_done")


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name])


class Forward extends Pad:
	func stick() -> Vector2:
		return Vector2(0.0, 1.0)
