class_name Progress
extends RefCounted
# How far a game is: the chapters done, who has joined, the graffiti, the best results and the round. What a finished mission changes is
# FUN_004C27E0, what the two maps of the garage offer FUN_00469400 and FUN_0046B320, the scene that follows FUN_00454E60.

const SLOTS := 10
const CHAPTERS := 32
const CHARACTERS := 15
const GRAFFITI := 111
const SIZES := [0, 0x25, 0x4A]          # the first graffiti of the three sizes
const PLACES := 5                       # results a table keeps
const AREA_SIZE := 12                   # members of MISSIONDATA to an area; the last four areas have fewer
const FIRST_MEMBER := [0, 12, 24, 36, 40, 46, 52]
const STAGES := ["1", "2", "3", "last", "5", "6"]
const TABLES := {0: 0, 1: 1, 2: 2, 4: 3, 5: 4}                  # area -> its tables of results
const FIRST_CHAPTER := {0: 1, 1: 5, 2: 9, 4: 0x16, 5: 0x1B}
const STORY := 0                        # the tables of an area: the chapters, races, and the two kinds of tagging against the clock
const RACE := 1
const TABLE_OF := {8: RACE, 2: 2, 1: 3}
const LAST := 0x15
const LESSONS := 10                     # the member a new game starts with
const DONE_SHARE := {0: 5, 1: 5, 2: 4, 4: 20, 5: 20}            # percent for each rank of a chapter
const FULL := {0: [11, 0x20], 1: [10, 0x1E], 2: [12, 0x1F]}     # who joins and which graffiti comes when an area is complete

enum {AWAY, JOINED, CHALLENGE}

# slot of a map -> area and mission of it
const TOWN := [[0, 0], [0, 1], [0, 2], [0, 3], [1, 0], [1, 1], [1, 2], [1, 3], [2, 0], [2, 1], [2, 2], [2, 3], [2, 4], [3, 0],
		[0, 7], [0, 8], [0, 9], [1, 7], [1, 8], [1, 9], [2, 7], [2, 8], [2, 9]]
const UPTOWN := [[4, 0], [5, 0], [4, 1], [4, 2], [4, 3], [5, 1], [5, 2], [5, 3]]
# who the skater races against and cannot be, by area and mission
const AGAINST := {Vector2i(0, 9): 0, Vector2i(1, 9): 1, Vector2i(2, 9): 2, Vector2i(4, 3): 3, Vector2i(5, 3): 6}
# who challenges, in the order the garage asks, and where (FUN_00460360, FUN_004606E0)
const CHALLENGES := [[3, 0, 6], [6, 0, 6], [14, 2, 10], [4, 1, 6], [5, 0, 5], [8, 2, 6], [7, 2, 5], [9, 1, 4]]

static var game := Progress.new()

var slot := -1
var round_number := 0
var done: Array = []
var characters: Array = []
var graffiti: Array = []
var sprayed: Array = []                 # the graffiti that were sprayed at least once
var chosen: Array = [0, 0, 0]           # the one the player sprays, by size
var results: Array = []                 # [area table][table][place] = [score, rank, character, picture]
var percent: Array = [0, 0, 0, 0, 0]
var counts := {}                        # what the achievements ask for: how often something was done, and whether anyone held on
var way := 0                            # the part of the town that was finished with first: 1 the second area, 2 the third


func _init() -> void:
	done.resize(CHAPTERS)
	done.fill(false)
	characters.resize(CHARACTERS)
	characters.fill(AWAY)
	characters[0] = JOINED
	graffiti.resize(GRAFFITI)
	graffiti.fill(false)
	sprayed = graffiti.duplicate()
	for first in SIZES:
		graffiti[first] = true
	for a in TABLES.size():
		results.append(range(4).map(func(_t: int) -> Array: return range(PLACES).map(func(_p: int) -> Array: return [0, 0, 0, 0])))


static func member_of(area: int, mission: int) -> int:
	return FIRST_MEMBER[area] + mission


static func area_of(member: int) -> int:
	var area := FIRST_MEMBER.size() - 1
	while FIRST_MEMBER[area] > member:
		area -= 1
	return area


## Who joins with a won mission, -1 for nobody (FUN_004C4420).
static func joins(chapter: int, scene: int) -> int:
	match chapter:
		0: return 1 if scene == 0x12 else 2 if scene == 0x15 else -1
		0xE: return 5 if scene == 0x1A else -1
		0xF: return 3 if scene == 0x1C else 6
		0x10: return 9 if scene == 7 else -1
		0x11: return 14 if scene == 0x18 else -1
		0x12: return 4
		0x13: return 7 if scene == 10 else -1
		0x14: return 8
	return -1


