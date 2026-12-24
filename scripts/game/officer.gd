class_name Officer
extends Node3D
# One member of a squad of enemies on foot (FUN_0051ADA0): it keeps its place in the squad, leaps at the player when its turn comes, holds on
# when it gets him, and goes over when he runs into it.
const FEET := 3.0                      # its ground ray starts above it, and ends a little below where it goes
const BELOW := 1.0
const MASK := 99
const WALLS := [1, 4, 18, 29]          # FUN_0050A070
const LOW := Vector3(0.0, 2.419, 0.178)    # its body, and how thick it is
const HIGH := Vector3(0.0, 15.297, 0.237)
const GIRTH := 2.362
const STRIKES := 50.0                  # how near the player has to be for its body to touch him
const CHEST := 9                       # the bone the reach of the arms goes by, where from it and how thick it is
const REACH := Vector3(0.0, 4.1, 2.8)
const REACH_GIRTH := 3.0
const ARM_OUT := 20.0
const ARM_BACK := 25.0
const APART := 4.0                     # how far from each other two of them are kept
const ACROSS := 70.0                   # nobody farther from the player is tested against him
const FAST := 1.85185
const SLOW := 0.925926
const SLIDE := 0.0925926
const LIMBS := [3, 4, 6, 7, 13, 14, 15, 17, 18, 19]     # the objects of the player that are his arms and legs
const HOLDS := [23, 24, 25]            # the points of his figure they hold on to
const LET_GO := [Vector3(-1.41, -12.74, 7.45), Vector3(-0.26, -9.09, 5.03)]
const HOLD_WAY := 200.0                # how far he can carry one, and how often he can land with it
const LANDINGS := 10
const DRAGS := 5.0
const TAKES_OFF := [28, 29]
const TURN := 910
const UP_ANGLE := 0x2239
enum {REST, WAIT, STARTLED, KEEP, CROUCH, LEAP, FALLEN, LIE, RETURN, CALLED, FORWARD, FORWARD_FAR, RISE, BACK, BACK_FAR, RISE_BACK, HOLD, DROPPED, THROWN, SHOOTS, BURSTS, STUNNED}
# the motion of each motion state: number, whether it stays on its last frame, and the state that comes after it
const MOTIONS := {0: [11, false, -1], 1: [23, false, -1], 2: [8, false, -1], 3: [20, false, -1], 4: [12, true, -1], 5: [13, true, 6], 6: [14, false, -1],
	7: [15, true, -1], 8: [9, false, -1], 9: [0, true, -1], 10: [18, true, 12], 11: [19, true, 12], 12: [5, true, 0], 13: [16, true, 15], 14: [17, true, 15],
	20: [26, true, 21], 21: [28, true, 22], 22: [30, true, 0], 15: [4, true, 0], 16: [21, false, -1], 17: [21, false, -1], 18: [19, true, 12], 19: [16, true, 15], 23: [3, false, -1], 24: [25, true, 25], 25: [26, false, -1], 26: [27, true, -1],
	27: [25, true, -1], 28: [26, true, -1], 30: [25, false, -1], 31: [26, true, -1], 32: [27, true, -1], 33: [28, true, -1], 34: [29, true, 0]}
const RUN := 7
const SCRATCH := 10
const WALKS := 23
const ARMS := {20: 27, 21: 29, 22: 31}      # what the arms do while it walks and shoots
const SCRATCHES := 0.01
const TURNS := {4: [34, 35], 7: [33, 34]}      # what the feet do while one turns and shoots
const SHOOTING := [21, 33]
const LOOKS := 2                       # the motion of a look up or down
const FADE := 0.2
const BLOWS := 15.0                    # how near the player one has to land to blow up
const DAZE := 23
const SPARKS := [9, 11]                # the hands the current is around, and where on them
const SPARK_AT := Vector3(0.0, -3.27, 2.77)
const LANDS := 11.0                    # the frame a dropped one begins on

static var _poses := {}

