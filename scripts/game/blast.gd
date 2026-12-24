class_name Blast
extends Node3D
# What is left where one of the enemies blows up (FUN_0050D5A0 and FUN_0050DD30): fire, and a ring that goes first.
const RADIUS := 20.0
const HEARD := [6, 9]                  # the frames in which it sets off what lies beside it (FUN_0050DBD0)
const FELT := 21                       # the ticks it throws whoever is near
const ABOVE := 20.0                    # it looks for cars from this far above, at one of these places a tick (0x90D2C4)
const LOOKS: Array[Vector3] = [Vector3(0.0, 0.0, 5.0), Vector3(5.0, 0.0, 0.0), Vector3(0.0, 0.0, -5.0), Vector3(-5.0, 0.0, 0.0), Vector3(8.0, 0.0, 8.0), Vector3(8.0, 0.0, -8.0), Vector3(-8.0, 0.0, -8.0), Vector3(-8.0, 0.0, 8.0), Vector3.ZERO]
const BONE := 1                        # the part of the fire that is felt
const RING_FULL := 4.0                 # the frames the two are solid, and how fast they fade after
const RING_FADE := 0.1
const FIRE_FULL := 49.0
const FIRE_FADE := 1.0 / 30.0

var done := false
var _fire: Figure
var _ring: Figure
var _models: Array[Node3D] = []
var _frames: Array[int] = []
var _frame := -1
var _ticks := 0
var _clear := [0.0, 0.0]


func setup(at: Vector3, made: Dictionary) -> void:
	position = at
	rotation.y = randf() * TAU
	_fire = _part(made["blast"])
	_ring = _part(made["blast_ring"])


func tick() -> void:
	_frame += 1
	_ticks += 1
	if _frame >= _frames[0]:
		done = true
		return
	_fire.show(_fire.pose(0, _frame))
	_clear[0] += FIRE_FADE if _frame > FIRE_FULL else 0.0
	_models[1].visible = _frame < _frames[1]
	if _frame < _frames[1]:
		_ring.show(_ring.pose(0, _frame))
		_clear[1] += RING_FADE if _frame > RING_FULL else 0.0
	for i in 2:
		if _clear[i] > 0.0:
			Fade.all(_models[i], _clear[i])


func heard() -> bool:
	return not done and _frame >= HEARD[0] and _frame <= HEARD[1]


## The place it looks for a car at in this tick, or Vector3.INF.
func look() -> Vector3:
	return transform * LOOKS[_ticks - 1] if _ticks <= LOOKS.size() else Vector3.INF


## Where it is felt from, or Vector3.INF once it is not felt any more.
func middle() -> Vector3:
	if done or _frame < 0 or _ticks >= FELT:
		return Vector3.INF
	var skeleton := _fire.skeleton()
	return (skeleton.global_transform * skeleton.get_bone_global_pose(BONE)).origin


func _part(made: Dictionary) -> Figure:
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_models.append(model)
	_frames.append(int(made["frames"]))
	return Figure.of(model, str(made["file"]), [int(made["frames"])])
