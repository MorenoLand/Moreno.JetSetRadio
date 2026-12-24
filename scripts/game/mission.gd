class_name Mission
extends RefCounted
# The rules of a mission (assets/missions.json, exported by tools/missions.py). Eight tables of triggers start lists of events; the
# game looks at one table a tick in a round of nine (FUN_00437CA0). Events other tasks answer to (enemies, demonstrations ...) are
# handed on with `event`; the ones that change the rules themselves are done here (FUN_00437E10).
signal event(kind: int, values: Array, number: int)
signal ended(won: bool)

const ROUND := 9
const LESSON := 4                      # a move that was shown has to be made, and the part that shows it
const WATCH := 6
const DISTRICTS := 6
const ALL := 6                         # the group of a tag trigger that counts every district
const REACH := 1.2                     # of the squared distance from the middle of a line to its farthest corner
const ONWARD := 0x10000                # crossed the way the normal of the line points, and against it
const AGAINST := 0x20000
const SURVIVE := 2                     # the type of mission that is won when the time is over

# kinds of events
const FORCE := 1                      # the group another event brought does not wait any more,
const GROUP := 2                      # a group of enemies comes,
const GROUP_ITEM := 3                 # a group that has something to take from it comes
const REMOVE := 4                     # one is gone at once
const DISMISS := 5                    # and goes away
const DISMISS_ALL := 0x13
const CROWD := 6                      # a crowd comes to a block, or none is there any more
const NO_CROWD := 7
const TRAFFIC := 9
const RIVAL := 0xC                     # slot, recording
const SCENE := 0xE                     # a scene plays in the stage (0x1C has it loaded before)
const REPLAY := 0xF                    # the last seconds once more, from the camera it names
const RIVALS_GO := 0x2C                # those that wait for the player do not any more
const MESSAGE := 0x10                  # voice, text, language
const ENGLISH := 1
const WIN := 0x11
const LOSE := 0x12
const LEAPS := 0x26
const SIGN := 0x17                     # the sign points to a place,
const SIGN_STATE := 0x1D              # with one of its texts,
const NO_SIGN := [0x18, 0x1E]          # or goes
const ESCAPE := 0x1F                   # a way out for when he is chased, none, and those who lose him there
const NO_ESCAPE := 0x20
const CLOSING := 0x21
const TRAFFIC_GOES := 0xA               # the vehicle another event brought is gone
const TRAINS := 0x29
const LEAVES := 0x19                   # the way out of the stage
const NO_TRAFFIC := 0x24
const PRACTICE := 0x2A
const PRACTICE_OVER := 0x2B
const NEXT_RULES := 0x14
const NEXT_PLACES := 0x15
const AGAIN := 0x16
const AGAIN_RULES := 0x22
const AGAIN_PLACES := 0x23
const LINE_MASK := 0x1B

var rules: Dictionary
var score := 0
var ticks_left := 0
var next_rules := 0                    # the blocks the next part of the mission uses, -1 for none
var next_places := 0
var again_rules := 0                   # and those of another try
var again_places := 0
var over := false

var _events: Array
var _ticks := 0
var _score_seen := 0
var _tags_seen: Array[int] = []
var _was := Vector3.ZERO
var _lines: Array = []
var escaped := func() -> bool: return false     # whether he got away from those who were after him
var _open := false                     # he was not away yet since the last way out was given (0x826AD4)
var _given: Array[int] = []            # the ways out that were given (flag +8 of the event)
var _gone: Array[int] = []             # and the triggers that are done
var _on := {}                          # the triggers of the other tables that are true at the moment


