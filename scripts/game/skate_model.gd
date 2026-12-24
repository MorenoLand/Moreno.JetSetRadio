class_name SkateModel
extends Node3D
# One of the small models that move by themselves around a skater (tools/items.py): it goes round for as long as it is shown, or ends once.

const SHADED := ["dust", "hiss", "spray"]

var frame := 0.0
var last := 0
var rate := 1.0                         # frames a tick
var _figure: Figure


func _init(kind: String, file := "") -> void:
	top_level = true
	visible = false
	file = file if file else "models/skates/%s.glb" % kind
	last = int(Assets.json("skates")[kind]) - 1
	var model := Assets.model(file)
	add_child(model)
	# drawn the easy way a shape shows both its sides (FUN_0059B680)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false) if not kind in SHADED else []:
		for i in mesh.mesh.get_surface_count():
			(mesh.mesh.surface_get_material(i) as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	if last >= 0:
		_figure = Figure.of(model, file, [last + 1])


## Stands at a place, turned and as large as the basis says, and goes on by a frame. True when a motion that plays `once` is over.
func show_at(at: Vector3, turned: Basis, once := false) -> bool:
	visible = turned.determinant() != 0.0
	if visible:
		global_transform = Transform3D(turned, at)
	if _figure == null:
		return false
	_figure.show(_figure.pose(0, frame))
	# FUN_00489DF0
	frame += rate
	if once:
		return frame > last
	frame = 0.0 if frame > last else frame
	return false
