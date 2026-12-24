class_name Captain
extends Squad
# The captain, who comes alone (FUN_0052B0D0): he walks from place to place and looks at the spots there, goes after the player when he sees
# him, and draws his gun. A spot sprayed on his back leaves him dazed.
const BODY_LOW := Vector3(0.0, 2.419, 0.237)
const BODY_HIGH := Vector3(0.0, 13.16, 0.77)
const BODY_GIRTH := 2.4385
const HAND := 10
const GUN := Vector3(-0.1463, -4.0, 1.4832)
const GUN_GIRTH := 3.0
const UNASKED := 4                     # his first shots go by
const LAST := -3
const AWAY := 89
const LOOKS := 210
const RESTS := 60
const FIRES_FROM := 7.0
const ASKS_FROM := 10.0
const ALONG := 15                      # how long he keeps to a wall
const STEP := 0.2
const RUNS := 0.36
const EASE := 0.1
const FIDGETS := 0.1
const LEAN := 0                        # motions of his list
const STAND := 14
const WALK := 21
const RUN := 6
enum {SETS_OFF, SLEEPS, PICKS, WAY, TO_PLACE, CHASE, BACK_IN, DRAWS, FIRES, PUTS_AWAY, CALLS, AT_PLACE, LOOKS_ROUND, DISMISSED, GOES, SPRAYED, DAZED,
	ON, ON_FAR, ON_RISE, OVER, OVER_FAR, OVER_RISE}
enum {STANDS, WALKS, HALTS, CALLING, NONE, DRAWING, FIRING, LOWERS, LOOKING, RESTING, FIDGET, FALLS_ON, FALLS_ON_FAR, RISES_ON, FALLS_OVER, FALLS_OVER_FAR, RISES_OVER, SITS}
# the clips that play one motion through, and the clip after it (-1: it goes on)
const THROUGH := {LOOKING: [1, RESTING], RESTING: [14, RESTING], FIDGET: [15, RESTING], FALLS_ON: [18, RISES_ON], FALLS_ON_FAR: [19, RISES_ON], RISES_ON: [4, STANDS],
	FALLS_OVER: [16, RISES_OVER], FALLS_OVER_FAR: [17, RISES_OVER], RISES_OVER: [3, STANDS], SITS: [1, -1]}
# what the arms do while he draws, fires and lowers the gun: with one hand or the other
const ENGINE_VOICE := 3                # of his voices the one that goes on while he moves
const ARMS := {DRAWING: [11, 8], FIRING: [12, 9], LOWERS: [13, 10]}

var off := false
var was: Vector3
var _figure := Figure.new()
var _fire_light: MuzzleFlash
var _frames: Array
var _moved: Array
var _round: Array                      # his places, and which one is next
var _place := 1
var _then: int = PICKS                     # +0x74
var _goal: Vector3                     # +0xD4: the player when _follows
var _follows := false
var _hunts := false                    # flag 0x100000
var _draws := false                    # flag 2
var _calls := false                    # flag 0x10000
var _leaves := false
var _seen := {}                        # +0x170: the spot at the place he came to
var _face := 0                         # +0xC0
var _pitch := 0
var _spent := false                    # flag 0x400000
var _wait := 0                         # +0x98
var _left := 0                         # +0xA8: shots
var _hand := 0                         # +0xAC
var _asked := false
var _sure := false
var _push: Vector3
var _away := 0
var _yaw_was := 0                      # +0xC4
var _by_wall := 0                      # +0xD8
var _wall_at: Vector3
var _side := 0
var _clip: int = RESTING
var _clip_was := -1
var _started := false
var _base := STAND
var _frame := 0.0
var _arm_frame := 0.0
var _stride := 0.0                     # +0x148
var _runs := 0.0                       # +0x14C
var _fade := 0.0
var _faded := {}
var _shown_at: Vector3
var _shown_turn := 0


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	_numbers = made["numbers"]
	_frames = made["frames"]
	_moved = made["moved"]
	_wake = int(data["wake"])
	_near = data["near"]
	_round = data["round"]
	probe.world = skater.probe.world
	probe.typed = skater.probe.typed
	probe.body = skater.probe.body
	at = _spot_of(0)
	turn = int(_round[0][3])
	_goal = _spot_of(_place % _round.size())
	_next = at
	_known = at
	_shown_at = at
	was = at
	_was = player.global_position
	var node := Assets.model(str(made["file"]))
	add_child(node)
	_figure.bind(node)
	_figure.sample(_frames)
	_fire_light = MuzzleFlash.of(kind, _figure)
	if _fire_light:
		add_child(_fire_light)
	visible = false