var squad: Squad
var spot: Vector3                      # its place in the squad
var at: Vector3
var was: Vector3                       # where it was a tick ago
var turn := 0                          # +0x7C
var speed := 0.0
var state: int = REST
var asleep := true
var leaps := false                     # flag 2: its turn to leap
var returning := false                 # flag 0x80000000
var leaving := false
var off := false
var in_place := false
var drops := false                     # flag 0x100000: it still comes down
var called := false                    # flag 0x10000: the squad stands still for a call
var holds := -1                        # which point of the player it holds on to
var aim: Vector3
var _next: Vector3
var _fall := 0.0                       # +0xF0: up and down a tick
var _lift := 0.0                       # +0xF4: the same in a leap
var _aloft := false                    # flag 0x80
var _lying := false                    # flag 0x2000000
var _arm := false                      # flag 0x8000000
var _down := false                     # flag 0x1000000
var _blocked := Vector3.ZERO           # flag 0x200 and +0x108
var _loose: float
var _turning := 0                      # +0x190
var _wall_wait := 0                    # +0x198
var _wall_side := 1
var _wall_at: Vector3
var _shown_turn := 0
var _pitch := 0                        # +0x78
var _aim := 0                          # +0x114: which way its next shell goes
var _far := 0.0
var _push := Vector3.ZERO
var _away := 0
var _wait := 0
var _touched := false                  # flag 4
var _carried := 0.0
var _landings := 0
var _flew := false
var _still := 0
var _numbers: Dictionary
# its body, how it comes off the player, and for either place: where its feet hang and how long they are (0x90EED8 to 0x90EF10)
var _form := {"low": LOW, "high": HIGH, "girth": GIRTH, "up": UP_ANGLE, "let_go": LET_GO, "legs": [13.0, 18.0], "feet": [Vector3(0.32, -12.69, -2.37), Vector3(0.49, -9.26, -15.5)]}
var _figure := Figure.new()
var _frames: Array
var _moved: Array
var _motion := 8                       # +0x204
var _played := -1
var _frame := 0.0
var _fade := 0.0
var _faded: Dictionary = {}
var _stride := 0.0
var _walked := 0.0
var _scratch := -1.0
var spent := false                     # it blew up, and nothing is left of it
var sprayed := false                   # flag 0x2000
var _model: Node3D
var _pieces: Figure
var _sparks: Array[Spark] = []
var _fire_light: MuzzleFlash
var _faced := 0                        # +0x184: the way it looked before it turned to him
var _turned := 0.0                     # +0x1EC


func setup(owner_squad: Squad, kind: Dictionary, place: Vector3, facing: int) -> void:
	squad = owner_squad
	_numbers = kind["numbers"]
	_frames = kind["frames"]
	_moved = kind["moved"]
	var model := Assets.model(str(kind["file"]))
	add_child(model)
	_model = model
	_figure.bind(model)
	if not _poses.has(kind["file"]):
		_poses[kind["file"]] = _figure.sample(_frames)
	_figure.use(_poses[kind["file"]])
	spot = place
	at = place
	_next = place
	turn = facing
	_away = facing
	_loose = _numbers["loose"]
	_fire_light = MuzzleFlash.of(squad.kind, _figure)
	if _fire_light:
		add_child(_fire_light)
	_show()


func tick() -> void:
	if off:
		visible = false
		return
	was = at
	_far = at.distance_to(squad.player.global_position)
	if state == BURSTS:
		_burst_tick()
		return
	# the arm goes out within one distance and comes back beyond another
	_arm = state == KEEP and (_far < ARM_OUT or _arm and _far <= ARM_BACK)
	if called:
		called = false
		if not returning and state != HOLD:
			state = CALLED
			_enter(3 if speed == 0.0 else 2)
	_ground()
	_keep_apart()
	if not _acts():
		_act()
	_animate()
	if state != FALLEN:
		_shown_turn = turn
	_show()
	if _fire_light:
		_fire_light.tick(_motion in SHOOTING)
	if squad.kind == Squad.SHOCKERS and not squad.hidden:
		_spark_tick()


## The states of a kind that are its own: whether this was one.
func _acts() -> bool:
	return false


