class_name Flock
extends Post
# Flyers and the way they go together (FUN_00522AB0): along a ring of places towards the player, they pass him, turn, hang in the air and shoot
# or come down to rest.
const TURNS := 1                       # what is done at a place (+0x14): 1 the other way round, 2 fast from here, 4 shooting from here
const FAST := 2
const SHOOTS := 4
const RESTS := 8
const ENTRY := 0x10
const LEVEL_OFF := 20.0
const SLOWS := 1.85185
const LOOP := 0x333
const SPEEDS := 2.77778
const ABOVE := 15.0
const WAITS_TICKS := 60
const WAITS_MORE := 150
const DOWN := 99
enum {SETS_OFF, SLEEPS, COMES, CHOOSES, FLIES, MEETS, PASSES, LOOPS, HANGS, RUSHES, LANDS, STANDS, GOES, SETTLES}

var pitch := 0
var speed := 0.0
var asleep := true
var fast := false                      # flag 0x800000
var falling := true                    # flag 0x80
var _fires := false                    # flag 0x400000
var _lands := false                    # flag 0x100000
var _cruises := false                  # flag 0x10000
var _hovers := false                   # flag 0x20000
var _dazed := false                    # flag 0x2000
var _path: Array
var _index := 0                        # +0x84
var _past := 0                         # +0x80
var _way := 0                          # +0xA8
var _way_was := 0                      # +0xAC
var _ahead := false                    # +0xB0
var _brake_far := 0.0
var _down: Vector3                     # +0xB4
var _face := 0                         # +0xC0
var _places: Array
var _does := SETS_OFF
var _back := SETS_OFF
var _step := 0
var carried := {}                      # the spot on the first one (+0x108)
var _just := false                     # flag 0x4000
var _count := 0


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	numbers = made["numbers"]
	_wake = int(data["wake"])
	_near = data["near"]
	_path = data["path"]
	_places = made["places"][int(data["count"]) - 1]
	at = _place(0)
	_was = player.global_position
	for i in int(data["count"]):
		var flyer := Flyer.new()
		add_child(flyer)
		flyer.setup(self, made, at, 0)
		members.append(flyer)


func _place(n: int) -> Vector3:
	return Vector3(_path[n][0], _path[n][1], _path[n][2])


func _flags(n: int) -> int:
	return int(_path[n][5])


func _go(does: int) -> void:
	_does = does
	_step = 0
	_count = 0


func _tell(what: int) -> void:
	for member: Flyer in members:
		member.told |= what


func tick() -> void:
	if leaving:
		if asleep or members.all(func(m: Flyer) -> bool: return m.unseen):
			gone = true
			return
		if _does != GOES:
			_go(GOES)
	_act()
	var frame := Transform3D(Basis(Vector3.UP, float(turn + 0x8000) / 65536.0 * TAU) * Basis(Vector3.RIGHT, float(pitch) / 65536.0 * TAU), at)
	for i in members.size():
		(members[i] as Flyer).slot = frame * Vector3(_places[i][0], _places[i][1], _places[i][2])
	_direct()
	_ticks += 1
	for member in members:
		member.tick()
	if not carried.is_empty():
		police.spots.move(carried, Transform3D(members[0].basis, members[0].at), (members[0] as Flyer).on_ground())
	_was = player.global_position


func _act() -> void:
	match _does:
		SETS_OFF:
			# FUN_00524510
			speed = float(_path[0][3])
			_choose()
			fast = false
			_fires = false
			_lands = false
			var to := _place(1) - at
			turn = Officer.bearing(to)
			pitch = 0 if to.y >= 0.0 else 0x8000
			_go(SLEEPS)
		SLEEPS:
			if _wakes():
				asleep = false
				_go(COMES)
		COMES:
			_come()
		CHOOSES:
			_decide()
		FLIES:
			if _poised(false) and _fly():
				_choose()
				_go(CHOOSES)
		MEETS:
			# FUN_005247E0
			if _poised(false):
				if _step == 0:
					attacks = attacks or _fires
					_step = 1
				elif _fly():
					_choose()
					attacks = false
					_go(CHOOSES)
		PASSES:
			if _poised(false):
				if _fly():
					_choose()
				_count += 1
				if _count > int(numbers["passes"]):
					_go(CHOOSES)
		LOOPS:
			_loop()
		HANGS:
			_hang()
		RUSHES:
			# FUN_00524940
			if _poised(false):
				if _step == 0:
					_tell(Flyer.TOLD_FAST)
					_step = 1
				if _fly():
					_choose()
					if not fast:
						_go(CHOOSES)
		LANDS:
			if _poised(false) and _fly():
				_go(STANDS)
		STANDS:
			_stand()
		GOES:
			# FUN_00524010
			if _poised(true):
				if _step == 0:
					_count += 1
					if _count >= int(numbers["leaves"]):
						_tell(Flyer.TOLD_LEAVE)
						_step = 1
				else:
					at.y += float(numbers["rises"])
		SETTLES:
			_settle()


