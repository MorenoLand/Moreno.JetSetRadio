class_name Helicopter
extends Node3D
# A helicopter (FUN_00513B50): it flies a ring of places towards the player, goes down to the ground there, shoots, or launches missiles. With the
# spot on it done it flies off to crash, and the wreck is full of current.
const BACK := 1                        # what is done at a place (+0x14): 1 the other way round, 2 down from here, 4 shooting, 0x20 missiles,
const LANDS := 2
const SHOOTS := 4
const FALLS := 8                       # 8 where it crashes,
const ASIDE := 0x10                    # and one that is not on the ring
const LAUNCHES := 0x20
const EAGER := 32                      # wakes at once, and launches only while the player is in its area and above a height
const EAGER_HEIGHT := 120.0
const GROUND := 3
const FLOOR := 1
const FROM := 5.0
const BELOW := 1.0
const LOOKS := 45.0                    # how far ahead it feels for what it crashes into
const FASTEST := 4.62963
const LEANS := 0.216
const LEAN_MOST := 0x2000
const CRUISES := 2.31481
const BLENDS := 0.432
const WATCHES := 30
const FALLS_AFTER := 56
const SPARK_TICKS := 9
const BALL := [Vector3(0.0, 30.0, -20.0), 30.0]        # 0x90DB74: what throws the skater while it skims the ground
const LIVE := [[Vector3(13.2607, 9.9956, -11.1113), 32.0], [Vector3(-24.4627, 0.1641, -19.8539), 32.0]]     # 0x90DCE8, 0x90DD3C
const GUN := 1
const ROTORS := 1                      # the motions that lie over the others: of the rotors, and of the gun
const RECOIL := 5
const GLIDE := 0                       # and those of the clips
const HANG := 6
enum {WAITS, NEXT, FLIES, BRAKES, TURNS, HOLDS, FIRES, DROPS, SKIMS, CLIMBS, STOPS, LOOKS_ON, BREAKS_OFF, PLUNGES, BURNS, LIES, WRECKED}
enum {IN_AIR, OPENS, OPEN, CLOSES, BURSTS, BREAKS, STILL}
enum {READY, SHOOTING, PAUSES}

var police: Police
var player: Skater
var kind: int
var gone := false
var leaving := false                   # flag 0x10
var at: Vector3
var turn := 0
var pitch := 0
var roll := 0
var speed := 0.0
var carried := {}                      # the spot on it (+0x108)
var type := 0x1E
var anchor: Vector3                    # the places of the ball and of the flying hull, now and a tick ago
var anchor_was: Vector3
var body: Vector3
var body_was: Vector3
var _numbers: Dictionary
var _wake: int
var _near: Array
var _path: Array
var _index := 1                        # +0x84
var _way := 1                          # +0xA0
var _does := WAITS
var _lands := false                    # flag 0x100000
var _shoots := false                   # flag 0x40000
var _launches := false                 # flag 0x80000
var _dazed := false                    # flag 0x2000
var _off := false                      # flag 0x800000: the next place is where it crashes
var _over := false                     # flag 0x2000000: it is over the place next to the player
var _aloft := false                    # flag 0x80
var _landed := false                   # flag 0x200
var _burst := false                    # flag 0x1000000
var _hit := {}                         # +0x1A0
var _goes: Vector3                     # +0xA4
var _heads: Vector3                    # +0xCC
var _to: Vector3                       # what +0xD4 points at
var _at_player := false
var _want := 0                         # +0xD8
var _turn_was := 0                     # +0xDC
var _lean := 0                         # +0xE0
var _grip := 0                         # +0xFC
var _brake_far := 0.0                  # +0x88
var _far := INF
var _ahead := false                    # +0xC8
var _count := 0                        # +0x78
var _tube := 0                         # +0xC4
var _salvo := 0
var _rest := 0                         # +0xC6
var _was_player: Vector3
var _clip := IN_AIR
var _clip_was := -1
var _frame := 0.0
var _glide := 0.0                      # +0x164
var _rotor := 0.0                      # +0x160
var _recoil := -1.0
var _flash := false
var _flash_frame := 0.0                # +0x15C
var _armed := false                    # flag 0x400000
var _attack := READY
var _shots := 0
var _wait := 0
var _asked := false
var _sure := false
var _muzzle: Vector3                   # +0xF0
var _times := [0.0, 0.0, 0.0]          # +0x178: the clocks of the pieces of the crash
var _clear := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]     # +0x184: how far they have faded
var _sparks := 0                       # +0x87
var left: Array[Spark] = []            # what burns on the wreck
var _made: Dictionary
var _frames: Array
var _moved: Array
var _figure := Figure.new()
var _body_node: Node3D
var _wreck: Node3D
var _wreck_figure: Figure
var _pieces: Array = []
var _flash_node: Node3D
var _flash_figure: Figure
var _solids: Array
var _shown := 1.0

