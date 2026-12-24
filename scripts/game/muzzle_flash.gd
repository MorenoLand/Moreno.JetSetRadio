class_name MuzzleFlash
extends Node3D
# The fire at the end of a gun (FUN_00509F20): it points the way the barrel does.
# the fire of each kind, the part that holds the gun, its end and a point farther back on it
const GUNS := {4: ["flash_shell", 9, Vector3(-0.2097, -6.7511, 0.9011), Vector3(-0.2097, -6.0, 0.9011)], 7: ["flash_heavy", 9, Vector3(-1.8623, -11.5911, 0.9183), Vector3(-1.5956, -10.4435, 0.9183)],
	8: ["flash_heavy", 9, Vector3(-1.253, -8.7755, 0.9236), Vector3(-1.0121, -7.6801, 0.9236)], 24: ["flash_heavy", 9, Vector3(-1.253, -8.7755, 0.9236), Vector3(-1.0121, -7.6801, 0.9236)],
	10: ["flash_heavy", 4, Vector3(-1.8623, -11.5911, 0.9183), Vector3(-1.5956, -10.4435, 0.9183)],
	30: ["flash_heavy", 4, Vector3(-1.8623, -11.5911, 0.9183), Vector3(-1.5956, -10.4435, 0.9183)],
	16: ["flash_shell", 9, Vector3(-2.1204, -13.2194, 1.2148), Vector3(-1.6458, 11.1784, 1.2148)],
	17: ["flash", 10, Vector3(-0.1463, -6.6444, 1.4832), Vector3(-0.1463, -6.0, 1.4832)], 26: ["flash", 9, Vector3(-0.1524, -7.2159, 0.83), Vector3(-0.1524, -6.0, 0.83)],
	27: ["flash_shell", 9, Vector3(-0.2097, -6.7511, 0.9011), Vector3(-0.2097, -6.0, 0.9011)], 28: ["flash_long", 9, Vector3(-1.8623, -11.5911, 0.9183), Vector3(-1.5956, -10.4435, 0.9183)],
	29: ["flash_long", 9, Vector3(-1.0662, -7.1673, 0.921), Vector3(-0.9681, -6.8705, 0.921)]}

var on := false
var _figure: Figure
var _frame := 0.0
var _last := 0
var _gun: Array
var _holder: Figure


## The fire of the gun of a kind, or none.
static func of(kind: int, holder: Figure) -> MuzzleFlash:
	if not GUNS.has(kind):
		return null
	var flash := MuzzleFlash.new()
	flash._setup(GUNS[kind], holder)
	return flash


func _setup(gun: Array, holder: Figure) -> void:
	_gun = gun
	_holder = holder
	var made: Dictionary = Assets.json("enemies")["effects"][gun[0]]
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_figure = Figure.of(model, str(made["file"]), [int(made["frames"])])
	_last = int(made["frames"]) - 1
	top_level = true
	visible = false


## The end of the gun, in the world.
func end() -> Vector3:
	var skeleton := _holder.skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(_gun[1]) * (_gun[2] as Vector3)


func start() -> void:
	on = true
	_frame = 0.0


## `goes` is whether it burns on: it stays as it is while the one who holds the gun does something else.
func tick(goes: bool) -> void:
	var skeleton := _holder.skeleton()
	visible = on and not FoeShape.gone(skeleton)
	if not on:
		return
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(_gun[1])
	var end: Vector3 = hand * (_gun[2] as Vector3)
	var along := end - hand * (_gun[3] as Vector3)
	global_transform = Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)) * Basis(Vector3.RIGHT, -atan2(along.y, Vector2(along.x, along.z).length())) * Basis(Vector3.BACK, PI), end)
	_figure.show(_figure.pose(0, _frame))
	if goes:
		_frame += 1.0
		on = _frame <= float(_last)