func _act() -> void:
	match state:
		REST:
			state = WAIT
		WAIT:
			_wait_tick()
		STARTLED:
			if _frame >= int(_frames[0]) - 1:
				state = KEEP
				_enter(0)
		KEEP:
			_keep_tick()
		CROUCH when squad.kind == Squad.SHOOTERS:
			# FUN_0051F3B0
			state = SHOOTS
			_aim = 2
			_go()
		CROUCH:
			_crouch_tick()
		SHOOTS:
			_shoot_tick()
		LEAP:
			_leap_tick()
		STUNNED:
			# FUN_00504510
			_meet()
			if not sprayed:
				state = KEEP
				_enter(0)
		FALLEN:
			_next.y += _fall
			if returning:
				state = LIE
				_enter(7)
		LIE:
			_lie_tick()
		RETURN:
			_wait += 1
			if _go() <= float(_numbers["near"]) or _wait > 300:
				returning = false
				leaps = false
				state = KEEP
				_wait = 0
		CALLED:
			_called_tick()
		FORWARD, FORWARD_FAR:
			_slide(false)
		BACK, BACK_FAR:
			_slide(true)
		RISE, RISE_BACK:
			_rise_tick()
		HOLD:
			_hold_tick()
		DROPPED, THROWN:
			_dropped_tick()


func _show() -> void:
	global_position = at
	basis = Basis(Vector3.UP, float(_shown_turn) / 65536.0 * TAU) * (Basis(Vector3.RIGHT, -float(_pitch) / 65536.0 * TAU) if state == HOLD else Basis.IDENTITY)


func strikes() -> bool:
	# FUN_0051B8A0
	return not (off or squad.hidden or holds >= 0 or _lying or _down) and _far < STRIKES


func limbs() -> Array:
	# its body, and the fist while the arm is out: the ends of each and how thick it is
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	var out := [[frame * LOW, frame * HIGH, GIRTH]]
	if _arm:
		var hand := _figure.skeleton().global_transform * _figure.skeleton().get_bone_global_pose(CHEST) * REACH
		out.append([hand, hand, REACH_GIRTH])
	return out


func _enter(motion: int) -> void:
	if motion != _motion:
		_motion = motion
		_played = -1


func _ground() -> void:
	# FUN_0051CCC0: what the ray of the last tick met is where it goes: along the ground, or off a wall and on
	if state == HOLD:
		return
	_blocked = Vector3.ZERO
	if not _aloft and speed == 0.0 and _fall == 0.0:
		at = _next
		return
	var from := at + Vector3.UP * FEET
	var hit := squad.probe.ground(from, _next + Vector3.DOWN * (0.0 if leaps else BELOW), MASK)
	if not hit.is_empty() and WALLS.has(squad.probe.type_of(hit)):
		_blocked = hit["normal"]
		_next = hit["position"] + _blocked - Vector3.UP * (float(hit["position"].y) - _next.y)
		hit = squad.probe.ground(Vector3(_next.x, from.y, _next.z), _next + Vector3.DOWN * BELOW, MASK & ~WorldProbe.LAYER_WALL)
	if not hit.is_empty() and not WALLS.has(squad.probe.type_of(hit)):
		_next.y = (hit["position"] as Vector3).y
		_pitch = pitch_of(_next - at, _pitch)
		_fall = _next.y - at.y
		_aloft = false
	else:
		_pitch = 0
		_fall = maxf(minf(_fall, 0.0) - float(_numbers["fall"]), -float(_numbers["fall_most"]))
		_aloft = true
	at = _next


func _keep_apart() -> void:
	# FUN_0051C480: the first other one it stands in pushes it off by half of what is missing
	if state == HOLD or _down:
		return
	for other in squad.others(self):
		var between: Vector3 = at - other.at
		if between == Vector3.ZERO or between.length() >= float(_form["girth"]) * 2.0:
			continue
		if between.length() < APART:
			at += between.normalized() * (APART - between.length()) * 0.5
		return


func _wait_tick() -> void:
	# FUN_0051B670
	if leaving:
		state = KEEP
		_enter(1)
	elif not asleep:
		state = STARTLED
		_enter(9)
	else:
		_meet()