static var _poses := {}


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var enemies: Dictionary = Assets.json("enemies")
	_made = enemies[str(kind)]
	_numbers = _made["numbers"]
	_frames = _made["frames"]
	_moved = _made["moved"]
	_wake = int(data["wake"])
	_near = data["near"]
	_path = data["path"]
	_body_node = Assets.model(str(_made["file"]))
	add_child(_body_node)
	_figure.bind(_body_node)
	if not _poses.has(_made["file"]):
		_poses[_made["file"]] = _figure.sample(_frames)
	_figure.use(_poses[_made["file"]])
	var wreck: Dictionary = _made["wreck"]
	_wreck = Assets.model(str(wreck["file"]))
	add_child(_wreck)
	_wreck_figure = Figure.of(_wreck, str(wreck["file"]), wreck["frames"])
	for piece: Dictionary in _made["pieces"]:
		var node := Assets.model(str(piece["file"]))
		add_child(node)
		node.visible = false
		_pieces.append({"node": node, "figure": Figure.of(node, str(piece["file"]), [int(piece["frames"])]), "frames": int(piece["frames"])})
	var flash: Dictionary = enemies["effects"]["muzzle"]
	_flash_node = Assets.model(str(flash["file"]))
	add_child(_flash_node)
	_flash_figure = Figure.of(_flash_node, str(flash["file"]), [int(flash["frames"])])
	_solids = StageProps.stand(self, StageProps.solids_of(wreck["hull"]), "vehicle")
	for shape: CollisionShape3D in _solids:
		shape.disabled = true
	for node in [_body_node, _wreck, _flash_node]:
		node.visible = false
	visible = false
	# FUN_00510D90
	at = _place(0)
	_goes = at
	speed = float(_path[0][3])
	_lands = _flags(0) & LANDS != 0
	_shoots = _flags(0) & SHOOTS != 0
	_launches = _flags(0) & LAUNCHES != 0
	_index = 1 % _path.size()
	_to = _place(_index)
	_aim(_to - at)
	_turn_was = turn
	_was_player = player.global_position


func carry(mark: Dictionary) -> void:
	carried = police.spots.carry(mark, _figure.skeleton())


## It has no way of its own to go: it keeps the way round it has.
func dismiss() -> void:
	leaving = true


func asleep() -> bool:
	return _does == WAITS


func _place(n: int) -> Vector3:
	return Vector3(_path[n][0], _path[n][1], _path[n][2])


func _flags(n: int) -> int:
	return int(_path[n][5])


func _aim(way: Vector3) -> void:
	if absf(way.x) >= 0.1 or absf(way.z) >= 0.1:
		turn = Officer.bearing(way)
		pitch = Interceptor._rise(way)


func tick() -> void:
	_far = at.distance_to(player.global_position)
	_act()
	if _does == WAITS:
		_was_player = player.global_position
		return
	visible = true
	_dazed = _dazed or not carried.is_empty() and carried["tagged"] and not _burst
	position = at
	basis = _basis_of()
	if _burst:
		_break_up()
	else:
		_play()
	_hulls()
	if not _burst:
		_fight()
	_show_flash()
	_fade()
	if not carried.is_empty():
		police.spots.move(carried, Transform3D(basis, at), not _burst)
	_rest = maxi(_rest - 1, 0)
	_was_player = player.global_position


func _basis_of() -> Basis:
	return Basis(Vector3.UP, float(turn) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -float(pitch) / 65536.0 * TAU) * Basis(Vector3.BACK, -float(roll) / 65536.0 * TAU)


