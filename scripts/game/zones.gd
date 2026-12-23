class_name Zones
extends RefCounted
# The boxes of a district enemies find their way through (set +0x10): each has a middle and the crossings to its neighbours.
const MOST := 64                      # places a way can have (FUN_00505010)
const LEAVES := 3                     # how many boxes on one goes that leaves
const TRIED := 3                      # the neighbours nearest to the goal that are tried

var _boxes: Array
var _into := Transform3D.IDENTITY


func _init(graph: Dictionary) -> void:
	_boxes = graph["boxes"]
	var m: Array = graph["matrix"]
	if not m.is_empty():
		_into = Transform3D(Basis(Vector3(m[0], m[1], m[2]), Vector3(m[4], m[5], m[6]), Vector3(m[8], m[9], m[10])), Vector3(m[12], m[13], m[14]))


func box_of(at: Vector3) -> int:
	# FUN_00504F50
	var p := _into * at
	for i in _boxes.size():
		var b: Array = _boxes[i]["box"]
		if p.x >= b[0] and p.x < b[3] and p.y >= b[1] and p.y < b[4] and p.z >= b[2] and p.z < b[5]:
			return i
	return -1


func middle(box: int) -> Vector3:
	return _vector(_boxes[box]["middle"])


func way(from: int, to: int, at: Vector3, goal: Vector3) -> Array:
	# FUN_005055A0: the places on the way as [box, place], the last crossing leads into the box of the goal. The middle of the first box is
	# left out when it lies the other way from the first crossing
	var found: Array = []
	if not _search(found, [from], from, -1, to, goal):
		return [[from, middle(from)]]
	return found if (middle(from) - at).dot(found[0][1] - at) < 0.0 else [[from, middle(from)]] + found


func out_of(box: int, from: Vector3) -> Array:
	# FUN_005065E0: three boxes on, away from the player, and to the middle of the last one
	var found: Array = []
	return found if _flee(found, box, -1, from, 0) else [[box, middle(box)]]


func _flee(found: Array, box: int, before: int, from: Vector3, deep: int) -> bool:
	# FUN_00506270
	if deep >= LEAVES:
		found.append([box, middle(box)])
		return true
	var next: Array = []
	for w in _boxes[box]["ways"]:
		if int(w[0]) != before:
			next.append([from.distance_squared_to(Vector3(w[1], w[2], w[3])), int(w[0]), Vector3(w[1], w[2], w[3])])
	next.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for n in next.slice(0, TRIED):
		found.append([n[1], n[2]])
		if _flee(found, n[1], box, from, deep + 1):
			return true
		found.pop_back()
	return false


func _search(found: Array, gone: Array, box: int, before: int, to: int, goal: Vector3) -> bool:
	# FUN_00505110
	if gone.size() >= MOST:
		return true
	var next: Array = []
	for w in _boxes[box]["ways"]:
		var other := int(w[0])
		if other == before:
			continue
		var place := Vector3(w[1], w[2], w[3])
		if other == to:
			found.append([other, place])
			return true
		if not other in gone:
			next.append([goal.distance_squared_to(place), other, place])
	next.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n in next.slice(0, TRIED):
		found.append([n[1], n[2]])
		if _search(found, gone + [n[1]], n[1], box, to, goal):
			return true
		found.pop_back()
	return false


static func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])
