class_name ChaseCamera
extends RefCounted
# The camera that follows a skater (FUN_004D27D0). Every skater has one, seen or not: the stick is read against the way it looks.
const NEAR := 30.0                     # it is kept at least this far from the skater (DAT_00618DF8)
const FAR := 43.0                      # and at most this far (DAT_0061D0E0), which is also how far ahead of it the point looked at is
const HEIGHT := 18.0                   # the eye is this far above the ground the skater last stood on (DAT_0061A280)
const LOOK := 14.0                     # and the point looked at this far above it (DAT_0061D0CC)
const CHEST := 10.0                    # the point it keeps in view from, up the figure as it is drawn (FUN_004D6010, DAT_00619524, +0x854 of the player)
const CLEAR := 4.0                     # the distance it stands off a wall that is in the way (DAT_006194F0)
const RISE := 2.0                      # on a slope with a drop ahead it goes up this much a tick (DAT_00618D9C)
const RISEN := 30.0                    # and at most this far (DAT_00618DF8)
const SLOPES := [5, 13, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45]   # DAT_00900390
const STICK := 5.0 / 255.0 / Skater.TICK   # what a unit of the right stick turns the eye by in a tick (FUN_005856C0, DAT_007DC378)
const HIGHEST := 1.0                   # the angle between straight up and the way it looks stays between these (DAT_00618D8C, DAT_00618D9C)
const LOWEST := 2.0
const HELD := 0.05                     # and what is left of the way back to its height while the stick is held (DAT_0061D0C0)
const SMOOTH := 0.3                    # the picture moves this much of the way to the wanted view a tick (DAT_006196D4)

var yaw := 0.0
var eye := Vector3.ZERO                # +0x88: where the camera wants its eye
var look := Vector3.ZERO               # +0xA0: the point it wants to look at
var eye_shown := Vector3.ZERO          # +0x7C: where they are on the screen
var look_shown := Vector3.ZERO         # +0x94
var radius := 0.0                      # +0xBC: how far the eye was from the point looked at when the last tick ended
var lift := 0.0                        # +0xD0: how far it is up for the view down a slope
var _rising := false                   # +0x23C: nothing was in the way of the view down ahead of the skater when the last tick ended
var roll := 0                          # +0xC8: turned about the way it looks, 1/65536 of a turn
var _skater: Skater
var _sight: Callable                   # what is in the way from one point to another: {position, normal} or {}


func _init(skater: Skater, sight: Callable) -> void:
	_skater = skater
	_sight = sight


func snap() -> void:
	# FUN_004D01F0: the camera put 30 behind the skater and 18 up, looking at the point 14 above it. The spray button asks for it
	# at any time (FUN_004CE390, +0x84)
	var p := _skater.global_position
	var ahead := Vector3(sin(_skater.heading), 0.0, cos(_skater.heading))
	eye = p - ahead * NEAR + Vector3.UP * HEIGHT
	look = p + Vector3.UP * LOOK
	eye_shown = eye
	look_shown = look
	radius = NEAR
	lift = 0.0
	_rising = false
	yaw = _skater.heading


func hand_over(from: Vector3) -> void:
	# the end of FUN_004D2510: a camera motion leaves its eye here
	eye = from
	eye_shown = from
	look = _skater.global_position + Vector3.UP * LOOK
	look_shown = look


func _mode() -> int:
	# +0x80 of the player code picks the camera: 0 the leash, 4 on a rail (3 on a wall, 5 and 6 after the launches)
	match _skater.mode:
		Skater.MODE_GRIND:
			return 4
		Skater.MODE_WALL:
			return 3
	if _skater.launch_camera > 0:
		return _skater.launch_camera
	return 0


