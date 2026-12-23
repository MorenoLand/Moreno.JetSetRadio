class_name SkaterAnimator
extends RefCounted
# Poses the skater from the motion table of the game (assets/motions.json), one step a tick.

const RATE_MAX := 2.0
const RATE_BURST := 1.3
const FADE := 1.0 / 6.0
const FAST := 2.314815
const MEDIUM := 1.851852
const SLOW := 0.925926
const CREEP := 0.462963
const ANIM_COAST := 13
const ANIM_COAST_SLOPE := 14
const ANIM_GRIND := 14
const ANIM_GESTURE := 17
const ANIM_MIRROR := 58
const ANIM_MIRROR_COAST := 61
const ANIM_MIRROR_GESTURE := 62
const ANIM_STAIRS_ALONG := 91
const ANIM_STAIRS := 92
const SLOPE_FULL := 6371
const CURVES := {
	1: [0.0, 0.184, 0.35, 0.5, 0.629, 0.741, 0.833, 0.905, 0.958, 0.99, 1.0],
	2: [0.0, 0.01, 0.027, 0.064, 0.121, 0.199, 0.301, 0.43, 0.588, 0.777, 1.0]}

var pace := 0.0
var lean := 0.0
var slope := 0
var off_downhill := 0
var burst := false
var rate_factor := 1.0
var trick := false
var weak := false
var motion := -1
var mirror := false
var frame := 0.0
var ended := false
var slot := -1
var turned := 0.0
var reversed := false
var progress := 0.0

var _table: Array = []
var _slots: Array = []
var _anims: Array = []
var _player: AnimationPlayer
var _skel: Skeleton3D
var _cache: Dictionary = {}
var _shown: Dictionary = {}
var _from: Dictionary = {}
var _fade := 1.0
var _boost := 0.0
var _burst := 0.0
var _slope_mix := 0.0
var _stage := 0
var _blend := 0.0
var _blend_from := 0.0
var _overlay := -1
var _overlay_ticks := 0
var _overlay_frame := 0.0
var _overlay_mix := 0.0
var _raw := -1
var _spray := -1                       # the motion of the arms over whatever else plays (+0x294, +0x2B8)
var _spray_frame := 0.0


func setup(model: Node3D) -> void:
	var data: Dictionary = Assets.json("motions")
	_table = data.get("motions", [])
	_slots = data.get("slots", [])
	_anims = data.get("anims", [])
	_player = Assets.player_of(model)
	_skel = _skeleton_in(model)
	if _player:
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func definition(id: int) -> Dictionary:
	if id < 0 or id >= _table.size():
		return {}
	return _table[id]["alternate_def"] if mirror else _table[id]["normal_def"]


func slot_of(anim: int) -> int:
	if anim < 0 or anim >= _anims.size():
		return -1
	var entry: Dictionary = _anims[anim]
	return int(entry["alternate"]) if weak and int(entry["alternate"]) >= 0 else int(entry["normal"])


func frames_of(id: int) -> int:
	return _frames(slot_of(int(definition(id).get("anim", -1))))


func overlay(anim: int, ticks: int) -> void:
	_overlay = anim
	_overlay_ticks = ticks
	_overlay_frame = 0.0


## The motion of a small spot (FUN_004CEFE0), which ends the one that was laid over (FUN_004EA190).
func spray(anim: int) -> void:
	_spray = anim
	_spray_frame = 0.0
	_overlay = -1
	_overlay_ticks = 0
	_overlay_mix = 0.0


func spraying() -> bool:
	return _spray >= 0