func _face_him() -> void:
	# FUN_0051BF80
	var to := squad.player.global_position - at
	if not leaps and not squad.attacks:
		turn = Skater.rotate_bams(turn, squad.turn, int(_numbers["turn"]))
	elif absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
		turn = Skater.rotate_bams(turn, bearing(to), int(_numbers["turn"]))


func _spark_tick() -> void:
	# FUN_00504320 and FUN_00503E50
	var made: Dictionary = Assets.json("enemies")["effects"]
	var skeleton := _figure.skeleton()
	for i in SPARKS.size():
		if _sparks.size() <= i:
			_sparks.append(Spark.new())
			add_child(_sparks[i])
			_sparks[i].setup(made)
		_sparks[i].tick(skeleton.global_transform * skeleton.get_bone_global_pose(SPARKS[i]) * SPARK_AT, _far, squad.police._camera)


## Whether the current of its hands is felt.
func shocks(balls: Array) -> bool:
	return not off and _sparks.any(func(spark: Spark) -> bool: return spark.touches(balls, _far))


func _burst_tick() -> void:
	# FUN_005049B0: it flies to pieces, and is gone when they lie
	if _pieces == null:
		var made: Dictionary = Assets.json("enemies")[str(squad.kind)]["pieces"]
		var model := Assets.model(str(made["file"]))
		add_child(model)
		_model.visible = false
		_pieces = Figure.of(model, str(made["file"]), [int(made["frames"])])
		_frame = 0.0
	else:
		_frame += 1.0
	_pieces.show(_pieces.pose(0, _frame))
	spent = _frame >= float(Assets.json("enemies")[str(squad.kind)]["pieces"]["frames"]) - 1.0
	off = spent


func _keep_tick() -> void:
	# FUN_0051B6D0, and FUN_00504410 for those who blow up or have current in their hands
	_go()
	if squad.kind in Squad.LEAPERS:
		if leaps:
			state = CROUCH
		elif sprayed:
			state = STUNNED
			_enter(DAZE)
			speed = 0.0
		else:
			_meet()
		return
	_still = _still + 1 if speed == 0.0 and _fall == 0.0 else 0
	if _still > 30:
		_still = 0
		_aloft = true
	if leaps:
		state = CROUCH
	else:
		_meet()


func _go() -> float:
	# FUN_0051D040: to its place in the squad. Far from it the member hurries, near it takes the speed of the squad. Returns the way still to go
	in_place = false
	var way := Vector3(spot.x - _next.x, 0.0, spot.z - _next.z)
	var gap := way.length()
	if gap >= float(_numbers["near"]):
		if not _aloft:
			_loose = _numbers["loose"]
			var pace := float(_numbers["chase"] if squad.attacks else _numbers["pace"])
			var gain := float(_numbers["gain"])
			if float(_numbers["catch_up"]) + pace < gap - float(_numbers["join"]):
				pace += float(_numbers["catch_up"])
			if leaving:
				pace = float(_numbers["pace"]) * 2.0
				gain *= 4.0
			if speed < pace:
				speed = minf(speed + gain, pace)
			elif speed > pace:
				speed -= float(_numbers["loss"])
	elif gap >= _loose:
		_loose = _numbers["loose"]
		if speed > squad.speed:
			speed = maxf(speed - float(_numbers["loss"]), 0.0)
		elif speed == 0.0:
			way = _to_player()
	else:
		_loose = _numbers["tight"]
		gap = maxf(gap - 1.0, 0.0)
		speed = minf(squad.speed, gap)
		way = _to_player()
	in_place = gap < float(_numbers["join"])
	if _wall_wait > 0:
		_wall_wait -= 1
	elif _blocked == Vector3.ZERO:
		var to := bearing(way)
		var off_way := absi(Skater.wrap_bams(to - turn))
		_turning = off_way if off_way < _turning else mini(Skater.rotate_bams(_turning, off_way, int(_numbers["turn_slow"])), int(_numbers["turn"]))
		turn = Skater.rotate_bams(turn, to, _turning)
	else:
		_wall_side = 1 - _wall_side if at.distance_to(_wall_at) <= 2.0 else 1
		turn = along_wall(_blocked, turn, _wall_side)
		_wall_wait = 15
		_wall_at = at
	if speed != 0.0:
		_next += toward(turn) * speed
	_next.y += _fall
	return gap - speed


