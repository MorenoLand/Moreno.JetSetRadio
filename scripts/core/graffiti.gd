class_name Graffiti
# The pictures the player sprays: one is chosen for each size, and every spot and every wall of a story scene that
# shows the player's graffiti uses the one of its size.
enum { SMALL, LARGE, EXTRA_LARGE }
const SHEETS := ["128x128", "256x128", "512x128"]

static var chosen := [0, 0, 0]


static func picture(size: int) -> Texture2D:
	var list: Array = Assets.json("graffiti").get(SHEETS[size], [])
	return Assets.texture(str(list[chosen[size]])) if chosen[size] < list.size() else null
