class_name Thrown
extends Node3D
# A piece on its way from a hand to where it will lie (FUN_00536E40 and FUN_00536F90).
const RISES := 2.0
const FALLS := 0.2
const CLOSE := 3.0
const LONGEST := 150
const SPIN := Vector3(0x500, 0x800, 0x1000)

var landed := false
var to: Vector3
var number: int
var _way: Vector3
var _up := RISES
var _angles := Vector3.ZERO
var _ticks := 0


func setup(from: Vector3, there: Vector3, what: int) -> void:
	to = there
	number = what
	var model := Assets.model(Vandal.MODELS[what][0])
	for child in model.get_children():
		if child is MeshInstance3D and child.name != Vandal.MODELS[what][1]:
			model.remove_child(child)
			child.free()
	add_child(model)
	position = from
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var ticks := sqrt((to.y - from.y) * RISES * 5.0) + 10.0 if from.y < to.y else (from.y - to.y) * 0.5 + 20.0
	landed = flat.length() <= 0.0
	_way = flat / ticks


func tick() -> void:
	position += _way + Vector3.UP * _up
	_up = maxf(_up - FALLS, -RISES)
	_angles += SPIN
	basis = Basis.from_euler(_angles / 65536.0 * TAU, EULER_ORDER_ZYX)
	_ticks += 1
	landed = Vector2(position.x - to.x, position.z - to.z).length() < CLOSE or _ticks > LONGEST
