class_name Rider
extends Interceptor
# Somebody on a motorcycle (FUN_00501F50): rides a route the way the agents' car does, leans into the bends, slides, brakes, and is thrown off
# where the route ends in a fall, against a wall or another vehicle.
enum {RESTS, READY, FALLS, HITS_WALL, SPINS_LEFT, SPINS_RIGHT, BRAKES_RIGHT, BRAKES_LEFT, FROM_LEFT, FROM_RIGHT, RIDES, SLIDES_LEFT, SLIDES_RIGHT, FLIES, SHAKES, SHAKEN, LANDS}
const MOTIONS := {0: 8, 1: 8, 2: 0, 3: 1, 4: 2, 5: 3, 6: 4, 7: 5, 8: 6, 9: 7, 10: 8, 11: 10, 12: 11, 13: 12, 14: 13, 15: 14, 16: 15}
const TURNS := 9                       # the motion of the wheels
const THROWS := {2: 32, 3: 27, 4: 16, 5: 16, 6: 14, 7: 14}      # the frame in which the headlight is out
# how far it turns in a slide and the frame that is held (FUN_005021C0)
const BENDS := {1: [0x2000, 7], 2: [-0x2000, 7], 3: [0x3000, 10], 4: [-0x3000, 10], 5: [0x4000, 13], 6: [-0x4000, 13], 7: [0x6000, 19], 8: [-0x6000, 19], 9: [0x6000, 19], 10: [-0x6000, 19]}
const KNOCKS := {2: [1.0, 21.0, 32.0], 3: [15.0, 27.0, 37.0], 4: [1.0, 16.0, 22.0], 5: [1.0, 16.0, 22.0], 6: [14.0], 7: [14.0]}
const FASTEST := 8.33333
const LEANS := 0.84
const LEAN_BY := 0x222
const AGAINST_WALL := 3.0

const AGAINST := 0.12

var _point: Vector3                    # +0x70: where the ground is felt
var _point_was := 0.0                  # +0x80
var _ground_y := 0.0                   # +0x7C
var _climbs := 0.0                     # +0xA8
var _under := {}                       # +0x110
var _headed := 0                       # +0xB0


func _init() -> void:
	type = 0x1F


func _shoved() -> void:
	# FUN_00501790: a car it runs into throws the rider off, one from the side knocks it over, and so does another motorcycle
	for other: Interceptor in contacts:
		if other == _met:
			continue
		_met = other
		var way := _push(other, 0.5 if other.type == type else AGAINST)
		var side := _side(other, 0x71C, 0x10000)
		if other.type != type and side == 0:
			_does = 12
			return
		var own := (anchor - anchor_was).normalized()
		_spin = (SPINS_RIGHT if own.z * way.x - own.x * way.z >= 0.0 else SPINS_LEFT) if other.type == type else SPINS_LEFT if side == 2 else SPINS_RIGHT
		_does = 18
		_deflect(way)
		return


func _tilt() -> void:
	# FUN_00501C30
	if _shown < 0:
		_point = at
		_point_was = at.y
		_ground_y = at.y
		_headed = turn
	if speed == 0.0 and _lift == 0.0:
		return
	if _state >= FALLS and _state <= BRAKES_LEFT:
		_lie()
		return
	if _under.is_empty():
		var by := _point.y - _point_was
		_ground_y += by
		_climbs = minf(by - float(_numbers["fall"]), FALL_MOST)
	else:
		_climbs = _under["position"].y - _ground_y
		_point = _under["position"]
		_ground_y = _point.y
	_point_was = _point.y
	if _state == FLIES:
		_roll = 0
		_pitch = 0
		return
	if _state == RIDES or _state > FLIES:
		_roll = Skater.rotate_bams(_roll, int((FASTEST - speed) * LEANS * Skater.wrap_bams(turn - _headed)), LEAN_BY)
	# FUN_00496420 gives a quarter of a turn when there is no way along the ground
	var level := is_zero_approx(Vector2(at.x - _point.x, at.z - _point.z).length())
	_pitch = (-0x4000 if _point.y >= at.y else 0x4000) if level else _rise(at - _point)