func _to_player() -> Vector3:
	var to := squad.player.global_position - _next
	return Vector3(to.x, 0.0, to.z)


func _crouch_tick() -> void:
	# FUN_00519B90 and FUN_0051C220: a leap that lands where the player will be. One he comes straight at does not aim well
	var to := aim - _next
	var ticks := float(_numbers["leap_ticks"])
	if squad.head_on:
		to += Vector3(randf_range(-20.0, 20.0), 0.0, randf_range(-20.0, 20.0))
	to.y = 0.0
	speed = to.length() / ticks if squad.head_on else float(_numbers["leap"]) / ticks
	turn = Skater.rotate_bams(turn, bearing(to), 0x71C if squad.head_on else 0x2AAA)
	_lift = ticks * float(_numbers["fall"]) * 0.5 + _fall
	_enter(4)
	state = LEAP
	_touched = false
	_aloft = true
	_fly()
	squad.police.voices.tell(self, squad.kind, EnemyVoices.ATTACKS)


func _shoot_tick() -> void:
	# FUN_0051F3E0
	_go()
	if returning:
		returning = false
		_aim = (_aim + 1) % 3
		_enter(20)
	if not squad.attacks:
		leaps = false
		state = KEEP


func _fly() -> void:
	# FUN_0051BE10
	if _blocked != Vector3.ZERO:
		_next += _blocked * 3.0
		speed = 0.0
	_next += toward(turn) * speed + Vector3.UP * _lift
	_lift = maxf(_lift - float(_numbers["fall"]), -float(_numbers["fall_most"]))


func _leap_tick() -> void:
	# FUN_0051B060
	_fly()
	_touched = _touched or not _touching().is_empty()
	if squad.kind == Squad.BOMBERS:
		# FUN_00504820: where it lands on him or near him it blows up
		if not _aloft and (_touched or at.distance_to(squad.player.global_position) <= BLOWS):
			state = BURSTS
			squad.police.burst(at)
			ParkedCar.feels(squad.probe.ground(at + Vector3.UP * Blast.ABOVE, at, 3), ParkedCar.BLAST)
			_burst_tick()
			return
	elif _touched and _grab():
		return
	if not _aloft:
		state = FALLEN
		_enter(5)
		speed = 0.0
		_lying = true
		squad.police.voices.tell(self, squad.kind, EnemyVoices.ATTACKS if squad.kind == Squad.BOMBERS else EnemyVoices.FALLS)


func _lie_tick() -> void:
	# FUN_00519C60: it does not get up under the player
	_next.y += _fall
	if not leaving and not _touching().is_empty():
		_lying = true
		_enter(6)
		return
	_enter(7)
	_lying = false
	_down = true
	if _played == 7 and _frame >= int(_frames[15]) - 1:
		state = RETURN
		_enter(1)
		_down = false
		_wait = 0


func _called_tick() -> void:
	# FUN_0051B7E0
	if speed != 0.0:
		_go()
		speed = maxf(speed - float(_numbers["loss"]), 0.0)
	if squad.stopped and not leaving:
		_meet()
		return
	state = KEEP
	_enter(0)


func _touching() -> Dictionary:
	# the part of the player that is deepest in its body: where it is and was, and whether it is an arm or a leg
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	return {} if _far > ACROSS else deepest(squad.balls, frame * (_form["low"] as Vector3), frame * (_form["high"] as Vector3), _form["girth"])


static func deepest(balls: Array, low: Vector3, high: Vector3, girth: float) -> Dictionary:
	var best := {}
	var most := 0.0
	for ball in balls:
		var near := Geometry3D.get_closest_point_to_segment(ball["now"], low, high)
		var deep: float = girth + ball["radius"] - near.distance_to(ball["now"])
		if deep > most:
			most = deep
			best = ball
	return best