func _poised(hovering: bool) -> bool:
	# FUN_005232D0: they lie in the air to fly and stand in it to hang, and change between the two first
	if _hovers if hovering else _cruises:
		return true
	var does := _does
	_hovers = hovering
	_cruises = not hovering
	_go(SETTLES)
	_back = does
	return false


func _settle() -> void:
	# FUN_005240E0
	if _step == 0:
		if speed < float(numbers["still"]):
			_tell(Flyer.TOLD_CRUISE if _cruises else Flyer.TOLD_HOVER)
			_step = 1
			return
		speed = maxf(speed - float(numbers["loss"]), 0.0)
		_move()
		return
	_count += 1
	if _count - 1 > int(numbers["settles"]):
		_go(_back)
		if _cruises:
			speed = SPEEDS
	elif speed > 0.0:
		_move()


func _come() -> void:
	# FUN_00524660: straight up or down to the height of the first place
	if _step == 0:
		var to := _place(_index).y
		if pitch == 0:
			at.y += speed
			_step = 1 if at.y > to - LEVEL_OFF else 0
		else:
			at.y -= speed
			_step = 1 if at.y < to + LEVEL_OFF else 0
	elif _fly():
		_choose()
		_go(CHOOSES)


func _near_player() -> bool:
	return player.global_position.distance_to(at) <= float(numbers["range"])


func _decide() -> void:
	# FUN_00523730
	if fast:
		_go(RUSHES)
		return
	if not _near_player():
		for member in members:
			member.shoots = false
		_go(LANDS if _lands else FLIES if _way == _way_was else LOOPS)
		return
	# FUN_005233B0
	var way := toward(pitch, turn)
	_ahead = (player.global_position - at).dot(way) >= 0.0
	if way.dot(Vector3(sin(player.heading), 0.0, cos(player.heading))) >= 0.0:
		_go(HANGS if _ahead else PASSES)
	else:
		_go(MEETS if _ahead else LOOPS)


func _loop() -> void:
	# FUN_00523880: over the head and on the other way
	match _step:
		0:
			if _poised(false):
				pitch = 0
				_step = 1
				_slow_down()
		1:
			_slow_down()
		2:
			_tell(Flyer.TOLD_LOOP)
			_step = 3
			_turn_over()
		3:
			_turn_over()
		4:
			turn = Skater.wrap_bams(turn + 0x8000)
			pitch = 0
			_way_was = _way
			_go(CHOOSES)


func _slow_down() -> void:
	if speed != SLOWS:
		speed = maxf(speed - float(numbers["loss"]), SLOWS) if speed > SLOWS else minf(speed + float(numbers["gain"]), SLOWS)
	if speed == SLOWS:
		_step = 2
	_move()


func _turn_over() -> void:
	pitch += LOOP
	_move()
	if pitch >= 0x8000:
		pitch = 0x8000
		_step = 4


func _hang() -> void:
	# FUN_00523A60: at one place, as high over the player as it takes to shoot at him
	match _step:
		0:
			if _poised(true):
				attacks = attacks or _fires
				_step = 2
				speed = float(numbers["sinks"])
				_down = Vector3(at.x, player.global_position.y, at.z)
		2:
			_reach_down()
			_to_height(_down.y + ABOVE)
			_down.y = player.global_position.y
			if not _near_player():
				attacks = false
				_step = 3
		3:
			if _to_height(_place(_past).y):
				_go(CHOOSES)


func _reach_down() -> void:
	# FUN_00523690 and FUN_00523620
	var hit := police._probe().ground(at, _down, DOWN)
	falling = hit.is_empty()
	if not falling:
		_down = hit["position"]


func _to_height(height: float) -> bool:
	# FUN_00523550
	var off := at.y - height
	speed = float(numbers["sinks"])
	if absf(off) <= float(numbers["close"]):
		return true
	at.y -= signf(off) * minf(speed, absf(off))
	return false


