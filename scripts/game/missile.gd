class_name Missile
extends Node3D
# A missile of a helicopter (FUN_005161B0): it turns after the player, sways, and bursts where it touches something.
const FASTEST := 5.55556
const GAIN := 0.37037037
const GRIP := 0x10
const TURN := 0xAAA
const SWAYS := 10.0
const SWAY_LESS := 0.99
const LASTS := 300
const STAYS := 29
const RADIUS := 3.0
const SOLID := 3
const TRAIL := 30
const TAIL := Vector3(0.0, 0.0, -29.0)                 # 0x90DF74
const WIDE := [[Vector2(1.5, 1.5), Vector2(-1.5, -1.5)], [Vector2(1.5, -1.5), Vector2(-1.5, 1.5)]]     # 0x90DF90, three times as wide at the end
const FULL := 14                       # the pieces of the trail that do not fade
const PICTURE_STEP := 0.125
const PUFF_FADES := 17.0
enum {STARTS, GOES, BURSTS, ENDS, GONE}

var state := STARTS
var at: Vector3
var by := 0                            # whose it is, for the sound of the blast
var was: Vector3
var touched := false                   # +0x2D4
var _police: Police
var _player: Skater
var _from: Vector3
var _first: Vector3
var _mid: Vector3                      # +0x94: where it would be if it did not sway
var _pitch := 0
var _turn := 0
var _speed := 0.0
var _pitch_grip := 0
var _turn_grip := 0
var _phase := 0x10000
var _phase_step := 0
var _aside := Vector3.ZERO
var _sways := SWAYS
var _ticks := 0
var _hit := {}
var _trail: PackedVector3Array = []
var _newest := 0
var _odd := false
var _slide := 0.0
var _frame := 0.0
var _parts := {}
var _smoke := ImmediateMesh.new()
var _paint := StandardMaterial3D.new()


func setup(owner_police: Police, skater: Skater, from: Vector3, to: Vector3, made: Dictionary) -> void:
	_police = owner_police
	_player = skater
	_from = from
	_first = to
	at = from
	was = from
	_mid = from
	for name: String in ["body", "flash", "puff"]:
		var known: Dictionary = made[name]
		var node := Assets.model(str(known["file"]))
		add_child(node)
		node.visible = false
		_parts[name] = {"node": node, "figure": Figure.of(node, str(known["file"]), [int(known["frames"])]), "frames": int(known["frames"])}
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = _smoke
	ribbon.top_level = true
	add_child(ribbon)
	_paint.albedo_texture = Assets.texture(str(made["trail"]))
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo = true
	_paint.texture_repeat = true


func tick(camera: Camera3D) -> void:
	was = at
	match state:
		STARTS:
			# FUN_00514FD0
			var to := _first - at
			if to == Vector3.ZERO:
				state = GONE
				return
			_turn = Officer.bearing(to)
			_pitch = Interceptor._rise(to)
			_trail.resize(TRAIL)
			_trail.fill(_tail())
			state = GOES
		GOES:
			# FUN_00516540
			_slide = fposmod(_slide - PICTURE_STEP, 1.0)
			_frame += 1.0
			if not _hit.is_empty() or touched:
				at = _hit.get("position", at)
				state = BURSTS
			else:
				_go()
				_hit = _police._probe().ground(was, at, SOLID)
				ParkedCar.feels(_hit, ParkedCar.BLAST)
				_ticks += 1
				if _ticks > LASTS:
					state = GONE
		BURSTS:
			# FUN_005166A0
			state = ENDS
			_ticks = 0
			_leave(at)
			_police.burst(at, by)
		ENDS:
			_ticks += 1
			_leave(at)
			if _ticks > STAYS:
				state = GONE
	if state == STARTS or state == GONE:
		return
	if state != ENDS and _odd:
		_leave(_tail())
	_odd = not _odd
	_show(camera)


func _basis_of() -> Basis:
	return Basis(Vector3.UP, float(_turn) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -float(_pitch) / 65536.0 * TAU)


func _tail() -> Vector3:
	return at + _basis_of() * TAIL


func _leave(place: Vector3) -> void:
	_newest = (_newest + 1) % TRAIL
	_trail[_newest] = place


func _go() -> void:
	# FUN_00515200
	_speed = minf(_speed + GAIN, FASTEST)
	var to := _player.global_position - at
	if to == Vector3.ZERO:
		touched = true
		return
	var rises := Interceptor._rise(to)
	var turns := Officer.bearing(to) if absf(to.x) >= 0.1 or absf(to.z) >= 0.1 else 0
	_pitch_grip = _rate(_pitch_grip, absi(Skater.wrap_bams(_pitch - rises)))
	_turn_grip = _rate(_turn_grip, absi(Skater.wrap_bams(_turn - turns)))
	_pitch = Skater.rotate_bams(_pitch, rises, _pitch_grip)
	_turn = Skater.rotate_bams(_turn, turns, _turn_grip)
	_phase += _phase_step
	_mid += Flock.toward(_pitch, _turn) * _speed
	if _phase > 0xFFFF:
		var by := randf()
		_phase = 0
		_phase_step = int(by * 256.0 + 1024.0)
		_aside = Vector3.RIGHT.rotated(Vector3.BACK, by * PI)
	var sways := sin(float(_phase) / 65536.0 * TAU) * _sways
	_sways *= SWAY_LESS
	at = _mid + _aside * sways


static func _rate(now: int, off: int) -> int:
	return off if off < now else mini(Skater.rotate_bams(now, off, GRIP), TURN)


func _show(camera: Camera3D) -> void:
	# FUN_00516350
	_part("body", at, state == GOES, fmod(_frame, float(_parts["body"]["frames"])))
	_part("flash", _from, _frame < float(_parts["flash"]["frames"]), _frame)
	_part("puff", _from, _frame < float(_parts["puff"]["frames"]), _frame)
	if _frame >= PUFF_FADES and _parts["puff"]["node"].visible:
		Fade.all(_parts["puff"]["node"], clampf((_frame - PUFF_FADES + 1.0) / 13.0, 0.0, 1.0))
	_frame += 1.0 if state >= BURSTS else 0.0
	# FUN_00515760
	var faces := -camera.global_basis.z
	var side := Basis(Vector3.UP, atan2(faces.x, faces.z))
	_smoke.clear_surfaces()
	_smoke.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _paint)
	for pair: Array in WIDE:
		for n in TRAIL - 1:
			var alphas := [_alpha(n), _alpha(n)]
			for corner: Array in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
				var on: int = n + int(corner[0])
				var out: Vector2 = pair[corner[1]] * (1.0 + 2.0 * float(on) / float(TRAIL))
				_smoke.surface_set_color(Color(1.0, 1.0, 1.0, alphas[corner[0]]))
				_smoke.surface_set_uv(Vector2(_slide + PICTURE_STEP * float(on), float(corner[1])))
				_smoke.surface_add_vertex(_trail[posmod(_newest - on, TRAIL)] + side * Vector3(out.x, out.y, 0.0))
	_smoke.surface_end()


static func _alpha(n: int) -> float:
	return 1.0 if n < FULL else float((2 * FULL - n) * 16 + 15) / 255.0


func _part(name: String, place: Vector3, shown: bool, when: float) -> void:
	var part: Dictionary = _parts[name]
	var node: Node3D = part["node"]
	node.visible = shown
	if shown:
		node.global_transform = Transform3D(_basis_of(), place)
		part["figure"].show(part["figure"].pose(0, when))


func touches(ball: Dictionary) -> bool:
	return state == GOES and at.distance_to(ball["now"]) < RADIUS + float(ball["radius"])
