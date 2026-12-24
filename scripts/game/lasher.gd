class_name Lasher
extends Captain
# One who follows the player from roof to roof and strikes with a long ribbon (FUN_0053EB80). He finds his way as the captain does.
const TRUNK_LOW := Vector3(0.0, 2.4188, 0.1778)
const TRUNK_HIGH := Vector3(0.0, 15.2972, 0.2371)
const TRUNK_GIRTH := 2.3625
const ROD := 9                         # the part that holds it, the end of the rod and which way it points
const ROD_END := Vector3(-0.0526, -4.9536, 5.5123)
const ROD_ON := Vector3(-0.0526, -5.2459, 6.4686)
const LINKS := 20
const LINK := 3.0
const LASH_GIRTH := 3.0
const TOUCH_EVERY := 3
const UNROLLS_AFTER := 15
const UNROLLS_BY := 2
const LASHES_FOR := 31
const BOUNCE := -0.75                  # what is left of a step that goes through the ground
const FOLLOWS_BY := [0.7, 0.2, 0.1]
const GLOWS_BY := 0.2
const BROAD := 0.15
const OVER_ROOFS := 20.0               # how far a leap goes above the higher of its ends
const OFF_WALL := 3.0
const SPOKES := [Vector3(-BROAD, BROAD, 0.0), Vector3(BROAD, -BROAD, 0.0), Vector3(BROAD, BROAD, 0.0), Vector3(-BROAD, -BROAD, 0.0)]
enum {AWAKES = 30, UNROLLS, LASHES, ROLLS_UP, LEAPS, FLIES, LANDS}
enum {STARTS = 30, LIFTS, SWINGS, DROPS, SPRINGS, SETTLES}
const STILL := 15
const PACE := 30
const SPRINT := 13
const NOD := 16
const SLOWS := 14
const PAUSES := 29
const LEANS := 4
# the clips that play one motion through, and the clip after it (-1: it stays at the end, -2: it goes round)
const ONCE := {STARTS: [0, Captain.STANDS], LIFTS: [6, SWINGS], SWINGS: [7, -2], DROPS: [8, Captain.STANDS], SPRINGS: [1, -1], SETTLES: [2, Captain.WALKS]}

var _long := 0                         # +0x188: how many links are out
var _links: PackedVector3Array         # in his own space, and a tick ago
var _links_was: PackedVector3Array
var _steps: PackedVector3Array
var _glow: PackedFloat32Array
var _touches: Array = []               # the links that touch: {now, was}
var _shouted := false
var _to_roof: Vector3
var _flight: Vector3
var _rise := 0.0                       # +0xEC
var _strip := ImmediateMesh.new()
var _cloth := StandardMaterial3D.new()
var _shine := StandardMaterial3D.new()


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	super.setup(owner_police, data, skater)
	_hunts = true
	_follows = true
	_clip = RESTING
	_links.resize(LINKS)
	_links_was.resize(LINKS)
	_steps.resize(LINKS + 2)
	_glow.resize(LINKS)
	for paint: StandardMaterial3D in [_cloth, _shine]:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.vertex_color_use_as_albedo = true
		paint.albedo_texture = Assets.texture(str(Assets.json("enemies")[str(kind)]["ribbon"]))
	_shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = _strip
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon)


func strikes() -> bool:
	return not hidden and at.distance_to(player.global_position) < Officer.STRIKES


func limbs() -> Array:
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	return [[frame * TRUNK_LOW, frame * TRUNK_HIGH, TRUNK_GIRTH]]


## The links of the ribbon that touch the player: where each is and was.
func lash() -> Array:
	return _touches


func tick() -> void:
	super.tick()
	_touches = []
	_strip.clear_surfaces()
	if state in [UNROLLS, LASHES, ROLLS_UP] and not hidden:
		_swing()
		_show_ribbon()


