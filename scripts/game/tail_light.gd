class_name TailLight
extends RefCounted
# The streak of light a vehicle of the police pulls (FUN_004F8DE0, FUN_0052F4B0, FUN_00500910).
const HEAD := [Vector2(0.5, 0.0), Vector2(0.5, 1.0)]
const TAIL := [Vector2(0.0, 0.0), Vector2(0.0, 1.0)]

var over := false
var _streak: Streak
var _holder: Node3D
var _from: Callable                    # where the line is: a transform, for as long as the vehicle is whole
var _ends: Array
var _was: Array = []


func _init(camera: Camera3D, picture: Texture2D, holder: Node3D, ends: Array, from: Callable) -> void:
	_streak = Streak.new(camera, picture, HEAD, TAIL)
	_holder = holder
	_ends = ends
	_from = from


func tick() -> void:
	if not is_instance_valid(_holder) or _holder.is_queued_for_deletion() or not _holder.is_inside_tree():
		over = true
		_streak.queue_free()
		return
	var now: Variant = _from.call()
	if now is Transform3D:
		_was = _ends.map(func(at: Vector3) -> Vector3: return now * at)
	if _holder.is_visible_in_tree() and _was:
		_streak.put(_was[0], _was[1])
	_streak.tick()