func _act() -> void:
	# the functions at 0x90DDD8
	match _does:
		WAITS:
			if kind == EAGER or _in_area():
				_does = NEXT
		NEXT:
			# FUN_00512B40
			_count = 0
			if _dazed:
				_nearest_crash()
				_next_crash()
				_does = BREAKS_OFF
				return
			_choose()
			_does = STOPS if _over else FLIES
			if not _over:
				_turn_was = turn
				_lean = 0
		FLIES:
			_fly_on()
		BRAKES:
			_slow_down()
			if speed == 0.0:
				_does = TURNS
			_level(true)
		TURNS:
			# FUN_00510FE0
			_level(true)
			turn = _towards(turn, _want)
			if turn == _want:
				_does = BREAKS_OFF if _dazed else FLIES
				_turn_was = turn
				_lean = 0
		HOLDS:
			# FUN_00512D00
			if speed > 0.0:
				_slow_down()
				_level(false)
				return
			_at_player = true
			if _face():
				_does = FIRES
				_tube = 0
				_salvo = int(_numbers["salvo"])
				_count = 0
		FIRES:
			_launch()
		DROPS:
			# FUN_00514020
			if _skim():
				_choose()
			_level(false)
			if _clip != OPENS:
				_does = SKIMS
		SKIMS:
			# FUN_00514080
			if _skim():
				_choose()
			pitch = 0
			if not _lands:
				_does = CLIMBS
				_clip = CLOSES
				_heads.y = 1.0
		CLIMBS:
			# FUN_005130B0
			at += _heads * speed
			_goes = at
			pitch = 0
			if _clip != CLOSES:
				_does = NEXT
				_hit = {}
		STOPS:
			# FUN_00513160
			speed = maxf(speed - float(_numbers["loss"]), 0.0)
			if speed == 0.0:
				_does = LOOKS_ON
				_at_player = true
				_count = 0
			at += _heads * speed
			_goes = at
			_level(true)
		LOOKS_ON:
			# FUN_005132B0
			_face()
			_level(true)
			_ahead = _faces()
			if _can_launch():
				_does = HOLDS
				return
			_count += 1
			if _count > WATCHES:
				_does = NEXT
				_over = false
		BREAKS_OFF:
			# FUN_005140E0
			if _fly():
				_next_crash()
			_far = at.distance_to(player.global_position)
			if absi(Skater.wrap_bams(_want - turn)) > int(_numbers["bends"]):
				_does = BRAKES
			elif _off:
				_does = PLUNGES
		PLUNGES:
			if _plunge():
				# FUN_00514190
				_does = BURNS
				_burst = true
				_clip = BURSTS
				speed = 0.0
				_landed = false
		BURNS:
			# FUN_00514250
			if _times[0] < FALLS_AFTER:
				return
			_come_down()
			if _aloft:
				_goes.y -= float(_numbers["fall"])
				_hit = police._probe().ground(at, _goes, FLOOR)
				return
			_does = LIES
			_clip = BREAKS
			_count = 0
			_sparks = 0
			_clear[0] = 0.0
			_times[0] = 0.0
		LIES, WRECKED:
			# FUN_005110B0
			if _does == LIES and _clip != BREAKS:
				_does = WRECKED
				police.sign_of(self, Police.DONE)
				Achievements.add("helicopters", Achievements.FIVE, Achievements.HELICOPTERS)
			if _sparks >= _made["sparks"].size():
				return
			_count += 1
			if _count > SPARK_TICKS:
				_count = 0
				var p: Array = _made["sparks"][_sparks]
				_sparks += 1
				left.append(police.spark(at + Basis(Vector3.UP, float(turn) / 65536.0 * TAU) * Vector3(p[0], p[1], p[2]), -1, false))


func _in_area() -> bool:
	return police.wakes(self, _wake, _near, turn, _was_player)


func _towards(from: int, to: int) -> int:
	return Skater.rotate_bams(from, to, int(_numbers["level"]))


func _level(both: bool) -> void:
	pitch = _towards(pitch, 0)
	if both:
		roll = _towards(roll, 0)