func _lie() -> void:
	# FUN_00500C60
	if _under.is_empty():
		_point.y = _ground_y
		_ground_y += _climbs
		_climbs = minf(_climbs - float(_numbers["fall"]), FALL_MOST)
		return
	if speed == 0.0:
		_lift = 0.0
	else:
		_climbs = _under["position"].y - _ground_y
	_point = _under["position"]
	_ground_y = _point.y
	var way := Basis(Vector3.UP, float(_yaw) / 65536.0 * TAU) * (_under["normal"] as Vector3)
	_pitch = Skater.angle_bams(atan2(-way.z, way.y))
	_roll = -Skater.angle_bams(atan2(way.x, Vector2(way.y, way.z).length()))


func _act() -> void:
	# the functions at 0x909BD8
	var slides := SLIDES_LEFT if _does & 1 else SLIDES_RIGHT
	match _does:
		1, 2, 3, 4, 5, 6, 7, 8:
			if _state != SLIDES_LEFT and _state != SLIDES_RIGHT:
				_sliding = true
				_state = slides
		9, 10:
			if _state == BRAKES_RIGHT or _state == BRAKES_LEFT:
				_sliding = false
				_swerved = true
				if speed > 0.0:
					var stops := speed < float(_numbers["loss"])
					_slow()
					_coasting = _coasting and not stops
			elif _state != SLIDES_LEFT and _state != SLIDES_RIGHT:
				_state = slides
				_sliding = true
				_let_go()
		11:
			if _state == SLIDES_LEFT or _state == SLIDES_RIGHT:
				_sliding = false
				_state = FROM_LEFT if _state == SLIDES_LEFT else FROM_RIGHT
		12:
			if _state == FALLS:
				_wind_down()
			else:
				_thrown(FALLS)
		13:
			if _state == HITS_WALL:
				_wind_down()
			else:
				_thrown(HITS_WALL)
				speed = AGAINST_WALL
		14:
			if _state != SHAKES and _state != SHAKEN:
				_state = SHAKES
		15:
			if _state == SHAKEN:
				_state = LANDS
		16:
			_to_coast = true
			if speed == 0.0:
				_done = true
				_coasting = false
			else:
				_coasting = true
				_slow()
		17:
			# FUN_00501640
			if not police.voices.speaks(self, 1):
				police.voices.say(self, (kind << 16) + 3 + randi() % 3, 1)
				_does = 0
		18:
			if _state == SPINS_LEFT or _state == SPINS_RIGHT:
				_wind_down()
			else:
				_thrown(_spin)
	if _state == RIDES and _dropped > 3:
		_state = FLIES
	elif _state == FLIES and not _aloft:
		_state = LANDS


func _thrown(how: int) -> void:
	_swerved = true
	_let_go()
	_state = how


