class_name Sniper
extends Post
# One who aims with a beam of red light from where it stands, and runs away when the player comes near (FUN_0053B3F0).
const STANDS := [Vector3(0.0, 2.7153, 0.4149), Vector3(0.0, 17.6098, 0.1778), 2.628]
const LIES := [Vector3(-3.0537, 0.0, -1.1752), Vector3(3.0537, 16.4274, -1.1752)]      # a flat one along the back of one who lies
const MIDDLE := 10.342
const WIDE := 0.1
const BEYOND := 50.0                   # how far the beam goes on, and how thick it is to touch
const THICK := 1.0
const RED := Color(1.0, 0.0, 0.0, 1.0)
const QUARTER := 0x2000
const RUNS := 1.38889
const FADES := 0.72
const RUN := 6
const RUN_SLOW := 7
enum {TAKES, RESTS, LOOKS_OUT, AIMS, SHOOTS, SHOT, CAUGHT_OUT, TURNS, FLEES}
enum {STILL, FIRES_ONE, FRIGHT, RUNNING}

var speed := 0.0
var was: Vector3
var carried := {}                      # the spot on it (+0x108)
var off := false
var beam := false
var _does := TAKES
var _lies := false                   # +0x84
var _next_at: Vector3
var _fall := 0.0
var _wall := Vector3.ZERO
var _away := 0                         # +0xB4
var _wait := 0                         # +0x98
var _late := 0                         # +0x86
var _yaw := 0                          # +0xBC
var _aim := 0                          # +0xC4
var _asked := false                    # flag 0x40000
var _sure := false                     # flag 0x80000
var _muzzle: Vector3
var _meets := false                    # flag 0x20000
var _felt := false
var _motion := STILL
var _played := -1
var _clip := 0
var _frame := 0.0
var _slow := 0.0
var _twist := -1
var _twisted := 0.0
var _frames: Array
var _moved: Array
var _figure := Figure.new()
var _fire_light: MuzzleFlash
var _strip := ImmediateMesh.new()
var _paint := StandardMaterial3D.new()


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	numbers = made["numbers"]
	_wake = int(data["wake"])
	_near = data["near"]
	var place: Array = data["place"]
	at = Vector3(place[0], place[1], place[2])
	was = at
	_next_at = at
	turn = Skater.wrap_bams(int(data["turn"][1]))
	_yaw = turn
	_aim = turn
	_was = player.global_position
	_lies = int(data["count"]) > 1
	_frames = made["frames"]
	_moved = made["moved"]
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_figure.bind(model)
	_figure.use(_figure.sample(_frames))
	_fire_light = MuzzleFlash.of(kind, _figure)
	add_child(_fire_light)
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = _strip
	ribbon.top_level = true
	add_child(ribbon)
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo = true
	position = at
	rotation.y = float(_yaw) / 65536.0 * TAU


func carry(mark: Dictionary) -> void:
	carried = police.spots.carry(mark, _figure.skeleton())


func bodies() -> Array:
	return [self]


func strikes() -> bool:
	return not _lies and _does != FLEES and at.distance_to(player.global_position) < Officer.STRIKES


func limbs() -> Array:
	var frame := Transform3D(Basis(Vector3.UP, float(_yaw) / 65536.0 * TAU), at)
	return [[frame * (STANDS[0] as Vector3), frame * (STANDS[1] as Vector3), STANDS[2]]]


func tick() -> void:
	was = at
	if _does == FLEES:
		_ground()
	elif _does != AIMS and _felt:
		_flee()
	_act()
	if gone:
		return
	position = at
	_animate()
	rotation.y = float(_yaw) / 65536.0 * TAU
	_fire_light.tick(_motion == FIRES_ONE)
	_felt = at.distance_to(player.global_position) < Officer.STRIKES and police.balls.any(func(ball: Dictionary) -> bool: return _touches(ball["now"], float(ball["radius"])))
	beam = _does == AIMS
	if beam:
		_meets = _crosses()
	_show_beam()
	if not carried.is_empty():
		police.spots.move(carried, Transform3D(basis, at), true)
	_was = player.global_position


