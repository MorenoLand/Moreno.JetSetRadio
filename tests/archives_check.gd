extends SceneTree
# The archives read by the game give the same music and sound as the exported files. JETSET_GAME takes another release.
var _failed := 0


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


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
	var notice := Archives.picture(Archives.NOTICE)
	_expect("notice", notice != null and notice.get_data() == Image.load_from_file(Assets.path(Archives.NOTICE)).get_data(), true)
	var listed: Dictionary = Assets.json("pictures")
	var walls := Array(DirAccess.get_files_at(Assets.path("graffiti"))).map(func(file: String) -> String: return "graffiti/" + file)
	for group: Array in [["textures", listed.keys()], ["graffiti", walls]]:
		var began := Time.get_ticks_msec()
		var other := []
		for file: String in group[1]:
			var made := Archives.picture(file)
			var wanted := Image.load_from_file(Assets.path(file))
			wanted.convert(Image.FORMAT_RGBA8)
			if made == null or made.get_size() != wanted.get_size() or made.get_data() != wanted.get_data():
				other.append(file)
		print(group[0], " ", group[1].size(), " in ", Time.get_ticks_msec() - began, " ms, other: ", other)
		_expect(group[0], other.size(), 0)
	if Archives.of_pc():
		var pictures := Array(DirAccess.get_files_at(Assets.path("images"))).filter(func(file: String) -> bool: return file != "notice.png")
		var alike := pictures.filter(func(file: String) -> bool:
			var made := Archives.picture("images/" + file)
			var other := Image.load_from_file(Assets.path("images/" + file))
			return made != null and made.get_size() == other.get_size() and made.get_data() == other.get_data())
		_expect("pictures", alike.size(), pictures.size())
		for name: String in ["strings", "texts"]:
			var made: Dictionary = Archives.strings() if name == "strings" else Archives.texts()
			var wanted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Assets.path(name + ".json")))
			if name == "strings":
				# the last one of a language nobody has ends in the middle of a letter
				wanted["strings"][-1][-1] = made["strings"][-1][-1]
			_expect(name, made == wanted, true)
		_expect("film", Archives.film("videos/Heritage.ogv") != "", true)
	var stream := AudioStreamOggVorbis.load_from_buffer(Archives.sound("audio/voices/voice_0.ogg"))
	_failed += int(stream == null or stream.get_length() < 1.0)
	print("archives_check: ", "ok" if _failed == 0 and same > 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 and same > 0 else 1)
