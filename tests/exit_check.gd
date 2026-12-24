extends SceneTree
# The ways out of a stage: through one the picture goes black in 25 ticks while the skater goes on, nothing is won or lost, and it is back
# to the garage, or to the title from the practice.
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	await _leave(12, "garage")
	await _leave(4, "title")
	print("exit_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _leave(member: int, wanted: String) -> void:
	var stage: Node = load("res://scripts/game/stage.gd").new()
	var id: String = Progress.STAGES[int(Assets.json("missions")["data"][member]["blocks"][0]["slot"])]
	stage.data = {"stage_id": id, "stage": Assets.model("models/stage%s.glb" % id), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0, "mission": member}
	var went: Array = []
	stage.finished.connect(func(screen: String, _given: Dictionary) -> void: went.append(screen))
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 300:
		await physics_frame
		if stage._path.is_empty() and stage._scene == null and stage._scene_due < 0 and stage._curtain.color.a <= 0.0:
			break
	var lines: Array = stage._mission._lines.filter(func(line: Dictionary) -> bool:
		return line["events"].any(func(n: Variant) -> bool: return int(stage._mission._events[int(n)][0]) == Mission.LEAVES))
	_expect("member %d has ways out" % member, lines.size() > 0, true)
	# from one side of it to the other, the way its mask asks for
	var line: Dictionary = lines[0]
	var step: Vector3 = line["normal"] * (2.0 if line["mask"] == Mission.ONWARD else -2.0)
	stage._mission._was = line["middle"] - step
	stage._mission._cross(line["middle"] + step)
	_expect("he leaves", stage._leaving, true)
	stage._mission.finish(false)
	stage._halt()
	_expect("no pause then", stage._pause == null, true)
	var ticks := 0
	while went.is_empty() and ticks < 60:
		await physics_frame
		ticks += 1
	_expect("black after", ticks in [25, 26], true)
	_expect("where to", went, [wanted])
	_expect("neither won nor lost", stage._skater.ending, 0)
	stage.free()
