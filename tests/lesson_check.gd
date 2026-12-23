extends SceneTree
# Plays the recording of every lesson and holds it against what the lesson asks for: the skater who shows a move has to pass it. Then that a
# lesson leads from the part that shows a move to the part that asks for it. --only=MEMBER,BLOCK plays one; --trace prints its way.
# Needs the exported assets.
const LESSONS := [["1", 10, [0, 2, 4, 6, 8, 20]], ["1", 6, [0]], ["2", 16, [0, 2, 4]], ["2", 34, [0, 2, 4]], ["3", 29, [0, 2, 4]], ["1", 5, [0, 2, 4]]]
const LAST_PLACES := {20: 5}           # every other lesson has the placements of half its number
const KINDS := {0: "grind", 2: "wall", 4: "long jump", 5: "tag", 6: "hop", 7: "jump", 8: "stand", 9: "passed"}

var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	for lesson in LESSONS:
		for block in lesson[2]:
			if only.is_empty() or (int(only[0]) == lesson[1] and (only.size() == 1 or int(only[1]) == block)):
				await _play(lesson[0], lesson[1], block)
	print("lesson_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(int(_failed > 0))


func _play(place: String, member: int, block: int) -> void:
	var table: Dictionary = Assets.json("missions")
	var places: int = LAST_PLACES.get(block, block / 2)
	var shown := Mission.shown([member, block, places] as Array[int])
	var skater: Dictionary = Assets.json("skaters")["skaters"][int(shown["scene"])]
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": place, "stage": Assets.model("models/stage%s.glb" % place), "skater": Assets.model(str(skater["file"])), "character": 0,
			"figure": int(shown["scene"]), "mission": member, "block": block, "places": places}
	var left: Array = []
	stage.finished.connect(func(screen: String, given: Dictionary) -> void: left.append([screen, given]))
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	stage._people.clear()
	stage._traffic.clear()
	var goals := Goals.new(table["sets"][int(stage._mission.rules["set"])][places]["goals"])
	stage._skater.goals = goals
	var skater_node: Skater = stage._skater
	var moves: Array = []
	var ticks := 0
	while left.is_empty() and ticks < 9000:
		var at := goals._at
		await physics_frame
		ticks += 1
		if goals._at != at:
			moves.append("%s at %d" % [KINDS[int(goals._list[at][0])], ticks])
		if goals.result != Goals.DUE and stage._skater.goals == null:
			stage._skater.goals = null
	var asked := goals._list.map(func(goal: Array) -> String: return KINDS[int(goal[0])])
	var good: bool = goals.result == Goals.PASSED and not left.is_empty() and left[0][0] == "loading" and int(left[0][1]["block"]) == stage._mission.next_rules
	_failed += int(not good)
	print("ok   " if good else "FAIL ", member, "/", block, " ", skater["name"], " asked ", asked, " made ", moves, " in ", ticks, " ticks, result ", goals.result, ", ended at ", skater_node.global_position.snapped(Vector3.ONE))
	stage.queue_free()
	await process_frame
