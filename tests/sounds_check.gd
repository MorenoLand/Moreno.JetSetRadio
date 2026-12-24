extends SceneTree
# The sounds that belong to places of the stages and the list of sequences all stages share.
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _run() -> void:
	root.add_child(Sound.new())
	for number in Sound.SEQUENCES.size():
		_expect("sequence %d is there" % number, FileAccess.file_exists(Assets.path("audio/sounds/s_%s%03d.ogg" % [Sound.SEQUENCES[number], number])), true)
	_expect("only these go on", range(Sound.SEQUENCES.size()).filter(func(n: int) -> bool: return Sound.goes_on(Sound.STAGE_SEQ << 16 | n)), [3, 6, 12, 13])
	_expect("a streamed one near, half way and far", [Sound.stream_level(0.0), Sound.stream_level(275.0), Sound.stream_level(900.0)], [0.0, -14.0, -28.0])
	var first := {"1": 1, "2": 1, "3": 89, "5": 89, "6": 89}
	for stage: String in StageSounds.PLACED:
		var camera := Camera3D.new()
		root.add_child(camera)
		var voices := EnemyVoices.new()
		voices.camera = camera
		root.add_child(voices)
		var sounds := StageSounds.new(stage, voices)
		for place in sounds.places:
			camera.global_position = place.at + Vector3(5.0, 0.0, 0.0)
			var ticks := 0
			while not place.goes and ticks < 1000:
				sounds.tick(camera.global_position)
				ticks += 1
			if place == sounds.places[0]:
				_expect("stage %s begins at tick" % stage, ticks, first[stage])
			_expect("stage %s, %x is heard" % [stage, place.id], [place.goes, voices.speaks(place)], [true, true])
			for i in 90:
				sounds.tick(place.at + Vector3(0.0, 5000.0, 0.0))
			_expect("and not from afar", [place.goes, voices.speaks(place)], [false, false])
		voices.queue_free()
		camera.queue_free()
	print("sounds_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)
