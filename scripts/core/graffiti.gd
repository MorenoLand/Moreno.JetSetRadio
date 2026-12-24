class_name Graffiti
# The pictures the player sprays: one is chosen for each size, and every spot and every wall of a story scene that
# shows the player's graffiti uses the one of its size.
enum { SMALL, LARGE, EXTRA_LARGE }
const SHEETS := ["128x128", "256x128", "512x128"]
const COUNTS := [37, 35, 35]           # the pictures of the game; those the player made come after them
const ROOM := 23
const OWN := "%d_%d.png"

const RIVALS := [0, 0, 2, 1, 4, 3]     # the picture on the walls by the number of the rivals in the rules of a mission (FUN_004F21E0)

static var folder := "user://graffiti"
static var _made := {}                 # the player's own pictures that were read, by their file
static var rivals := 0                 # a mission without a number leaves what the one before it had


static func mark() -> Texture2D:
	var list: Array = Assets.json("graffiti").get("marks", [])
	return Assets.texture(str(list[RIVALS[rivals]])) if RIVALS[rivals] < list.size() else null


static func picture(size: int) -> Texture2D:
	var list: Array = Assets.json("graffiti").get(SHEETS[size], [])
	var number := int(Progress.game.chosen[size])
	if number >= COUNTS[size]:
		return _own(size, number - COUNTS[size])
	return Assets.texture(str(list[number])) if number < list.size() else null


static func _own(size: int, number: int) -> Texture2D:
	var file := folder.path_join(OWN % [size, number])
	if not _made.has(file) and FileAccess.file_exists(file):
		_made[file] = ImageTexture.create_from_image(Image.load_from_file(file))
	return _made.get(file)


## How many pictures of a size the player made.
static func own_count(size: int) -> int:
	var count := 0
	while count < ROOM and FileAccess.file_exists(folder.path_join(OWN % [size, count])):
		count += 1
	return count


## Stores a picture the player made; false when there is no room for it.
static func keep(size: int, picture_made: Image) -> bool:
	var number := own_count(size)
	if number >= ROOM:
		return false
	DirAccess.make_dir_recursive_absolute(folder)
	var kept := picture_made.save_png(folder.path_join(OWN % [size, number])) == OK
	# FUN_00484FE0
	if range(COUNTS.size()).all(func(each: int) -> bool: return own_count(each) > 0):
		Achievements.give(Achievements.CREATIVE)
	return kept


## The one of a size the player sprays has been sprayed (FUN_004C2530).
static func used(size: int) -> void:
	if int(Progress.game.chosen[size]) < COUNTS[size]:
		Progress.game.sprayed[Progress.SIZES[size] + int(Progress.game.chosen[size])] = true
		if Achievements.whole(Progress.game.sprayed):
			Achievements.give(Achievements.ALL_GRAFFITI)