func _act() -> void:
	match state:
		SLEEPS:
			# FUN_0053BE90
			if hidden and police.seen(at, float(_numbers["shown"])):
				return
			hidden = false
			if _wakes():
				state = AWAKES
				police.voices.say(self, 0x150000, 0, true)
				_clip = STARTS
		AWAKES:
			if _clip != STARTS:
				state = PICKS
		WAY:
			# FUN_0053E050
			_clip = WALKS
			_quicken(float(_numbers["pace"]))
			_ticks += 1
			if _ticks - 1 > int(_numbers["follow"]):
				state = PICKS
			if not _on_way():
				state = PICKS
			if _finds_leap():
				state = LEAPS
				return
			_may_call()
		CHASE:
			# FUN_0053E160
			_clip = WALKS
			_quicken(float(_numbers["pace"]))
			var far := _toward_goal()
			if far < 0.0 or _box != police.box:
				state = PICKS
			elif far <= float(_numbers["reach"]):
				state = UNROLLS
				_clip = LIFTS
				_draws = true
				_wait = 0
				_ticks = 0
				speed = 0.0
			else:
				_may_call()
		UNROLLS:
			# FUN_0053E330
			_faces()
			if _clip != LIFTS:
				state = LASHES
				_ticks = 0
				police.voices.say(self, 0x150005, 0, true)
			_ticks += 1
			if _ticks == UNROLLS_AFTER:
				police.voices.say(self, 0x150004, 0, true)
			if _ticks - 1 > UNROLLS_AFTER:
				_long = mini(_long + UNROLLS_BY, LINKS - 1)
		LASHES:
			# FUN_0053E490
			var to := player.global_position - at
			to.y = 0.0
			if to.length() <= float(_numbers["reach"]):
				_ticks += 1
				if _ticks - 1 < LASHES_FOR and police.box >= 0:
					_faces()
					police.escape.chased_by(kind, members.size(), at.distance_to(player.global_position))
					return
			state = ROLLS_UP
			_clip = DROPS
			_wait = 0
			_ticks = 0
		ROLLS_UP:
			# FUN_0053E5F0
			_faces()
			if _clip != DROPS:
				state = PICKS
				_draws = false
				_wait = 0
			_long = maxi(_long - 1, 0)
		GOES:
			# FUN_0053E730
			var pace := float(_numbers["pace"]) * 2.0
			if speed < pace:
				speed = minf(speed + float(_numbers["gain"]) * 2.0, pace)
			if not _on_way():
				gone = true
				speed = 0.0
		LEAPS:
			_spring()
		FLIES:
			# FUN_0053EAD0
			_fly()
			if not _shouted and _rise < 0.0 and not police.voices.speaks(self):
				_shouted = true
				police.voices.say(self, 0x150002)
			if not _aloft:
				state = LANDS
				_clip = SETTLES
				_rise = 0.0
				_fall = 0.0
		LANDS:
			# FUN_0053C190
			if speed > 0.0:
				speed -= float(_numbers["loss"])
			if _clip != SETTLES:
				state = PICKS
		_:
			super._act()


func _met() -> void:
	pass


func _may_call() -> void:
	# FUN_0053CD30
	_wait += 1
	if _wait > int(_numbers["after"]):
		_calls = true
		_then = state
		state = CALLS
		_wait = 0


func _faces() -> void:
	# FUN_0053D000
	turn = Skater.rotate_bams(turn, Officer.bearing(player.global_position - at), int(_numbers["turn"]))


func _finds_leap() -> bool:
	# FUN_0053CD90: the last of the places a mark leads to is taken, whichever way he goes
	for mark in police.leaps:
		if at.distance_to(Vector3(mark["at"][0], mark["at"][1], mark["at"][2])) < float(mark["near"]):
			var to: Array = mark["to"][-1]
			_to_roof = Vector3(to[0], to[1], to[2])
			return true
	return false


func _spring() -> void:
	# FUN_0053E800
	_clip = SPRINGS
	var fall := float(_numbers["fall"])
	var top := maxf(at.y, _to_roof.y) + OVER_ROOFS
	var up := ceilf(sqrt((top - at.y) * 2.0 / fall))
	var down := ceilf(sqrt((top - _to_roof.y) * 2.0 / fall))
	_rise = up * fall
	_flight = _to_roof - at
	_flight.y = 0.0
	speed = _flight.length() / (up + down)
	_flight = _flight.normalized()
	turn = Officer.bearing(_flight)
	_fly()
	state = FLIES
	_shouted = false
	police.voices.say(self, 0x150001, 0, true)


func _fly() -> void:
	# FUN_0053CEE0
	if _blocked != Vector3.ZERO:
		_next += _blocked * OFF_WALL
		speed = 0.0
	_next += _flight * speed + Vector3.UP * _rise
	_rise -= float(_numbers["fall"])


func _swing() -> void:
	# FUN_0053D0A0: every link goes on with what the one before it did, and stays as far from it as it was
	var skeleton := _figure.skeleton()
	var hand := global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(ROD)
	var end := hand * ROD_END
	var on := (hand * ROD_ON - end) * 0.5
	for i in range(_steps.size() - 1, 0, -1):
		_steps[i] = _steps[i - 1]
	_links_was[0] = _links[0]
	_steps[0] = end - _links[0]
	_links[0] = end
	if _long == 0:
		_links.fill(end)
		_links_was.fill(end)
		return
	var fastest := 0
	for n in range(1, LINKS):
		_links_was[n] = _links[n]
		var step := on + _steps[n] * FOLLOWS_BY[0] + _steps[n + 1] * FOLLOWS_BY[1] + _steps[n + 2] * FOLLOWS_BY[2]
		var next := _links[n] + step
		if next.y < 0.0:
			next.y = step.y * BOUNCE
		var way := next - _links[n - 1]
		if way == Vector3.ZERO:
			_links[n] = _links[0]
		else:
			next = _links[n - 1] + way.normalized() * LINK
		_steps[n] = next - _links[n]
		_links[n] = next
		if n < _long:
			_glow[n] = minf(_steps[n].length() * GLOWS_BY, 1.0)
			fastest = n if _steps[n].length() > _steps[fastest].length() * float(fastest > 0) else fastest
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	if fastest > 0 and _steps[fastest].length() * GLOWS_BY > 1.0:
		police.voices.feed(EnemyVoices.LASHES, frame * _links[fastest])
	for n in range(1, _long, TOUCH_EVERY):
		if (frame * _links[n]).distance_to(player.global_position) < Officer.STRIKES:
			_touches.append({"now": frame * _links[n], "was": frame * _links_was[n]})