func _act() -> void:
	match _does:
		TAKES:
			_does = RESTS
		RESTS:
			_does = LOOKS_OUT
			_wait = 0
		LOOKS_OUT:
			# FUN_0053AE80
			if leaving or _surprised():
				_flee()
				return
			_aim = turn
			_wait -= 1
			if _wait >= 0:
				return
			_wait = int(numbers["again"])
			if _wakes():
				_does = AIMS
				_late = 0
		AIMS:
			_aims()
		SHOOTS:
			# FUN_00539F30
			_does = SHOT
			_motion = FIRES_ONE
			police.fire(_muzzle, _sure)
			_asked = false
			_sure = false
		SHOT:
			if _motion != FIRES_ONE:
				_does = LOOKS_OUT
				_yaw = turn
		CAUGHT_OUT:
			# FUN_0053A050
			_away = Officer.bearing(at - player.global_position)
			_does = TURNS
		TURNS:
			# FUN_0053A0D0
			turn = Skater.rotate_bams(turn, _away, int(numbers["turn"]))
			if _motion != FRIGHT:
				_does = FLEES
				_next_at = at
				_wait = 0
			_yaw = turn
		FLEES:
			# FUN_0053B190
			if not police.seen(at + Vector3.UP * MIDDLE, float(numbers["shown"])):
				gone = true
				return
			_runs()
			_yaw = turn


func _flee() -> void:
	_does = CAUGHT_OUT
	_motion = FRIGHT


func _surprised() -> bool:
	# FUN_0053A660
	var to := player.global_position - at
	return to.length() < float(numbers["near"]) and to.dot(Officer.toward(turn)) > 0.0


func _aims() -> void:
	# FUN_0053AF40: the faster the player goes the later it is
	var behind := roundi(absf(player.speed) / Skater.TICK * float(numbers["late"]))
	_late = mini(behind, Police.TRAIL - 1)
	if not _wakes():
		_does = LOOKS_OUT
		_wait = 0
	elif _surprised():
		_flee()
	else:
		_wait -= 1
		if _wait < 1:
			_does = SHOOTS
			_wait = int(numbers["between"])
		elif _wait <= int(numbers["asks"]) and not _asked:
			_asked = true
			_sure = police.clear(_muzzle)
		elif _sure:
			_sure = player.can_be_shot()
	_face()


func _face() -> void:
	# FUN_0053AB70
	var to := _target() - at
	var way := Officer.bearing(to) if absf(to.x) >= 0.1 or absf(to.z) >= 0.1 else _yaw
	_aim = way if _lies else _yaw
	_yaw = _yaw if _lies else way


func _target() -> Vector3:
	return police.trail_at(0 if _sure else _late)


func _runs() -> void:
	# FUN_0053A520
	speed = minf(speed + float(numbers["gain"]), float(numbers["pace"]))
	if _wall != Vector3.ZERO:
		turn = Skater.wrap_bams(Officer.along_wall(_wall, turn, randi() % 2))
	_next_at += Officer.toward(turn) * speed + Vector3.UP * _fall


func _ground() -> void:
	# FUN_0053A270
	_wall = Vector3.ZERO
	if speed == 0.0 and _fall == 0.0:
		at = _next_at
		return
	var probe := police._probe()
	var from := at + Vector3.UP * Officer.FEET
	var hit := probe.ground(from, _next_at + Vector3.DOWN * Officer.BELOW, Officer.MASK)
	if not hit.is_empty() and Officer.WALLS.has(probe.type_of(hit)):
		_wall = hit["normal"]
		_next_at = Vector3(hit["position"].x, _next_at.y, hit["position"].z) + _wall
		hit = probe.ground(Vector3(_next_at.x, from.y, _next_at.z), _next_at + Vector3.DOWN * Officer.BELOW, Officer.MASK & ~WorldProbe.LAYER_WALL)
	if not hit.is_empty() and not Officer.WALLS.has(probe.type_of(hit)):
		_next_at.y = (hit["position"] as Vector3).y
		_fall = _next_at.y - at.y
		var went := _next_at - at
		turn = Skater.rotate_bams(turn, Officer.bearing(went), int(numbers["turn"])) if absf(went.x) >= 0.1 or absf(went.z) >= 0.1 else turn
	else:
		_fall = maxf(_fall - float(numbers["fall"]), -float(numbers["fall_most"])) if _fall <= 0.0 else 0.0
	at = _next_at


