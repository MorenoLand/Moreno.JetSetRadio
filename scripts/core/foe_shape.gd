class_name FoeShape
extends Node3D
# What the model of an enemy or of its vehicle has besides itself (tools/enemies.py): it gets clearer far ahead of the eye (FUN_005096F0),
# and a small closed body makes its shadow (FUN_00487C10). That body turns with the light, and its tip is put where the light goes.

const GROUP := "foe_shapes"
const TIP := Vector3(30.0, 10.0, 30.0)     # times the way of the light, as the eye sees it (0x8DD9B0)

var made: Dictionary
var also: Array[Node] = []                 # what goes clear with it
var limits: Array = []                     # [node, from, to]: drawn only while it is this far ahead of the eye
var _skeleton: Skeleton3D
var _corners: PackedVector3Array = []
var _clear := 0.0


## Puts one on a model that has any of it.
static func on(model: Node3D, file: String) -> void:
	var known: Dictionary = Assets.json("enemies").get("drawn", {}).get(file, {})
	if known:
		var shape := far(model, known)
		for corner: Array in known.get("corners", []):
			shape._corners.append(Vector3(corner[0], corner[1], corner[2]))
		shape.add_to_group(GROUP)


## One that only makes the model clearer.
static func far(model: Node3D, known: Dictionary) -> FoeShape:
	var shape := FoeShape.new()
	shape.made = known
	shape._skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	model.add_child(shape)
	return shape


## Whether the model that has these bones is so far that none of it is drawn.
static func gone(bones: Skeleton3D) -> bool:
	var above: Node = bones
	while above:
		for part in above.get_children():
			if part is FoeShape:
				return part._clear >= 1.0
		above = above.get_parent()
	return false


func casts() -> bool:
	return not _corners.is_empty() and is_visible_in_tree() and _clear < 1.0


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_visible_in_tree():
		return
	var ball: Array = made["ball"]
	var ahead := (_skeleton.global_transform * Vector3(ball[0], ball[1], ball[2]) - camera.global_position).dot(-camera.global_basis.z.normalized())
	for row: Array in limits:
		(row[0] as Node3D).visible = ahead > row[1] and ahead <= row[2]
	var clear := clampf((ahead - float(made["near"])) / (float(made["far"]) - float(made["near"])), 0.0, 1.0)
	if clear != _clear:
		_clear = clear
		for node: Node in [get_parent()] + also:
			Fade.all(node, clear)


## The corners of the faces of the body as it stands now, three a face.
func faces(way: Vector3, eye: Basis) -> PackedVector3Array:
	var stands := _skeleton.global_transform * _skeleton.get_bone_global_pose(int(made["bone"]))
	if made["turns"]:
		stands *= Transform3D(Basis(Vector3.UP, atan2(way.x, way.z) - atan2(_skeleton.global_basis.z.x, _skeleton.global_basis.z.z)))
	var there := stands * _corners
	there[int(made["tip"])] = stands.origin + eye * (eye.transposed() * way.normalized() * TIP)
	var out: PackedVector3Array = []
	for n in made["faces"]:
		out.append(there[int(n)])
	return out
