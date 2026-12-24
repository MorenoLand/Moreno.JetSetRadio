extends SceneTree
# The pause: everything stands still under it, the menu goes round, the map shows the right district with its marks, and the game goes on.
const MISSIONS := {3: "1", 12: "2", 25: "3", 40: "5", 46: "6"}

var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL ", what, ": ", got, " instead of ", wanted)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame


func _heard(pause: Pause) -> void:
	while pause._box._time <= MessageBox.DEAF:
		await process_frame


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_expect("lines of a question", Array(MessageBox.lines_of("Are you sure you want to quit? Any unsaved progress will be lost")), ["Are you sure you want to quit?", " Any unsaved progress will be", " lost"])
	# the choice of the map (FUN_004CA500, FUN_004CB0F0)
	for row: Array in [[0, 4, 0, 0, 4], [0, 4, 0, 2, 2], [0, 4, 0, 7, 4], [1, 5, 0, 0, 0], [1, 18, 5, 2, 4], [2, 9, 0, 3, 3], [2, 9, 8, 3, 5], [3, 21, 0, 2, 0]]:
		_expect("area %s" % str(row), Pause.area_of(row[0], row[1], row[2], row[3]), row[4])
	for member: int in MISSIONS:
		await _mission(member)
	print("pause_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _mission(member: int) -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": MISSIONS[member], "stage": Assets.model("models/stage%s.glb" % MISSIONS[member]), "skater": Assets.model(str(skater["file"])),
			"character": 0, "mission": member}
	var gone: Array = []
	stage.finished.connect(func(next: String, _info: Dictionary) -> void: gone.append(next))
	root.add_child(stage)
	while not stage._started or not stage._path.is_empty():
		await physics_frame
	for i in 20:
		await physics_frame
	await _press("pause")
	_expect("%d paused" % member, stage._pause != null and paused, true)
	if stage._pause == null:
		stage.queue_free()
		return
	var pause: Pause = stage._pause
	var ticks: int = stage._ticks
	var left: float = stage._clock_left
	_expect("%d the first press waits for the sheet" % member, pause.state, Pause.OPENS)
	while pause.state == Pause.OPENS:
		await process_frame
	_expect("%d nothing moves" % member, [stage._ticks, stage._clock_left, stage._hud_view.visible], [ticks, left, false])
	await _press("up")
	_expect("%d the menu goes round" % member, pause.lines[pause.line], "exit")
	await _press("down")
	await _press("down")
	_expect("%d map" % member, pause.lines[pause.line], "map")
	await _press("confirm")
	_expect("%d map is up" % member, pause.state, Pause.MAP)
	var spots := pause.marks.filter(func(mark: Array) -> bool: return mark[0] == "spot")
	print("%d: %d pieces, %d spots of %d, %d others" % [member, pause.map[4].size(), spots.size(), pause.spots_left, pause.marks.size() - spots.size()])
	_expect("%d marks" % member, pause._on_map.size(), pause.map[4].size() + pause.marks.size())
	await _press("back")
	_expect("%d back in the menu" % member, pause.state, Pause.MENU)
	await _press("back")
	_expect("%d goes on" % member, [stage._pause == null, paused, stage._hud_view.visible], [true, false, true])
	await _press("pause")
	_expect("%d not again at once" % member, stage._pause == null, true)
	for i in 20:
		await physics_frame
	await _press("pause")
	pause = stage._pause
	while pause.state == Pause.OPENS:
		await process_frame
	await _press("up")
	await _press("up")
	_expect("%d leaving" % member, pause.lines[pause.line], "garage" if int(stage._mission.rules["chapter"]) != 0 else "title")
	await _press("confirm")
	await _press("confirm")
	_expect("%d the box does not hear at once" % member, pause.state, Pause.ASKS)
	await _heard(pause)
	await _press("confirm")
	_expect("%d asked and said no" % member, [pause.state, gone], [Pause.MENU, []])
	await _press("confirm")
	await _heard(pause)
	await _press("left")
	await _press("confirm")
	_expect("%d left" % member, [gone, paused], [["garage" if int(stage._mission.rules["chapter"]) != 0 else "title"], false])
	stage.queue_free()
	await process_frame
