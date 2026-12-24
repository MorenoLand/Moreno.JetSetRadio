class_name GlbWriter
extends RefCounted
# Puts a model together as a binary glTF file, the kind tools/glb.py writes.

const REAL := 5126
const POINTS := 34962
const NUMBERS := 34963

var materials := []
var pictures := {}                     # for each picture by its key its number
var _data := PackedByteArray()
var _views := []
var _accessors := []
var _images := []
var _textures := []
var _meshes := []
var _nodes := []
var _animations := []
var _skins := []
var _children := {}
var _known := {}


func _view(bytes: PackedByteArray, target := 0) -> int:
	var view := {"buffer": 0, "byteOffset": _data.size(), "byteLength": bytes.size()}
	if target:
		view["target"] = target
	_data.append_array(bytes)
	_data.resize(_data.size() + 3 & ~3)
	_views.append(view)
	return _views.size() - 1


func _accessor(view: int, component: int, count: int, kind: String, more := {}) -> int:
	_accessors.append({"bufferView": view, "componentType": component, "count": count, "type": kind}.merged(more))
	return _accessors.size() - 1


static func _flat(rows: Array) -> PackedByteArray:
	var out := PackedFloat32Array()
	for row: Array in rows:
		out.append_array(row)
	return out.to_byte_array()


## The number of a picture. A held one shows its last row past the edge, any other one starts again.
func picture(key: Variant, image: Image, held := false) -> int:
	if not pictures.has(key):
		_images.append({"bufferView": _view(image.save_png_to_buffer()), "mimeType": "image/png"})
		_textures.append({"source": _images.size() - 1, "sampler": int(held)})
		pictures[key] = _textures.size() - 1
	return pictures[key]


func material(texture: int, both_sides: bool, mask: bool, blend := false, unlit := true, name := "") -> int:
	var key := [texture, both_sides, mask, blend, unlit, name]
	if not _known.has(key):
		var look := {"baseColorFactor": [1.0, 1.0, 1.0, 1.0], "metallicFactor": 0.0, "roughnessFactor": 1.0}
		var made := {"pbrMetallicRoughness": look, "doubleSided": both_sides}
		if name:
			made["name"] = name
		if unlit:
			made["extensions"] = {"KHR_materials_unlit": {}}
		if texture >= 0:
			look["baseColorTexture"] = {"index": texture}
		if blend:
			made["alphaMode"] = "BLEND"
		elif mask:
			made.merge({"alphaMode": "MASK", "alphaCutoff": 0.5})
		materials.append(made)
		_known[key] = materials.size() - 1
	return _known[key]


## A mesh of parts with places, sheet and material and what else there is of normals, colours and joints; three corners after the other are
## a triangle, or the three that "numbers" says.
func mesh(name: String, parts: Array) -> int:
	var out := []
	for part: Dictionary in parts:
		var places: Array = part["places"]
		var count := places.size()
		var low: Array = places[0].duplicate()
		var high: Array = places[0].duplicate()
		for place: Array in places:
			for i in 3:
				low[i] = minf(low[i], place[i])
				high[i] = maxf(high[i], place[i])
		var made := {"POSITION": _accessor(_view(_flat(places), POINTS), REAL, count, "VEC3", {"min": low, "max": high})}
		made["TEXCOORD_0"] = _accessor(_view(_flat(part["sheet"]), POINTS), REAL, count, "VEC2")
		if part.get("normals") != null:
			made["NORMAL"] = _accessor(_view(_flat(part["normals"]), POINTS), REAL, count, "VEC3")
		if part.has("colours"):
			made["COLOR_0"] = _accessor(_view(part["colours"].to_byte_array(), POINTS), 5121, count, "VEC4", {"normalized": true})
		# every corner follows one joint; the strips between two parts then stretch with the motion
		if part.has("joints"):
			var joints := PackedByteArray()
			var weights := PackedFloat32Array()
			joints.resize(8 * count)
			weights.resize(4 * count)
			for i in count:
				joints.encode_u16(8 * i, part["joints"][i])
				weights[4 * i] = 1.0
			made["JOINTS_0"] = _accessor(_view(joints, POINTS), 5123, count, "VEC4")
			made["WEIGHTS_0"] = _accessor(_view(weights.to_byte_array(), POINTS), REAL, count, "VEC4")
		var numbers: PackedInt32Array = part.get("numbers", PackedInt32Array(range(count)))
		out.append({"attributes": made, "indices": _accessor(_view(numbers.to_byte_array(), NUMBERS), 5125, numbers.size(), "SCALAR"), "material": part["material"], "mode": 4})
	_meshes.append({"name": name, "primitives": out})
	return _meshes.size() - 1


