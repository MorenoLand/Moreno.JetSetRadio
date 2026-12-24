extends SceneTree

# The end of a mission in a loaded stage: a won one with its count, its rank and what follows, a lost one with the choice to try again.
# Also the tunes. --shots=FOLDER saves pictures of the steps (not with --headless). Needs the exported assets.
#   stage, mission, won, time over, what is chosen, the title, whether the results leave on their own
const CASES := [["1", 0, true, false, 0, "cleared", false], ["2", 18, true, false, 0, "you_won", true], ["1", 1, true, false, 1, "cleared", false], ["6", 49, true, false, 0, "you_won", false],
		["1", 0, false, true, 1, "time_over", false], ["5", 43, false, false, 0, "you_lost", false]]

const SCENE_AFTER := {0: 2}              # the story scene that follows a won mission

var _failed := 0
var _shots := ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		_shots = arg.trim_prefix("--shots=") if arg.begins_with("--shots=") else _shots
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_ranks()
	_tunes()
	for at in CASES.size():
		await _end(at, CASES[at])
	print("end_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _ranks() -> void:
	var limits := [9000, 14000, 19000, 23000, 33000]
	for pair in [[0, 0], [8999, 0], [9000, 1], [18999, 2], [33000, 5], [90000, 5]]:
		_expect("rank of %d points" % pair[0], MissionEnd.rank_of(pair[0], limits, false), pair[1])
	for pair in [[6001, 0], [6000, 1], [2131, 1], [2130, 2], [1860, 5], [10, 5]]:
		_expect("rank of %d ticks" % pair[0], MissionEnd.rank_of(pair[0], [200, 71, 68, 65, 62], true), pair[1])


func _tunes() -> void:
	#   mission, scene, turn, roll, tune, the tune of a won end
	for row in [[0, 0, 0, 0, 5, 76], [3, 0, 1, 9, 12, 75], [4, 0, 0, 15, 191, 91], [7, 0, 0, 20, 169, 175], [13, 0, 1, 0, 16, 75], [28, 0, 1, 0, 30, 75],
			[36, 0, 0, 0, 31, -1], [40, 0, 1, 0, 121, 199], [47, 0, 0, 24, 35, 80], [0, 1, 0, 0, 50, 95], [6, 19, 0, 0, 47, 92], [10, 17, 0, 0, -1, 108]]:
		var tune := MissionMusic.of(row[0], row[1], row[2], row[3])
		_expect("tune of mission %d" % row[0], tune, row[4])
		_expect("tune after mission %d" % row[0], MissionMusic.won(tune, row[1]), row[5])


func _end(at: int, case: Array) -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][at % 3]
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": case[0], "stage": Assets.model("models/stage%s.glb" % case[0]), "skater": Assets.model(str(skater["file"])), "character": at % 3, "mission": case[1]}
	var left: Array = []
	stage.finished.connect(func(name: String, next: Dictionary) -> void: left.append([name, next]))
	root.add_child(stage)
	while not stage._started or stage._path.is_empty():
		await physics_frame
	var label := "mission %d" % case[1]
	for i in 20:
		await physics_frame
	await _shot("%d_begins" % at)
	while not stage._path.is_empty():
		await physics_frame
	for i in 20:
		await physics_frame
	var rules: Dictionary = stage._mission.rules
	stage._tagger.score = 6000
	stage._tagger.cans = 7
	stage._mission.ticks_left = 0 if case[3] else 3725
	stage._clock_left = stage._mission.ticks_left / 30.0
	stage._mission.finish(case[2])
	await physics_frame
	await physics_frame
	var view: MissionEnd = stage._end_view
	_expect(label + ": the pose begins", view != null and stage._skater.mode == Skater.MODE_END, true)
	if view == null:
		stage.free()
		return
	if case[2]:
		var place: Array = rules["ends"][stage._props.district()]
		_expect(label + ": the place of the pose", stage._skater.global_position.distance_to(Vector3(place[0], place[1], place[2])) < 0.01, true)
		_expect(label + ": title", MissionEnd.won_title(int(rules["type"])), case[5])
		for i in 60:
			await physics_frame
		await _shot("%d_count" % at)
		while view.state == MissionEnd.COUNT:
			await physics_frame
		var row: Array = MissionEnd.ROWS[MissionEnd.KINDS[int(rules["type"])]]
		var wanted: int = 6000 + (3000 + 3000 if row[MissionEnd.HEALTH] else 0) + (3720 if row[MissionEnd.CLOCK] else 0) + (700 if row[MissionEnd.CANS] else 0)
		var display: Array = [stage._hud_view.ticks_left, stage._hud_view.cans, stage._hud_view.health]
		if MissionEnd.KINDS[int(rules["type"])] == MissionEnd.RACE:
			_expect(label + ": the time", [view.total, display[0]], [int(rules["seconds"]) * 30 - 3725, view.total])
		else:
			_expect(label + ": total", view.total, wanted)
			_expect(label + ": the count reaches it", view._shown, wanted)
			_expect(label + ": the display is empty", display, [0, 0, 0])
		_expect(label + ": leaves on its own", view.state == MissionEnd.LEAVE, case[6])
	else:
		_expect(label + ": title", MissionEnd.lost_title(int(rules["type"]), case[3]), case[5])
		while view.state != MissionEnd.CHOOSE:
			await physics_frame
	for i in 40:
		await physics_frame
	await _shot("%d_after" % at)
	if view.state == MissionEnd.CHOOSE:
		_expect(label + ": what is chosen at first", view._choice, MissionEnd.GARAGE if case[2] else MissionEnd.RETRY)
		if view._choice != case[4]:
			await _press("right")
			_expect(label + ": the other choice", view._choice, case[4])
			for i in 20:
				await physics_frame
			await _shot("%d_other" % at)
		await _press("confirm")
	for i in 120:
		if left.is_empty():
			await physics_frame
	# somebody who joins says so first
	for i in 900:
		if stage._scene == null or not left.is_empty():
			break
		await physics_frame
	_expect(label + ": where it leads", [left[0][0], left[0][1].get("scene", 0)] if not left.is_empty() else [],
			["loading", 0] if case[4] == MissionEnd.RETRY else ["cutscene", SCENE_AFTER[case[1]]] if case[2] and SCENE_AFTER.has(case[1]) else ["garage", 0])
	if not left.is_empty() and case[4] == MissionEnd.RETRY:
		_expect(label + ": the mission again", left[0][1]["mission"], case[1])
	stage.free()


func _press(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/end_%s.png" % [_shots, name])


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print(what, ": got ", got, ", expected ", wanted)
