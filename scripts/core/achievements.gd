class_name Achievements
# What the player has achieved (FUN_00576850). It holds for all saved games and lies in user:// beside them.
enum {CREW, TRAINING, FIRST_COAT, SECOND_COAT, RED_TOWN, CREATIVE, JET, SOULS, NO_RECOVERY, GANG, HELICOPTERS, COMBO, BULLY, MENACE, DETACHED, RIVAL, BEAT, KING,
	COPS, GARAM, TURN, FALL, POISON, UNMASKED, NOISE, LOVE, POTS, GOJI, ALL_GRAFFITI, SONGS}
const COUNT := 30
const PLAYED := {9: GARAM, 10: POISON, 11: LOVE, 12: NOISE, 13: GOJI, 14: POTS}      # FUN_00461CD0
const GRAFFITI := 34                    # of each size
# the songs of the bonus menu, by what brings them (0x7DB6E0)
const TUNES := [[1, "The Concept Of Love", "1 the concept of love.ogg"], [0, "Fly Like a Butterfly", "2 fly like a butterfly.ogg"], [2, "Funky Dealer", "3 funky dealer.ogg"],
		[3, "Shape Da Future", "4 shape da future.ogg"], [4, "Teknopathetic", "5 teknopathetic.ogg"], [9, "Oldies But Happies", "6 oldies but happies.ogg"],
		[17, "Like It Like This Like That", "7 like it like this like that.ogg"]]
const FIVE := 5
const HUNDRED := 100

static var path := "user://achievements.json"
static var _got: Array = []


static func has(number: int) -> bool:
	if _got.is_empty():
		_got.resize(COUNT)
		_got.fill(false)
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		for i in mini(saved.size(), COUNT) if saved is Array else 0:
			_got[i] = bool(saved[i])
	return _got[number]


static func give(number: int) -> void:
	if has(number):
		return
	_got[number] = true
	# FUN_005766D0
	if TUNES.all(func(tune: Array) -> bool: return has(tune[0])):
		_got[SONGS] = true
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_got))


static func count() -> int:
	return range(COUNT).filter(has).size()


static func forget() -> void:
	_got = []


## One more of what is counted over a saved game; the last one brings the achievement.
static func add(what: String, wanted: int, number: int) -> void:
	var counts := Progress.game.counts
	counts[what] = int(counts.get(what, 0)) + 1
	if int(counts[what]) >= wanted:
		give(number)


## Whether as many of the graffiti as there are to find are marked in a list.
static func whole(list: Array) -> bool:
	return Progress.SIZES.all(func(first: int) -> bool: return range(first, first + GRAFFITI).all(func(i: int) -> bool: return bool(list[i])))