func _spot_of(n: int) -> Vector3:
	return Vector3(_round[n][0], _round[n][1], _round[n][2])


func bodies() -> Array:
	return [self]


func carry(mark: Dictionary) -> void:
	carried = police.spots.carry(mark, _figure.skeleton())


func strikes() -> bool:
	return not hidden and at.distance_to(player.global_position) < Officer.STRIKES and state < ON


func limbs() -> Array:
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	var out := [[frame * BODY_LOW, frame * BODY_HIGH, BODY_GIRTH]]
	if _draws:
		var hand := _figure.skeleton().global_transform * _figure.skeleton().get_bone_global_pose(HAND) * GUN
		out.append([hand, hand, GUN_GIRTH])
	return out


func dismiss() -> void:
	_leaves = true


func tick() -> void:
	if _leaves:
		_leaves = false
		state = DISMISSED
	if not _spent and not carried.is_empty() and carried["tagged"]:
		_spent = true
		state = SPRAYED
	was = at
	_step_on_ground()
	_act()
	_animate()
	visible = not hidden
	position = at
	rotation.y = float(turn) / 65536.0 * TAU
	if _fire_light:
		_fire_light.tick(_clip == FIRING)
	if not carried.is_empty():
		police.spots.move(carried, Transform3D(Basis(Vector3.UP, rotation.y), at), not hidden)
	_was = player.global_position
	# FUN_0052B0D0
	if speed == 0.0:
		police.voices.hush(self, ENGINE_VOICE)
	else:
		police.voices.say(self, EnemyVoices.SHARED + 6, ENGINE_VOICE)


func _step_on_ground() -> void:
	# FUN_0052A730: he turns and tilts the way he really went
	var before := at
	_ground()
	if speed == 0.0 and _fall == 0.0:
		return
	var went := at - before
	if absf(went.x) >= 0.1 or absf(went.z) >= 0.1:
		_pitch = Skater.rotate_bams(_pitch, Interceptor._rise(went), int(_numbers["turn"]))
		turn = Skater.rotate_bams(turn, Officer.bearing(went), int(_numbers["turn"]))
	if _aloft:
		_pitch = 0