func play(id: int, turns := true) -> void:
	# FUN_004EB830: the change of motion. The pose on the bones is what the new one grows out of; the turn a clip has
	# given the figure goes into the heading, and flag 0x40 sends the skater the other way
	turned = 0.0
	reversed = false
	if id == motion:
		return
	var old := definition(motion)
	var next := definition(id)
	if next.is_empty():
		return
	var old_flags := int(old.get("flags", 0))
	var next_flags := int(next.get("flags", 0))
	var carried := (old_flags & 1) != 0 and id == 15
	var previous := motion
	_from = _shown
	if turns and (old_flags & 2) != 0 and not carried and int(next["kind"]) != 7:
		_take_turn(PI if mirror else 0.0)
	if (next_flags & 0x40) != 0:
		_take_turn(0.0)
		reversed = true
	if (previous == 6 and id == 7) or (previous == 7 and id == 6):
		_fade = 1.0
	else:
		_fade = 1.0 if _from.is_empty() else float(next["scale"])
		if not carried:
			frame = 0.0
		if id == 7:
			_boost = 1.0
		elif id == 6:
			_boost = 0.0
	_stage = 0
	ended = false
	if id == 4:
		_slope_mix = minf(absf(slope) / float(SLOPE_FULL), 1.0)
	if id != 17:
		mirror = _mirror_after(old_flags, next_flags)
	motion = id
	_raw = -1


func play_slot(id: int) -> void:
	if id != _raw and _frames(id) > 0:
		_raw = id
		frame = 0.0
		_from = {}
		_fade = 1.0


func tick() -> void:
	ended = false
	if _skel == null or (motion < 0 and _raw < 0):
		return
	var pose := _pose(_raw, floorf(_advance(_raw, 1.0, false))) if _raw >= 0 else _handler()
	if pose.is_empty():
		return
	if _fade < 1.0 and not _from.is_empty():
		pose = _mix(_from, pose, _fade)
		_fade += float(definition(motion)["scale"])
	_shown = _overlaid(pose)
	_apply(_shown)


func _handler() -> Dictionary:
	var def := definition(motion)
	var rate := float(def["rate"])
	match int(def["kind"]):
		0:
			return _looped(int(def["anim"]), rate)
		1:
			return _looped(ANIM_MIRROR_COAST, rate) if mirror else _coast(rate)
		2:
			var anim := ANIM_MIRROR_GESTURE if mirror else ANIM_GESTURE
			var pose := _still(anim)
			_advance(slot_of(anim), rate, false)
			return pose
		3, 4:
			return _skate(int(def["kind"]), rate)
		5:
			return _looped(ANIM_MIRROR_COAST if mirror else ANIM_GRIND, rate)
		6:
			return _sequence(def, rate)
		7:
			var pose := _still(int(def["anim"]))
			progress = frame / maxf(_frames(slot_of(int(def["anim"]))), 1.0)
			ended = _finish(slot_of(int(def["anim"])), rate)
			return pose
		8:
			return _stairs_down()
		9:
			var pose := _still(ANIM_STAIRS)
			_advance(slot_of(ANIM_STAIRS), _stair_rate(), false)
			return pose
	return {}


func _looped(anim: int, rate: float) -> Dictionary:
	_advance(slot_of(anim), rate, false)
	return _still(anim)


func _still(anim: int) -> Dictionary:
	slot = slot_of(anim)
	return _pose(slot, floorf(frame))


func _coast(rate: float) -> Dictionary:
	# FUN_004EA2C0: rolling, crouched the more the ground slopes
	_slope_mix = move_toward(_slope_mix, minf(absf(slope) / float(SLOPE_FULL), 1.0), 0.06)
	_advance(slot_of(ANIM_COAST), rate, false)
	slot = slot_of(ANIM_COAST)
	return _mix(_pose(slot, frame), _pose(slot_of(ANIM_COAST_SLOPE), frame), _slope_mix)