func _meet() -> void:
	# FUN_0051B590: the player touches one that stands or walks. He knocks it over, or it gets hold of him
	if not squad.touchable():
		return
	var hit := _touching()
	if hit.is_empty():
		return
	squad.wake()
	var side := side_of(hit, at, turn)
	if LIMBS.has(hit["object"]) and speed != 0.0:
		if side != 3:
			_grab()
	elif side == 0:
		_knock(hit, true)
	elif side == 1:
		_knock(hit, false)
	elif side == 2 and speed != 0.0:
		_grab()


## From where he touches one: 0 he comes from ahead, 1 he goes away behind it, 2 he goes away ahead, 3 he comes from behind (FUN_0051AA00).
static func side_of(hit: Dictionary, there: Vector3, angle: int) -> int:
	var to: Vector3 = hit["now"] - there
	var leaves := to.dot(hit["now"] - hit["was"]) >= 0.0
	return (2 if leaves else 0) if to.dot(toward(angle)) >= 0.0 else (1 if leaves else 3)


## The way one goes that is knocked over (FUN_00509AC0).
static func pushed(hit: Dictionary, there: Vector3, angle: int, pace: float) -> Vector3:
	var from: Vector3 = there - hit["now"]
	var his := (hit["now"] as Vector3).distance_to(hit["was"])
	from.y = 0.0
	var way := from.normalized() * (pace + his) * 0.5 + toward(angle) * pace if from != Vector3.ZERO else -toward(angle) * pace
	return Vector3(way.x, 0.0, way.z).normalized()


func _knock(hit: Dictionary, back: bool) -> void:
	# FUN_0051A8A0 and FUN_0051A750
	_push = pushed(hit, at, turn, speed)
	var far := (hit["now"] as Vector3).distance_to(hit["was"]) - speed >= FAST
	turn = Skater.rotate_bams(turn, bearing(-_push if back else _push), TURN)
	_away = turn
	_down = true
	speed = FAST if far else SLOW
	_fall = 0.0
	state = (BACK_FAR if far else BACK) if back else (FORWARD_FAR if far else FORWARD)
	_enter(state)
	_next = at


func _slide(back: bool) -> void:
	# FUN_00519DC0 and FUN_0051A120
	if speed != 0.0:
		_next += _push * speed + Vector3.UP * _fall
		turn = Skater.rotate_bams(_away, bearing(-_push if back else _push), TURN)
		_away = turn
		speed = maxf(speed - SLIDE, 0.0)
	if _motion != state:
		_next = at
		state = RISE_BACK if back else RISE
		_enter(state)
		speed = 0.0


func _rise_tick() -> void:
	# FUN_0051A060 and FUN_0051A3E0
	_next.y += _fall
	if _motion == state:
		return
	_down = false
	state = WAIT if asleep else CALLED if squad.stopped else KEEP
	_enter(8 if asleep else 2 if squad.stopped else 0)


func _grab() -> bool:
	# FUN_0051A5C0: it takes the first of the three places on the player that is free
	if not squad.attackable() or squad.player.mode == Skater.MODE_SHAKE:
		return false
	holds = squad.take()
	if holds < 0:
		return false
	state = HOLD
	_enter(16)
	leaps = false
	_touched = false
	_carried = 0.0
	_landings = LANDINGS
	_flew = squad.player.mode == Skater.MODE_AIR
	_fall = 0.0
	speed = 0.0
	_pitch = 0
	_next = Transform3D(Basis(Vector3.UP, float(turn) / 65536.0 * TAU), at) * (_form["feet"][mini(holds, 1)] as Vector3)
	return true