## A skin over nodes; a matrix of three rows for each.
func skin(joints: Array, inverses: Array) -> int:
	var rows := []
	for m: Array in inverses:
		rows.append([m[0], m[4], m[8], 0.0, m[1], m[5], m[9], 0.0, m[2], m[6], m[10], 0.0, m[3], m[7], m[11], 1.0])
	_skins.append({"joints": joints, "inverseBindMatrices": _accessor(_view(_flat(rows)), REAL, joints.size(), "MAT4")})
	return _skins.size() - 1


func node(name: String, more: Dictionary, parent := -1) -> int:
	_nodes.append({"name": name}.merged(more))
	var number := _nodes.size() - 1
	if parent >= 0:
		if not _nodes[parent].has("children"):
			_nodes[parent]["children"] = []
		_nodes[parent]["children"].append(number)
		_children[number] = true
	return number


## Channels are [node, "translation", "rotation" or "scale", a value a frame]; a single value holds for the whole animation.
func animation(name: String, channels: Array, rate: float) -> void:
	var frames := 0
	for channel: Array in channels:
		frames = maxi(frames, channel[2].size())
	var last := (frames - 1) / rate
	var times := PackedFloat32Array(range(frames).map(func(f: int) -> float: return f / rate))
	var time := _accessor(_view(times.to_byte_array()), REAL, frames, "SCALAR", {"min": [0.0], "max": [last]})
	var hold := -1
	var samplers := []
	var targets := []
	for channel: Array in channels:
		var values: Array = channel[2]
		var held := values.size() == 1 and frames > 1
		if held:
			values = [values[0], values[0]]
		var made := _accessor(_view(_flat(values)), REAL, values.size(), "VEC4" if channel[1] == "rotation" else "VEC3")
		if held and hold < 0:
			hold = _accessor(_view(PackedFloat32Array([0.0, last]).to_byte_array()), REAL, 2, "SCALAR", {"min": [0.0], "max": [last]})
		samplers.append({"input": hold if held else time, "output": made, "interpolation": "LINEAR"})
		targets.append({"sampler": samplers.size() - 1, "target": {"node": channel[0], "path": channel[1]}})
	_animations.append({"name": name, "samplers": samplers, "channels": targets})


func bytes() -> PackedByteArray:
	var doc := {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": range(_nodes.size()).filter(func(i: int) -> bool: return not _children.has(i))}],
		"nodes": _nodes, "samplers": [10497, 33071].map(func(wrap: int) -> Dictionary: return {"magFilter": 9729, "minFilter": 9987, "wrapS": wrap, "wrapT": wrap})}
	for list: Array in [["meshes", _meshes], ["materials", materials], ["bufferViews", _views], ["accessors", _accessors], ["animations", _animations], ["skins", _skins], ["images", _images], ["textures", _textures]]:
		if list[1]:
			doc[list[0]] = list[1]
	if not _data.is_empty():
		doc["buffers"] = [{"byteLength": _data.size()}]
	if materials.any(func(made: Dictionary) -> bool: return made.has("extensions")):
		doc["extensionsUsed"] = ["KHR_materials_unlit"]
	var text := JSON.stringify(doc, "", false, true).to_utf8_buffer()
	while text.size() % 4:
		text.append(0x20)
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u32(0, 0x46546C67)
	out.encode_u32(4, 2)
	out.encode_u32(8, 28 + text.size() + _data.size())
	out.encode_u32(12, text.size())
	out.encode_u32(16, 0x4E4F534A)
	out.append_array(text)
	var head := PackedByteArray()
	head.resize(8)
	head.encode_u32(0, _data.size())
	head.encode_u32(4, 0x004E4942)
	out.append_array(head)
	out.append_array(_data)
	return out
