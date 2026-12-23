class_name WallFaces
extends RefCounted

# The triangles of one solid, in the cells of a grid, and the test of a swept sphere against them (FUN_0049B130).
const CELL := 32.0

var _points: PackedVector3Array
var _normals := PackedVector3Array()
var _cells := {}
var _all := PackedInt32Array()      # a small solid has no grid


func _init(points: PackedVector3Array) -> void:
	_points = points
	var count := points.size() / 3
	for i in count:
		_normals.append((points[i * 3 + 2] - points[i * 3]).cross(points[i * 3 + 1] - points[i * 3]).normalized())
		if count <= 24:
			_all.append(i)
			continue
		var low := points[i * 3].min(points[i * 3 + 1]).min(points[i * 3 + 2])
		var high := points[i * 3].max(points[i * 3 + 1]).max(points[i * 3 + 2])
		for x in range(floori(low.x / CELL), floori(high.x / CELL) + 1):
			for z in range(floori(low.z / CELL), floori(high.z / CELL) + 1):
				var cell := Vector2i(x, z)
				if not _cells.has(cell):
					_cells[cell] = PackedInt32Array()
				_cells[cell].append(i)


func meet(at: Transform3D, from: Vector3, to: Vector3, radius: float, kind: int, met: Array) -> void:
	# what the sphere meets on its way, in front of the face where it started: how deep it is in, and its first place put on the plane
	var still := at.is_equal_approx(Transform3D.IDENTITY)
	var back := Transform3D.IDENTITY if still else at.affine_inverse()
	var a := back * from
	var b := back * to
	var reach := radius if still else radius / minf(at.basis.x.length(), minf(at.basis.y.length(), at.basis.z.length()))
	var low := a.min(b) - Vector3.ONE * reach
	var high := a.max(b) + Vector3.ONE * reach
	for i in _near(low, high):
		var p := _points[i * 3]
		var q := _points[i * 3 + 1]
		var r := _points[i * 3 + 2]
		if maxf(p.y, maxf(q.y, r.y)) < low.y or minf(p.y, minf(q.y, r.y)) > high.y or maxf(p.x, maxf(q.x, r.x)) < low.x \
				or minf(p.x, minf(q.x, r.x)) > high.x or maxf(p.z, maxf(q.z, r.z)) < low.z or minf(p.z, minf(q.z, r.z)) > high.z:
			continue
		var n := _normals[i]
		if not still:
			p = at * p
			q = at * q
			r = at * r
			n = (r - p).cross(q - p).normalized()
		var before := n.dot(from - p)
		if before <= 0.0:
			continue
		var depth := _depth(from, to, radius, p, q, r, n, before)
		if depth > 0.0:
			met.append({"type": kind, "normal": n, "depth": depth, "point": from - n * before})


func _near(low: Vector3, high: Vector3) -> PackedInt32Array:
	if _cells.is_empty():
		return _all
	var x := Vector2i(floori(low.x / CELL), floori(high.x / CELL))
	var z := Vector2i(floori(low.z / CELL), floori(high.z / CELL))
	if x.x == x.y and z.x == z.y:
		return _cells.get(Vector2i(x.x, z.x), _all)
	var found := {}
	for i in range(x.x, x.y + 1):
		for j in range(z.x, z.y + 1):
			for face in _cells.get(Vector2i(i, j), _all):
				found[face] = true
	return PackedInt32Array(found.keys())


static func _depth(from: Vector3, to: Vector3, radius: float, p: Vector3, q: Vector3, r: Vector3, n: Vector3, before: float) -> float:
	var after := n.dot(to - p)
	var through := after <= 0.0 and from.distance_to(to) > 1.0
	if through and _inside(from.lerp(to, before / (before - after)), p, q, r, n):
		return radius - after
	if not through and before > radius and absf(after) > radius:
		return 0.0
	var gap := radius
	for edge in [[p, q], [q, r], [r, p]]:
		var pair := Geometry3D.get_closest_points_between_segments(from, to, edge[0], edge[1])
		gap = minf(gap, pair[0].distance_to(pair[1]))
	if not through:
		if before < gap and _inside(from - n * before, p, q, r, n):
			gap = before
		if absf(after) < gap and _inside(to - n * after, p, q, r, n):
			gap = absf(after)
	return radius - gap


static func _inside(at: Vector3, p: Vector3, q: Vector3, r: Vector3, n: Vector3) -> bool:
	return (at - p).cross(q - p).dot(n) >= 0.0 and (at - q).cross(r - q).dot(n) >= 0.0 and (at - r).cross(p - r).dot(n) >= 0.0
