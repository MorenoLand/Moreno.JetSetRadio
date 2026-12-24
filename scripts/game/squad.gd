class_name Squad
extends Node3D
# A squad of enemies on foot: where it goes (FUN_00521C90) and whose turn it is to leap (FUN_004F72D0).
const INSIDE := 0                      # the tests that wake a squad (0x90A1F4): the player inside four corners,
const AHEAD := 1                       # ahead of it within an angle and a distance,
const ACROSS := 2                      # over a line, or over it one way,
const ONE_WAY := 3
const AROUND := 4                      # near it,
const BEFORE := 5                      # inside four corners that turn with it
const HEAD_ON := 0x1555
const DROPPING := 300                  # how long it waits for those who still come down
const SHOOTERS := 4
const RUN_VOICE := 1                   # a squad speaks with four voices: it sees him with the first
const WARN_VOICE := 2
const SEND_VOICE := 3
const SHOTS := 5
const BOMBERS := 5                     # they blow up,
const SHOCKERS := 23                   # or have current in their hands
const LEAPERS := [BOMBERS, SHOCKERS]
const BRUTE := 6
const RIDER := 12
const PATROL := 11
const HELICOPTERS := [13, 15, 32]
const VANDALS := [18, 19, 20]          # rivals at a wall
const DOGS := 2
const GUNNERS := 7                     # they come by parachute
const SPRAYERS := [9, 25]              # they blow at him, the second kind for longer
enum {ASLEEP, STARTLED, CHOOSE, ON_WAY, STRAIGHT, HOME, ATTACK, CALLED, LEAVES, STUNNED}
enum {READY, SENDS, WAITS, GATHERS}

var probe := WorldProbe.new()
var player: Skater
var balls: Array                       # the spheres of the player now and a tick ago
var police: Police
var kind: int
var state: int = ASLEEP
var speed := 0.0
var attacks := false                   # flag 2
var head_on := false                   # flag 0x800
var stopped := false                   # flag 0x10000
var gone := false
var hidden := true                     # flag 0x100
var at: Vector3
var turn := 0
var members: Array[Officer] = []
var carried := {}                      # the spot on the back of the first of them (+0x108)
var _dazed := false                    # flag 0x2000: it has been sprayed, which works once
var _numbers: Dictionary
var _places: Array
var _wake: int
var _near: Array
var _next: Vector3
var _fall := 0.0
var _aloft := false
var _blocked := Vector3.ZERO
var _known: Vector3                    # the last place inside the boxes
var _box := -1
var _way: Array = []
var _was: Vector3                      # where the player was
var _heading: Vector3                  # the way it goes
var _ticks := 0
var _stood := 0                        # +0x98
var _after := STRAIGHT
var _leader: Squad
var _follower: Squad
var _gap := 0.0                        # +0xA0
var _behind := false                   # flag 0x40: it has come up to the squad it follows
var _loose: float
var _leaving := false
var _attack := READY
var _stands := false                   # flag 8
var _turn_ticks := 0
var _sent := 0
var firing := false                    # flag 0x80000000
var _shots := 0                        # +0x9C
var _salvos := 0
var _next_shot := 0
var _player_was: Vector3
var _player_before: Vector3


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	_numbers = made["numbers"]
	_wake = int(data["wake"])
	_near = data["near"]
	probe.world = skater.probe.world
	probe.typed = skater.probe.typed
	probe.body = skater.probe.body
	var place: Array = data["place"]
	at = Vector3(place[0], place[1], place[2])
	turn = int(data["turn"][1])
	_next = at
	_known = at
	_was = player.global_position
	_player_was = _was
	_player_before = _was
	_loose = _numbers["loose"]
	_shots = SHOTS
	_places = made["places"][int(data["count"]) - 1]
	for i in int(data["count"]):
		var member: Officer = Sprayer.new() if kind in SPRAYERS else Basher.new() if kind == BRUTE else Gunman.new() if kind == GUNNERS else Dog.new() if kind == DOGS else Officer.new()
		add_child(member)
		member.setup(self, made, place_of(i) if kind != GUNNERS else _from(made["starts"][int(data["count"]) - 1][i]), turn)
		members.append(member)