func _show_ribbon() -> void:
	# FUN_0053D630: two bands across each other, and the way each link has come
	if _long < 2:
		return
	var camera := get_viewport().get_camera_3d()
	var across := Basis(Vector3.UP, float(Officer.bearing(-camera.global_basis.z)) / 65536.0 * TAU) if camera else Basis.IDENTITY
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _cloth)
	for n in range(1, _long):
		for band in [0, 2]:
			var a: Vector3 = across * SPOKES[band]
			var b: Vector3 = across * SPOKES[band + 1]
			_quad([_links[n - 1] + a, _links[n - 1] + b, _links[n] + a, _links[n] + b], 0.5, 1.0, 1.0, 1.0)
	_strip.surface_end()
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _shine)
	for n in range(1, _long):
		_quad([_links_was[n - 1], _links[n - 1], _links_was[n], _links[n]], 0.0, 0.5, _glow[n - 1] * _glow[n - 1] if n > 1 else 0.0, _glow[n] * _glow[n])
	_strip.surface_end()


func _quad(corners: Array, high: float, low: float, first: float, second: float) -> void:
	for k in [0, 1, 2, 2, 1, 3]:
		_strip.surface_set_color(Color(1.0, 1.0, 1.0, first if k < 2 else second))
		_strip.surface_set_uv(Vector2(0.0 if k < 2 else 1.0, high if k % 2 == 0 else low))
		_strip.surface_add_vertex(corners[k])


func _animate() -> void:
	# FUN_0053EBD0 with the functions at 0x911DDC
	if hidden:
		return
	if _clip != _clip_was:
		_clip_was = _clip
		_started = false
		_frame = 0.0
		_arm_frame = 0.0
		_fade = 0.0
	var first := not _started
	_started = true
	var pose := {}
	var nods := false
	if ONCE.has(_clip):
		_base = ONCE[_clip][0]
		var then := int(ONCE[_clip][1])
		if not first and _forward(_base, then != -2) and then >= 0:
			_clip = then
	else:
		match _clip:
			STANDS:
				_base = STILL
				if first:
					_fade_from()
				elif not _fades():
					_forward(_base, false)
				if not first and (at.x != _shown_at.x and at.z != _shown_at.z or _shown_turn != turn):
					_clip = WALKS
			WALKS:
				_base = PACE
				if first:
					_fade_from()
					_stride = fmod(_stride + 1.0, float(_frames[PACE]))
					_runs = 0.0
				elif speed == 0.0 and _shown_turn == turn:
					_clip = STANDS
				elif _fades():
					_runs = 0.0
				else:
					pose = _strides()
				_frame = _stride if pose.is_empty() else _frame
			HALTS:
				_base = SLOWS
				if at.x == _shown_at.x and at.z == _shown_at.z:
					_clip = CALLING
				else:
					_stride = fmod(_stride + 1.0, float(_frames[SLOWS]))
					_frame = _stride
			CALLING:
				_base = PAUSES
				if first:
					_fade_from()
					speed = 0.0
				elif not _fades():
					_forward(_base, false)
			RESTING:
				_base = STILL
				if not first and _forward(_base, true):
					_clip = FIDGET if randf() < FIDGETS else RESTING
					_frame = 0.0 if _clip == RESTING else _frame
			FIDGET:
				_base = STILL
				nods = true
				if not first:
					_arm_frame += 1.0
					if _arm_frame > float(int(_frames[NOD]) - 1):
						_arm_frame = float(int(_frames[NOD]) - 1)
						_clip = RESTING
	if pose.is_empty():
		pose = _figure.pose(_base, _frame)
	if _fade > 0.0:
		pose = _figure.mix(pose, _faded, _fade)
	if nods:
		pose = _figure.over(pose, _figure.pose(NOD, _arm_frame), _moved[NOD])
	if _pitch != 0:
		pose = _figure.over(pose, _figure.pose(LEANS, _lean_frame()), _moved[LEANS])
	_figure.show(pose)
	_shown_at = at
	_shown_turn = turn


func _strides() -> Dictionary:
	# FUN_0053EFF0
	var wanted := minf(speed * RUNS, 1.0)
	_runs = wanted if absf(wanted - _runs) < EASE else _runs + EASE * signf(wanted - _runs)
	var shown := _figure.mix(_figure.pose(PACE, _stride), _figure.pose(SPRINT, fmod(_stride, float(_frames[SPRINT]))), _runs)
	_stride = fmod(_stride + 1.0, float(_frames[PACE]))
	return shown