func _skate(kind: int, rate: float) -> Dictionary:
	# FUN_004EA780 and FUN_004EAC60: the plain layers and the boost layers, each leaning into the turn, and the way
	# between the two
	_burst = move_toward(_burst, 1.0 if burst else 0.0, FADE)
	slot = slot_of(0)
	var pose: Dictionary
	if mirror:
		slot = slot_of(ANIM_MIRROR)
		pose = _pose(slot, floorf(frame))
	else:
		var bands := [[0, 0, 0.0], [0, 1, (pace - CREEP) * 2.16], [1, 2, (pace - SLOW) * 1.08], [2, 3, (pace - MEDIUM) * 2.16], [3, 3, 0.0]]
		var band: Array = bands[0 if pace < CREEP else (1 if pace < SLOW else (2 if pace < MEDIUM else (3 if pace < FAST else 4)))]
		var stride := clampf((pace - SLOW) * 1.08, 0.0, 1.0)
		var side := 4 if lean < 0.0 else 6
		var plain := _mix(_layer(band[0]), _layer(band[1]), band[2])
		plain = _mix(plain, _mix(_layer(side), _layer(side + 1), stride), absf(lean))
		var push := (pace - SLOW) * 0.72 if pace >= SLOW and pace < FAST else 0.0
		var boost := _layer(3) if pace >= FAST else _mix(_layer(2), _layer(3), push)
		boost = _mix(boost, _layer(8), _burst)
		boost = _mix(boost, _pose(slot_of(side + 1), floorf(frame)), absf(lean))
		pose = _mix(plain, boost, _boost)
	_boost = move_toward(_boost, 1.0 if kind == 4 else 0.0, FADE)
	var step := (absf(lean) + 1.0) * rate if kind == 4 and absf(lean) >= 0.1 else rate * rate_factor
	_advance(slot_of(0), RATE_BURST if burst else (RATE_MAX if trick else minf(step, RATE_MAX)), false)
	return pose


func _layer(anim: int) -> Dictionary:
	return _pose(slot_of(anim), frame)


func _sequence(def: Dictionary, rate: float) -> Dictionary:
	# FUN_004EB3A0: a clip, and the clip that follows it, blended between where the first stopped and its first frame
	var first := int(def["anim"])
	var second := int(def["anim_b"])
	if _stage == 0:
		var pose := _still(first)
		progress = frame / maxf(_frames(slot_of(first)), 1.0)
		if int(_anims[first]["always"]) == 0:
			_advance(slot_of(first), rate, false)
		elif _finish(slot_of(first), rate):
			if second < 0:
				ended = true
			else:
				_blend_from = frame
				_blend = float(def["blend_step"])
				_stage = 1
				frame = 0.0
		return pose
	slot = slot_of(second)
	if _stage == 1:
		var pose := _mix(_pose(slot_of(first), _blend_from), _pose(slot, 0.0), _curve(int(def["blend_kind"]), _blend))
		_blend += float(def["blend_step"])
		if _blend >= 1.0:
			_stage = 2
		return pose
	var pose := _still(second)
	if int(_anims[second]["always"]) != 0:
		ended = _finish(slot, rate)
	else:
		_advance(slot, rate, false)
	return pose


func _stairs_down() -> Dictionary:
	# FUN_004EAF30: down the stairs, the figure of going along them mixed in as the heading leaves the fall line
	var weight := clampf(float(off_downhill - 0x4000) * 9.155832e-05, 0.0, 1.0)
	slot = slot_of(0)
	var pose := _pose(slot, floorf(frame))
	if off_downhill >= 0x6aaa:
		pose = _pose(slot_of(ANIM_STAIRS_ALONG), floorf(frame))
	elif off_downhill >= 0x4000:
		pose = _mix(_layer(0), _layer(ANIM_STAIRS_ALONG), weight)
	_advance(slot, _stair_rate(), false)
	return pose


func _stair_rate() -> float:
	return pace * 2.16 if pace >= CREEP else 1.0