## Who of it can touch the player.
func bodies() -> Array:
	return members


func carry(mark: Dictionary) -> void:
	carried = police.spots.carry(mark, members[0]._figure.skeleton())


func place_of(i: int) -> Vector3:
	return _from(_places[i])


func _from(p: Array) -> Vector3:
	return at + Basis(Vector3.UP, float(turn + 0x8000) / 65536.0 * TAU) * Vector3(p[0], p[1], p[2])


func tick() -> void:
	if _leaving and state != LEAVES:
		for member in members:
			member.leaving = true
		_part()
		state = LEAVES
		_box = police.zones.box_of(at) if police.zones else -1
		_way = police.zones.out_of(_box, player.global_position) if _box >= 0 else []
	if not carried.is_empty() and carried["tagged"] and not _dazed and not _leaving and state != ATTACK:
		# FUN_00521C90
		_dazed = true
		state = STUNNED
		members[0].sprayed = true
		_ticks = 0
	_ground()
	match state:
		ASLEEP:
			_wait_tick()
		STARTLED:
			# FUN_00521150
			_ticks += 1
			if _ticks > DROPPING or not members.any(func(m: Officer) -> bool: return m.drops):
				state = CHOOSE
		CHOOSE:
			_choose()
		ON_WAY:
			_way_tick()
		STRAIGHT:
			_straight_tick()
		HOME:
			_home_tick()
		ATTACK:
			_attack_tick()
		CALLED:
			_called_tick()
		LEAVES:
			_leave_tick()
		STUNNED:
			# FUN_00521370
			_ticks += 1
			if _ticks > int(_numbers["dazed"]):
				state = CHOOSE
				members[0].sprayed = false
	_direct()
	for i in members.size():
		members[i].spot = place_of(i)
		members[i].visible = not hidden
		members[i].tick()
	for i in range(members.size() - 1, -1, -1):
		if members[i].spent:
			_lose(i)
			gone = members.is_empty()
	if not carried.is_empty() and not members.is_empty():
		police.spots.move(carried, Transform3D(Basis(Vector3.UP, members[0].rotation.y), members[0].at), not hidden)
	var walk := members.filter(func(m: Officer) -> bool: return m.in_place).size()
	if kind != DOGS and walk > 0 and speed != 0.0:
		police.voices.walk(at, walk)
	_was = player.global_position


func _lose(i: int) -> void:
	_sent -= 1 if i < _sent else 0
	police.officers.erase(members[i])
	members[i].queue_free()
	members.remove_at(i)


## Everything it does stops where it is and it goes away (events 1, 5 and 0x13).
func dismiss() -> void:
	_leaving = true


func wake() -> void:
	if state != ASLEEP:
		return
	state = STARTLED
	police.voices.tell(self, kind, EnemyVoices.SEES, members.size())
	for member in members:
		member.asleep = false


func target() -> Vector3:
	return _leader.place_of(_leader._places.size() - 1) if _leader else player.global_position


func attackable() -> bool:
	# FUN_0050A000
	if player.ending != 0:
		return false
	return not player.long_jump() if player.mode == Skater.MODE_AIR else player.mode in [Skater.MODE_GROUND, Skater.MODE_CRASH]


func touchable() -> bool:
	# the player states 6 and 8 to 11 (FUN_0051B590)
	return player.ending == 0 and not player.mode in [Skater.MODE_CRASH, Skater.MODE_SHAKE, Skater.MODE_PIT, Skater.MODE_END]


func others(member: Officer) -> Array:
	return police.officers.filter(func(o: Node3D) -> bool: return o != member and not o.off and o.at.distance_squared_to(member.at) < 36.0)


