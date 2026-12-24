class_name Figure
extends RefCounted
# The motions of a model as poses of its bones, one a frame.

static var _known := {}

var _player: AnimationPlayer
var _skel: Skeleton3D
var _cache: Dictionary = {}
var _counts: Array = []
var shown: Dictionary = {}


func bind(model: Node3D) -> void:
	_player = Assets.player_of(model)
	_skel = _skeleton_in(model)
	if _player:
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## The figure of a model that many are made of: its poses are read once.
static func of(model: Node3D, file: String, frames: Array) -> Figure:
	var figure := Figure.new()
	figure.bind(model)
	if not _known.has(file):
		_known[file] = figure.sample(frames)
	figure.use(_known[file])
	return figure


func skeleton() -> Skeleton3D:
	return _skel


## The poses of every motion, for a model whose motions are all short; `use` gives them to another one of its kind.
func sample(frames: Array) -> Dictionary:
	_counts = frames
	for at in frames.size():
		_sampled(at)
	return _cache


func use(poses: Dictionary) -> void:
	_cache = poses


func pose(at: int, when: float) -> Dictionary:
	return _pose(at, when)


func mix(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	return _mix(a, b, weight)


## The parts of `b` that are listed, over `a`.
func over(a: Dictionary, b: Dictionary, parts: Array) -> Dictionary:
	var out := a.duplicate(true)
	for part in parts:
		for channel in out:
			out[channel][int(part)] = b[channel][int(part)]
	return out


func show(pose_shown: Dictionary) -> void:
	shown = pose_shown
	_apply(pose_shown)


func _frames(at: int) -> int:
	return int(_counts[at]) if at >= 0 and at < _counts.size() else 0


func _pose(at: int, when: float) -> Dictionary:
	# a clip at a frame: whole frames are taken as they are, between two the pose is between them
	var poses := _sampled(at)
	if poses.is_empty():
		return {}
	var first := clampi(int(when), 0, poses.size() - 1)
	var part := when - floorf(when)
	return poses[first] if part < 0.0001 else _mix(poses[first], poses[(first + 1) % poses.size()], part)


func _sampled(at: int) -> Array:
	if _cache.has(at):
		return _cache[at]
	var name := "m%03d" % at
	var poses: Array = []
	if _player and _skel and _player.has_animation(name) and _frames(at) > 0:
		var clip := _player.get_animation(name)
		clip.loop_mode = Animation.LOOP_NONE
		_skel.reset_bone_poses()
		_player.play(name, 0.0)
		for i in _frames(at):
			_player.seek(float(i) / 30.0, true)
			poses.append(_read())
		_player.stop()
	_cache[at] = poses
	return poses


func _read() -> Dictionary:
	var pos := PackedVector3Array()
	var rot: Array[Quaternion] = []
	var scl := PackedVector3Array()
	for i in _skel.get_bone_count():
		pos.append(_skel.get_bone_pose_position(i))
		rot.append(_skel.get_bone_pose_rotation(i))
		scl.append(_skel.get_bone_pose_scale(i))
	return {"pos": pos, "rot": rot, "scl": scl}


func _apply(pose: Dictionary) -> void:
	for i in mini(_skel.get_bone_count(), pose["pos"].size()):
		_skel.set_bone_pose_position(i, pose["pos"][i])
		_skel.set_bone_pose_rotation(i, pose["rot"][i])
		_skel.set_bone_pose_scale(i, pose["scl"][i])


func _mix(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	if a.is_empty() or weight >= 1.0:
		return b
	if b.is_empty() or weight <= 0.0:
		return a
	var pos := PackedVector3Array()
	var rot: Array[Quaternion] = []
	var scl := PackedVector3Array()
	for i in mini(a["pos"].size(), b["pos"].size()):
		pos.append((a["pos"][i] as Vector3).lerp(b["pos"][i], weight))
		rot.append((a["rot"][i] as Quaternion).slerp(b["rot"][i], weight))
		scl.append((a["scl"][i] as Vector3).lerp(b["scl"][i], weight))
	return {"pos": pos, "rot": rot, "scl": scl}


func _skeleton_in(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _skeleton_in(child)
		if found:
			return found
	return null
