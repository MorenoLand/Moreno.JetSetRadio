class_name StageSounds
extends RefCounted
# The sounds that belong to places of the stages: heard near them, and begun again at every so many ticks once they are over
# (FUN_0043D1F0, FUN_00444F00, FUN_00450350, and the same again for the fifth and sixth stage: FUN_0040F600, FUN_004130A0).
const EVERY := {"1": 900, "2": 30, "3": 90, "5": 90, "6": 90}
const FOUR := [[Sound.STREAM << 16 | 3, Vector3(1281.4, -30.9, 70.2), 40000.0], [Sound.STREAM << 16 | 4, Vector3(-783.5, -177.2, -852.6), 10000.0],
		[Sound.STREAM << 16 | 4, Vector3(1228.4, -182.3, -154.1), 10000.0], [Sound.STREAM << 16, Vector3(1138.4, -32.5, -1150.8), 40000.0]]
const PLACED := {
	"1": [[Sound.STREAM << 16 | 4, Vector3(1000.0, 3.5, 1426.0), 250000.0], [Sound.STREAM << 16 | 1, Vector3(-175.0, 140.0, -284.0), 250000.0]],
	"2": [[Sound.STAGE_SEQ << 16 | 6, Vector3(403.0, 638.0, 1662.0), 250000.0]],
	"3": FOUR, "5": FOUR, "6": FOUR}
const SELDOM := ["3", "5", "6"]                    # there everything is looked at only when something may begin

var places: Array[Place] = []
var _voices: EnemyVoices
var _every: int
var _seldom: bool
var _count := 0


class Place:
	var id: int
	var at: Vector3
	var reach: float
	var goes := false


func _init(stage: String, voices: EnemyVoices) -> void:
	_voices = voices
	_every = EVERY.get(stage, 1)
	_seldom = stage in SELDOM
	for row: Array in PLACED.get(stage, []):
		var place := Place.new()
		place.id = row[0]
		place.at = row[1]
		place.reach = row[2]
		places.append(place)
		voices.brought[place.id >> 16] = true


func tick(eye: Vector3) -> void:
	var due := _count % _every == (_every - 2 if _seldom else 0)
	_count += 1
	for place in places if due or not _seldom else []:
		if place.at.distance_squared_to(eye) >= place.reach or place.goes and not _voices.speaks(place):
			_voices.hush(place)
			place.goes = false
		elif due and not place.goes:
			_voices.say(place, place.id)
			place.goes = true
