extends SceneTree
# The models made from the archives are the exported ones, number by number. JETSET_GAME takes another release, --only=NAME one character, or the files with that in their name.

const SAME := "same"

var _failed := 0


static func read(bytes: PackedByteArray) -> Array:
	var size := bytes.decode_u32(12)
	return [JSON.parse_string(bytes.slice(20, 20 + size).get_string_from_utf8()), bytes.slice(28 + size)]


static func part(file: Array, number: int) -> PackedByteArray:
	var view: Dictionary = file[0]["bufferViews"][number]
	return file[1].slice(int(view["byteOffset"]), int(view["byteOffset"]) + int(view["byteLength"]))


## The first thing that is not the same, SAME when there is none: a comparison that breaks off gives neither.
static func compared(made: PackedByteArray, wanted: PackedByteArray) -> String:
	var a := read(made)
	var b := read(wanted)
	for key: String in b[0]:
		if key in ["asset", "buffers", "bufferViews", "images"]:
			continue
		var one: Variant = a[0].get(key)
		if one is not Array or one.size() != b[0][key].size() or one[0] is not Dictionary:
			if str(one) != str(b[0][key]):
				return "%s: %s of %s" % [key, str(one.size()) if one is Array else str(one), str(b[0][key].size()) if b[0][key] is Array else str(b[0][key])]
			continue
		for i in one.size():
			var other: Dictionary = b[0][key][i]
			for name: String in other:
				if name != "bufferView" and not alike(one[i].get(name), other[name]):
					return "%s %d %s: %s instead of %s" % [key, i, name, str(one[i].get(name)).left(200), str(other[name]).left(200)]
	for i in b[0].get("images", []).size():
		var one := Image.new()
		var other := Image.new()
		one.load_png_from_buffer(part(a, int(a[0]["images"][i]["bufferView"])))
		other.load_png_from_buffer(part(b, int(b[0]["images"][i]["bufferView"])))
		if one.get_size() != other.get_size() or one.get_data() != other.get_data():
			return "image %d %s %s" % [i, one.get_size(), other.get_size()]
	for i in b[0]["accessors"].size():
		var one := part(a, int(a[0]["accessors"][i]["bufferView"]))
		var other := part(b, int(b[0]["accessors"][i]["bufferView"]))
		if one == other:
			continue
		if int(b[0]["accessors"][i]["componentType"]) != 5126 or one.size() != other.size():
			return "accessor %d %s" % [i, b[0]["accessors"][i]]
		var x := one.to_float32_array()
		var y := other.to_float32_array()
		for k in x.size():
			if absf(x[k] - y[k]) > 1e-6 * maxf(1.0, absf(y[k])):
				return "accessor %d number %d: %s instead of %s" % [i, k, x[k], y[k]]
	return SAME


static func alike(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return alike(a[i], b[i]))
	if a is float and b is float:
		return absf(a - b) <= 1e-6 * maxf(1.0, absf(b))
	return a == b


func _kept() -> void:
	MadeModels._folder = "user://models/check"
	var character: Dictionary = Assets.json("skaters")["skaters"][0]
	var file := "models/skaters/%s_far.glb" % character["name"]
	var before := MadeModels.path(file)
	MadeModels._make(character)
	var after := MadeModels.path(file)
	var figure := Assets.model(file)
	var good := before == Assets.path(file) and after.begins_with("user://models/check") and figure != null and compared(FileAccess.get_file_as_bytes(after), FileAccess.get_file_as_bytes(before)) == SAME
	good = good and DirAccess.get_files_at("user://models/check/skaters").size() == 3 and Array(DirAccess.get_files_at("user://models/check/skaters")).all(func(name: String) -> bool: return name.ends_with(".glb"))
	_failed += int(not good)
	print("ok   " if good else "FAIL ", "kept ", before.get_file(), " ", after)
	if figure:
		figure.free()
	for name in DirAccess.get_files_at("user://models/check/skaters"):
		DirAccess.remove_absolute("user://models/check/skaters/" + name)
	DirAccess.remove_absolute("user://models/check/skaters")
	DirAccess.remove_absolute("user://models/check")


func _init() -> void:
	var only := ""
	for word in OS.get_cmdline_user_args():
		only = word.trim_prefix("--only=") if word.begins_with("--only=") else only
	for character: Dictionary in Assets.json("skaters")["skaters"]:
		var name := str(character["name"])
		if only and name != only:
			continue
		var model := CharacterModel.new(int(character["member"]))
		for kind: String in ["", "far", "face"]:
			var file := Assets.path("models/skaters/%s%s.glb" % [name, "_" + kind if kind else ""])
			if not FileAccess.file_exists(file):
				continue
			var began := Time.get_ticks_msec()
			var bytes := model.made(name, kind)
			var took := Time.get_ticks_msec() - began
			var differs := "nothing made" if bytes.is_empty() else compared(bytes, FileAccess.get_file_as_bytes(file))
			_failed += int(differs != SAME)
			print("ok   " if differs == SAME else "FAIL ", file.get_file(), " ", took, " ms ", differs)
	for stage: String in ["1", "2", "3", "5", "6"]:
		if only and only not in "stage" + stage:
			continue
		var before := Time.get_ticks_msec()
		var model := StageModel.new(Assets.json("recipes/stage" + stage))
		var whole := model.made()
		for pair: Array in [[whole, ""], [model.zones(), "_zones"]]:
			var file := Assets.path("models/stage%s%s.glb" % [stage, pair[1]])
			if pair[0].is_empty() and not FileAccess.file_exists(file):
				continue
			var differs := "nothing made" if pair[0].is_empty() else compared(pair[0], FileAccess.get_file_as_bytes(file))
			_failed += int(differs != SAME)
			print("ok   " if differs == SAME else "FAIL ", file.get_file(), " ", Time.get_ticks_msec() - before, " ms ", differs)
	var recipes: Dictionary = Assets.json("models")
	var maker := RecipeModel.new()
	var slowest := 0
	var began := Time.get_ticks_msec()
	var good := 0
	for file: String in recipes:
		if only and only not in file:
			continue
		var from := Time.get_ticks_msec()
		var bytes := maker.made(recipes[file])
		slowest = maxi(slowest, Time.get_ticks_msec() - from)
		var wanted := FileAccess.get_file_as_bytes(Assets.path(file))
		var differs := "nothing made" if bytes.is_empty() else compared(bytes, wanted) if file.ends_with(".glb") else SAME if bytes == wanted else "%d bytes, %d wanted" % [bytes.size(), wanted.size()]
		good += int(differs == SAME)
		_failed += int(differs != SAME)
		if differs != SAME:
			print("FAIL ", file, " ", differs)
	print("recipes ", good, " of ", recipes.size(), ", ", Time.get_ticks_msec() - began, " ms, the slowest ", slowest)
	if only == "":
		_kept()
	print("models_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)