func take() -> int:
	return police.take()


func leave(place: int) -> void:
	police.leave(place)


func hold_point(point: int) -> Vector3:
	return police.hold_point(point)


func _ground() -> void:
	# FUN_005216F0
	if speed == 0.0 and _fall == 0.0:
		return
	_blocked = Vector3.ZERO
	var from := at + Vector3.UP * Officer.FEET
	var hit := probe.ground(from, _next + Vector3.DOWN * Officer.BELOW, Officer.MASK)
	if not hit.is_empty() and Officer.WALLS.has(probe.type_of(hit)):
		_blocked = hit["normal"]
		_next = Vector3(hit["position"].x, _next.y, hit["position"].z) + _blocked
		hit = probe.ground(Vector3(_next.x, from.y, _next.z), _next + Vector3.DOWN * Officer.BELOW, Officer.MASK & ~WorldProbe.LAYER_WALL)
	if not hit.is_empty() and not Officer.WALLS.has(probe.type_of(hit)):
		_next.y = (hit["position"] as Vector3).y
		_fall = _next.y - at.y
		_aloft = false
	else:
		_fall = maxf(minf(_fall, 0.0) - float(_numbers["fall"]), -float(_numbers["fall_most"]))
		_aloft = true
	at = _next


func _wait_tick() -> void:
	# FUN_00521010 and FUN_005050B0
	if hidden:
		# nobody appears where the camera looks
		if members.any(func(m: Officer) -> bool: return police.seen(m.at, float(_numbers["shown"]))):
			return
		hidden = false
	if _wakes():
		wake()


func _wakes() -> bool:
	return police.wakes(self, _wake, _near, turn, _was)


## Whether the test that wakes a squad holds: `there` and `angle` are its own place and way, `was` and `here` the player's.
static func wakes(test: int, near: Array, there: Vector3, angle: int, was: Vector3, here: Vector3) -> bool:
	match test:
		INSIDE:
			return _inside(near, here)
		BEFORE:
			var turned: Array = []
			var frame := Transform3D(Basis(Vector3.UP, float(angle) / 65536.0 * TAU), there)
			for i in 4:
				var p := frame * Vector3(near[2 * i], 0.0, near[2 * i + 1])
				turned.append_array([p.x, p.z])
			return _inside(turned, here)
		AHEAD:
			var to := Vector3(here.x - there.x, 0.0, here.z - there.z)
			return to.length() <= float(near[1]) and to.dot(Officer.toward(angle)) >= 0.0 and Officer.toward(angle).angle_to(to) / TAU * 65536.0 <= float(near[0])
		AROUND:
			return Vector2(here.x - there.x, here.z - there.z).length() <= float(near[0])
	var from := Vector2(near[0], near[1])
	var to := Vector2(near[2], near[3])
	var a := Vector2(was.x, was.z)
	var b := Vector2(here.x, here.z)
	if Geometry2D.segment_intersects_segment(from, to, a, b) == null:
		return false
	return test == ACROSS or (to.y - from.y) * (b.x - a.x) - (to.x - from.x) * (b.y - a.y) >= 0.0


static func _inside(corners: Array, here: Vector3) -> bool:
	# FUN_00505720: the first three corners are one triangle, the last three the other
	var p := Vector2(here.x, here.z)
	var at_corner: Array = []
	for i in 4:
		at_corner.append(Vector2(corners[2 * i], corners[2 * i + 1]))
	return Geometry2D.point_is_inside_triangle(p, at_corner[0], at_corner[1], at_corner[2]) \
			or Geometry2D.point_is_inside_triangle(p, at_corner[3], at_corner[1], at_corner[2])


