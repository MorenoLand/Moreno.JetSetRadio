class_name Tank
extends Post
# A tank (FUN_00542300 and FUN_00542510): one drives along a ring of places towards the player, the other stands. The turret follows him,
# the big gun shoots ahead of where he goes, and a small one comes out of the hatch when he is near.
const DRIVES := 10
const CORNERS := [Vector3(-15.8, 0.0, 18.5), Vector3(15.8, 0.0, 18.5), Vector3(-15.8, 0.0, -20.3), Vector3(15.8, 0.0, -20.3)]
const FRONT := 0.262                   # what a corner counts for in the place of the hull
const REAR := 0.238
const RAY_FROM := 8.0
const RAY_TO := 2.0
const LEAD_FROM := 5.0
const GROUND := 3
const MOUTH := [2, Vector3(0.0, 0.0, 31.2329), Vector3(0.0, 0.0, 20.0)]    # the end of the big gun and a point farther back
const MOUNT := [1, Vector3(-1.2385, 0.0, 0.0)]
const AHEAD := 20.0                    # how many ticks ahead it aims
const TOO_NEAR := 150.0
const GUN_NEAR := 160.0
const HIT_NEAR := 50.0
const FULL := 0x222                    # the turns of the hull and of the turret, and how fast that of the hull comes
const GAINS := 0x10
const SIDE := 24576
const TWISTS := 24576.0
const STOPS_TURN := 7938
const LOOSE := 30.0
const TURN_MOST := 0xAAA
const TURN_GAINS := 0x40
const LEADS := 1.3333                  # how much faster the place it follows goes
const ENTRY := 0x10
const PAUSE := 30
const SMOKE_FADES := 39.0
const FADES := 0.025
const IDLE := 18                       # the clips
const START := 7
const DRIVE := 5
const STOP := 11
const TURN := [[15, 16, 17], [12, 13, 14]]
const SHOT := 0
const TURRET := [2, 3]
const SHAKE := 19
const HATCH := [8, 9, 10]
enum {PLACED, WAITS_ON, FOLLOWS, AIMS, SHOOTS, STOPS, TURNS, ENDS_TURN}
enum {STANDS_STILL, SETS_OFF, ROLLS, HALTS, TURN_FIRST, TURN_ON, TURN_LAST, BIG_SHOT}
enum {ARRIVES, SLEEPS, CHOOSES, GOES, STAYS, WAITS_TURN, BRAKES, GOES_AWAY}

var shoots := false                    # flag 2
var placed := true                     # flag 0x40: near the place it follows
var off := false
var hidden := true                     # flag 0x100
var was: Vector3
var anchor: Vector3
var anchor_was: Vector3
var speed := 0.0
var pitch := 0
var roll := 0
var yaw := 0
var _asleep := true
var _turning := false                  # flag 0x20000
var _does := PLACED
var _motion := STANDS_STILL
var _played := -1
var _frame := 0.0
var _clip := IDLE
var _shake := 0.0
var _shakes := false
var _side := 0                         # +0x138
var _hatch := -1
var _hatch_frame := 0.0
var _hull_turn := 0                    # +0x104
var _turret := 0                       # +0x100
var _bend := 0                         # +0x170
var _way := Vector3.BACK
var _middle: Vector3                   # +0xD0
var _corners: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _falls: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _seen_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # the player one and two ticks ago
var _gun: TankGun
var _path: Array
var _lead := ARRIVES
var _step := 0
var _index := 0                        # +0x8C
var _round := 1                        # +0xA8
var _pause := 0
var _brake_far := 0.0
var _pace := 0.0                       # the speed of the place it follows
var _drop := 0.0                       # and how it falls
var _aloft := false                    # flag 0x80
var _goes: Vector3
var _lead_at: Vector3
var _lead_hidden := true
var _frames: Array
var _moved: Array
var _figure := Figure.new()
var _smokes: Array[Dictionary] = []
var _fade := 0.0
var _smoke_at: Transform3D
var _box: Array
var _solids: Array


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	numbers = made["numbers"]
	_wake = int(data["wake"])
	_near = data["near"]
	_path = data.get("path", [])
	_frames = made["frames"]
	_moved = made["moved"]
	_box = made["box"]
	members = [self]
	var place: Array = data["place"]
	at = Vector3(place[0], place[1], place[2])
	if kind != DRIVES:
		yaw = Skater.wrap_bams(int(data["turn"][1]) + 0x8000)
		turn = yaw
	was = at
	_middle = at
	_goes = at
	_lead_at = at
	_was = player.global_position
	_seen_at = [_was, _was]
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_figure.bind(model)
	_figure.use(_figure.sample(_frames))
	for name: String in ["smoke", "puff"]:
		var known: Dictionary = made[name]
		var node := Assets.model(str(known["file"]))
		add_child(node)
		node.top_level = true
		node.visible = false
		_smokes.append({"node": node, "figure": Figure.of(node, str(known["file"]), [int(known["frames"])]), "frame": -1.0, "last": float(int(known["frames"]) - 1)})
	_solids = StageProps.stand(self, StageProps.solids_of(made["hull"]), "vehicle")
	for shape: CollisionShape3D in _solids:
		shape.disabled = true
	visible = false