func _slow_down() -> void:
	# FUN_00512BD0
	speed = maxf(speed - float(_numbers["loss"]), 0.0)
	at += _heads * speed
	_goes = at


func _face() -> bool:
	# FUN_00511970
	var to := (player.global_position if _at_player else _to) - at
	var want := Officer.bearing(to) if absf(to.x) >= 0.1 or absf(to.z) >= 0.1 else turn
	turn = _towards(turn, want)
	return turn == want


func _faces() -> bool:
	# FUN_00512350
	return (player.global_position - at).dot(_heads) > 0.0


func _fly_on() -> void:
	# FUN_00513F20
	if _fly():
		_does = HOLDS if _can_launch() else NEXT
		return
	_far = at.distance_to(player.global_position)
	_ahead = _faces()
	if _lands and _far <= float(_numbers["lands"]) and _ahead:
		_does = DROPS
		_clip = OPENS
	elif absi(Skater.wrap_bams(_want - turn)) > int(_numbers["bends"]):
		_does = BRAKES


func _fly() -> bool:
	# FUN_00513360
	var to := _to - at
	var far := to.length()
	_pace(far)
	var there := _steer(to, far)
	_heads = Flock.toward(pitch, turn)
	at += _heads * speed
	_goes = at
	_bank()
	return there


func _pace(far: float) -> void:
	# FUN_00511790
	var wanted := float(_path[_index][3])
	if far <= _brake_far and wanted < speed:
		speed = maxf(speed - float(_numbers["loss"]), wanted)
	if speed < wanted:
		speed = minf(speed + float(_numbers["gain"]), wanted)


func _steer(way: Vector3, far: float) -> bool:
	# FUN_00511860: the rate comes from the way it should turn to and the way it is tilted
	if far < float(_numbers["reach"]):
		return true
	var level := absf(way.x) < 0.1 and absf(way.z) < 0.1
	_want = 0 if level else Officer.bearing(way)
	var rises := Interceptor._rise(way)
	var off := absi(Skater.wrap_bams(_want - pitch))
	_grip = off if off < _grip else mini(Skater.rotate_bams(_grip, off, int(_numbers["grip"])), int(_numbers["turn"]))
	pitch = Skater.rotate_bams(pitch, rises, _grip)
	turn = Skater.rotate_bams(turn, _want, _grip)
	roll = 0
	return false


func _bank() -> void:
	# FUN_005123D0
	var lean := int((FASTEST - speed) * LEANS * (8192.0 / float(_numbers["turn"])) * Skater.wrap_bams(turn - _turn_was))
	_lean = _towards(_lean, mini(lean, LEAN_MOST))
	roll = _lean
	_turn_was = turn


func _come_down() -> void:
	# FUN_00512020
	_landed = not _hit.is_empty()
	_aloft = not _landed
	if _landed:
		_goes = _hit["position"]
	at = _goes
	_hit = {}


func _skim() -> bool:
	# FUN_005134F0
	_come_down()
	var to := (_to - at) * Vector3(1.0, 0.0, 1.0)
	var far := to.length()
	_pace(far)
	var there := _steer(to, far)
	_heads = Flock.toward(pitch, turn)
	_goes += _heads * Vector3(1.0, 0.0, 1.0) * speed
	if _aloft:
		_goes.y -= float(_numbers["fall"])
	if speed != 0.0:
		_hit = police._probe().ground(at + Vector3.UP * FROM, _goes + Vector3.DOWN * BELOW, GROUND)
	return there


func _plunge() -> bool:
	# FUN_00513670: on to the place where it crashes, or into what is before it
	_landed = not _hit.is_empty()
	_aloft = not _landed
	at = _goes
	_hit = {}
	if _landed:
		return true
	var to := _to - at
	var far := to.length()
	_pace(far)
	if _steer(to, far):
		return true
	_heads = Flock.toward(pitch, turn)
	_goes = at + _heads * speed
	_hit = police._probe().ground(at + Vector3.UP * FROM, _goes + Vector3(_heads.x * LOOKS, -BELOW, _heads.z * LOOKS), GROUND)
	_bank()
	return false


