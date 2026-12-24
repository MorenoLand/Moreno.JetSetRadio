class_name LetterModel
extends Object
# The letters of a graffiti (tools/letters.py): five shapes that share their strips, blended by where the stick stands (FUN_00475CC0,
# FUN_004A5F70).
const FILE := "ui/letters.bin"
const SHAPES := 5
const PLAIN := 0
const LEFT := 1
const UP := 2
const RIGHT := 3
const DOWN := 4
const POINT := 12                       # bytes of a corner in one shape
const SPOT := 8                         # and of its place on the picture
static var _data := PackedByteArray()


static func letter(name: String) -> Dictionary:
	return Assets.json("screens")["graffiti"]["letters"].get(name, {})


## How much of every shape: `to` is up to one long, y down.
static func shares(to: Vector2) -> PackedFloat32Array:
	var all := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0])
	var far := minf(to.length(), 1.0)
	if far > 0.0:
		var whole := absf(to.x) + absf(to.y)
		all[PLAIN] = 1.0 - far
		all[LEFT if to.x < 0.0 else RIGHT] = absf(to.x) / whole * far
		all[UP if to.y < 0.0 else DOWN] = absf(to.y) / whole * far
	return all


static func radius(name: String, shares_of: PackedFloat32Array) -> float:
	var radii: Array = letter(name).get("radii", [0.0, 0.0, 0.0, 0.0, 0.0])
	var sum := 0.0
	for i in SHAPES:
		sum += radii[i] * shares_of[i]
	return sum


## Fills the mesh with the letter in this shape; its surfaces are the parts in their order.
static func build(mesh: ArrayMesh, parts: Array, shares_of: PackedFloat32Array) -> void:
	if _data.is_empty():
		_data = FileAccess.get_file_as_bytes(MadeModels.path(FILE))
	mesh.clear_surfaces()
	for part: Dictionary in parts:
		var corners := int(part["corners"])
		var from := int(part["at"])
		var shapes := SHAPES if shares_of.size() == SHAPES else 1
		var place := Vector3(part["place"][0], part["place"][1], part["place"][2])
		var points := PackedVector3Array()
		points.resize(corners)
		points.fill(place)
		for shape in shapes:
			var share := shares_of[shape]
			if share == 0.0:
				continue
			var values := _data.slice(from + shape * corners * POINT, from + (shape + 1) * corners * POINT).to_float32_array()
			for i in corners:
				points[i] += Vector3(values[i * 3], values[i * 3 + 1], values[i * 3 + 2]) * share
		from += shapes * corners * POINT
		var spots := _data.slice(from, from + corners * SPOT).to_float32_array()
		var uvs := PackedVector2Array()
		uvs.resize(corners)
		for i in corners:
			uvs[i] = Vector2(spots[i * 2], spots[i * 2 + 1])
		from += corners * SPOT
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = _data.slice(from, from + int(part["triangles"]) * 12).to_int32_array()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