func _act() -> void:
	match state:
		SETS_OFF:
			state = SLEEPS
		SLEEPS:
			# FUN_005299F0: he does not appear where the camera looks
			if not police.seen(at, float(_numbers["shown"])):
				hidden = false
				state = PICKS
				_clip = STANDS
		PICKS:
			_pick()
		WAY:
			_clip = WALKS
			_quicken(float(_numbers["pace"]))
			_ticks += 1
			if _ticks - 1 > int(_numbers["follow"]):
				state = PICKS
			if not _on_way():
				state = PICKS
			_notice()
			_met()
		TO_PLACE:
			# FUN_0052BB30
			_clip = WALKS
			_quicken(float(_numbers["pace"]))
			var far := _toward_goal()
			if far < 0.0:
				state = PICKS
			elif far <= float(_numbers["there"]):
				state = AT_PLACE
				_seen = police.spot_at(at)
			_notice()
			_met()
		CHASE:
			_chase()
		BACK_IN:
			# FUN_0052BDE0
			_clip = WALKS
			_quicken(float(_numbers["pace"]))
			_toward_goal()
			_box = _box_at(at)
			if _box >= 0:
				state = PICKS
				_follows = true
			_met()
		DRAWS:
			# FUN_0052B3C0
			if _wait == 0:
				_wait = 1
				_left = int(_numbers["shots"])
				_clip = DRAWING
				police.voices.say(self, 0x110002)
				_hand = randi() % 2
			_wait += 1
			if _wait - 1 >= int(_numbers["draws"]):
				state = FIRES
				_wait = int(_numbers["first"])
			_quicken(float(_numbers["chase"]))
			_toward_goal()
		FIRES:
			_fire()
		PUTS_AWAY:
			# FUN_00529A70
			_wait += 1
			if _wait == 1:
				_clip = LOWERS
				speed = 0.0
				police.voices.say(self, 0x110004 if player.ending != 0 else 0x110003, 0, true)
				_follows = true
			elif _wait - 1 > AWAY:
				state = PICKS
				_draws = false
				_wait = 0
		CALLS:
			# FUN_0052C290
			_clip = HALTS
			var pace := 0.0
			if speed > 0.0:
				speed -= float(_numbers["loss"])
				if speed >= 0.0:
					_toward_goal()
					pace = speed - float(_numbers["gain"])
				speed = pace
			_met()
			_wait += 1
			if _wait > int(_numbers["called"]) and state == CALLS:
				_calls = false
				_wait = 0
				state = _then
		AT_PLACE:
			# FUN_0052C360: on to the next place; he turns to a spot here, and looks longer when it has been sprayed
			state = LOOKS_ROUND
			speed = 0.0
			_place = (_place + 1) % _round.size()
			_goal = _spot_of(_place)
			_follows = false
			_face = turn
			_seen = {} if is_same(_seen, carried) else _seen
			if not _seen.is_empty():
				_face = Officer.bearing(_seen["first"] - at)
			var sprayed: bool = not _seen.is_empty() and (_seen["tagged"] or int(_seen["count"]) > 0)
			_clip = LOOKING if sprayed else RESTING
			_wait = LOOKS if sprayed else RESTS
			if sprayed:
				police.voices.say(self, 0x110003, 0, true)
			_met()
		LOOKS_ROUND:
			turn = Skater.rotate_bams(turn, _face, int(_numbers["turn"]))
			_wait -= 1
			if _wait < 1:
				state = PICKS
				_clip = STANDS
			_met()
		DISMISSED:
			# FUN_00529B70 and FUN_00506840
			_way = police.zones.out_of(_box, player.global_position) if not hidden and police.zones and _box >= 0 and at.distance_to(player.global_position) <= float(_numbers["shown"]) else []
			gone = _way.is_empty()
			state = GOES
			_clip = WALKS
		GOES:
			# FUN_0052B530
			_hurry_off()
		SPRAYED:
			# FUN_0052C520
			police.voices.say(self, 0x110003, 0, true)
			speed = 0.0
			_follows = true
			_draws = false
			_wait = 0
			state = DAZED
			Achievements.add("captains", Achievements.FIVE, Achievements.COPS)
			_clip = SITS
			_met()
		DAZED:
			_wait += 1
			if _wait > int(_numbers["dazed"]):
				state = PICKS
				_clip = STANDS
			_met()
		ON, ON_FAR, OVER, OVER_FAR:
			_slide()
		ON_RISE, OVER_RISE:
			_next.y += _fall
			if _clip != (RISES_ON if state == ON_RISE else RISES_OVER):
				state = CALLS if _calls else PICKS
				_clip = HALTS if _calls else STANDS


func _box_at(there: Vector3) -> int:
	return police.zones.box_of(there) if police.zones else -1


func _slow() -> void:
	speed = maxf(speed - float(_numbers["loss"]), 0.0)


func _quicken(most: float) -> void:
	speed = minf(speed + float(_numbers["gain"]), most) if speed < most else most


func _to() -> Vector3:
	return player.global_position if _follows else _goal


func _pick() -> void:
	# FUN_0052B7E0 and FUN_00506760
	_ticks = 0
	if police.box < 0 and _hunts:
		_slow()
		if _aloft:
			_next.y += _fall
		return
	_box = _box_at(at)
	if _box >= 0:
		var to := _box_at(_to())
		_way = police.zones.way(_box, to, at, _to()) if to >= 0 and to != _box else []
		state = WAY if not _way.is_empty() else CHASE if _hunts else TO_PLACE
		_met()
		return
	var home := _box_at(_known)
	if home >= 0:
		_goal = police.zones.middle(home)
		_follows = false
		state = BACK_IN
		return
	_slow()


func _notice() -> void:
	# FUN_005050B0
	if not _hunts and _wakes():
		state = CHASE
		_follows = true
		_hunts = true
		police.voices.say(self, 0x110000 + randi() % 2, 0, true)


func _on_way() -> bool:
	# FUN_0052A220: from crossing to crossing, false when there is none left
	if _way.is_empty():
		return false
	var to: Vector3 = _way[0][1] - _next
	to.y = 0.0
	if absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
		turn = Skater.rotate_bams(turn, Officer.bearing(to), int(_numbers["turn"]))
	_next += Officer.toward(turn) * speed + Vector3.UP * _fall
	if _box_at(at) >= 0:
		_known = at
	if to.length_squared() <= speed * speed:
		_box = int(_way[0][0])
		_way.pop_front()
		if _way.is_empty():
			speed = 0.0
	return not (state == GOES and _way.size() < 2)