func _step_on(n: int, by: int) -> int:
	return posmod(n + by, _path.size())


func _skip(n: int, by: int) -> int:
	n = _step_on(n, by)
	while _flags(n) & (FALLS | ASIDE):
		n = _step_on(n, by)
	return n


func _choose() -> void:
	# FUN_00511D40
	var flags := _flags(_index)
	if not _lands and not leaving:
		_pick_way()
	if not _over:
		_index = _skip(_index, _way)
	var on := (_way < 1) if flags & BACK else (_way > 0)
	_lands = on if flags & LANDS else _lands
	_shoots = on if flags & SHOOTS else _shoots
	_launches = on if flags & LAUNCHES else _launches
	_go_to(_index)


func _go_to(n: int) -> void:
	# FUN_00511A20
	_index = n
	_to = _place(n)
	_at_player = false
	var loss: float = _numbers["loss"]
	var count := ceilf((speed - float(_path[n][3])) / loss) + 1.0
	_brake_far = (speed - loss * 0.5 * count) * count


func _pick_way() -> void:
	# FUN_00511AE0: the shorter way round to the place next to the player
	var best := -1
	var nearest := INF
	for n in _path.size():
		var far := player.global_position.distance_to(_place(n))
		if not _flags(n) & (FALLS | ASIDE) and far < nearest:
			nearest = far
			best = n
	if best == _index:
		_way = 1 if (player.global_position - at).dot(_place(_skip(_index, 1)) - at) > 0.0 else -1
		_over = true
		return
	var up := _index
	var down := _index
	var forward := 0.0
	var backward := 0.0
	while true:
		if up == best:
			if forward <= backward:
				_way = 1
				return
		else:
			forward += float(_path[up][4])
			up = _step_on(up, 1)
		if down == best:
			if backward <= forward:
				_way = -1
				return
		else:
			down = _step_on(down, -1)
			backward += float(_path[down][4])


func _nearest_crash() -> void:
	# FUN_00512490: the shorter way round to a place where it can crash
	var up := _index
	var down := _index
	var forward := 0.0
	var backward := 0.0
	for n in _path.size():
		if not _flags(up) & FALLS:
			forward += float(_path[up][4])
			up = _step_on(up, 1)
		elif forward <= backward:
			_way = 1
			return
		if not _flags(down) & FALLS:
			down = _step_on(down, -1)
			backward += float(_path[_step_on(down, -1) if _flags(down) & FALLS else down][4])
		elif backward <= forward:
			_way = -1
			return


func _next_crash() -> void:
	# FUN_005125A0
	var after := _step_on(_index, 1)
	_off = _off or _flags(after) & FALLS != 0
	_go_to(after if _flags(after) & FALLS else _skip(_index, _way))


func _can_launch() -> bool:
	# FUN_00511F80
	if police.escape.over or not _launches or _dazed or _armed or _rest != 0:
		return false
	return _in_area() and player.global_position.y > EAGER_HEIGHT if kind == EAGER else _far <= float(_numbers["launches"])


func _launch() -> void:
	# FUN_00512E60
	_face()
	_level(false)
	if not _can_launch():
		_rest = int(_numbers["rests"])
		_does = NEXT
		return
	_count -= 1
	if _count >= 1:
		return
	var frame := Transform3D(_basis_of(), at) * _figure.skeleton().get_bone_global_pose(0)
	var moves := player.global_position - _was_player
	police.voices.say(self, (kind << 16) + 1, 0, true)
	for side in 2:
		var p: Array = _made["tubes"][_tube][side]
		police.launch(frame * Vector3(p[0], p[1], p[2]), player.global_position + moves * float(side + 1), _made["missile"], 2 if kind == EAGER else 1)
	_salvo -= 1
	if _salvo < 1:
		_rest = int(_numbers["rests"])
		_does = NEXT
		return
	_tube = (_tube + 1) % _made["tubes"].size()
	_count = int(_numbers["between"])


func _wants_to_shoot() -> bool:
	# FUN_00513860
	if police.escape.over or not _shoots or _dazed:
		return false
	var near := _does == FLIES or _does == LOOKS_ON
	return (_far if near else at.distance_to(player.global_position)) <= float(_numbers["shoots"]) and (_ahead if near else _faces())


