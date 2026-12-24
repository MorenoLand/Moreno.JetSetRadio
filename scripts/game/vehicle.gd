class_name Vehicle
extends RefCounted
# What a vehicle that drives does to the skater: it throws whoever its boxes touch (FUN_0049D750 with 8, code 5), and it sounds its horn
# when the skater gets in its way, with its lamps growing for a moment where it has some (FUN_00429C30).
const HEARS := 102.0
const AHEAD := 0x1B05                  # how wide the way ahead of it is
const FLARE := 0.25
const BRIGHT := 3.0
const REACH := 40.0                    # of the skater's body and a tick's way
const CLEAR_FROM := 3600.0             # nearer to the eye than this, squared, a car gets clear, and nearer than the other it is not drawn (FUN_00429860)
const UNSEEN := 625.0
const PASSES := 30.0                   # ticks before the end of its way that a train is heard once more, within 300 (FUN_00410D50)
const PASSES_NEAR := 90000.0

static var _sizes := {}                # type -> how big its lamps are: all of a type share them

var at: Vector3:
	get: return _now.origin
var anchor := Vector3.ZERO             # the middle of the box that was looked at last, and a tick ago
var anchor_was := Vector3.ZERO
var lamps: Array[Node3D] = []
var _boxes: Array[AABB] = []
var _now := Transform3D.IDENTITY
var _was := Transform3D.IDENTITY
var _kind := 0
var _far := 0.0
var _armed := true
var _flares := 0                       # 1 they grow, -1 they shrink


func _init(kind: int, touch: Array) -> void:
	_kind = kind
	for shape: Array in touch:
		var box := AABB(Vector3(shape[1][0], shape[1][1], shape[1][2]), Vector3.ZERO)
		for k in range(3, 24, 3):
			box = box.expand(Vector3(shape[1][k], shape[1][k + 1], shape[1][k + 2]))
		_boxes.append(box)
		_far = maxf(_far, maxf(box.position.length(), box.end.length()) + REACH)


## The lamps of a stage that has just been loaded are as they were made.
static func forget() -> void:
	_sizes.clear()


func moves(now: Transform3D, was: Transform3D) -> void:
	_now = now
	_was = was


func near(who: Vector3) -> bool:
	return not _boxes.is_empty() and _now.origin.distance_to(who) < _far


## Where a sphere touches it, or INF.
func meets(middle: Vector3, radius: float) -> Vector3:
	var inside := _now.affine_inverse() * middle
	for box in _boxes:
		var close := inside.clamp(box.position, box.end)
		if close.distance_to(inside) <= radius:
			anchor = _now * box.get_center()
			anchor_was = _was * box.get_center()
			return _now * close
	return Vector3.INF


## Whether it sounds its horn now: once for every time the skater comes close, when they are ahead. It does not while it still sounds.
func honks(who: Vector3, sounds: bool) -> bool:
	if sounds:
		return false
	var to := who - _now.origin
	if to.length() >= HEARS:
		_armed = true
		return false
	var way := Vector2(_now.basis.z.x, _now.basis.z.z)
	if not _armed or absf(way.angle_to(Vector2(to.x, to.z))) >= Skater.bams_rad(AHEAD) * 0.5:
		return false
	_armed = false
	if not lamps.is_empty():
		_flares = 1
	return true


## What the eye sees of a car that is close to it.
static func shows(node: Node3D, eye: Vector3) -> void:
	var off := node.global_position.distance_squared_to(eye)
	node.visible = off >= UNSEEN
	for mesh: Node in [node] + node.get_children():
		if mesh is MeshInstance3D:
			Fade.one(mesh, maxf((CLEAR_FROM - off) / (CLEAR_FROM - UNSEEN), 0.0))


## A tick of the lamps: the one that sounded its horn makes those of its type grow and shrink.
func flare() -> void:
	if _flares != 0:
		var size: float = _sizes.get(_kind, 1.0) + (FLARE if _flares > 0 else -FLARE)
		if size > BRIGHT or size < 1.0:
			_flares = -1 if _flares > 0 else 0
		_sizes[_kind] = clampf(size, 1.0, BRIGHT)
	for lamp in lamps:
		lamp.scale = Vector3.ONE * float(_sizes.get(_kind, 1.0))
