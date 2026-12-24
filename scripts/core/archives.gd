class_name Archives
extends RefCounted
# Reads the files of a release of the game where they are, one member at a time (docs/formats.md): the containers of CUSTOM and the
# archives of JETRADIO.

const ROOT := "res://build/xbla"
const OVERRIDE := "JETSET_GAME"        # environment variable: the folder of the release
const MADE_OF := 0x7FFFFFFF
const ENTRY := 0x48
const NAME := 0x40
const PICTURES := "CUSTOM/IMAGES.ARC"
const NOTICE := "images/notice.png"        # cut out of a sheet of the English logos
const NOTICE_AT := ["U_SEGALOGO.AFS", 3, 1, Rect2i(8, 8, 624, 448)]
const GRAFFITI := "E_GRF.AFS"
const GRAFFITI_SIZES := [131072, 65536, 32768]
const TEXTS := ["instructions", "credits"]
const LANGUAGES := ["en", "es", "jp", "it", "fr", "de", "jp2", "jp3"]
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
			var found := member("CUSTOM/SOUNDS.ARC", "midi_" + parts[1])
			return found if not found.is_empty() else member("CUSTOM/SOUNDS.ARC", "music_" + parts[1])
		"voices":
			var words := parts[1].get_basename().rsplit("_", true, 1)
			return member(data(TALKS[words[0]]), int(words[1])) if words.size() == 2 and TALKS.has(words[0]) else PackedByteArray()
	return PackedByteArray()


## Whether the folder is the PC release: its pictures, texts and films are the ones the game shows.
static func of_pc() -> bool:
	return FileAccess.file_exists(folder().path_join(PICTURES)) and not DirAccess.dir_exists_absolute(folder().path_join("DATA_BE"))


static func picture(relative: String) -> Image:
	if relative == NOTICE:
		return _texture(NOTICE_AT[0], int(NOTICE_AT[1]), int(NOTICE_AT[2]), NOTICE_AT[3])
	if relative.begins_with("graffiti/"):
		var name := relative.get_file().get_basename()
		return _graffiti(member(data(GRAFFITI), int(name.trim_prefix("mark"))), name.begins_with("mark"))
	var place: Array = Assets.json("pictures").get(relative, [])
	if place.size() == 3:
		return _texture(str(place[0]), int(place[1]), int(place[2]))
	var bytes := member(PICTURES, relative.trim_prefix("images/").to_lower()) if of_pc() and relative.begins_with("images/") else PackedByteArray()
	var image := Image.new()
	return image if not bytes.is_empty() and image.load_png_from_buffer(bytes) == OK else null


static func _texture(archive: String, number: int, at: int, part := Rect2i()) -> Image:
	var pack := member(data(archive), number)
	var places := Pvr.places(pack)
	var sheet: Image = Pvr.image(pack, places[at][0], places[at][1]) if at < places.size() else null
	return sheet.get_region(part) if sheet and part.has_area() else sheet


## What is sprayed on the walls has no head: rows of 16 bit colours, or for the marks of the rivals a compressed square.
static func _graffiti(pixels: PackedByteArray, mark: bool) -> Image:
	return Pvr.bare(pixels, 0x04, 256, 256) if mark else Pvr.bare(pixels, 0x09, pixels.size() / 256, 128) if pixels.size() in GRAFFITI_SIZES else null


static func film(relative: String) -> String:
	var path := folder().path_join("DATA/VIDEOS").path_join(relative.get_file())
	return path if of_pc() and FileAccess.file_exists(path) else ""


## What tools/pcdata.py writes as strings.json: for each number the text in every language.
static func strings() -> Dictionary:
	var data := FileAccess.get_file_as_bytes(folder().path_join("CUSTOM/STRINGS.STR"))
	var many := data.decode_u16(0)
	var rows := []
	for number in data.decode_u16(2):
		var row := 4 + 20 * number
		var at := (data[row] << 16 | data[row + 1] << 8 | data[row + 2]) + 1
		var texts := []
		for language in many:
			var size := 2 * data.decode_u16(row + 4 + 2 * language)
			texts.append(data.slice(at, at + size).get_string_from_utf16())
			at += size
		rows.append(texts)
	return {"languages": LANGUAGES, "strings": rows}


static func texts() -> Dictionary:
	var out := {}
	for name: String in TEXTS:
		out[name] = FileAccess.get_file_as_bytes(folder().path_join("CUSTOM/%s.txt" % name)).slice(2).get_string_from_utf16().replace("\r\n", "\n")
	return out


## The bytes of a member, by its name in a container of CUSTOM or by its number in an archive; folders are part of the name, joined by _.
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


## The console release has the highest byte of a number first.
static func high_first() -> bool:
	return DirAccess.dir_exists_absolute(folder().path_join("DATA_BE"))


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
		var name := raw.slice(i * ENTRY, i * ENTRY + NAME).get_string_from_ascii().replace("\\", "_").replace("/", "_").to_lower()
		words.seek(i * ENTRY + NAME)
		out[name] = [words.get_u32(), words.get_u32()]
	return out
