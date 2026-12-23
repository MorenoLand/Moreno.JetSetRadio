class_name Graffiti
# The pictures the player sprays: one is chosen for each size, and every spot and every wall of a story scene that
# shows the player's graffiti uses the one of its size.
enum { SMALL, LARGE, EXTRA_LARGE }
const SHEETS := ["128x128", "256x128", "512x128"]

const RIVALS := [0, 0, 2, 1, 4, 3]     # the picture on the walls by the number of the rivals in the rules of a mission (FUN_004F21E0)

static var chosen := [0, 0, 0]
static var rivals := 0                 # a mission without a number leaves what the one before it had


static func mark() -> Texture2D:
	var list: Array = Assets.json("graffiti").get("marks", [])
	return Assets.texture(str(list[RIVALS[rivals]])) if RIVALS[rivals] < list.size() else null


static func picture(size: int) -> Texture2D:
	var list: Array = Assets.json("graffiti").get(SHEETS[size], [])
	return Assets.texture(str(list[chosen[size]])) if chosen[size] < list.size() else null
