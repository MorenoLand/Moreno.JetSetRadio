class_name Streak
extends MeshInstance3D
# The streak of light a line leaves behind (FUN_00494B10): the last ten places of the line, kept where they were ON THE SCREEN with
# their depth, so the mesh hangs on the camera. Once the line stops or leaves the picture its streak gets shorter from the front.
const PLACES := 10
const NEAR := 1.0
const FAR := 500.0
const LEAST := 3

var _camera: Camera3D
var _head: Array                       # the corners of the picture at the line, and at the end of the streak
var _tail: Array
var _line: Array = []
var _parts: Array[Dictionary] = []     # {places, most, age}, the first one is the one that grows, if there is any
var _grows := false
var _strip := ArrayMesh.new()


func _init(camera: Camera3D, picture: Texture2D, head: Array, tail: Array) -> void:
	_camera = camera
	_head = head
	_tail = tail
	mesh = _strip
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -FAR, Vector3.ONE * FAR * 2.0)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_texture = picture
	material_override = paint
	camera.add_child(self)


## Where the line is in this tick.
func put(from: Vector3, to: Vector3) -> void:
	_line = [from, to]


func tick() -> void:
	# FUN_00495D30
	var places := _line.map(func(at: Vector3) -> Vector3: return _camera.global_transform.affine_inverse() * at)
	_line = []
	if places and places.all(_in_picture):
		if not _grows:
			_parts.push_front({"places": [], "most": PLACES, "age": 0})
			_grows = true
		_parts[0]["places"].push_front(places)
		_parts[0]["places"].resize(mini(_parts[0]["places"].size(), PLACES))
	else:
		_grows = false
	for part: Dictionary in _parts.slice(int(_grows)):
		if part["most"] < LEAST:
			_parts.erase(part)
			continue
		part["most"] -= 1
		part["age"] += 1
		part["places"].resize(mini(part["places"].size(), part["most"]))
	_show()


func _in_picture(at: Vector3) -> bool:
	var size := _camera.get_viewport().get_visible_rect().size
	var high := tan(deg_to_rad(_camera.fov) * 0.5) * -at.z
	return -at.z > NEAR and -at.z < FAR and absf(at.y) <= high and absf(at.x) <= high * size.x / size.y


func _show() -> void:
	_strip.clear_surfaces()
	for part in _parts:
		if part["places"].size() < 2:
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var corners: PackedVector3Array = []
		var marks: PackedVector2Array = []
		for i in part["places"].size():
			for side in 2:
				corners.append(part["places"][i][side])
				marks.append(_head[side].lerp(_tail[side], float(i + part["age"]) / (PLACES - 1)))
		arrays[Mesh.ARRAY_VERTEX] = corners
		arrays[Mesh.ARRAY_TEX_UV] = marks
		_strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