func here() -> Vector3:
	return _lead_at


func strikes() -> bool:
	return false


func limbs() -> Array:
	return []


func tick() -> void:
	was = at
	if kind == DRIVES:
		_leads()
	else:
		if leaving and (hidden or not _in_sight()):
			gone = true
		_watches()
	if gone:
		return
	if not hidden and not _asleep and kind == DRIVES:
		_settle()
	_act()
	var seen := _in_sight()
	if kind != DRIVES and not seen:
		hidden = false
	visible = not hidden
	if not hidden:
		_animate()
		global_transform = Transform3D(_turned_to(yaw), at)
		_small_gun()
	anchor_was = was
	anchor = at
	for shape: CollisionShape3D in _solids:
		shape.disabled = hidden or speed != 0.0
	_seen_at = [player.global_position, _seen_at[0]]
	_was = player.global_position


func _in_sight() -> bool:
	return police.seen(at + Vector3.UP * 13.6, float(numbers["shown"]))


func _turned_to(angle: int) -> Basis:
	return Basis(Vector3.UP, float(angle) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -float(pitch) / 65536.0 * TAU) * Basis(Vector3.BACK, -float(roll) / 65536.0 * TAU)


## Where a sphere touches it while it rolls, or INF.
func meets(middle: Vector3, radius: float) -> Vector3:
	if hidden or kind != DRIVES or speed == 0.0 or at.distance_to(player.global_position) >= HIT_NEAR:
		return Vector3.INF
	var frame := Transform3D(_turned_to(yaw), at)
	var low := Vector3(_box[0], _box[1], _box[2])
	var high := low
	for k in range(3, 24, 3):
		var corner := Vector3(_box[k], _box[k + 1], _box[k + 2])
		low = low.min(corner)
		high = high.max(corner)
	var near := frame * (frame.affine_inverse() * middle).clamp(low, high)
	return near if near.distance_to(middle) <= radius else Vector3.INF


func _place(n: int) -> Vector3:
	return Vector3(_path[n][0], _path[n][1], _path[n][2])


func _entry(n: int) -> bool:
	return int(_path[n][5]) & ENTRY != 0


