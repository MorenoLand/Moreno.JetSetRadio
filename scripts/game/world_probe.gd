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
const LAYER_LOW := 1 << 25            # those the lowest sphere of a skater on the ground meets: kerbs are not among them
const LOW_TYPES := [1, 4, 18, 55, 56]  # DAT_00900304
const LAYER_RIDE := 1 << 24           # the walls of type 4, which can be ridden
const RAY_GROUND := 0x81              # the mask of the ground ray of the skater
const RAY_CAMERA := 3                 # and of the ray of the camera
const FLOOR_NORMAL := 0.34          # a surface is ground to stand on when its normal points up this much (about 70 degrees)
const WALL_NORMAL := 0.7            # and a wall when it leans less than this either way (about 45 degrees)
const PUSH_ROUNDS := 4
const MAX_CONTACTS := 24

var body: RID
var world: World3D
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
		return mask | LAYER_SIDE | (LAYER_RIDE if kind == 4 else 0) | (LAYER_LOW if kind in LOW_TYPES else 0)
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
	var hit := space.intersect_ray(query)
	if typed:
		return hit
	var guard := 0
	while not hit.is_empty() and (hit["normal"] as Vector3).y < FLOOR_NORMAL and guard < 6:
		# a wall seen through: carry on under it
		query.from = (hit["position"] as Vector3) + (to - from).normalized() * 0.05
		hit = space.intersect_ray(query)
		guard += 1
	return hit


func push_out(at: Vector3, heights: Array, radius: float, up: Vector3 = Vector3.UP, air: bool = false, low: bool = false) -> Dictionary:
	# FUN_004D4950 and FUN_004D42F0: the spheres are pushed out of what they overlap, by the depth and along the way
	# the surface faces: walls sideways, ceilings down. With the game's collision data the layers say which surface is
	# which (on the ground the spheres see the walls of mask 2, in the air the surfaces of type 10 as well). Without it
	# the normals tell: surfaces that face upward are the ground's business (the ray finds them). Returns the moved
	# position, the normals of the walls touched (sideways part) and whether a ceiling pushed down. `up` is the way up in
	# the frame of the skater (the ground tilts it)
	sphere.radius = radius
	var space := world.direct_space_state
	_query.exclude = [body]
	var wall_mask := 0xFFFFFFFF
	if typed:
		wall_mask = LAYER_LOW if low else (LAYER_SIDE | LAYER_AIR_SIDE) if air else LAYER_SIDE
	var pos := at
	var walls: Array[Vector3] = []
	var ceiling := false
	for _pass in PUSH_ROUNDS:
		var moved := false
		for h in heights:
			_query.transform = Transform3D(Basis.IDENTITY, pos + up * float(h))
			_query.collision_mask = wall_mask
			var best := _deepest(space.collide_shape(_query, MAX_CONTACTS))
			if best != Vector3.ZERO:
				var depth := best.length()
				var n := best / depth
				if not typed and n.y > WALL_NORMAL:
					pass
				elif not typed and n.y < -WALL_NORMAL:
					ceiling = true
					pos += Vector3(0.0, best.y, 0.0)
					moved = true
				else:
					var flat := Vector3(n.x, 0.0, n.z)
					if flat.length() > 0.001:
						_note_wall(walls, flat.normalized())
					pos += Vector3(best.x, 0.0, best.z)
					moved = true
			if typed:
				_query.collision_mask = LAYER_CEILING
				best = _deepest(space.collide_shape(_query, MAX_CONTACTS))
				if best != Vector3.ZERO:
					ceiling = true
					pos += Vector3(0.0, best.y, 0.0)
					moved = true
		if not moved:
			break
	return {"pos": pos, "walls": walls, "ceiling": ceiling}


func contact(at: Vector3, heights: Array, radius: float, layer: int) -> Vector3:
	# the sideways normal of the deepest overlap of the spheres with the surfaces of a layer, or zero
	sphere.radius = radius
	var space := world.direct_space_state
	_query.exclude = [body]
	_query.collision_mask = layer
	var found := Vector3.ZERO
	var most := 0.0
	for h in heights:
		_query.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, float(h), 0.0))
		var push := _deepest(space.collide_shape(_query, MAX_CONTACTS))
		if push.length() > most:
			most = push.length()
			found = Vector3(push.x, 0.0, push.z)
	return found.normalized() if found.length() > 0.001 else Vector3.ZERO


func _deepest(contacts: PackedVector3Array) -> Vector3:
	# the push of the deepest of the overlaps: the point of the surface less the point of the sphere
	var best := Vector3.ZERO
	var best_depth := 0.001
	var i := 0
	while i + 1 < contacts.size():
		var push: Vector3 = contacts[i + 1] - contacts[i]
		i += 2
		var depth := push.length()
		if depth > best_depth:
			best = push
			best_depth = depth
	return best


func _note_wall(walls: Array[Vector3], n: Vector3) -> void:
	# FUN_004D42F0 keeps the normals that differ: a second one within 20 degrees of one it has is the same wall
	for w in walls:
		if w.dot(n) > 0.9397:
			return
	walls.append(n)