func _choose() -> void:
	# FUN_005211B0 and FUN_00506760
	_ticks = 0
	var zones := police.zones
	if zones:
		_box = zones.box_of(at)
		if _box >= 0:
			var to := zones.box_of(target())
			if to == _box:
				state = STRAIGHT
				return
			_way = zones.way(_box, to, at, target()) if to >= 0 else []
			if not _way.is_empty():
				state = ON_WAY
				return
		elif zones.box_of(_known) >= 0:
			state = HOME
			return
	speed = maxf(speed - float(_numbers["loss"]), 0.0)


func _way_tick() -> void:
	# FUN_00521F50 and FUN_005213B0: from crossing to crossing
	if attackable() and at.distance_to(player.global_position) < float(_numbers["reach"]):
		_begin_attack()
		if _leader:
			_leader._follower = null
			_leader = null
		return
	_ticks += 1
	if _ticks > int(_numbers["follow"]) or _way.is_empty():
		state = CHOOSE
		if _way.is_empty():
			speed = maxf(speed - float(_numbers["loss"]), 0.0)
		return
	var to: Vector3 = _way[0][1] - _next
	to.y = 0.0
	_walk(to)
	if to.length_squared() <= speed * speed:
		_box = int(_way[0][0])
		_way.pop_front()
	_hurry(float(_numbers["pace"]))
	if _leader == null:
		_stood += 1
		_join()
		_call()


func _straight_tick() -> void:
	# FUN_005226A0: in the same box as the one it goes for
	if _leader == null:
		_join()
		_stood += 1
	_close_in()
	if _gap < 0.0 or police.zones == null or police.zones.box_of(target()) != _box:
		state = CHOOSE
		_behind = false
		return
	if _leader:
		_behind = _gap <= float(_numbers["join"])
		if not _behind:
			return
	elif _gap <= float(_numbers["reach"]):
		if attackable():
			_begin_attack()
		return
	_call()


func _close_in() -> void:
	# FUN_005221D0: towards who it goes for, as fast as he goes when it is near
	var to := target() - _next
	to.y = 0.0
	_gap = to.length()
	var his := _leader.speed if _leader else absf(player.speed / Skater.TICK)
	var near := float(_numbers["near"] if _leader else _numbers["stop"])
	if stopped:
		speed -= float(_numbers["loss"])
	elif _gap >= near:
		_loose = _numbers["loose"]
		_hurry(float(_numbers["chase"] if attacks else _numbers["pace"]))
	elif _gap >= _loose:
		_loose = _numbers["loose"]
		if speed > his:
			speed = maxf(speed - float(_numbers["loss"]), his)
	else:
		_loose = _numbers["tight"]
		speed = minf(minf(his, float(_numbers["chase"])), _gap)
	speed = maxf(speed, 0.0)
	var was := _next
	_walk(to)
	if police.zones and police.zones.box_of(_next) < 0:
		_next = Vector3(was.x, _next.y, was.z)
	else:
		_known = at
		_box = police.zones.box_of(_next) if police.zones else -1


func _walk(to: Vector3) -> void:
	if _blocked != Vector3.ZERO:
		turn = Officer.along_wall(_blocked, turn, 1)
	elif absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
		turn = Skater.rotate_bams(turn, Officer.bearing(to), int(_numbers["turn"]))
	_heading = Officer.toward(turn)
	_next += _heading * speed + Vector3.UP * _fall


func _hurry(pace: float) -> void:
	# FUN_00521A70
	speed = minf(speed + float(_numbers["gain"]), pace) if speed < pace else speed
	if _leader:
		speed = _leader.speed if _behind else minf(speed + float(_numbers["gain"]), pace + float(_numbers["catch_up"]))


func _home_tick() -> void:
	# FUN_005227D0: back to the last place inside the boxes
	_hurry(float(_numbers["pace"]))
	_walk(Vector3(_known.x - _next.x, 0.0, _known.z - _next.z))
	_box = police.zones.box_of(at)
	if _box >= 0:
		state = CHOOSE