func _leads() -> void:
	# FUN_00528570: the place the tank follows
	if leaving:
		if hidden or not _in_sight():
			gone = true
			return
		if _lead != GOES_AWAY:
			_lead_to(GOES_AWAY)
	if _lead > SLEEPS:
		_lead_ground()
	match _lead:
		ARRIVES:
			# FUN_005286D0
			_pace = float(_path[0][3])
			_choose()
			var to := _place(1 % _path.size()) - at
			turn = Officer.bearing(to)
			pitch = Skater.angle_bams(atan2(to.y, Vector2(to.x, to.z).length()))
			_lead = SLEEPS
		SLEEPS:
			if _lead_hidden and police.seen(at, float(numbers["shown"])):
				return
			_lead_hidden = false
			if police.wakes(self, _wake, _near, turn, _was):
				_asleep = false
				_lead_to(GOES)
		CHOOSES:
			# FUN_005287F0: how far it has to turn is told by the angle itself, not by the way to go
			_lead_to(BRAKES if _far() <= float(numbers["near"]) else STAYS if _choose() else GOES if absi(Skater.wrap_bams(-turn)) < 21845 else WAITS_TURN)
		GOES:
			if _goes_on():
				_lead_to(CHOOSES)
		STAYS:
			_pause += 1
			_lead_to(BRAKES if _far() <= float(numbers["near"]) else CHOOSES if _pause > PAUSE else STAYS)
		WAITS_TURN:
			# FUN_00527A40
			if _step == 0:
				_turning = true
				_pace = 0.0
				turn = Officer.bearing(_place(_index) - _lead_at)
				_step = 1
			elif _step == 1:
				_step = 1 if _turning else 2
			else:
				_lead_to(GOES)
		BRAKES:
			# FUN_00528980
			if _step == 0:
				_pace = maxf(_pace - float(numbers["loss"]), 0.0)
				_step = 1 if _pace <= 0.0 else 0
				_goes += Officer.toward(turn) * _pace
			elif _step == 1:
				attacks = _far() <= float(numbers["near"])
				_step = 1 if attacks else 2
			else:
				_lead_to(CHOOSES)
			police.escape.chased_by(kind, members.size(), _far())
		GOES_AWAY:
			if _goes_on():
				_choose()
	_direct()
	_ticks += 1


func _lead_to(lead: int) -> void:
	if lead != _lead:
		_step = 0
		_pause = 0
	_lead = lead


func _far() -> float:
	return _lead_at.distance_to(player.global_position)


func _choose() -> bool:
	# FUN_005280E0 and FUN_00527E90: the shorter way round to the place nearest to the player, and whether it is there already
	if not _asleep and not leaving:
		var here := player.global_position
		var best := -1
		for n in _path.size():
			if not _entry(n) and (best < 0 or _place(n).distance_to(here) < _place(best).distance_to(here)):
				best = n
		if best == _index:
			return true
		var ahead := 0.0
		var n := _index
		while n != best:
			ahead += float(_path[n][4])
			n = (n + 1) % _path.size()
		var back := 0.0
		n = _index
		while n != best:
			n = posmod(n - 1, _path.size())
			back += float(_path[n][4])
		_round = 1 if ahead <= back else -1
	_index = posmod(_index + _round, _path.size())
	while _entry(_index):
		_index = posmod(_index + _round, _path.size())
	# FUN_00527DD0
	var loss := float(numbers["loss"])
	var ticks := float(int((_pace - float(_path[_index][3])) / loss) + 1)
	_brake_far = (_pace - loss * 0.5 * ticks) * ticks
	return false


func _goes_on() -> bool:
	# FUN_00527C60 and FUN_00527B50
	var to := _place(_index) - _lead_at
	to.y = 0.0
	var far := to.length()
	var want := float(_path[_index][3])
	if not _aloft:
		if far <= _brake_far and want < _pace:
			_pace = maxf(_pace - float(numbers["loss"]), want)
		if _pace < want:
			_pace = minf(_pace + float(numbers["gain"]), want)
	if far >= LOOSE:
		turn = Skater.rotate_bams(turn, Officer.bearing(to), TURN_MOST)
	_goes = _lead_at + Officer.toward(turn) * _pace * (1.0 if _aloft else LEADS) + Vector3.UP * _drop
	return far < LOOSE