func _stand() -> void:
	# FUN_00523CA0: with the spot on them done they sit there dazed
	if not carried.is_empty() and carried["tagged"] and not _dazed:
		_dazed = true
		_just = true
	match _step:
		0:
			if _poised(true):
				_tell(Flyer.TOLD_LAND)
				speed = float(numbers["sinks"])
				_down = at + Vector3.DOWN * speed
				_step = 2
		2:
			_reach_down()
			at = _down
			_down.y -= float(numbers["sinks"])
			if falling:
				return
			var next := _past
			_past = _index
			_index = next
			_face = turn
			var spot := police.spot_at(at)
			_count = WAITS_TICKS
			if not spot.is_empty():
				_face = Officer.bearing(spot["first"] - at)
				_count += WAITS_MORE if spot["tagged"] else 0
			_step = 3
		3:
			turn = Skater.rotate_bams(turn, _face, int(numbers["turn"]))
			if _just:
				_just = false
				_count = int(numbers["dazed"])
				_tell(Flyer.TOLD_DAZED)
			_count -= 1
			if _count < 1:
				for member: Flyer in members:
					member.told &= ~Flyer.TOLD_DAZED
				_step = 4
		4:
			# FUN_00522DA0
			var want := Officer.bearing(_place(_index) - at)
			turn = Skater.rotate_bams(turn, want, int(numbers["turn"]))
			if turn == want:
				_tell(Flyer.TOLD_CRUISE)
				_go(FLIES)
				speed = SPEEDS
				_hovers = false
				_cruises = true


func carry(mark: Dictionary) -> void:
	carried = police.spots.carry(mark, members[0]._figure.skeleton())


func _fly() -> bool:
	# FUN_00522E50
	var to := _place(_index) - at
	var far := to.length()
	# FUN_00522C90
	var wanted := float(_path[_index][3])
	if far <= _brake_far and wanted < speed:
		speed = maxf(speed - float(numbers["loss"]), wanted)
	if speed < wanted:
		speed = minf(speed + float(numbers["gain"]), wanted)
	if far >= float(numbers["reach"]):
		turn = Skater.rotate_bams(turn, Officer.bearing(to), int(numbers["turn"]))
		pitch = Skater.rotate_bams(pitch, Interceptor._rise(to), int(numbers["turn"]))
	_move()
	return far < float(numbers["reach"])


func _move() -> void:
	at += toward(pitch, turn) * speed


static func toward(up: int, angle: int) -> Vector3:
	# FUN_00544320
	var rise := float(up) / 65536.0 * TAU
	return Officer.toward(angle) * cos(rise) + Vector3.UP * sin(rise)


func _step_on(n: int, by: int) -> int:
	return posmod(n + by, _path.size())


func _skip(n: int, by: int) -> int:
	# the next place that is no entry and no place to rest
	n = _step_on(n, by)
	while _flags(n) & (RESTS | ENTRY):
		n = _step_on(n, by)
	return n


func _choose() -> void:
	# FUN_00524220
	_past = _index
	if fast or _does == PASSES:
		_index = _skip(_index, _way)
		_lands = false
	else:
		_pick_way()
		var n := _index
		while true:
			var after := _step_on(n, 1)
			if _flags(after) & RESTS and not _lands:
				if player.global_position.distance_to(at) > float(numbers["range"]):
					_lands = true
					_index = after
					break
			else:
				_lands = false
			n = _step_on(n, _way)
			if not _flags(n) & (RESTS | ENTRY):
				_index = n
				break
	var flags := _flags(_past)
	var on := (_way < 1) if flags & TURNS else (_way > 0)
	if flags & FAST:
		fast = on
		if on and _lands:
			_lands = false
			_index = _step_on(_index, -1 if flags & TURNS else 1)
	if flags & SHOOTS:
		_fires = on
	# FUN_00522FB0
	var loss: float = numbers["loss"]
	var count := ceilf((speed - float(_path[_index][3])) / loss) + 1.0
	_brake_far = (speed - loss * 0.5 * count) * count


func _pick_way() -> void:
	# FUN_00523070: round the ring the shorter way to the place next to the player
	_way_was = _way
	var to := -1
	var nearest := INF
	for n in _path.size():
		var far := player.global_position.distance_to(_place(n))
		if not _flags(n) & (RESTS | ENTRY) and far < nearest:
			nearest = far
			to = n
	if to == _past:
		return
	var up := _past
	var down := _past
	var forward := 0.0
	var backward := 0.0
	while true:
		if up == to:
			if forward <= backward:
				_way = 1
				return
		else:
			forward += float(_path[up][4])
			up = _skip(up, 1)
		if down == to:
			if backward <= forward:
				_way = -1
				return
		else:
			down = _skip(down, -1)
			backward += float(_path[down][4])
