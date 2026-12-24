class_name Doorways
extends RefCounted
# The doorways of a stage that lead to another height (FUN_004B6F50): the hidden passages are built twice, one above the other, and who
# walks through a quad against its normal is moved to the other copy. Some have no way to go: they only count as passed.
var _doors: Array = []


func _init(stage: String) -> void:
	for row in Assets.json("props/stage" + stage).get("doors", []):
		var c: Array = row[1]
		_doors.append({"box": AABB(_vector(row[0]), _vector(row[0], 3) - _vector(row[0])), "corners": range(4).map(func(i: int) -> Vector3: return _vector(c, 3 * i)),
				"normal": _vector(row[2]), "by": _vector(row[3])})


static func _vector(v: Array, at := 0) -> Vector3:
	return Vector3(v[at], v[at + 1], v[at + 2])


## How far the way from one point to another is carried on: the first doorway it leads through.
func through(from: Vector3, to: Vector3) -> Vector3:
	if from == to:
		return Vector3.ZERO
	for door in _doors:
		if (door["box"] as AABB).intersects_segment(from, to) and (to - from).dot(door["normal"]) <= 0.0:
			var c: Array = door["corners"]
			if Geometry3D.segment_intersects_triangle(from, to, c[0], c[1], c[2]) != null or Geometry3D.segment_intersects_triangle(from, to, c[1], c[2], c[3]) != null:
				return door["by"]
	return Vector3.ZERO