func _orbit(mode: int) -> int:
	# FUN_004D02F0, FUN_004D05C0, FUN_004D0850 and FUN_004D0B00: the camera of a skater on a rail or a wall, or in the air after
	# a launch. A point is worked out on the player's frame (30 behind and 20 or 25 up on a wall or the way the skater is
	# going, 10 and 30 about the ground under the skater after a quarter pipe), the eye goes round the point looked at
	# by 60 of 65536 a tick towards the angle it is at, its distance changes by 0.463 and its height by 1.85. Returns what
	# the picture is turned to (a wall turns it a quarter)
	var p := _skater.global_position
	var up := 25.0
	var back := 25.0
	var around := _skater.heading
	var focus := p + _skater.tilt * Vector3(0.0, LOOK, 0.0)
	var wanted: Vector3
	var roll_to := 0
	match mode:
		3:
			up = 20.0
			wanted = p + _skater.tilt * (-Vector3(sin(around), 0.0, cos(around)) * back + Vector3.UP * up)
			roll_to = 0x4000 if _skater.wall_side else -0x4000
		5:
			up = 10.0
			back = 30.0
			focus = p + _skater.basis.y * CHEST
			var base := Vector3(p.x, _skater.ground_y, p.z)
			wanted = base + (-Vector3(sin(Skater.bams_rad(_skater.cam_angle)), 0.0, cos(Skater.bams_rad(_skater.cam_angle))) * back + Vector3.UP * up)
		_:
			wanted = p + _skater.tilt * (-Vector3(sin(around), 0.0, cos(around)) * back + Vector3.UP * up)
	var here := Vector2(eye.x - focus.x, eye.z - focus.z)
	var there := Vector2(wanted.x - focus.x, wanted.z - focus.z)
	var angle := Skater.rotate_bams(Skater.angle_bams(atan2(here.x, here.y)), Skater.angle_bams(atan2(there.x, there.y)), 60)
	var distance := move_toward(radius, there.length(), 0.462963)
	look = focus
	eye.x = focus.x + sin(Skater.bams_rad(angle)) * distance
	eye.z = focus.z + cos(Skater.bams_rad(angle)) * distance
	eye.y = move_toward(eye.y, wanted.y, 1.85185)
	yaw = atan2(-(eye.x - focus.x), -(eye.z - focus.z))
	return roll_to


func _turned(from: Vector3, stick: Vector2) -> Vector3:
	# FUN_005856C0: the eye goes round the point looked at and stays as far from it as it is
	var way := look - from
	var far := way.length()
	if far == 0.0:
		return from
	var around := atan2(way.z, way.x) + stick.x * STICK
	var down := clampf(acos(clampf(way.y / far, -1.0, 1.0)) + stick.y * STICK, HIGHEST, LOWEST)
	return look - Vector3(cos(around) * sin(down), cos(down), sin(around) * sin(down)) * far


## `stick` is the right one, -128 to 127 each way, right and down.
func tick(stick := Vector2.ZERO) -> void:
	# FUN_004D1680 and FUN_004CFDF0 (the camera of free skating). The picture is the eye and the point looked at, each a third of the way a
	# tick to where the camera wants them. The camera wants the eye on the line it already has to the skater, not nearer than 30 nor further
	# than 43, 18 above the ground the skater last stood on (it does not follow a jump up), and the point looked at 43 along that line from
	# it, 14 above the ground, or at the skater when that is higher
	var p := _skater.global_position
	eye += _skater.moved_on
	look += _skater.moved_on
	eye_shown += _skater.moved_on
	look_shown += _skater.moved_on
	if p.y == _skater.ground_y:
		var up := _rising and _skater.mode != Skater.MODE_GRIND and SLOPES.has(_skater._surface)
		lift = minf(lift + RISE, RISEN) if up else maxf(lift - RISE, 0.0)
	look_shown += (look - look_shown) * SMOOTH
	eye_shown += (eye - eye_shown) * SMOOTH
	var chest := p + _skater.basis.y * CHEST
	var blocked: Dictionary = _sight.call(chest, eye)
	if not blocked.is_empty():
		# FUN_004CF910 and FUN_004D0DF0: something between the skater and the camera, which stands in front of it
		eye_shown = (blocked["position"] as Vector3) + (blocked["normal"] as Vector3) * CLEAR
		look_shown = chest
	var mode := _mode()
	var roll_to := 0
	if mode == 0:
		var was := eye
		var base := minf(_skater.ground_y, p.y)
		var flat := Vector2(eye.x - p.x, eye.z - p.z)
		var length := flat.length()
		var dir := flat / length if length > 0.001 else Vector2(-sin(yaw), -cos(yaw))
		var dist := clampf(length, NEAR, FAR)
		var lean := _skater.normal.y if _skater.mode != Skater.MODE_AIR else 1.0
		eye.x = p.x + dir.x * dist
		eye.z = p.z + dir.y * dist
		eye.y = base + HEIGHT * lean + lift
		look.x = p.x + dir.x * (dist - FAR)
		look.z = p.z + dir.y * (dist - FAR)
		look.y = base + maxf(LOOK, p.y - _skater.ground_y) * lean
		yaw = atan2(-dir.x, -dir.y)
		if stick != Vector2.ZERO:
			eye = _turned(was, stick) + (eye - was) * Vector3(1.0, HELD, 1.0)
	else:
		roll_to = _orbit(mode)
	radius = Vector2(eye.x - look.x, eye.z - look.z).length()
	# FUN_004CF990
	var ahead := Vector3(chest.x - eye.x, 0.0, chest.z - eye.z).normalized() * 30.0
	_rising = _sight.call(chest, p + ahead + Vector3.DOWN * 5.0).is_empty()
	roll = Skater.rotate_bams(roll, roll_to, 0xB6)