func _begin_attack() -> void:
	state = ATTACK
	attacks = true
	# FUN_00521BE0: whether he comes straight at it
	var his := player.flat
	head_on = his != Vector3.ZERO and (-his).angle_to(_heading) / TAU * 65536.0 < HEAD_ON


func _attack_tick() -> void:
	# FUN_00522850 and FUN_005212B0
	if not attacks:
		_stood = 0
		head_on = false
		state = CHOOSE
		police.voices.hush(self, RUN_VOICE)
	else:
		var closes := not _stands if kind == GUNNERS else _attack == READY or _attack == SENDS and not kind in SPRAYERS
		if closes:
			_close_in()
			var run := members.filter(func(m: Officer) -> bool: return m.in_place).size()
			if run > 0:
				police.voices.tell(self, kind, EnemyVoices.RUNS, run, RUN_VOICE)
		else:
			police.voices.hush(self, RUN_VOICE)
		if (closes or kind == GUNNERS) and _leader == null:
			police.escape.chased_by(kind, members.size(), at.distance_to(player.global_position) if kind == GUNNERS else _gap)


func _direct_fire() -> void:
	# FUN_004F79B0: shooters fire in salvos, five shots for them and those who follow them
	match _attack:
		READY:
			if not attacks:
				return
			if _leader == null and police.squads.any(func(s: Squad) -> bool: return s != self and s != _follower and s.kind == kind and s.attacks and s._leader != self):
				attacks = false
				return
			_attack = SENDS
			_turn_ticks = 0
			_next_shot = int(_numbers["shots"])
			if _leader:
				_turn_ticks = int(_numbers["salvo"])
				_next_shot = 0
				return
			var count := 0
			var one := self
			while one:
				count += one.members.size()
				one = one._follower
			_shots = SHOTS
			_salvos = count / SHOTS + 3
			police.voices.tell(self, kind, EnemyVoices.WARNS, 1, WARN_VOICE)
		SENDS:
			if _leaving or not attacks:
				_attack = READY
				attacks = false
				firing = false
				return
			if _leader == null:
				if _salvos < 1 and not firing:
					var one := _follower
					while one:
						if one.firing:
							return
						one = one._follower
					one = self
					while one:
						one.attacks = false
						one = one._follower
					return
				if _turn_ticks >= int(_numbers["salvo"]):
					_turn_ticks = 0
					_salvos -= 1
					firing = true
					police.voices.tell(self, kind, EnemyVoices.SENDS, 1, SEND_VOICE)
				else:
					_turn_ticks += 1
			if not firing:
				_sent = 0
				if _leader == null:
					_shots = SHOTS
					_next_shot = int(_numbers["shots"])
				return
			if _shots < 1 or _sent >= members.size():
				firing = false
				return
			_next_shot += 1
			if _next_shot > int(_numbers["shots"]):
				_next_shot = 0
				members[_sent].leaps = true
				members[_sent].returning = true
				_sent += 1
				_shots -= 1
				if _sent >= members.size() and _follower and _shots > 0:
					_follower._shots = _shots
					_follower.attacks = true
					_follower.firing = true


func _direct_guns() -> void:
	# FUN_004F8370: one squad of a kind shoots at a time, five of them at once, and those who follow it make up what it lacks
	match _attack:
		READY:
			_attack = WAITS
			_sent = 0
		WAITS:
			if _turn_ticks >= int(_numbers["salvo"]) and attacks:
				if _leader == null and police.squads.any(func(s: Squad) -> bool: return s != self and s.kind == kind and s.attacks):
					attacks = false
				elif _leader == null and members.any(func(m: Officer) -> bool: return m.leaps):
					attacks = false
					_turn_ticks = int(_numbers["salvo"]) / 2
				else:
					_attack = SENDS
		SENDS:
			if _leader == null:
				_shots = int(_numbers["most"])
				_stands = true
				_sent = 0
				police.voices.tell(self, kind, EnemyVoices.WARNS, 1, WARN_VOICE)
			_next_shot = 0
			_attack = GATHERS
		GATHERS:
			_send_guns()
	_turn_ticks += 1