func _overlaid(pose: Dictionary) -> Dictionary:
	# the end of FUN_004EB830: the arms of a small spot, then a second motion laid over the first for a number of ticks
	if _spray >= 0:
		var arms := slot_of(_spray)
		pose = _covered(pose, arms, _spray_frame)
		_spray_frame += 1.0
		_spray = _spray if _spray_frame <= float(_frames(arms) - 1) else -1
	_overlay_mix = minf(_overlay_mix + FADE, 1.0) if _overlay_ticks > 0 else maxf(_overlay_mix - FADE, 0.0)
	_overlay_ticks = maxi(_overlay_ticks - 1, 0)
	if _overlay_mix <= 0.0 or _overlay < 0:
		return pose
	var at := slot_of(_overlay)
	var last := _frames(at) - 1
	_overlay_frame += 1.0
	if _overlay_frame > float(last):
		_overlay_frame = float(last) if int(_anims[_overlay]["always"]) != 0 else 0.0
	return _mix(pose, _covered(pose, at, _overlay_frame), _overlay_mix)


func _covered(pose: Dictionary, at: int, when: float) -> Dictionary:
	var over := _pose(at, when)
	if over.is_empty():
		return pose
	var keys: Array = _slots[at].get("keys", [])
	var pos := (pose["pos"] as PackedVector3Array).duplicate()
	var rot: Array[Quaternion] = (pose["rot"] as Array[Quaternion]).duplicate()
	var scl := (pose["scl"] as PackedVector3Array).duplicate()
	for i in mini(rot.size(), keys.size()):
		pos[i] = over["pos"][i] if int(keys[i]) & 1 else pos[i]
		rot[i] = over["rot"][i] if int(keys[i]) & 2 else rot[i]
		scl[i] = over["scl"][i] if int(keys[i]) & 4 else scl[i]
	return {"pos": pos, "rot": rot, "scl": scl}


func _advance(at: int, rate: float, hold: bool) -> float:
	# FUN_00489DF0, which gives back what went past the end of a looped clip
	var count := float(_frames(at))
	frame += rate
	if count <= 0.0:
		frame = 0.0
	elif hold:
		frame = clampf(frame, 0.0, count - 1.0)
	else:
		frame = fposmod(frame, count)
	return frame


func _finish(at: int, rate: float) -> bool:
	var past := frame + rate > float(_frames(at) - 1)
	_advance(at, rate, true)
	return past


func _curve(kind: int, t: float) -> float:
	# FUN_005B08B0: a Bezier curve through eleven points
	if not CURVES.has(kind):
		return t
	var points: Array = CURVES[kind]
	var level := points.duplicate()
	for n in range(level.size() - 1, 0, -1):
		for i in n:
			level[i] = lerpf(level[i], level[i + 1], t)
	return level[0]


func _mirror_after(old_flags: int, next_flags: int) -> bool:
	var out := mirror
	if (old_flags & 8) != 0:
		out = true
	elif (old_flags & 0x20) != 0:
		out = false
	if (next_flags & 4) != 0:
		out = true
	elif (next_flags & 0x10) != 0:
		out = false
	return out


func _take_turn(kept: float) -> void:
	# the turn of the root goes into the heading; the figure of a mirrored motion keeps half a turn
	if _from.is_empty():
		return
	var rot: Array = (_from["rot"] as Array).duplicate()
	var ahead: Vector3 = (rot[0] as Quaternion) * Vector3(0.0, 0.0, 1.0)
	var yaw := atan2(ahead.x, ahead.z)
	turned = wrapf(turned + yaw + kept, -PI, PI)
	rot[0] = (Quaternion(Vector3.UP, kept - yaw) * (rot[0] as Quaternion)).normalized()
	_from = {"pos": _from["pos"], "rot": rot, "scl": _from["scl"]}


func _frames(at: int) -> int:
	return int(_slots[at].get("frames", 0)) if at >= 0 and at < _slots.size() else 0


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


func balls(hull: Array) -> Array:
	# the spheres of the skater where the bones are now: [middle, radius, bone]
	var out := []
	for ball in hull:
		var bone := mini(int(ball[0]), _skel.get_bone_count() - 1)
		var pose := _skel.global_transform * _skel.get_bone_global_pose(bone)
		out.append([pose * Vector3(ball[1], ball[2], ball[3]), float(ball[4]), pose.origin])
	return out
