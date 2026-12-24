extends SceneTree
# The sounds decoded from the banks of the game are the exported ones. JETSET_GAME takes another release.
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var banks := {}
	var same := 0
	var longest := 0
	var whole := 0
	var sounds: Array = Assets.json("audio/sfx")["sounds"]
	for item: Dictionary in sounds:
		var use: Array = item["uses"][0]
		var member := int(use[0])
		if not banks.has(member):
			banks[member] = Archives.member(Archives.data("E_SND_SE.AFS"), member)
		var wav := FileAccess.get_file_as_bytes(Assets.path("audio/sfx/" + str(item["file"])))
		var began := Time.get_ticks_usec()
		var made := SoundBank.sound(banks[member], int(use[1]))
		var took := Time.get_ticks_usec() - began
		if same > 0:
			longest = maxi(longest, took)
		whole += took
		var good := made != null and made.data == wav.slice(44) and made.mix_rate == wav.decode_u32(24)
		same += int(good)
		if not good and _failed < 5:
			print("FAIL ", item["file"], " ", use, " ", made.data.size() if made else -1, " of ", wav.size() - 44)
		_failed += int(not good)
	var sound := Sound.new()
	root.add_child(sound)
	WorkerThreadPool.wait_for_task_completion(sound._task)
	sound._task = -1
	_failed += int(sound._decoded.size() != sounds.size())
	print("decoded by the thread: ", sound._decoded.size(), " of ", sounds.size())
	var first := str(sounds[0]["file"])
	_failed += int(sound._stream("audio/sfx/" + first) != sound._decoded[first])
	print("longest %.1f ms, all %.1f ms" % [longest / 1000.0, whole / 1000.0])
	print("banks_check: ", "ok" if _failed == 0 and same == sounds.size() else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)
