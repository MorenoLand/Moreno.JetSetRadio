class_name WorldProbe
extends RefCounted

# What the player code asks of the stage each tick (FUN_004D68A0 and FUN_004D6FD0 queue the tests, FUN_004D9960 and
# FUN_004D9F00 read them back): a ray through the feet for the ground, and spheres up the body that push the skater
# out of walls and ceilings. The game tests them against collision shapes it has typed (floor, wall, ceiling ...); the
# stage here has its surfaces only, so a hit is told by the way its normal points.
const LAYER_FLOOR := 1                # the mask of a surface is its collision layer (tools/collision.py)
const LAYER_WALL := 2
const LAYER_SIDE := 1 << 21           # the walls the spheres of the body meet on the ground
const LAYER_CEILING := 1 << 22        # the ceilings
const LAYER_AIR_SIDE := 1 << 23       # and the surfaces that are walls to it in the air only
const RAY_GROUND := 0x81              # the mask of the ground ray of the skater
const RAY_CAMERA := 3                 # and of the ray of the camera
const FLOOR_NORMAL := 0.34          # a surface is ground to stand on when its normal points up this much (about 70 degrees)
const PUSH_TYPES := [1, 2, 4, 18, 27, 10, 55, 56]   # what pushes sideways (DAT_008FFE64)

var body: RID
var world: World3D
var touched: Array[Node] = []        # what the spheres met on the last way
var typed := false                  # the stage has the game's collision data: masks, not normals, tell what a surface is
var sphere := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	_query.shape = sphere
	_query.margin = 0.0
	_query.collide_with_bodies = true
	_query.collide_with_areas = false


static func layer_of(mask: int, kind: int) -> int:
	# the layers of a surface: its mask, and what the spheres of the body take it for
	if mask == 2 and kind == 11:
		return mask | LAYER_CEILING
	if mask == 2:
		return mask | LAYER_SIDE
	return mask | LAYER_AIR_SIDE if mask == 1 and kind in [10, 55, 56] else mask


func touching(at: Vector3, radius: float, mask: int) -> Vector3:
	# the normal of what a sphere is in, or zero
	sphere.radius = radius
	_query.transform = Transform3D(Basis.IDENTITY, at)
	_query.collision_mask = mask
	_query.exclude = [body]
	return world.direct_space_state.get_rest_info(_query).get("normal", Vector3.ZERO)


func ground(from: Vector3, to: Vector3, mask: int = RAY_GROUND) -> Dictionary:
	# the first surface a ray finds that a skater can stand on, between the two points
	var space := world.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, mask if typed else 0xFFFFFFFF)
	query.exclude = [body]
	query.collide_with_areas = false
	# FUN_0049C4E0: a ray meets the fronts of the surfaces only
	query.hit_back_faces = not typed
	var hit := space.intersect_ray(query)
	if typed:
		return _settled(hit, from, to)
	var guard := 0
	while not hit.is_empty() and (hit["normal"] as Vector3).y < FLOOR_NORMAL and guard < 6:
		# a wall seen through: carry on under it
		query.from = (hit["position"] as Vector3) + (to - from).normalized() * 0.05
		hit = space.intersect_ray(query)
		guard += 1
	return hit


static func _settled(hit: Dictionary, from: Vector3, to: Vector3) -> Dictionary:
	# FUN_0049A9F0: the crossing worked out in the 32 bit steps of the game. A ray whose end only touches the face finds nothing
	var face := int(hit.get("face_index", -1))
	if face < 0 or not (hit["collider"] as Node3D).global_transform.is_equal_approx(Transform3D.IDENTITY):
		return hit
	var shape := _shape_of(hit["collider"], int(hit["shape"])).shape
	if not shape.has_meta("points"):
		shape.set_meta("points", (shape as ConcavePolygonShape3D).get_faces())
	var points: PackedVector3Array = shape.get_meta("points")
	var corner := points[face * 3]
	var n := (points[face * 3 + 2] - corner).cross(points[face * 3 + 1] - corner)
	var way := to - from
	way *= WallFaces.single(1.0 / WallFaces.single(way.length()))
	var slope: float = way.dot(n)
	if slope == 0.0 or n.length_squared() == 0.0:
		return hit
	var at: Vector3 = way * WallFaces.single(WallFaces.single(from.dot(n) - corner.dot(n)) * WallFaces.single(-1.0 / slope)) + from
	if absf(WallFaces.above((from + to) * 0.5, corner, n)) > WallFaces.single(from.distance_to(to) * 0.5) or (at - from).dot(at - to) > 0.0:
		return hit if at.distance_squared_to(from) < at.distance_squared_to(to) else {}
	hit["position"] = at
	hit["corner"] = corner
	hit["normal"] = n * WallFaces.single(1.0 / WallFaces.single(sqrt(n.length_squared())))
	return hit