func _lead_ground() -> void:
	# FUN_005281C0 with the ray of FUN_005283E0
	if _pace == 0.0 and _drop == 0.0:
		_lead_at = _goes
		return
	var probe := police._probe()
	var from := _lead_at + Vector3.UP * LEAD_FROM
	var hit := probe.ground(from, _goes + Vector3.DOWN * RAY_TO, GROUND)
	if not hit.is_empty() and Officer.WALLS.has(probe.type_of(hit)):
		_goes = Vector3(hit["position"].x, _goes.y, hit["position"].z)
		hit = probe.ground(Vector3(_goes.x, from.y, _goes.z), _goes + Vector3.DOWN * RAY_TO, GROUND & ~WorldProbe.LAYER_WALL)
	_aloft = hit.is_empty() or Officer.WALLS.has(probe.type_of(hit))
	if _aloft:
		_drop = maxf(minf(_drop, 0.0) - float(numbers["fall"]), -float(numbers["fall_most"]))
	else:
		_goes.y = (hit["position"] as Vector3).y
		_drop = _goes.y - _lead_at.y
	_lead_at = _goes


func _settle() -> void:
	# FUN_00540D20 with the rays of FUN_005411D0
	if speed == 0.0:
		at = _middle
		return
	var probe := police._probe()
	for n in 4:
		var hit := probe.ground(_corners[n] + Vector3.UP * RAY_FROM, _corners[n] + Vector3.DOWN * RAY_TO, GROUND)
		if ParkedCar.feels(hit, ParkedCar.TANK):
			police.voices.feed(EnemyVoices.CRUSHES, hit["position"])
		if hit.is_empty():
			_falls[n] = minf(_falls[n], 0.0)
			_corners[n].y += _falls[n]
			_falls[n] = maxf(_falls[n] - float(numbers["fall"]), -float(numbers["fall_most"]))
		else:
			_falls[n] = (hit["position"] as Vector3).y - _corners[n].y
			_corners[n] = hit["position"]
	# the hull does not twist: the end that is more out of level tells what the other is
	var left := _corners[0].y - _corners[2].y
	var right := _corners[1].y - _corners[3].y
	if absf(left) <= absf(right):
		if right < 0.0:
			_corners[2].y = _corners[0].y - right
		else:
			_corners[0].y = _corners[2].y + right
	elif left < 0.0:
		_corners[3].y = _corners[1].y - left
	else:
		_corners[1].y = _corners[3].y + left
	_middle = (_corners[0] + _corners[1]) * FRONT + (_corners[2] + _corners[3]) * REAR
	var front := (_corners[0] + _corners[1]) * 0.5 - _middle
	pitch = Skater.angle_bams(atan2(front.y, Vector2(front.x, front.z).length()))
	yaw = Officer.bearing(front)
	var side := _corners[0] * (FRONT * 2.0) + _corners[2] * (REAR * 2.0) - _middle
	var level := (Basis(Vector3.UP, float(yaw) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -float(pitch) / 65536.0 * TAU)).inverse() * side
	roll = Skater.angle_bams(atan2(level.y, Vector2(level.x, level.z).length()))
	at = _middle


func _act() -> void:
	match _does:
		PLACED:
			if kind == DRIVES:
				yaw = turn
				_does = WAITS_ON
			else:
				_asleep = false
				_does = FOLLOWS
		WAITS_ON:
			if not _asleep:
				_does = FOLLOWS
				_motion = SETS_OFF
				hidden = false
		FOLLOWS:
			# FUN_005426C0 and FUN_00540CC0
			if kind == DRIVES:
				_follow()
				if shoots or _turning:
					_does = STOPS
					_motion = HALTS if speed != 0.0 else _motion
			elif shoots:
				_does = AIMS
			_turret = Skater.rotate_bams(_turret, 0, FULL)
		AIMS:
			_aims()
		SHOOTS:
			if _motion != BIG_SHOT:
				shoots = false
				_does = AIMS
		STOPS:
			# FUN_00541F60
			if speed > 0.0:
				speed = maxf(speed - float(numbers["loss"]), 0.0)
				if speed > 0.0:
					_roll_on(yaw)
			if speed == 0.0:
				_hull_turn = 0
				_does = AIMS if shoots else TURNS
				_motion = STANDS_STILL if shoots else TURN_ON
		TURNS:
			# FUN_00540AC0
			_hull_turn = mini(_hull_turn + GAINS, FULL)
			yaw = Skater.rotate_bams(yaw, turn, _hull_turn)
			var left := Skater.wrap_bams(turn - yaw)
			_side = 1 if left < 0 else 0
			if absi(left) < STOPS_TURN:
				_does = ENDS_TURN
				_motion = TURN_LAST
		ENDS_TURN:
			_hull_turn = maxi(_hull_turn - GAINS, 0)
			yaw = Skater.rotate_bams(yaw, turn, _hull_turn)
			if _motion != TURN_LAST:
				_turning = false
				_does = FOLLOWS


