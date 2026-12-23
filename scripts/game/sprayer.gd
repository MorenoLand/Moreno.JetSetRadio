class_name Sprayer
extends Officer
# A member of a squad that does not leap (FUN_0050E110): it blows at the player from where it stands, with its aim a moment behind him, and now
# and then into the air.
const DRAWS := 24
const BLOWING := 25
const LOWERS := 26
const WAKES := 30                      # the ticks it blows when it is startled, at the player, and as one of the elite
const AT_HIM := 90
const AT_HIM_ELITE := 150
const ODDS := 0.00166667               # how often it blows into the air
const TIMES := 4                       # how often in a row, and what is between
const BETWEEN := 149
const NOZZLE := Vector3(-1.6, -9.7, 1.0)
const THROUGH := Vector3(-1.83, -10.7, 1.0)
const ABOVE := 10.0
const UP := 31                         # what lifts and turns the arms
const DOWN := 28
const LEFT := 29
const RIGHT := 30
const SWEEP := 0x71C
enum {SPRAYS = 40, LOWERED, AIMS, SWEEPS, WATCHES}

var _stream: Stream
var _made: Dictionary
var _lasts := 0
var _late := 0                         # +0x284
var _times := 0
var _which := 0
var _tilt := 0                         # +0x278
var _sweep := 0                        # +0x280, and +0x27C where it goes
var _sweep_to := 0
var _watched := 0


func setup(owner_squad: Squad, kind: Dictionary, place: Vector3, facing: int) -> void:
	super(owner_squad, kind, place, facing)
	_made = kind


func tick() -> void:
	super()
	if _stream:
		var frame := _figure.skeleton().global_transform * _figure.skeleton().get_bone_global_pose(CHEST)
		_stream.tick(frame * NOZZLE, frame * THROUGH, squad.balls)


func shocks(_balls: Array) -> bool:
	return not off and _stream != null and _stream.touches()


func _acts() -> bool:
	match state:
		WAIT:
			_waits()
		STARTLED:
			# FUN_0050E3D0
			if _frame >= int(_frames[0]) - 1 and _is_out():
				_drop()
				state = KEEP
				_enter(0)
		KEEP:
			_keeps()
		CROUCH:
			# FUN_0050E530
			state = SPRAYS
			_enter(DRAWS)
			_drop()
			_late = randi() % Police.TRAIL
			_lasts = AT_HIM_ELITE if squad.kind == Squad.SPRAYERS[1] else AT_HIM
			_face_him()
		SPRAYS:
			_sprays()
		LOWERED:
			# FUN_0050E730
			if _motion != LOWERS:
				leaps = false
				state = KEEP
				_enter(0)
		AIMS:
			_aims()
		SWEEPS:
			# FUN_0050E930
			if _motion == LOWERS or _breaks_off():
				_sweep_to = 0
				_watched = 0
				state = WATCHES
		WATCHES:
			_watches()
		_:
			return false
	return true


func _waits() -> void:
	# FUN_0050E2D0
	if leaving:
		state = KEEP
		_enter(1)
	elif not asleep:
		state = STARTLED
		_enter(9)
		_drop()
		_blow(WAKES)
	else:
		_meet()
		state = AIMS if state == WAIT and randf() < ODDS else state


func _keeps() -> void:
	# FUN_0050E440
	_go()
	if leaps:
		state = CROUCH
	elif sprayed:
		state = STUNNED
		_enter(DAZE)
		speed = 0.0
	else:
		_meet()
		state = AIMS if state == KEEP and in_place and speed == 0.0 and randf() < ODDS else state


func _sprays() -> void:
	# FUN_0050E600: at where he was some ticks ago
	_face_him()
	_tilt = _tilt_to(squad.police.trail[_late] - at - Vector3.UP * ABOVE)
	_late = (_late + 1) % Police.TRAIL
	if _motion == LOWERS or _breaks_off():
		state = LOWERED


func _aims() -> void:
	# FUN_0050E770
	state = SWEEPS
	_enter(DRAWS)
	_drop()
	_which = randi() % 3 if _times == 0 else (_which + 1) % 4
	_times += 1
	var aim_at: Array = _made["aims"][_which]
	_lasts = int(aim_at[3])
	var way := Basis(Vector3.UP, float(turn + 0x8000) / 65536.0 * TAU) * Vector3(aim_at[0], aim_at[1], aim_at[2]) - Vector3.UP * ABOVE
	_tilt = _tilt_to(way)
	_sweep = 0
	_sweep_to = Skater.wrap_bams(turn - bearing(way))


func _watches() -> void:
	# FUN_0050E990
	if _motion == LOWERS:
		return
	leaps = false
	if not (leaving or sprayed):
		if squad.speed == 0.0 and _times < TIMES:
			_watched += 1
			state = AIMS if _watched > BETWEEN else state
			return
		if asleep:
			state = WAIT
			_times = 0
			return
	_times = 0
	state = KEEP
	_enter(0)


func _breaks_off() -> bool:
	if not (leaving or sprayed):
		return false
	if _stream:
		_stream.stops = true
	return true


func _face_him() -> void:
	# FUN_0051BF80
	var to := squad.player.global_position - at
	if not leaps and not squad.attacks:
		turn = Skater.rotate_bams(turn, squad.turn, int(_numbers["turn"]))
	elif absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
		turn = Skater.rotate_bams(turn, bearing(to), int(_numbers["turn"]))


func _tilt_to(way: Vector3) -> int:
	return Skater.angle_bams(atan2(way.y, Vector2(way.x, way.z).length()))


func _blow(ticks: int) -> void:
	_stream = Stream.new()
	add_child(_stream)
	_stream.setup(squad.police, _made, ticks)


func _drop() -> void:
	if _stream:
		_stream.queue_free()
	_stream = null


func _is_out() -> bool:
	return _stream == null or _stream.state == Stream.GONE


func _animate() -> void:
	# FUN_0050F110, FUN_0050F1B0 and FUN_0050F2A0
	super()
	if _motion == BLOWING:
		if _stream == null:
			_blow(_lasts)
		elif _stream.stops:
			_enter(LOWERS)
	elif _motion == LOWERS and _played == LOWERS and _frame >= int(_frames[MOTIONS[LOWERS][0]]) - 1 and _is_out():
		_drop()
		_enter(8 if asleep else 0)


func _laid(pose: Dictionary) -> Dictionary:
	# FUN_0050EF30 and FUN_0050F000: the arms go up or down and to the side
	if state in [SPRAYS, SWEEPS] and _tilt != 0:
		pose = _over(pose, UP if _tilt > 0 else DOWN, float(_tilt) / 0x4000 if _tilt > 0 else float(-_tilt) / 0x2000)
	if state in [SWEEPS, WATCHES]:
		_sweep = Skater.rotate_bams(_sweep, _sweep_to, SWEEP)
		if _sweep != 0:
			pose = _over(pose, RIGHT if _sweep > 0 else LEFT, absf(float(_sweep)) / 0x4000)
	return pose


func _over(pose: Dictionary, clip: int, part: float) -> Dictionary:
	return _figure.over(pose, _figure.pose(clip, (float(_frames[clip]) - 1.0) * minf(part, 1.0)), _moved[clip])
