class_name Spark
extends Node3D
# The current around a hand (FUN_0050CAA0): it grows, turns to the camera, and changes its picture every tick and its shape every eighth.
const GROWS := 0.2
const SHRINKS := 0.1
const NEAR := 50.0                     # how near the player has to be to feel it, and from where on it is not drawn
const SHOWN := 500.0
const MIDDLE := Vector3(0.0, 3.0, 0.0)
const RADIUS := 3.0

var lasts := -1                        # the ticks it stays, or for as long as the hand is there
var felt := true
var _shrinks := false
var _size := 0.0
var _picture: int
var _shape: int
var _shapes: Array[Node3D] = []
var _paints: Array[StandardMaterial3D] = []
var _pictures: Array = []


func setup(made: Dictionary) -> void:
	top_level = true
	_pictures = made["sparks"].map(func(file: String) -> Texture2D: return Assets.texture(file))
	for name: String in ["spark0", "spark1"]:
		var model := Assets.model(str(made[name]["file"]))
		add_child(model)
		_shapes.append(model)
		_paints.append_array(paints(model))
	_picture = randi() % _pictures.size()
	_shape = randi() % 2


## The materials of a model, made its own so that their pictures can change.
static func paints(model: Node3D) -> Array:
	var out: Array = []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var paint: Material = mesh.get_active_material(i).duplicate()
			mesh.set_surface_override_material(i, paint)
			if paint is StandardMaterial3D:
				out.append(paint)
	return out


func tick(at: Vector3, far: float, camera: Camera3D) -> void:
	if _shrinks:
		_size = maxf(_size - SHRINKS, 0.0)
	elif _size >= 1.0:
		lasts -= 1
		_shrinks = lasts == 0
	else:
		_size = minf(_size + GROWS, 1.0)
	_picture += 1
	if _picture >= _pictures.size():
		_picture = 0
		_shape = randi() % 2
	global_transform = Transform3D(camera.global_basis.orthonormalized().scaled(Vector3.ONE * maxf(_size, 0.001)), at)
	visible = far < SHOWN
	for i in 2:
		_shapes[i].visible = i == _shape
	for paint in _paints:
		paint.albedo_texture = _pictures[_picture]


func done() -> bool:
	return _shrinks and _size <= 0.0


func touches(balls: Array, far: float) -> bool:
	return felt and _size >= 1.0 and not _shrinks and far < NEAR and balls.any(func(ball: Dictionary) -> bool: return ball["now"].distance_to(global_position + MIDDLE) < RADIUS + float(ball["radius"]))
