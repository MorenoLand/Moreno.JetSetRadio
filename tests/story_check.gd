extends SceneTree
# Plays every story scene from its first to its last tick without a window or sound:
#   redot --headless -s res://tests/story_check.gd
# Each object must have its mesh, each voice its file, and the scene must end by itself where the table says.

func _init() -> void:
	var failed := 0
	var table: Array = Assets.json("story")
	for number in range(1, table.size() + 1):
		var screen: Screen = load("res://scripts/screens/cutscene.gd").new()
		screen.data = {"scene": number, "next": "garage", "next_data": {"slot": 1}}
		var ended := []
		screen.finished.connect(func(next: String, info: Dictionary) -> void: ended.append([next, info]))
		root.add_child(screen)
		await process_frame
		screen.set_physics_process(false)
		var story: Dictionary = Assets.json("story/%02d" % number)
		var problems := []
		var expected := 0
		for n in story["shots"].size():
			var shot: Dictionary = story["shots"][n]
			expected += int(shot["frames"])
			if int(shot["voice"]) >= 0 and not FileAccess.file_exists(Assets.path("audio/voices/dj_%03d.ogg" % int(shot["voice"]))):
				problems.append("voice %d" % int(shot["voice"]))
			for object in screen._scene["shots"][n]["objects"]:
				if not object.has("mesh") and object["kind"] != "volume":
					problems.append(str(object["node"]))
		for talk in story["talks"]:
			if not FileAccess.file_exists(Assets.path("audio/voices/dj_%03d.ogg" % int(talk[2]))):
				problems.append("voice %d" % int(talk[2]))
		var ticks := 0
		var seen := {}
		while ended.is_empty() and ticks < 6000:
			screen._physics_process(0.0)
			ticks += 1
			seen[screen._shot] = true
			if not screen._camera.global_transform.is_finite():
				problems.append("camera at tick %d" % ticks)
				break
		if seen.size() != story["shots"].size():
			problems.append("%d of %d shots shown" % [seen.size(), story["shots"].size()])
		if ended.is_empty():
			problems.append("no end")
		elif int(table[number - 1]["next"]) > 0 and (ended[0][0] != "cutscene" or ended[0][1]["scene"] != int(table[number - 1]["next"]) or ended[0][1]["next"] != "garage"):
			problems.append("leads to " + str(ended[0]))
		elif int(table[number - 1]["next"]) == 0 and ended[0][0] != "loading":
			problems.append("leads to " + str(ended[0]))
		print("scene %d: %d ticks for %d frames %s" % [number, ticks, expected, "ok" if problems.is_empty() else str(problems)])
		failed += 0 if problems.is_empty() else 1
		root.remove_child(screen)
		screen.free()
	print("story_check: ", "ok" if failed == 0 else "%d scenes failed" % failed)
	quit(1 if failed else 0)
