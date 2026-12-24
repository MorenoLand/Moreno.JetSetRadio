class_name Dog
extends Officer
# One of the dogs (FUN_005173E0): it goes to and fro before its squad with its head to where that looks, runs, and jumps at the player.
const PACES := 0.648148
const TO_AND_FRO := 20.0
const STEERS := 0x444
const RUNS := 1.38889
const HEAD := 1                        # the motion of the head from side to side, and how fast and far it goes
const HEAD_STEP := 0x38E
const HEAD_MOST := 0x4000
const HELD := 0.01
# the clips that play one motion: number, and whether it stays on its last frame
const CLIPS := {0: [6, false], 4: [7, true], 5: [8, true], 7: [9, true], 8: [13, false], 9: [0, true], 18: [9, true], 19: [0, true], 20: [10, false]}
const TROT := 13
const GALLOP := 4
const HANGS := [12, 11, 11]
enum {LANDED = 40, SITS, GETS_UP}

var _ends: Array[Vector3] = []
var _end := 0                          # +0x284
var _head := 0                         # +0x268


func setup(owner_squad: Squad, kind: Dictionary, place: Vector3, facing: int) -> void:
	_form = {"low": Vector3(0.0, 5.8312, 5.3454), "high": Vector3(0.0, 4.9276, -4.2421), "girth": 2.8643, "up": 0x111B, "legs": [10.57, 13.5],
			"let_go": [Vector3(2.05, -5.96, 2.83), Vector3(-0.55, -7.94, 9.53)], "feet": [Vector3(0.96, -7.2, -7.68), Vector3(0.75, -9.35, -9.75)]}
	super(owner_squad, kind, place, facing)
	_away = 0


func limbs() -> Array:
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	return [[frame * (_form["low"] as Vector3), frame * (_form["high"] as Vector3), _form["girth"]]]


func _knock(_hit: Dictionary, _back: bool) -> void:
	pass


func _ground() -> void:
	if squad.hidden:
		return
	var from := at
	super()
	var went := at - from
	if state == WAIT and not _aloft and (absf(went.x) >= 0.1 or absf(went.z) >= 0.1):
		turn = bearing(went)


func _acts() -> bool:
	match state:
		REST:
			# FUN_00516A80
			var across := Basis(Vector3.UP, float(squad.turn) / 65536.0 * TAU) * Vector3(TO_AND_FRO, 0.0, 0.0)
			_ends = [at + across, at - across]
			turn = bearing(across)
			_head = Skater.wrap_bams(squad.turn - turn)
			speed = PACES
			state = WAIT
		WAIT:
			_waits()
		LEAP:
			# FUN_00516C10
			_touched = _touched or not _touching().is_empty()
			_fly()
			if not (_touched and _grab()) and not _aloft:
				_land()
		LANDED:
			# FUN_00516CD0
			if _played == 5 and _frame >= float(int(_frames[CLIPS[5][0]]) - 1):
				state = SITS if _touched else GETS_UP
				_enter(20 if _touched else 7)
				leaps = leaps and _touched
			_fall = HELD
			turn = _away
		SITS:
			# FUN_00516D70
			_fall = HELD
			if returning:
				state = GETS_UP
				_enter(7)
		GETS_UP:
			# FUN_00516DC0
			_lying = false
			_down = false
			_fall = HELD
			if _played == 7 and _frame >= float(int(_frames[CLIPS[7][0]]) - 1):
				state = RETURN
				_enter(1)
				_wait = 0
		DROPPED, THROWN:
			# FUN_00516E40 and FUN_00516EF0
			_next.y += _fall
			if _motion in [16, 17]:
				_enter(19 if state == THROWN else 18)
			if not _aloft:
				_touched = false
				_land()
			turn = _away
		_:
			return false
	return true


func _land() -> void:
	state = LANDED
	_pitch = 0
	_enter(5)
	speed = 0.0
	squad.police.voices.tell(self, squad.kind, EnemyVoices.ATTACKS)


func _waits() -> void:
	# FUN_00517350
	if leaving:
		state = KEEP
		_enter(1)
	elif not asleep:
		state = STARTLED
		_enter(9)
	elif squad.hidden or squad.police.seen(at, float(_numbers["shown"])):
		speed = PACES
		_go_to_end()
	else:
		speed = 0.0


func _go_to_end() -> void:
	# FUN_00516FA0
	var to := _ends[_end] - at
	to.y = 0.0
	var way := Skater.rotate_bams(turn, bearing(to), STEERS) if absf(to.x) >= 0.1 or absf(to.z) >= 0.1 else turn
	if to.length() <= float(_numbers["loose"]):
		_end = 1 - _end
	_next += toward(way) * speed + Vector3.UP * _fall
	_head = clampi(Skater.wrap_bams(Skater.rotate_bams(_head, Skater.wrap_bams(squad.turn - way), HEAD_STEP)), -HEAD_MOST, HEAD_MOST)


func _animate() -> void:
	# the functions at 0x90E638
	if _played != _motion:
		_faded = _figure.shown
		_fade = 0.8 if _motion in [0, 1, 16] else 0.0
		_frame = 0.0
		_played = _motion
	elif _motion == 1 and speed == 0.0 and _away == turn:
		_enter(0)
	elif _fade > 0.0:
		_fade = maxf(_fade - FADE, 0.0)
		if _motion == 1:
			_plays(TROT, 1.0, false)
		elif _motion == 16 and _fade <= 0.0:
			_enter(17)
	elif _motion == 1:
		_plays(GALLOP if speed > RUNS else TROT, 1.0, false)
	elif CLIPS.has(_motion):
		_plays(CLIPS[_motion][0], float(_frames[CLIPS[4][0]]) / float(_numbers["leap_ticks"]) if _motion == 4 else 1.0, CLIPS[_motion][1])
	elif _motion == 17:
		_plays(HANGS[maxi(holds, 0)], 1.0, false)
	if _motion == 0 and ((at.x - was.x) * (at.z - was.z) != 0.0 or _away != turn):
		_enter(1)
	var clip: int = CLIPS[_played][0] if CLIPS.has(_played) else HANGS[maxi(holds, 0)] if _played in [16, 17] else GALLOP if speed > RUNS and _fade <= 0.0 else TROT
	var pose := _figure.pose(clip, minf(_frame, float(int(_frames[clip]) - 1)))
	if _played == 8 and _head != 0:
		pose = _figure.over(pose, _figure.pose(HEAD, _head_frame()), _moved[HEAD])
	_figure.show(_figure.mix(pose, _faded, _fade) if _fade > 0.0 else pose)


func _plays(clip: int, rate: float, stays: bool) -> void:
	_frame += rate
	if _frame > float(int(_frames[clip]) - 1):
		_frame = float(int(_frames[clip]) - 1) if stays else fmod(_frame, float(_frames[clip]))


func _head_frame() -> float:
	# FUN_005175F0
	return float(HEAD_MOST - _head) / HEAD_MOST * 9.0 if _head > 0 else 19.0 - float(_head + HEAD_MOST) / HEAD_MOST * 10.0