func _fight() -> void:
	if not _armed:
		_armed = _wants_to_shoot()
		_attack = READY
		return
	# FUN_005115F0
	var gun := _figure.skeleton().global_transform * _figure.skeleton().get_bone_global_pose(GUN)
	var nozzle: Array = _made["nozzle"]
	_muzzle = gun * Vector3(nozzle[0], nozzle[1], nozzle[2])
	var along := _muzzle - gun * Vector3(nozzle[3], nozzle[4], nozzle[5])
	_flash_node.top_level = true
	_flash_node.global_transform = Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)) * Basis(Vector3.RIGHT, -atan2(along.y, Vector2(along.x, along.z).length())), _muzzle)
	match _attack:
		READY:
			# FUN_005112A0
			police.voices.say(self, kind << 16)
			_load()
			_wait = int(_numbers["first"])
		SHOOTING:
			_shoot()
			if _flash:
				_flash_frame += 1.0
				if _flash_frame > float(int(Assets.json("enemies")["effects"]["muzzle"]["frames"]) - 1):
					_flash = false
		PAUSES:
			# FUN_00514320
			if not _wants_to_shoot():
				_armed = false
				_flash = false
				return
			_wait -= 1
			if _wait < 1:
				_load()


func _load() -> void:
	_attack = SHOOTING
	_shots = int(_numbers["shots"])
	_flash = true
	_flash_frame = 0.0
	_asked = false
	_sure = false


func _shoot() -> void:
	# FUN_00511360
	_wait -= 1
	if _wait >= 1:
		if _wait > int(_numbers["asks"]):
			return
		if not _asked:
			_asked = true
			_sure = police.clear(_muzzle)
		elif _sure:
			_sure = player.can_be_shot()
		return
	police.fire(_muzzle, _sure)
	_shots -= 1
	_wait = int(_numbers["pause"])
	if _shots < 1:
		_wait = int(_numbers["first"])
		_attack = PAUSES


func _forward(motion: int, frame: float, stays: bool) -> Array:
	var last := float(int(_frames[motion]) - 1)
	return [frame + 1.0, false] if frame + 1.0 <= last else [last if stays else fmod(frame + 1.0, last + 1.0), true]


func _play() -> void:
	# FUN_00514BD0 and the functions at 0x90DEF8
	var first := _clip != _clip_was
	_clip_was = _clip
	var pose: Dictionary
	if _clip == IN_AIR:
		_glide = 0.0 if first else _glide
		_frame = _glide
		_glide = _forward(GLIDE, _glide, false)[0]
		pose = _figure.pose(HANG if speed == 0.0 else GLIDE, _frame)
		if speed > 0.0 and speed < CRUISES:
			pose = _figure.mix(_figure.pose(HANG, _frame), pose, speed * BLENDS)
	else:
		var motion := _clip + 1
		var next := [0.0, false] if first else _forward(motion, _frame, _clip != OPEN)
		_frame = next[0]
		pose = _figure.pose(motion, _frame)
		if next[1] and _clip != OPEN:
			_clip = OPEN if _clip == OPENS else IN_AIR
	if _armed:
		# FUN_00514470
		_recoil = 0.0 if _flash_frame == 0.0 else _recoil
		if _recoil >= 0.0:
			var next := _forward(RECOIL, _recoil, true)
			_recoil = -1.0 if next[1] else next[0]
			pose = _figure.over(pose, _figure.pose(RECOIL, next[0]), _moved[RECOIL])
	_figure.show(_figure.over(pose, _figure.pose(ROTORS, _rotor), _moved[ROTORS]))
	_rotor = _forward(ROTORS, _rotor, false)[0]
	if _does > NEXT and _does < WRECKED:
		police.voices.feed(EnemyVoices.ROTORS, at)


