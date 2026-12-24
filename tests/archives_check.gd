extends SceneTree
# The archives read by the game give the same music and sound as the exported files. JETSET_GAME takes another release.
var _failed := 0


func _init() -> void:
	var same := 0
	for kind: String in ["music", "sounds", "voices"]:
		var files := DirAccess.get_files_at(Assets.path("audio/" + kind))
		var found := 0
		for file in files:
			var bytes := Archives.sound("audio/%s/%s" % [kind, file])
			var good := bytes == FileAccess.get_file_as_bytes(Assets.path("audio/%s/%s" % [kind, file]))
			found += int(good)
			if not good:
				print("FAIL ", kind, "/", file, ": ", bytes.size(), " bytes")
		_failed += files.size() - found
		same += found
		print("ok   " if found == files.size() else "FAIL ", kind, ": ", found, " of ", files.size())
	var stream := AudioStreamOggVorbis.load_from_buffer(Archives.sound("audio/voices/voice_0.ogg"))
	_failed += int(stream == null or stream.get_length() < 1.0)
	print("archives_check: ", "ok" if _failed == 0 and same > 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 and same > 0 else 1)