static func type_of(hit: Dictionary) -> int:
	# the surface type of the collision data a ray found (-1 when the stage has none)
	var found := hit.get("collider") as Node
	return int(found.get_meta("type")) if found != null and found.has_meta("type") else -1


func sweep(from: PackedVector3Array, to: PackedVector3Array, radii: Array, mask: int) -> Array:
	# FUN_00499F70 and FUN_0049B130: the three spheres of the body, each swept from where it was in the last tick to where it is.
	# Returns what the first two met and what the last one met, the least deep first: {type, normal, depth, point}
	var met: Array = [[], []]
	touched.clear()
	for i in 3:
		var a := from[i]
		var b := to[i]
		sphere.radius = a.distance_to(b) * 0.5 + float(radii[i]) + 0.1
		_query.transform = Transform3D(Basis.IDENTITY, (a + b) * 0.5)
		_query.collision_mask = LAYER_SIDE | LAYER_CEILING | (LAYER_AIR_SIDE if mask & 1 else 0)
		_query.exclude = [body]
		for found in world.direct_space_state.intersect_shape(_query, 32):
			var other: Node3D = found["collider"]
			if other.has_meta("type"):
				var list: Array = met[1 if i == 2 else 0]
				var before := list.size()
				faces_of(_shape_of(other, int(found["shape"]))).meet(other.global_transform, a, b, float(radii[i]), int(other.get_meta("type")), list)
				if list.size() > before and not touched.has(other):
					touched.append(other)
	for list in met:
		list.sort_custom(func(one: Dictionary, two: Dictionary) -> bool: return one["depth"] < two["depth"])
	return met


static func press(met: Array, high: Array, low: Array, way: Vector3, limit: float, margin := 0.0) -> Dictionary:
	# FUN_004D4950 and FUN_004D42F0: the push out of what was met, of the types in the two lists: ceilings (type 11) up and down, the
	# others sideways. Faces that look nearly the same way are one wall and count as deep as the deepest. `ahead` when one of
	# them stands more against `way` than the cosine `limit`
	var walls: Array[Vector3] = []
	var depths: Array[float] = []
	var lifts: Array[float] = [0.0, 0.0]
	var ahead := false
	for i in 2:
		for touch in met[i]:
			var kind: int = touch["type"]
			if not (high if i == 0 else low).has(kind):
				continue
			var n: Vector3 = touch["normal"]
			if kind == 11:
				if absf(n.y) > 0.1:
					var side := 0 if n.y > 0.0 else 1
					lifts[side] = maxf(lifts[side], touch["depth"] + margin)
				continue
			if not PUSH_TYPES.has(kind):
				continue
			n.y = 0.0
			if n.length() <= 0.1:
				continue
			n = n.normalized()
			ahead = ahead or n.dot(way) < -limit
			var same := walls.find_custom(func(w: Vector3) -> bool: return w.dot(n) > 0.9397)
			if same < 0:
				walls.append(n)
				depths.append(touch["depth"])
			else:
				depths[same] = maxf(depths[same], touch["depth"])
	var move := Vector3.UP * (lifts[0] - lifts[1])
	for i in walls.size():
		move += walls[i] * (depths[i] + margin)
	return {"move": move, "count": walls.size(), "ahead": ahead}


static func first_of(met: Array, high: Array, low: Array) -> Dictionary:
	# FUN_004D8210: the first thing met that is of the types in the lists
	for i in 2:
		for touch in met[i]:
			if (high if i == 0 else low).has(touch["type"]):
				return touch
	return {}


static func _shape_of(other: Node3D, shape: int) -> CollisionShape3D:
	return (other as CollisionObject3D).shape_owner_get_owner((other as CollisionObject3D).shape_find_owner(shape)) as CollisionShape3D


static func faces_of(owner: CollisionShape3D) -> WallFaces:
	var solid := owner.shape as ConcavePolygonShape3D
	if not solid.has_meta("faces"):
		solid.set_meta("faces", WallFaces.new(solid.get_faces()))
	return solid.get_meta("faces")