func _init(member: int, block := 0) -> void:
	var file: Dictionary = Assets.json("missions")["data"][member]
	_events = file["events"]
	rules = file["blocks"][block]
	ticks_left = int(rules["seconds"]) * 30
	_tags_seen.resize(DISTRICTS + 1)
	_tags_seen.fill(0)
	for row in rules["lines"]:
		var corners: Array = row[0]["points"].map(_vector)
		var middle: Vector3 = (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
		_lines.append({"corners": corners, "normal": _vector(row[0]["normal"]), "middle": middle, "mask": int(row[1]), "events": row[4],
				"replays": row[4].any(func(number: Variant) -> bool: return int(_events[int(number)][0]) == REPLAY),
				"reach": corners.map(func(c: Vector3) -> float: return c.distance_squared_to(middle)).max() * REACH})


func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


## The state of a graffiti spot at the start: it counts, it is there but does not count, or the mission leaves it out.
func counts(district: int, number: int) -> bool:
	return float(number) in rules["counted"][district]


func marked(district: int, number: int) -> bool:
	return float(number) in rules["marked"][district]


func leaves_out(district: int, number: int) -> bool:
	return float(number) in rules["absent"][district]


## The part of a mission a stage is asked for: --mission=member[,block[,places]] or what the screen before it said; -1 for a stage without rules.
static func asked(data: Dictionary) -> Array[int]:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mission="):
			var given := a.substr(10).split_floats(",", false)
			return [int(given[0]), int(given[1]) if given.size() > 1 else 0, int(given[2]) if given.size() > 2 else 0]
	return [int(data.get("mission", -1)), int(data.get("block", 0)), int(data.get("places", 0))]


## The recording a part shows, {} when the player skates it. Its "scene" is the character.
static func shown(part: Array[int]) -> Dictionary:
	if part[0] < 0:
		return {}
	var table: Dictionary = Assets.json("missions")
	var block: Dictionary = table["data"][part[0]]["blocks"][part[1]]
	return table["sets"][int(block["set"])][part[2]]["recordings"][0][0][0] if int(block["type"]) == WATCH else {}


## A lesson is over (FUN_00438450).
func lesson(passed: bool) -> void:
	if not over:
		run(rules["stage_one"] if passed else rules["stage_two"])


## Whether a line asks for the last seconds once more, now or, with `ever`, at any time.
func replays(ever := false) -> bool:
	return _lines.any(func(line: Dictionary) -> bool: return line["replays"] and (ever or line["mask"] != 0))


func total() -> int:
	return rules["counted"].reduce(func(sum: int, list: Array) -> int: return sum + list.size(), 0)


func begin(at: Vector3) -> void:
	_was = at
	run(rules["begin"])


func run(list: Array) -> void:
	for number in list:
		var values: Array = _events[int(number)]
		var kind := int(values[0])
		match kind:
			WIN:
				finish(true)
			LOSE:
				finish(false)
			NEXT_RULES:
				next_rules = int(values[1])
			NEXT_PLACES:
				next_places = int(values[1])
			AGAIN_RULES:
				again_rules = int(values[1])
			AGAIN_PLACES:
				again_places = int(values[1])
			ESCAPE, NO_ESCAPE:
				_given.clear()
				_gone.clear()
				if kind == ESCAPE:
					_given.append(int(number))
					_open = false
				event.emit(kind, values.slice(1), int(number))
			LINE_MASK:
				_lines[int(values[1])]["mask"] = int(values[2])
			_:
				event.emit(kind, values.slice(1), int(number))


func finish(won: bool) -> void:
	if over:
		return
	over = true
	ended.emit(won)


## One tick. `tags` holds the counted spots that are done, for each district, `rivals` the skaters whose back is; `near` answers whether spot (district, number) is being sprayed.
func tick(at: Vector3, tags: Array, rivals: int, near: Callable, came_to := Callable()) -> void:
	if over:
		return
	match _ticks % ROUND:
		0:
			_cross(at)
		2:
			_routes()
		7:
			for i in rules["near"].size():
				var row: Array = rules["near"][i]
				_change(["near", i], int(row[0]) == 1 and near.call(int(row[2]), int(row[1])), row[5])
		8:
			var now: Array = tags + [tags.reduce(func(a: int, b: int) -> int: return a + b, rivals)]
			for row in rules["tags"]:
				var group := int(row[1])
				if (group < DISTRICTS - 1 or group == ALL) and _tags_seen[group] < int(row[0]) and int(row[0]) <= now[group]:
					run(row[2])
			_tags_seen.assign(now)
		4:
			_groups("first", 1, came_to)
		3:
			_groups("second", 2, came_to)
		5:
			for row in rules["scores"]:
				if _score_seen < int(row[0]) and int(row[0]) <= score:
					run(row[1])
			_score_seen = score
	_ticks += 1
	if ticks_left > 0 and not over:
		ticks_left -= 1
		if ticks_left == 0:
			finish(int(rules["type"]) == SURVIVE)


func _routes() -> void:
	# FUN_00438930: he got away on the way out an event gave him
	if not escaped.call():
		_open = true
		return
	for i in rules["routes"].size():
		var row: Array = rules["routes"][i]
		if _open and _given.has(int(row[0])) and not _gone.has(i):
			_gone.append(i)
			run(row[2])


func _groups(name: String, bit: int, came_to: Callable) -> void:
	# FUN_00438710 and FUN_00438590: the group of an event woke, or is done; it counts again when the group is gone
	for i in rules[name].size():
		var row: Array = rules[name][i]
		if came_to.is_valid() and int(row[0]) >= 0:
			_change([name, i], came_to.call(int(row[0]), bit) == 1, row[3])


func _change(key: Array, now: bool, list: Array) -> void:
	if now and not _on.get(key, false):
		run(list)
	_on[key] = now


func _cross(at: Vector3) -> void:
	# FUN_0043A340: the way since the last look, against every line that has a mask
	var was := _was
	_was = at
	for line in _lines:
		if line["mask"] != 0 and was.distance_squared_to(line["middle"]) <= line["reach"] and at.distance_squared_to(line["middle"]) <= line["reach"] \
				and line["mask"] & _side(line, was, at) != 0:
			run(line["events"])


func _side(line: Dictionary, was: Vector3, at: Vector3) -> int:
	# FUN_004B22D0: 0 when the way does not meet the four corners
	var normal: Vector3 = line["normal"]
	var corners: Array = line["corners"]
	var way := at - was
	var along := normal.dot(way)
	if is_zero_approx(along):
		return 0
	var hit := was + way * (normal.dot(corners[0] - was) / along)
	if (hit - was).dot(at - hit) < 0.0:
		return 0
	var arms: Array = [0, 1, 3, 2].map(func(i: int) -> Vector3: return corners[i] - hit)
	var turns: Array = range(4).map(func(i: int) -> Vector3: return arms[i].cross(arms[(i + 1) % 4]))
	var signs: Array = range(4).map(func(i: int) -> float: return signf(turns[i].dot(turns[(i + 1) % 4])))
	if signs[0] == 0.0 or signs.any(func(s: float) -> bool: return s != signs[0]):
		return 0
	return ONWARD if along > 0.0 else AGAINST
