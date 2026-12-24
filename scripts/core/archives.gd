class_name Archives
extends RefCounted
# Reads the files of a release of the game where they are, one member at a time (docs/formats.md): the containers of CUSTOM and the
# archives of JETRADIO.

const ROOT := "res://build/xbla"
const OVERRIDE := "JETSET_GAME"        # environment variable: the folder of the release
const MADE_OF := 0x7FFFFFFF
const ENTRY := 0x48
const NAME := 0x40
const TALKS := {"voice": "E_SND_SE.AFS", "radio": "E_SND_MUSEN.AFS", "dj": "SND_DJTALK.AFS"}

static var _lists := {}
static var _lock := Mutex.new()        # the banks are read by a thread


static func folder() -> String:
	var other := OS.get_environment(OVERRIDE)
	return other.trim_suffix("/") if other != "" else ProjectSettings.globalize_path(ROOT)


## What a file of assets/audio is in the archives, empty when it is not in them.
static func sound(relative: String) -> PackedByteArray:
	var parts := relative.trim_prefix("audio/").split("/", true, 1)
	if parts.size() < 2:
		return PackedByteArray()
	match parts[0]:
		"music":
			return member("CUSTOM/MUSIC.ARC", parts[1])
		"sounds":
			return member("CUSTOM/SOUNDS.ARC", parts[1])
		"voices":
			var words := parts[1].get_basename().rsplit("_", true, 1)
			return member(data(TALKS[words[0]]), int(words[1])) if words.size() == 2 and TALKS.has(words[0]) else PackedByteArray()
	return PackedByteArray()


## The bytes of a member, by its name in a container of CUSTOM or by its number in an archive.
static func member(file: String, key: Variant) -> PackedByteArray:
	var path := folder().path_join(file)
	_lock.lock()
	if not _lists.has(path):
		_lists[path] = _list(path)
	var place: Variant = _lists[path].get(key)
	_lock.unlock()
	if place == null:
		return PackedByteArray()
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return PackedByteArray()
	source.seek(place[0])
	return source.get_buffer(place[1])


## Where an archive of JETRADIO is in the release.
static func data(file: String) -> String:
	return "%s/JETRADIO/%s" % ["DATA_BE" if DirAccess.dir_exists_absolute(folder().path_join("DATA_BE")) else "DATA", file]


static func _list(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if file == null:
		return {}
	var kind := file.get_buffer(4)
	return _numbered(file) if kind == PackedByteArray([0x41, 0x46, 0x53, 0]) else _named(file, kind.get_string_from_ascii() == "ARCB") if kind.get_string_from_ascii() in ["ARCB", "ARCL"] else {}


static func _numbered(file: FileAccess) -> Dictionary:
	var out := {}
	for number in file.get_32():
		out[number] = [file.get_32(), file.get_32()]
	return out


static func _named(file: FileAccess, high_first: bool) -> Dictionary:
	file.big_endian = high_first
	var count := file.get_16()
	var raw := file.get_buffer(count * ENTRY)
	var key := count
	for i in raw.size():
		key = key * 48271 % MADE_OF
		raw[i] ^= (key + key / 255) & 0xFF
	var out := {}
	var words := StreamPeerBuffer.new()
	words.big_endian = high_first
	words.data_array = raw
	for i in count:
		# the names as tools/audio.py writes them: without the first folder, the others part of the name
		var name := raw.slice(i * ENTRY, i * ENTRY + NAME).get_string_from_ascii().replace("\\", "/").to_lower()
		words.seek(i * ENTRY + NAME)
		out[name.substr(name.find("/") + 1).replace("/", "_")] = [words.get_u32(), words.get_u32()]
	return out
