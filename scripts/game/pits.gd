class_name Pits
extends Node3D
# The places where a skater in the air is lost, by district (FUN_00445010, FUN_004AE4B0): boxes of six planes. The water splashes for
# every tick he is in one (FUN_00444C30).
const OTHERS := {86: 0, 87: 0}          # blocks of the fourth district with the boxes of the first
const LEVELS := {1: -419.8817138671875}
const LEVEL := -10.0
const RATE := 1.2
const LARGE := 2.0
const SPLASH := Sound.STAGE << 16 | 0x24

var splashes: Array[SkateModel] = []
var _districts: Dictionary
var _voices: EnemyVoices


func _init(stage: String, voices: EnemyVoices) -> void:
	_districts = Assets.json("pits").get(stage, {})
	_voices = voices


func splash(place: Vector3, district: int) -> void:
	var made := SkateModel.new("splash")
	made.rate = RATE
	made.position = Vector3(place.x, LEVELS.get(district, LEVEL), place.z)
	add_child(made)
	splashes.append(made)
	_voices.brought[Sound.STAGE] = true
	_voices.say(made, SPLASH)
	made.show_at(made.position, Basis.from_scale(Vector3.ONE * LARGE), true)


func tick() -> void:
	for one: SkateModel in splashes.duplicate():
		if one.frame > one.last:
			splashes.erase(one)
			one.queue_free()
		else:
			one.show_at(one.global_position, one.global_basis, true)


## What happens to a skater who is in a pit of the district at a place: {drift, place, turn}, or nothing.
func at(place: Vector3, district: int, block := -1) -> Dictionary:
	var here: Dictionary = _districts.get(str(OTHERS.get(block, district)), {})
	return here if not here.is_empty() and here["boxes"].any(func(box: Array) -> bool: return _inside(box, place)) else {}


static func _inside(box: Array, place: Vector3) -> bool:
	return box.all(func(p: Array) -> bool: return (Vector3(p[0], p[1], p[2]) - place).dot(Vector3(p[3], p[4], p[5])) >= 0.0)