func _send_guns() -> void:
	# FUN_004F85F0
	if _leaving or not attacks:
		_attack = READY
		attacks = false
		return
	if _leader == null:
		if _turn_ticks >= int(_numbers["salvo"]):
			_turn_ticks = 0
			firing = true
			_shots = int(_numbers["most"])
			police.voices.tell(self, kind, EnemyVoices.SENDS, 1, SEND_VOICE)
		if not firing:
			var one := _follower
			while one:
				if one.firing:
					return
				one = one._follower
			if police.box >= 0 and not police.escape.over and Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() <= float(_numbers["range"]):
				return
			one = self
			while one:
				one.attacks = false
				one = one._follower
			return
	elif not firing:
		_sent = 0
		return
	if _shots < 1 or _sent >= members.size():
		firing = false
		_sent = 0
		return
	_next_shot += 1
	if _next_shot < int(_numbers["between"]):
		return
	_next_shot = 0
	if members[_sent].in_place:
		members[_sent].leaps = true
		members[_sent].returning = true
		_shots -= 1
	_sent += 1
	if _sent >= members.size() and _follower and _follower._behind and _shots > 0:
		_follower._shots = _shots
		_follower._stands = true
		_follower.attacks = true
		_follower.firing = true


func fire(from: Vector3, aim_way: int) -> void:
	police.shoot(from, aim_way)


func _direct_spray() -> void:
	# FUN_004F7F40: five of them blow, one after the other, those who follow them too
	match _attack:
		READY:
			if not attacks:
				return
			if _leader == null and police.squads.any(func(s: Squad) -> bool: return s != self and s.kind == kind and s.attacks):
				attacks = false
				return
			_attack = SENDS
			_turn_ticks = int(_numbers["salvo"])
			_sent = 0
		SENDS:
			_turn_ticks -= 1
			if _turn_ticks < 1:
				_turn_ticks = 0
				_attack = WAITS
		WAITS:
			if _leaving:
				_attack = GATHERS
				return
			if police.box < 0 or police.escape.over or not carried.is_empty() and carried["tagged"] and not _dazed:
				_sent = members.size()
				_turn_ticks = 0
			_turn_ticks -= 1
			if _turn_ticks > 0:
				return
			_turn_ticks = int(_numbers["shots"])
			if _sent < members.size() and members[_sent].in_place:
				members[_sent].leaps = true
				members[_sent].returning = true
				_sent += 1
				_shots -= 1
			if _sent < members.size():
				return
			if _follower and _shots > 0:
				_follower._shots = _shots
				_shots = 0
				_follower.attacks = true
				_follower.firing = true
				return
			_attack = GATHERS
			_turn_ticks = 0
		GATHERS:
			if _leaving or not attacks:
				_attack = READY
				attacks = false
				firing = false
				_shots = SHOTS
				return
			if members.any(func(m: Officer) -> bool: return m.leaps):
				return
			firing = false
			if _leader:
				return
			var one := _follower
			while one:
				if one.firing:
					return
				one = one._follower
			one = self
			while one:
				one.attacks = false
				one = one._follower