func _follow() -> void:
	# FUN_00542030
	var want := _pace + float(numbers["lead"])
	if speed < want:
		speed = minf(speed + float(numbers["gain"]), want)
	elif speed > want:
		speed = maxf(speed - float(numbers["loss"]), want)
	var to := _lead_at - at
	to.y = 0.0
	var far := to.length()
	placed = far < LOOSE
	if far == 0.0:
		speed = maxf(speed - float(numbers["loss"]), 0.0)
		return
	var bearing := Officer.bearing(to)
	var apart := absi(Skater.wrap_bams(bearing - yaw))
	_bend = apart if apart < _bend else mini(Skater.rotate_bams(_bend, apart, TURN_GAINS), TURN_MOST)
	var next := Skater.rotate_bams(yaw, bearing, _bend)
	_way = Officer.toward(next)
	if far < LOOSE:
		speed = maxf(speed - float(numbers["loss"]), 0.0)
	elif far < speed:
		speed = maxf(far - 1.0, 0.0)
	_roll_on(next)


func _roll_on(angle: int) -> void:
	# FUN_005414E0
	_middle += _way * cos(float(pitch) / 65536.0 * TAU) * speed
	var frame := Transform3D(_turned_to(angle), _middle)
	for n in 4:
		_corners[n] = frame * (CORNERS[n] as Vector3)


func _aims() -> void:
	# FUN_00541D10
	var to := player.global_position - at
	to.y = 0.0
	if to.length() <= TOO_NEAR:
		shoots = false
		return
	if not attacks:
		shoots = false
		_does = FOLLOWS
		return
	var bearing := Officer.bearing(to)
	var apart := Skater.wrap_bams(bearing - yaw)
	if absi(apart) > SIDE:
		_hull_turn = mini(_hull_turn + GAINS, FULL)
		yaw = Skater.rotate_bams(yaw, bearing, _hull_turn)
		return
	_hull_turn = 0
	_turret = Skater.wrap_bams(Skater.rotate_bams(_turret, apart, FULL))
	if shoots and _turret == apart:
		_does = SHOOTS
		_motion = BIG_SHOT
		_shoot()
		police.voices.say(self, 0xA0000)


func _shoot() -> void:
	# FUN_00541630 and FUN_0053FCC0
	var hand := _part(MOUTH[0])
	var end: Vector3 = hand * (MOUTH[1] as Vector3)
	var along := end - hand * (MOUTH[2] as Vector3)
	_smoke_at = Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)) * Basis(Vector3.RIGHT, -atan2(along.y, Vector2(along.x, along.z).length())), end)
	var here := player.global_position
	var goes := (here * 2.0 - _seen_at[0] * 3.0 + _seen_at[1]) * AHEAD
	police.lob(end, here + Vector3(goes.x, 0.0, goes.z))


func _part(bone: int) -> Transform3D:
	var skeleton := _figure.skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone)