func _toward_goal() -> float:
	# FUN_0052A420: the way that is left, -1 at the edge of the boxes
	var to := _to() - _next
	to.y = 0.0
	var far := to.length()
	var his := absf(player.speed / Skater.TICK) if _hunts else 0.0
	if far < float(_numbers["stop" if _hunts else "near"]):
		_slow()
		if his < speed:
			speed = maxf(speed - float(_numbers["loss"]), his)
	if far < float(_numbers["close"]):
		return far - speed
	_yaw_was = turn
	if _by_wall > 0:
		_by_wall -= 1
	elif _blocked == Vector3.ZERO:
		if absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
			turn = Skater.rotate_bams(turn, Officer.bearing(to), int(_numbers["turn"]))
	else:
		var stuck := at.distance_to(_wall_at) <= float(_numbers["close"])
		turn = Officer.along_wall(_blocked, turn, _side if stuck else 1)
		_side = _side if not stuck else 0 if _side else 1
		_by_wall = ALONG
		_wall_at = at
	var next := _next + Officer.toward(turn) * speed + Vector3.UP * _fall
	if state != BACK_IN:
		var box := _box_at(next)
		if box < 0:
			return -1.0
		_known = at
		_box = box
	_next = next
	return far - speed


func _chase() -> void:
	# FUN_0052BCD0
	_clip = WALKS
	_quicken(float(_numbers["pace"]))
	var far := _toward_goal()
	if far >= 0.0 and _box == police.box:
		if far <= float(_numbers["reach"]):
			state = DRAWS
			_draws = true
			_wait = 0
			return
		# FUN_0052AC80
		_wait += 1
		if _wait > int(_numbers["after"]):
			_calls = true
			_then = state
			state = CALLS
			_wait = 0
	else:
		state = PICKS
	_met()


func _fire() -> void:
	# FUN_0052BEB0: he asks before a shot whether it can hit, and the first ones never do
	if _draws:
		_quicken(float(_numbers["chase"]))
		var far := _toward_goal()
		if far <= float(_numbers["reach"]) and player.ending == 0 and police.box >= 0:
			police.escape.chased_by(kind, members.size(), at.distance_to(player.global_position))
			_met()
			if state != FIRES:
				return
			_wait -= 1
			if _wait >= 0:
				if _wait > int(_numbers["asks"]) or _left > UNASKED or _left < 0:
					return
				if not _asked:
					_asked = true
					_sure = police.clear(at + Vector3.UP * ASKS_FROM)
				elif _sure:
					_sure = player.can_be_shot()
				return
			_clip = FIRING
			police.voices.say(self, 0x110005 if _left >= 1 else 0x110006, 2, true)
			if _left >= 1:
				police.fire(at + Vector3.UP * FIRES_FROM, _sure and _left <= UNASKED)
				_asked = false
				_sure = false
				_started = false
			_left -= 1
			if _left > LAST:
				_wait = int(_numbers["between"])
				return
	state = PUTS_AWAY
	_wait = 0


func _hurry_off() -> void:
	var pace := float(_numbers["pace"]) * 2.0
	if speed < pace:
		speed = minf(speed + float(_numbers["gain"]) * 2.0, pace)
	if not _on_way() or not police.seen(at, float(_numbers["shown"])):
		gone = true
		speed = 0.0


func _met() -> void:
	# FUN_0052B710: the player runs him over
	if hidden or not touchable() or at.distance_to(player.global_position) >= Officer.STRIKES:
		return
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	var hit := Officer.deepest(balls, frame * BODY_LOW, frame * BODY_HIGH, BODY_GIRTH)
	var side := Officer.side_of(hit, at, turn) if not hit.is_empty() else -1
	if not side in [0, 1]:
		return
	# FUN_0052AE50 and FUN_0052ACE0
	var over := side == 0
	var far := (hit["now"] as Vector3).distance_to(hit["was"]) - speed >= Officer.FAST
	_push = Officer.pushed(hit, at, turn, speed)
	turn = Skater.rotate_bams(turn, Officer.bearing(-_push if over else _push), Officer.TURN)
	_away = turn
	speed = Officer.FAST if far else Officer.SLOW
	_fall = 0.0
	state = (OVER_FAR if far else OVER) if over else (ON_FAR if far else ON)
	_clip = (FALLS_OVER_FAR if far else FALLS_OVER) if over else (FALLS_ON_FAR if far else FALLS_ON)