func _direct() -> void:
	if kind == SHOOTERS:
		_direct_fire()
		return
	if kind in SPRAYERS:
		_direct_spray()
		return
	if kind == GUNNERS:
		_direct_guns()
		return
	# FUN_004F72D0: one squad of a kind attacks at a time, and its members leap one after the other
	var now := player.global_position
	match _attack:
		READY:
			if attacks:
				if police.squads.any(func(s: Squad) -> bool: return s != self and s.kind == kind and s.attacks):
					attacks = false
				else:
					_attack = SENDS
					_sent = 0
					var stands := members.any(func(m: Officer) -> bool: return m.in_place)
					_turn_ticks = 1 if head_on or not stands else int(_numbers["back"])
					if stands:
						police.voices.tell(self, kind, EnemyVoices.SENDS, 1, SEND_VOICE)
		SENDS:
			if _leaving:
				_attack = WAITS
			elif _gap > float(_numbers["range"]) or police.box < 0 or police.escape.over or not carried.is_empty() and carried["tagged"] and not _dazed:
				_end_sending()
			else:
				_turn_ticks -= 1
				if _turn_ticks < 1:
					_turn_ticks = 1 if head_on else int(_numbers["between"])
					while _sent < members.size() and not members[_sent].in_place:
						_sent += 1
					if _sent < members.size():
						# FUN_004F7680: where he will be when the leap ends
						var ticks := float(_numbers["leap_ticks"])
						var went := now - _player_was
						members[_sent].leaps = true
						members[_sent].aim = now + went * ticks + (went - (_player_was - _player_before)) * 0.5 * ticks * ticks
						_sent += 1
					if _sent >= members.size():
						_end_sending()
		WAITS:
			if _leaving:
				_gather()
			elif _turn_ticks == 0 and not members.any(func(m: Officer) -> bool: return m.leaps):
				_attack = READY
				attacks = false
			else:
				_turn_ticks += 1
				if _turn_ticks > int(_numbers["wait"]):
					_gather()
		GATHERS:
			_turn_ticks += 1
			if _turn_ticks > int(_numbers["back"]) or not members.any(func(m: Officer) -> bool: return m.returning):
				_attack = READY
				attacks = false
				head_on = false
	_player_before = _player_was
	_player_was = now


func _end_sending() -> void:
	_attack = WAITS
	_turn_ticks = 0
	speed = 0.0
	if _follower:
		_follower._leader = null
		_follower = null


func _gather() -> void:
	for member in members:
		if member.leaps:
			member.leaps = false
			member.returning = true
	_attack = GATHERS
	_turn_ticks = 0


func _join() -> void:
	# FUN_005215D0: two squads of a kind in the same box go one behind the other, the nearer one first
	for other in police.squads:
		if other == self or other.kind != kind or other._leader or other._box != _box or other.attacks or other._leaving or other.stopped or other.state in [ASLEEP, STARTLED]:
			continue
		var here := player.global_position
		var first: Squad = other if other.at.distance_to(here) < at.distance_to(here) else self
		var second: Squad = self if first == other else other
		while first._follower and first._follower != second:
			first = first._follower
		if first != second and first._leader != second:
			first._follower = second
			second._leader = first
		return


func _part() -> void:
	if _leader:
		_leader._follower = null
	if _follower:
		_follower._leader = null
	_leader = null
	_follower = null


func _call() -> void:
	# FUN_00521B50: after some time under way the squad stands still for a call, and those behind it with it
	if kind == DOGS or (not _leader.stopped if _leader else _stood < int(_numbers["after"])):
		return
	stopped = true
	_after = state
	state = CALLED
	_stood = 0
	for member in members:
		member.called = true


func _called_tick() -> void:
	# FUN_005229B0
	_close_in()
	if _leader:
		if _leader.stopped:
			return
	else:
		_stood += 1
		if _stood <= int(_numbers["called"]):
			return
	stopped = false
	_stood = 0
	state = _after


func _leave_tick() -> void:
	# FUN_00521300 and FUN_005220D0: off to the middle of a box, until nobody sees it any more
	if police.zones == null or members.all(func(m: Officer) -> bool: return not police.seen(m.at, float(_numbers["shown"]))):
		gone = true
	var pace := float(_numbers["pace"]) * 2.0
	speed = minf(speed + float(_numbers["gain"]) * 2.0, pace)
	if _way.is_empty():
		gone = true
	if gone:
		for member in members:
			member.off = true
		return
	var to: Vector3 = _way[0][1] - _next
	to.y = 0.0
	_walk(to)
	if to.length_squared() <= speed * speed:
		_box = int(_way[0][0])
		_way.pop_front()