func _hold_tick() -> void:
	# FUN_0051B130: it hangs on to a point of his body, and lets go when he has carried it far, landed often, or shaken it off
	var was := at
	at = squad.hold_point(HOLDS[holds])
	if _motion == 16:
		at = at.lerp(was, _fade)
		return
	var moved := at - was
	_carried += moved.length()
	turn = Skater.rotate_bams(turn, bearing(moved), TURN) if absf(moved.x) >= 0.1 or absf(moved.z) >= 0.1 else turn
	var flies := squad.player.mode == Skater.MODE_AIR
	_landings -= 1 if flies and not _flew else 0
	_flew = flies
	if _carried <= HOLD_WAY and squad.player.mode != Skater.MODE_SHAKE and squad.attackable() and not leaving and _landings > 0 and not _drags():
		return
	var first := holds == 0
	squad.leave(holds)
	holds = -1
	var side: Vector3 = Basis(Vector3.UP, float(turn + 0x8000 + (int(_form["up"]) if first else 0)) / 65536.0 * TAU) * (_form["let_go"][0 if first else 1] as Vector3)
	_next = at + side
	at = _next
	state = THROWN if first else DROPPED
	_down = true
	_fall = 0.1
	_aloft = true
	_away = turn


func _drags() -> bool:
	# FUN_0051ACD0 and FUN_0051AAF0: its feet go along the ground behind him, and off a wall; what lies over a pit takes it off him
	var place := mini(holds, 1)
	var upright := Basis(Vector3.UP, float(turn) / 65536.0 * TAU)
	var feet: Vector3 = Transform3D(upright, at) * (_form["feet"][place] as Vector3)
	var from := _next + Vector3.UP * DRAGS
	_next = Transform3D(upright * Basis(Vector3.RIGHT, -float(_pitch) / 65536.0 * TAU), at) * (_form["feet"][place] as Vector3)
	var to := _next + Vector3.DOWN * BELOW
	var hit := squad.probe.ground(from, to, MASK)
	if hit.is_empty():
		_pitch = Skater.rotate_bams(_pitch, 0, int(_numbers["turn_slow"]))
		return false
	if squad.probe.type_of(hit) in TAKES_OFF:
		return true
	if WALLS.has(squad.probe.type_of(hit)):
		var off_wall: Vector3 = feet - hit["position"] - hit["normal"]
		turn = bearing(off_wall) if absf(off_wall.x) >= 0.1 or absf(off_wall.z) >= 0.1 else turn
		hit = squad.probe.ground(from, to, MASK & ~WorldProbe.LAYER_WALL)
	var up: float = -1.0 if hit.is_empty() or WALLS.has(squad.probe.type_of(hit)) else (hit["position"] as Vector3).y - feet.y
	_pitch = -Skater.angle_bams(atan2(up, float(_form["legs"][place]))) if up >= 0.0 else _pitch
	return false


func _dropped_tick() -> void:
	# FUN_0051A4A0 and FUN_0051A520
	_next.y += _fall
	var motion := 19 if state == THROWN else 18
	if _motion in [16, 17]:
		_enter(motion)
	elif _motion != motion:
		state = RISE_BACK if state == THROWN else RISE
		_enter(state)
	turn = _away


func _animate() -> void:
	# FUN_0051D580 and the functions at 0x90EF88
	var made: Array = MOTIONS[_motion]
	var clip: int = 22 if _motion in [16, 17] and holds == 0 else int(made[0])
	if _motion == 0 and _played == 0 and Vector2(_next.x - at.x, _next.z - at.z) != Vector2.ZERO:
		_enter(1)
	elif _motion == 1 and _played == 1 and speed == 0.0:
		_enter(0)
	elif _motion == 2 and _played == 2 and speed == 0.0:
		_enter(3)
	elif _motion == 16 and _played == 16 and _fade <= 0.0:
		_enter(17)
	made = MOTIONS[_motion]
	clip = 22 if _motion in [16, 17] and holds == 0 else int(made[0])
	if _played != _motion:
		_faded = _figure.shown
		_fade = 0.8 if _motion in [0, 1, 3, 16] else 0.0
		_frame = LANDS if _motion == 18 else _frame if _motion == 1 and _played == 2 else 0.0
		_played = _motion
		_stride = 0.0 if not ARMS.has(_motion) else _stride
		_scratch = -1.0
		if _motion == 21:
			squad.fire(at, _aim)
			_fire_light.start()
			squad.police.voices.say(self, 0x1000C)
	elif _fade > 0.0:
		_fade = maxf(_fade - FADE, 0.0)
	else:
		_step(clip, made)
	var pose := _figure.pose(clip, _frame)
	if ARMS.has(_motion) and speed != 0.0:
		_walked = fmod(_walked + _pace_of_walk(), float(_frames[WALKS]))
		var legs := _figure.mix(_figure.pose(WALKS, _walked), _figure.pose(RUN, minf(_walked, _frames[RUN] - 1.0)), _stride)
		pose = _figure.over(legs, _figure.pose(ARMS[_motion], _frame), _moved[ARMS[_motion]])
	elif _motion == 1:
		pose = _figure.mix(pose, _figure.pose(RUN, _frame), _stride)
	elif _motion == 8 and _scratch >= 0.0:
		pose = _figure.over(pose, _figure.pose(SCRATCH, _scratch), _moved[SCRATCH])
	_figure.show(_laid(_figure.mix(pose, _faded, _fade) if _fade > 0.0 else pose))


