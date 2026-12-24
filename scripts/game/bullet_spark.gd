class_name BulletSpark
extends Node3D
# What a bullet throws up where it lands (FUN_0050CE20): it stands on the surface and plays once.
var _figure: Figure
var _frames: int
var _frame := -1


func setup(at: Vector3, normal: Vector3, made: Dictionary) -> void:
	position = at
	var flat := Vector2(normal.x, normal.z).length()
	basis = Basis(Vector3.UP, atan2(normal.x, normal.z)) * Basis(Vector3.RIGHT, PI * 0.5 - atan2(normal.y, flat))
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_frames = int(made["frames"])
	_figure = Figure.of(model, str(made["file"]), [_frames])


## False when it has played.
func tick() -> bool:
	_frame += 1
	if _frame < _frames:
		_figure.show(_figure.pose(0, _frame))
	return _frame < _frames