## The picture of a graffiti soul: the last three of a size have no number.
static func soul(number: int) -> int:
	return number + (0 if number <= 0x24 else 3 if number < 0x4A else 6)


func _give(number: int) -> void:
	# a picture is there in the three sizes; the numbers of the table are the ones of the smallest
	for first in SIZES:
		graffiti[first + number] = true


func _join(id: int, number := -1) -> void:
	characters[id] = JOINED
	if number >= 0:
		_give(number)


func _challenge(id: int) -> void:
	if characters[id] == AWAY:
		characters[id] = CHALLENGE


## A won mission: what it changes.
func finish(member: int, rules: Dictionary, souls: Array = []) -> void:
	# FUN_00436AA0
	for picture: int in souls:
		graffiti[picture] = true
	var chapter := int(rules["chapter"])
	var scene := int(rules["scene"])
	if chapter < CHAPTERS:
		done[chapter] = true
	match chapter:
		0:
			if scene == 0x12: _join(1, 1)
			elif scene == 0x15:
				_join(2, 2)
				Achievements.give(Achievements.CREW)
		3:
			Achievements.give(Achievements.FIRST_COAT)
			characters[3] = CHALLENGE
			characters[6] = CHALLENGE
		4: _challenge(5)
		5:
			_challenge(9)
			way = way if way else 1
		8: _challenge(4)
		9:
			_challenge(7)
			way = way if way else 2
		0xB: _challenge(8)
		0xE:
			if scene == 0x1A: _join(5, 4)
		0xF:
			if scene == 0x1C:
				_join(6, 3)
				_join(3, 7)
		0x10:
			if scene == 7: _join(9, 5)
		0x11:
			if scene == 0x18: _join(14)
		0x12: _join(4, 9)
		0x13:
			if scene == 10: _join(7, 6)
		0x14: _join(8, 8)
		LAST:
			Achievements.give(Achievements.RED_TOWN)
			if not counts.has("held"):
				Achievements.give(Achievements.DETACHED)
			_next_round()
		0x1B: Achievements.give(Achievements.SECOND_COAT)
	_count_area(area_of(member), chapter)
	if characters[14] == AWAY and way == 1 and all_best() and area_of(member) == 5:
		characters[14] = CHALLENGE
	if round_number != 0:
		if characters[13] == AWAY and percent[3] > 99 and percent[4] > 99:
			_join(13, 0x21)
		if results.all(func(area: Array) -> bool: return _played(area)):
			Achievements.give(Achievements.KING)
			for number in [0x18, 0x19, 0x3B, 0x60]:
				graffiti[number] = true
	if all_best() and results.all(func(area: Array) -> bool: return range(1, 4).all(func(table: int) -> bool: return int(area[table][0][1]) == 5)):
		Achievements.give(Achievements.JET)
	if characters.all(func(state: int) -> bool: return state == JOINED):
		Achievements.give(Achievements.GANG)
		for number in [0x22, 0x23, 0x24, 0x47, 0x6C]:
			graffiti[number] = true
	if Achievements.whole(graffiti):
		Achievements.give(Achievements.SOULS)


func _next_round() -> void:
	# the chapters of the town can be played again, the ones of the challenges stay
	for chapter in range(1, 0xE) + [LAST, 0x16, 0x1B]:
		done[chapter] = false
	way = 0
	round_number += 1


func _chapters(area: int) -> int:
	return {0: 4, 1: 4, 2: 5}.get(area, 1)


func _count_area(area: int, chapter: int) -> void:
	if not TABLES.has(area) or not (chapter in range(1, 0xE) if area < 3 else chapter == FIRST_CHAPTER[area]):
		return
	var table: int = TABLES[area]
	var sum := 0
	for place in _chapters(area):
		sum += int(results[table][STORY][place][1]) * int(DONE_SHARE[area])
	percent[table] = mini(sum, 100) if area < 3 else sum
	if sum > 99 and FULL.has(area):
		_join(FULL[area][0], FULL[area][1])


func _played(area: Array) -> bool:
	var chapters := _chapters(results.find(area) if results.find(area) < 3 else 4)
	return range(chapters).all(func(place: int) -> bool: return int(area[STORY][place][0]) != 0) and range(1, 4).all(func(table: int) -> bool: return int(area[table][0][0]) != 0)


## Every chapter of the story has the best rank (FUN_004C26E0).
func all_best() -> bool:
	return TABLES.keys().all(func(area: int) -> bool:
		return range(_chapters(area)).all(func(place: int) -> bool: return int(results[TABLES[area]][STORY][place][1]) > 4))