func _laid(pose: Dictionary) -> Dictionary:
	# FUN_0051F7A0 and FUN_0052EBC0: the feet move while it turns
	if _motion in SHOOTING and speed == 0.0 and TURNS.has(squad.kind):
		var by := Skater.wrap_bams(_faced - turn)
		var clip: int = TURNS[squad.kind][0 if by < 0 else 1]
		_turned = fmod(_turned + 1.0, float(_frames[clip])) if by != 0 else 0.0
		pose = _figure.over(pose, _figure.pose(clip, _turned), _moved[clip]) if by != 0 else pose
	# FUN_0051D750: it leans by the way it goes or looks, up or down
	return pose if _pitch == 0 or _motion == 6 or int(_frames[LOOKS]) == 0 else _figure.over(pose, _figure.pose(LOOKS, look_frame(_pitch)), _moved[LOOKS])


static func look_frame(angle: int) -> float:
	var up := angle & 0xFFFF
	return maxf(float(0x2000 - up) / 0x2000 * 6.0, 0.0) if up < 0x8001 else clampf(10.0 - float(up - 0xEE39) * 4.0 * 0.000219732, 6.0, 10.0)


## How far up or down a way goes; one that goes straight up or down changes nothing (FUN_005091A0).
static func pitch_of(way: Vector3, known: int) -> int:
	return known if absf(way.x) < 0.1 and absf(way.z) < 0.1 else Skater.angle_bams(atan2(way.y, Vector2(way.x, way.z).length()))


func _pace_of_walk() -> float:
	# FUN_0051E900
	_stride = move_toward(_stride, minf(speed * 0.72, 1.0), 0.1)
	return _stride * 0.3 + 0.7


func _step(clip: int, made: Array) -> void:
	var rate := 1.0
	if _motion == 1:
		rate = _pace_of_walk()
	elif _motion == 4:
		rate = float(_frames[clip]) / float(_numbers["leap_ticks"])
	elif _motion == 8:
		if _scratch >= 0.0:
			_scratch = _scratch + 1.0 if _scratch + 1.0 <= int(_frames[SCRATCH]) - 1 else -1.0
		elif randf() < SCRATCHES:
			_scratch = 0.0
	_frame += rate
	if not made[1]:
		_frame = fmod(_frame, float(_frames[clip]))
	elif _frame > int(_frames[clip]) - 1:
		_frame = int(_frames[clip]) - 1
		if int(made[2]) >= 0:
			_enter(int(made[2]))


static func toward(angle: int) -> Vector3:
	# FUN_00544320
	var a := float(angle) / 65536.0 * TAU
	return Vector3(sin(a), 0.0, cos(a))


static func bearing(way: Vector3) -> int:
	return Skater.angle_bams(atan2(way.x, way.z))


static func along_wall(normal: Vector3, angle: int, side: int) -> int:
	# FUN_00509C60: along the wall the way it was going, or the other way
	var to := bearing(normal)
	var quarter := 0x4000 if side != 0 else -0x4000
	return to + quarter if (Skater.wrap_bams(angle - to)) >= 0 else to - quarter
