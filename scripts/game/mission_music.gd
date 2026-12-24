class_name MissionMusic
extends RefCounted
# Which tune a mission is played to (FUN_00413EC0), and which one its end starts (FUN_00415390, FUN_00415980). The numbers are those of
# the lists in assets/playlists.json. A mission is known by its number in the file of rules: twelve for each of the first three areas.
const FIRST := 5
const BONUS := [29, 30]
const RIVALS := [[177, 178, 179, 180, 181, 182, 183, 184, 185, 186, 187, 188, 189, 190, 191, 191, 193, 194, 195, 196, 197],
		[32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 164, 165, 166, 167, 168, 169]]
const SCENES := {1: 50, 4: 71, 5: 53, 8: 68, 11: 59, 12: 65, 15: 56, 16: 62, 19: 47, 22: 124, 27: 127, 28: 128}
const WON_SCENES := [-1, 95, 96, 97, 116, 98, 99, 100, 113, 114, 115, 106, 110, 111, 112, 103, 107, 108, 109, 92, 93, 94, 130, 131, 132, 117, 118, 133, 134, 135]
const LOST := 119
const STARTS := [0, 12, 24, 36, 40, 46, 52]    # the first mission of each area


static func area_of(mission: int) -> Vector2i:
	var area := STARTS.size() - 1
	while mission < STARTS[area]:
		area -= 1
	return Vector2i(area, mission - STARTS[area])


## The tune of a mission, -1 to let the one that plays go on. `turn` is which of its two tunes is due (0 or 1), `roll` a number from 0 to 29.
static func of(mission: int, scene: int, turn: int, roll: int) -> int:
	if scene > 0:
		return SCENES.get(scene, -1)
	var at := area_of(mission)
	if at.x < 3 and at.y < 4:
		return FIRST + at.x * 8 + at.y * 2 + turn
	if at.x < 3 and at.y == 4:
		return BONUS[turn] if at.x > 0 else RIVALS[0][roll % 21]
	if (at.x < 3 and at.y in [7, 8, 9]) or (at.x in [4, 5] and at.y in [1, 2, 3]):
		return RIVALS[1][roll % 21]
	match at.x:
		2: return 21
		3: return 31
		4: return 120 + (turn if at.y == 0 else 0)
		5: return 122 + (turn if at.y == 0 else 0)
		6: return 1 if roll % 21 > 1 and roll % 21 % 2 == 0 else 0
	return FIRST


## The tune a won mission ends with, -1 to let the one that plays go on.
static func won(tune: int, scene: int) -> int:
	if scene > 0:
		return WON_SCENES[scene] if scene < WON_SCENES.size() else -1
	if tune in range(120, 124):
		return 199
	if tune in range(32, 47) or tune in range(177, 192):
		return 77 + (tune - 32 if tune < 47 else tune - 177)
	if tune in range(164, 170) or tune in range(192, 198):
		return 170 + (tune - 164 if tune < 170 else tune - 192)
	if tune in [5, 6, 9, 10, 13, 14, 17, 18, 23, 24, 27, 28]:
		return 76
	return 75 if tune in range(7, 31) else -1