func _break_up() -> void:
	# FUN_00514780, FUN_005148C0 and FUN_00512A30
	var first := _clip != _clip_was
	_clip_was = _clip
	for shape: CollisionShape3D in _solids:
		shape.disabled = false
	var lasts: Array = _made["wreck"]["frames"]
	match _clip:
		BURSTS:
			_frame = 0.0 if first else minf(_frame + 1.0, float(int(lasts[0]) - 1))
			if first:
				police.voices.say(self, (kind << 16) + 2, 1, true)
			_times[0] = 0.0 if first else _times[0] + 1.0
			if not first and _times[0] >= 60.0:
				_clear[0] = minf(_clear[0] + 0.05, 1.0)
		BREAKS:
			if first:
				_frame = 0.0
				_times = [0.0, 0.0, 0.0]
			else:
				_frame = minf(_frame + 1.0, float(int(lasts[1]) - 1))
				for n in 3:
					if _frame < [0.0, 17.0, 22.0][n]:
						continue
					_times[n] += 1.0
					_clear[2 * n] = minf(_clear[2 * n] + (0.0344828 if _times[n] >= 50.0 else 0.0), 1.0)
					_clear[2 * n + 1] = minf(_clear[2 * n + 1] + (0.111111 if _times[n] >= 4.0 else 0.0), 1.0)
				if _times[2] >= 78.0:
					_clip = STILL
			if first or _frame in [17.0, 22.0]:
				police.voices.say(self, (kind << 16) + 2, 1, true)
		STILL:
			_frame = float(int(lasts[1]) - 1)
	_wreck_figure.show(_wreck_figure.pose(0 if _clip == BURSTS else 1, _frame))
	for n in _pieces.size():
		var piece: Dictionary = _pieces[n]
		var pair := n / 2 - 1
		var when: float = _times[maxi(pair, 0)]
		var node: Node3D = piece["node"]
		node.visible = when < float(piece["frames"]) and (_does == BURNS and n < 2 or _does == LIES and pair >= 0 and _frame >= [0.0, 17.0, 22.0][pair])
		if node.visible:
			piece["figure"].show(piece["figure"].pose(0, when))
			_thin(node, _clear[0] if n < 2 else _clear[n - 2])


func _hulls() -> void:
	# FUN_0050A0D0: where the two hulls are and were
	var there := Transform3D(basis, at)
	var now: Vector3 = there * BALL[0]
	var middle := (_figure.skeleton().global_transform * _figure.skeleton().get_bone_global_pose(0)).origin
	anchor_was = anchor if anchor != Vector3.ZERO else now
	anchor = now
	body_was = body if body != Vector3.ZERO else middle
	body = middle


func _show_flash() -> void:
	_flash_node.visible = _flash and not _burst
	if _flash_node.visible:
		_flash_figure.show(_flash_figure.pose(0, _flash_frame))


func _fade() -> void:
	# FUN_00512650
	var near := float(_numbers["fades"])
	var far := float(_numbers["shown"])
	var from := police._camera.global_position.distance_to(at)
	_body_node.visible = not _burst and from < far
	_wreck.visible = _burst and from < far
	var shown := clampf((far - from) / (far - near), 0.0, 1.0)
	if shown != _shown:
		_shown = shown
		_thin(_body_node, 1.0 - shown)
		_thin(_wreck, 1.0 - shown)


static func _thin(node: Node3D, by: float) -> void:
	for mesh: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		mesh.transparency = by


## Whether it goes along the ground and throws whoever it touches.
func rams() -> bool:
	return _does == SKIMS


## Whether a sphere touches it: the ball of one that skims the ground, or the flat hull of one that flies.
func meets(middle: Vector3, radius: float) -> bool:
	if _does == WAITS or _burst:
		return false
	if rams():
		return anchor.distance_to(middle) < float(BALL[1]) + radius
	var frame := _figure.skeleton().global_transform * _figure.skeleton().get_bone_global_pose(0)
	var box: Array = _made["box"]
	var near := (frame.affine_inverse() * middle).clamp(Vector3(box[0], box[1], box[2]), Vector3(box[18], box[19], box[20]))
	return (frame * near).distance_to(middle) < radius


## Whether the current in the wreck is felt.
func shocks(balls: Array) -> bool:
	var there := Transform3D(basis, at)
	return _burst and LIVE.any(func(live: Array) -> bool: return balls.any(func(ball: Dictionary) -> bool: return (there * live[0]).distance_to(ball["now"]) < float(live[1]) + float(ball["radius"])))