func _slide() -> void:
	# FUN_00529C00 to FUN_0052A050
	var over := state in [OVER, OVER_FAR]
	if speed != 0.0:
		_next += _push * speed + Vector3.UP * _fall
		turn = Skater.rotate_bams(_away, Officer.bearing(-_push if over else _push), Officer.TURN)
		_away = turn
		speed = maxf(speed - Officer.SLIDE, 0.0)
	if _clip in [RISES_ON, RISES_OVER]:
		state = OVER_RISE if over else ON_RISE
		speed = 0.0


func _animate() -> void:
	# FUN_0052C650 with the functions at 0x90FC78
	if hidden:
		return
	if _clip != _clip_was:
		_clip_was = _clip
		_started = false
		_frame = 0.0
		_fade = 0.0
	var first := not _started
	_started = true
	var pose := {}
	var over := -1
	if THROUGH.has(_clip):
		_base = THROUGH[_clip][0]
		if not first:
			var ended := _forward(_base, int(THROUGH[_clip][1]) >= 0)
			if ended and _clip == RESTING:
				if randf() < FIDGETS:
					_clip = FIDGET
				else:
					_frame = 0.0
			elif ended and int(THROUGH[_clip][1]) >= 0:
				_clip = THROUGH[_clip][1]
	elif ARMS.has(_clip):
		over = ARMS[_clip][_hand]
		if first and _clip == FIRING:
			_fire_light.start()
		_arm_frame = 0.0 if first else minf(_arm_frame + 1.0, float(int(_frames[over]) - 1))
		if speed == 0.0:
			_base = STAND if _clip != FIRING or absi(Skater.wrap_bams(_yaw_was - turn)) < 0xB6 else WALK
			_forward(_base, false)
		else:
			pose = _strides()
		if _clip == LOWERS and _arm_frame >= float(int(_frames[over]) - 1):
			_clip = WALKS
	else:
		match _clip:
			STANDS:
				_base = STAND
				if first:
					_fade_from()
				elif not _fades():
					_forward(_base, false)
				if at.x != _shown_at.x and at.z != _shown_at.z or _shown_turn != turn:
					_clip = WALKS
			WALKS:
				_base = WALK
				if first:
					_fade_from()
					_stride = fmod(_stride + 1.0, float(_frames[WALK]))
					_runs = 0.0
				elif speed == 0.0 and _shown_turn == turn:
					_clip = STANDS
				elif _fades():
					_runs = 0.0
				else:
					pose = _strides()
				_frame = _stride
			HALTS:
				_base = 7
				if at.x == _shown_at.x and at.z == _shown_at.z:
					_clip = CALLING
				else:
					_stride = fmod(_stride + 1.0, float(_frames[_base]))
				_frame = _stride
			CALLING:
				_base = 20
				if first:
					_fade_from()
					speed = 0.0
				elif not _fades():
					_forward(_base, false)
	if pose.is_empty():
		pose = _figure.pose(_base, _frame)
	if _fade > 0.0:
		pose = _figure.mix(pose, _faded, _fade)
	if over >= 0:
		pose = _figure.over(pose, _figure.pose(over, _arm_frame), _moved[over])
	if _pitch != 0:
		pose = _figure.over(pose, _figure.pose(LEAN, _lean_frame()), _moved[LEAN])
	_figure.show(pose)
	_shown_at = at
	_shown_turn = turn


func _forward(motion: int, ends: bool) -> bool:
	_frame += 1.0
	if _frame <= float(int(_frames[motion]) - 1):
		return false
	_frame = float(int(_frames[motion]) - 1) if ends else fmod(_frame, float(_frames[motion]))
	return true


func _fade_from() -> void:
	_faded = _figure.shown
	_fade = 0.0 if _faded.is_empty() else 1.0 - STEP


func _fades() -> bool:
	if _fade <= 0.0:
		return false
	_fade = maxf(_fade - STEP, 0.0)
	return true


func _strides() -> Dictionary:
	# FUN_0052CA70: between walking and running, by how fast he is
	var wanted := minf(speed * RUNS, 1.0)
	_runs = wanted if absf(wanted - _runs) < EASE else _runs + EASE * signf(wanted - _runs)
	_stride = fmod(_stride + 1.0, float(_frames[WALK]))
	return _figure.mix(_figure.pose(WALK, _stride), _figure.pose(RUN, _stride), _runs)


func _lean_frame() -> float:
	# FUN_0052C810
	var up := _pitch & 0xFFFF
	if up < 0x8001:
		return maxf(float(0x2000 - up) / 0x2000 * 6.0, 0.0)
	return clampf(10.0 - float(up - 0xEE39) * 4.0 * 0.000219732, 6.0, 10.0)