func _touches(place: Vector3, radius: float) -> bool:
	if _lies:
		var skeleton := _figure.skeleton()
		var there: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(0)).affine_inverse() * place
		return there.distance_to(there.clamp(LIES[0], LIES[1])) < radius
	return limbs().any(func(limb: Array) -> bool: return Geometry3D.get_closest_point_to_segment(place, limb[0], limb[1]).distance_to(place) < float(limb[2]) + radius)


func _crosses() -> bool:
	# FUN_0053AA80
	_muzzle = _fire_light.end()
	var to := _target()
	return police.balls.any(func(ball: Dictionary) -> bool: return Geometry3D.get_closest_point_to_segment(ball["now"], _muzzle, to).distance_to(ball["now"]) < THICK + float(ball["radius"]))


func _show_beam() -> void:
	# FUN_0053A740
	_strip.clear_surfaces()
	if not beam:
		return
	var to := _target()
	var side := police.camera_up() * WIDE
	var ends := [[_muzzle, RED], [to, RED]]
	if not _meets:
		ends.append([to + (to - _muzzle).normalized() * BEYOND, Color(RED, 0.0)])
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _paint)
	for end: Array in ends:
		for out: Vector3 in [side, -side]:
			_strip.surface_set_color(end[1])
			_strip.surface_add_vertex(end[0] + out)
	_strip.surface_end()


func _animate() -> void:
	# the functions at 0x911B5C
	var base := 3 if _lies else 0
	var starts := _played != _motion
	if starts:
		_played = _motion
		_frame = 0.0
		_twist = -1
	match _played:
		STILL:
			if starts:
				_clip = base
			else:
				if _lies:
					_twists()
				else:
					var by := Skater.wrap_bams(_aim - _yaw)
					_clip = base if by == 0 else 9 if by < 0 else 10
				_frame = fmod(_frame + 1.0, float(_frames[_clip]))
		FIRES_ONE:
			_clip = base + 1
			if starts:
				_fire_light.start()
				if _lies:
					_twists()
			elif _ends():
				_motion = STILL
		FRIGHT:
			_clip = base + 2
			if not starts and _ends():
				_motion = RUNNING
		RUNNING:
			_clip = RUN
			_slow = clampf(1.0 - speed * FADES, 0.0, 1.0) if speed < RUNS else 0.0
			_frame = 0.0 if starts else fmod(_frame + (minf(_slow + 0.2, 1.0) if _slow > 0.0 else 1.0), float(_frames[RUN]))
	var pose := _figure.pose(_clip, _frame)
	if _played == RUNNING and _slow > 0.0:
		pose = _figure.mix(pose, _figure.pose(RUN_SLOW, _frame), _slow)
	if _twist >= 0:
		pose = _figure.over(pose, _figure.pose(_twist, _twisted), _moved[_twist])
	_figure.show(pose)


func _ends() -> bool:
	_frame += 1.0
	if _frame <= float(int(_frames[_clip]) - 1):
		return false
	_frame = float(int(_frames[_clip]) - 1)
	return true


func _twists() -> void:
	var by := Skater.wrap_bams(_aim - _yaw)
	_twist = -1 if by == 0 else 12 if by < 0 else 11
	_twisted = minf(float(absi(by)) / QUARTER, 1.0)