## Writes a result down and says at which place it stands, -1 for none (FUN_004C3F60, FUN_004C4230). The time of a race counts the other way.
func record(member: int, rules: Dictionary, value: int, rank: int, character: int, picture := 0) -> int:
	var area := area_of(member)
	if not TABLES.has(area):
		return -1
	var type := int(rules["type"])
	var chapter := int(rules["chapter"])
	var entry := [value, rank, character, picture]
	var tables: Array = results[TABLES[area]]
	if not TABLE_OF.has(type):
		if not (chapter in range(1, 0xE) or chapter in [0x16, 0x1B]):
			return -1
		var place: int = chapter - int(FIRST_CHAPTER[area])
		if value <= int(tables[STORY][place][0]):
			return -1
		tables[STORY][place] = entry
		return place
	var list: Array = tables[TABLE_OF[type]]
	for place in PLACES:
		var there := int(list[place][0])
		if (there == 0 or value < there) if type == 8 else value > there:
			list.insert(place, entry)
			list.resize(PLACES)
			return place
	return -1


## The missions the map of the town offers, by slot of TOWN.
func town() -> Array:
	var open: Array = []
	open.resize(TOWN.size())
	open.fill(false)
	open[0] = not done[1]
	for first in [2, 5, 9]:
		open[first - 1] = done[1] and not done[first]
	open[2] = done[2] and done[7] and done[11] and not done[3]
	open[5] = done[5] and not done[6]
	open[6] = done[6] and not done[7]
	open[9] = done[9] and not done[10]
	open[10] = done[10] and not done[11]
	for last in [4, 8, 12]:
		open[last - 1] = done[0x1B] and not done[last]
	open[12] = done[4] and done[8] and done[12] and not done[13]
	open[13] = done[13] and not done[LAST]
	var again := round_number != 0
	for area in 3:
		open[14 + 3 * area] = again or done[3 + 4 * area]
		open[15 + 3 * area] = again or done[4 + 4 * area]
		open[16 + 3 * area] = characters[[5, 4, 8][area]] == JOINED
	return open


## The same for the map of the uptown, by slot of UPTOWN.
func uptown() -> Array:
	var again := round_number != 0
	var open: Array = [done[3] and not done[0x16], done[3] and done[0x16] and not done[0x1B]]
	for i in 6:
		open.append(again)
	return open


## The first of the challenges waiting, as area and mission; empty for none.
func challenge() -> Array:
	for entry in CHALLENGES:
		if characters[entry[0]] == CHALLENGE:
			return entry
	return []


## The number of the story scene that follows a chapter, 0 for none.
func scene_after(chapter: int) -> int:
	var ends := int(done[4]) + int(done[8]) + int(done[12])
	match chapter:
		0, 1: return chapter + 1
		2: return 4 if done[7] and done[11] else 3
		3: return 0x15
		4, 8, 12: return 0x15 + ends if ends else 0
		5, 6: return chapter + (2 if way == 2 else 0)
		7: return (11 if way == 2 else 9) + int(done[11])
		9, 10: return 0xD + 2 * (chapter - 9) + int(way != 1)
		11: return (0x11 if way == 1 else 0x13) + int(done[7])
		13: return 0x19
		0xF: return 0x20
		LAST: return 0x1A
		0x16: return 0x21
		0x1B: return 0x22
	return 0


func store() -> void:
	if slot < 0:
		return
	var file := FileAccess.open(_path(slot), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"round": round_number, "done": done, "characters": characters, "graffiti": graffiti, "sprayed": sprayed, "chosen": chosen, "results": results,
				"percent": percent, "way": way, "counts": counts}))


static func exists(number: int) -> bool:
	return FileAccess.file_exists(_path(number))


## The second the game of a slot was stored.
static func stored_at(number: int) -> int:
	return FileAccess.get_modified_time(_path(number))


static func _path(number: int) -> String:
	return "user://slot%d.json" % number


static func begin(number: int) -> void:
	game = Progress.new()
	game.slot = number


static func _whole(values: Array) -> Array:
	# a number read from a file is a real one
	return values.map(func(v: Variant) -> Variant: return _whole(v) if v is Array else int(v))


static func restore(number: int) -> bool:
	begin(number)
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path(number))) if exists(number) else null
	if not saved is Dictionary:
		return false
	game.round_number = int(saved["round"])
	game.done = saved["done"]
	game.characters = _whole(saved["characters"])
	game.graffiti = saved["graffiti"]
	game.sprayed = saved.get("sprayed", game.sprayed)
	game.chosen = _whole(saved.get("chosen", game.chosen))
	game.results = _whole(saved["results"])
	game.percent = _whole(saved["percent"])
	game.way = int(saved["way"])
	game.counts = saved.get("counts", {})
	return true