func _small_gun() -> void:
	# FUN_005413E0 and FUN_00541450
	if _gun == null:
		if at.distance_to(player.global_position) < GUN_NEAR:
			_gun = TankGun.new()
			add_child(_gun)
			_gun.setup(police, player, kind)
		return
	if _gun.done:
		_gun.queue_free()
		_gun = null
		return
	if _gun.asks != TankGun.NOTHING:
		_hatch = 0 if _gun.asks == TankGun.TO_OPEN else 2
		_hatch_frame = -1.0
		_gun.asks = TankGun.NOTHING
	_gun.tick(_part(MOUNT[0]) * (MOUNT[1] as Vector3), _turned_to(yaw), yaw)


func _animate() -> void:
	# FUN_00543CA0 and the functions at 0x912240
	var starts := _played != _motion
	var moves := speed != 0.0
	if starts:
		_played = _motion
		_frame = 0.0
		_shake = 0.0
	if _played >= SETS_OFF and _played <= TURN_FIRST:
		police.voices.feed(EnemyVoices.TRACKS, at)
	match _played:
		STANDS_STILL:
			_clip = IDLE
			_steps(starts, false)
			_motion = SETS_OFF if moves and not starts else _motion
		SETS_OFF:
			_clip = START
			_motion = ROLLS if _steps(starts, true) else _motion
		ROLLS:
			_clip = DRIVE
			_steps(starts, false)
			_motion = STANDS_STILL if not moves and not starts else _motion
		HALTS:
			_clip = STOP
			_motion = STANDS_STILL if _steps(starts, true) else _motion
		TURN_FIRST, TURN_ON, TURN_LAST:
			_clip = TURN[_side][_played - TURN_FIRST] if starts else _clip
			if _steps(starts, _played != TURN_ON):
				_motion = TURN_ON if _played == TURN_FIRST else STANDS_STILL
		BIG_SHOT:
			_clip = SHOT
			if starts:
				_fade = 0.0
				for smoke in _smokes:
					smoke["frame"] = 0.0
			_motion = STANDS_STILL if _steps(starts, true) else _motion
	var pose := _figure.pose(_clip, floorf(_frame))
	if _played in [SETS_OFF, ROLLS, HALTS, TURN_FIRST, TURN_ON, TURN_LAST]:
		_shake = 1.0 if _shakes else 0.0
		pose = _figure.over(pose, _figure.pose(SHAKE, _shake), _moved[SHAKE])
	if _turret != 0:
		var clip: int = TURRET[0 if _turret > 0 else 1]
		pose = _figure.over(pose, _figure.pose(clip, minf(float(absi(_turret)) / TWISTS, 1.0)), _moved[clip])
	if _hatch >= 0:
		_hatch_frame += 1.0
		var clip: int = HATCH[_hatch]
		var last := float(int(_frames[clip]) - 1)
		pose = _figure.over(pose, _figure.pose(clip, clampf(_hatch_frame, 0.0, last)), _moved[clip])
		if _hatch_frame > last:
			_hatch_frame = -1.0 if _hatch == 0 else 0.0
			_hatch = 1 if _hatch < 2 else -1
	_shakes = not _shakes
	_figure.show(pose)
	_show_smoke()


func _steps(starts: bool, stays: bool) -> bool:
	if starts:
		return false
	_frame += 1.0
	var last := float(int(_frames[_clip]) - 1)
	if _frame <= last:
		return false
	_frame = last if stays else fmod(_frame, last + 1.0)
	return true


func _show_smoke() -> void:
	for smoke in _smokes:
		if smoke["frame"] < 0.0:
			continue
		smoke["node"].visible = true
		smoke["node"].global_transform = _smoke_at
		smoke["figure"].show(smoke["figure"].pose(0, smoke["frame"]))
		if smoke == _smokes[1] and smoke["frame"] >= SMOKE_FADES:
			_fade = minf(_fade + FADES, 1.0)
		Fade.all(smoke["node"], _fade if smoke == _smokes[1] else 0.0)
		smoke["frame"] += 1.0
		if smoke["frame"] > smoke["last"]:
			smoke["frame"] = -1.0
			smoke["node"].visible = false
