class_name Settings
# What HELP & OPTIONS keeps (FUN_00585D60, FUN_00585AF0). It lies in user:// beside the saved games.

enum {CENTER_CAMERA, INVERT_X, INVERT_Y, GRAFFITI_CAMERA, VOLUME}
const FIRST := [1, 0, 0, 0, 50]
const FULL := 100
# The volume is a balance in 17 steps, in tenths of a decibel (FUN_004B05E0): below the middle the music gets lower, above it the effects
const MUSIC := [-999, -160, -150, -140, -130, -110, -90, -70, -50, -50, -50, -50, -50, -50, -50, -50, -50]
const EFFECTS := [0, 0, 0, 0, 0, 0, 0, 0, 0, -20, -40, -60, -80, -90, -100, -110, -999]
const SILENT := -999

static var path := "user://settings.json"
static var _values: Array = []


static func value(number: int) -> int:
	if _values.is_empty():
		_values = FIRST.duplicate()
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if saved is Array and saved.size() == FIRST.size():
			for i in FIRST.size():
				_values[i] = clampi(int(saved[i]), 0, FULL if i == VOLUME else 1)
	return _values[number]


static func on(number: int) -> bool:
	return value(number) != 0


static func put(number: int, new: int) -> void:
	if value(number) == new:
		return
	_values[number] = clampi(new, 0, FULL if number == VOLUME else 1)
	if number == VOLUME:
		mix()


static func store() -> void:
	value(0)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_values))


static func forget() -> void:
	_values = []


## Sets the two buses to the balance; the middle is what the sounds are made for.
static func mix() -> void:
	var step := value(VOLUME) * 16 / FULL
	for part: Array in [[Sound.MUSIC_BUS, MUSIC], [Sound.EFFECTS_BUS, EFFECTS]]:
		var bus := AudioServer.get_bus_index(part[0])
		if bus >= 0:
			AudioServer.set_bus_mute(bus, part[1][step] == SILENT)
			AudioServer.set_bus_volume_db(bus, (part[1][step] - part[1][8]) * 0.1)