func _play() -> void:
	# FUN_00502D00 and the functions at 0x909C68
	if _state != _shown:
		_step = 0
		_tail = ""
		_shown = _state
	var clip: int = MOTIONS[_state]
	var last := float(_frames[clip] - 1)
	var first := _step == 0
	var rolls := 0.0 if first else 1.0
	_step += 1
	match _state:
		RESTS:
			_frame = 0.0
			_cycle = 0.0
			_yaw = turn
			_wheel = randf() * float(_frames[TURNS])
			_state = READY
		READY:
			rolls = 0.0
			_state = RIDES
		FALLS, HITS_WALL, SPINS_LEFT, SPINS_RIGHT, BRAKES_RIGHT, BRAKES_LEFT:
			if _frame == float(THROWS[_state]) and not first:
				_wreck.visible = true
			if first:
				_frame = 0.0
				if _state == BRAKES_RIGHT or _state == BRAKES_LEFT:
					_yaw = Skater.wrap_bams(_yaw + _bend)
			elif _frame + 1.0 > last:
				_frame = last
				_done = true
			else:
				_frame += 1.0
		FROM_LEFT, FROM_RIGHT:
			if first:
				_frame = 0.0
				_yaw = Skater.wrap_bams(_yaw + _bend)
				_blend = 0.0
			else:
				if _frame + 1.0 > last:
					_frame = last
					_state = RIDES
				else:
					_frame += 1.0
				_yaw = Skater.wrap_bams(_yaw + int(Skater.wrap_bams(turn - _yaw) * _blend))
				_blend += 1.0 / float(_frames[clip])
		RIDES:
			if first:
				_frame = _cycle
			else:
				_cycle = fmod(_cycle + 1.0, float(_frames[clip]))
				_frame = _cycle
				_yaw = turn
				_tail = "dust" if _gains else ""
		SLIDES_LEFT, SLIDES_RIGHT:
			if first:
				_frame = 0.0
				_bend = BENDS.get(_does, [0, 0])[0]
				_stop = BENDS.get(_does, [0, 0])[1]
				_slide = _does
				_tail = "skid_left" if _state == SLIDES_LEFT else "skid_right"
			elif _frame + 1.0 > float(_stop):
				_frame = float(_stop)
				if _state == SLIDES_LEFT and _slide == 9:
					_state = BRAKES_LEFT
				elif _state == SLIDES_RIGHT and _slide == 10:
					_state = BRAKES_RIGHT
			else:
				_frame += 1.0
		FLIES, SHAKES, LANDS:
			if first:
				_frame = 0.0
			else:
				if _frame + 1.0 > last:
					_frame = last
					_state = {FLIES: FLIES, SHAKES: SHAKEN, LANDS: RIDES}[_state]
				else:
					_frame += 1.0
				if _shown != SHAKES:
					_yaw = turn
		SHAKEN:
			_frame = 0.0 if first else fmod(_frame + 1.0, float(_frames[clip]))
			_yaw = _yaw if first else turn
	_noise(first, KNOCKS, FROM_LEFT, SLIDES_LEFT, 0, 2, EnemyVoices.RIDERS)
	_wheel = fmod(_wheel + rolls, float(_frames[TURNS]))
	var figure := _broken if _wreck.visible else _figure
	_car.visible = not _wreck.visible
	basis = _basis_of()
	position = at
	var pose := figure.pose(clip, _frame)
	figure.show(pose if _shown >= FALLS and _shown <= BRAKES_LEFT else figure.over(pose, figure.pose(TURNS, _wheel), _moved[TURNS]))
	_stand()
	_trail(first)
	_feel()
	_headed = turn


func _trail(first: bool) -> void:
	for effect: String in _effects:
		var known: Dictionary = _effects[effect]
		known["node"].visible = effect == _tail
		if first:
			known["frame"] = 0.0
		elif effect == _tail:
			known["frame"] = fmod(known["frame"] + 1.0, float(known["frames"]))
		if effect == _tail:
			known["figure"].show(known["figure"].pose(0, known["frame"]))


func _feel() -> void:
	# FUN_00500DD0
	_under = {}
	if speed == 0.0 and _lift == 0.0:
		return
	_point = Transform3D(_basis_of(), at) * _wheels[0] if _state >= FALLS and _state <= BRAKES_LEFT else at
	var from := Vector3(_point.x, maxf(_ground_y, _point.y) + WHEELS_FROM, _point.z)
	var to := Vector3(_point.x, _ground_y - BELOW, _point.z)
	var probe := police._probe()
	_under = probe.ground(from, to, NEXT_REACH)
	if not _under.is_empty() and Officer.WALLS.has(probe.type_of(_under)):
		_under = probe.ground(from, to, NEXT_REACH & ~WorldProbe.LAYER_WALL)
	if not _under.is_empty() and Officer.WALLS.has(probe.type_of(_under)):
		_under = {}
