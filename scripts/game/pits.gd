class_name Pits
extends RefCounted
# The places where a skater in the air is lost, by district (FUN_00445010, FUN_004AE4B0): boxes of six planes.
var _districts: Dictionary


func _init(stage: String) -> void:
	_districts = Assets.json("pits").get(stage, {})


## What happens to a skater who is in a pit of the district at a place: {drift, place, turn}, or nothing.
func at(place: Vector3, district: int) -> Dictionary:
	var here: Dictionary = _districts.get(str(district), {})
	return here if not here.is_empty() and here["boxes"].any(func(box: Array) -> bool: return _inside(box, place)) else {}


static func _inside(box: Array, place: Vector3) -> bool:
	return box.all(func(p: Array) -> bool: return (Vector3(p[0], p[1], p[2]) - place).dot(Vector3(p[3], p[4], p[5])) >= 0.0)
