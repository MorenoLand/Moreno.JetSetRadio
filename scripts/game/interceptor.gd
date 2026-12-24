class_name Interceptor
extends Node3D
# The agents' car (FUN_00528B40 and FUN_004FE390) and the patrol car (FUN_00531190), which only looks and sounds different: woken like a squad it drives from place to place, each with its own speed and with what the
# car does there: slide round a bend, spin to a stop, or hit a wall. It throws the skater until it stands still.
const LIGHTS := {Squad.PATROL: ["car", Vector3(0.0, 17.48, -2.72), Vector3(0.0, 14.35, -2.72)], Squad.RIDER: ["bike", Vector3(0.0, 5.64, -0.61), Vector3(0.0, 4.04, -0.61)]}  # 0x9102FC, 0x909BA4
const NEXT_REACH := 3
const FROM := 3.0
const BELOW := 1.0
const FALL_MOST := 2.77778
const WHEELS_FROM := 5.0
const BUMP := 0.2
const FLASH_FALLS := 0.925926
const FLASH_GONE := -30.0
# how far the car turns in a slide and the frame that is held, by what it does (FUN_004FE5C0)
const SLIDES := {1: [0x2000, 10], 2: [-0x2000, 10], 3: [0x3000, 13], 4: [-0x3000, 13], 5: [0x4000, 16], 6: [-0x4000, 16], 7: [0x6000, 21], 8: [-0x6000, 21], 9: [0x6000, 21], 10: [-0x6000, 21]}
const CLIPS := {0: 11, 1: 11, 2: 0, 3: 1, 4: 2, 5: 3, 6: 4, 7: 5, 8: 6, 9: 7, 10: 8, 11: 9, 12: 10, 13: 11, 14: 12, 15: 13, 16: 11}
const ROLLS := 14                      # the motion of the wheels
const BREAKS := {2: 9, 4: 1, 5: 30, 6: 30, 7: 23, 8: 23}      # the frame in which the car is a wreck
const SKIPS := [1.0, 18.0]
const PUSH := 0.7                      # how much of a contact is left in the way it goes on (FUN_00509AC0)
const LIGHT := 0.88                    # how much of its own way counts against a motorcycle
enum {STARTS, WAITS, DRIVES, COASTS}
const CLANGS := {2: [0.0, 9.0], 3: [1.0, 18.0], 4: [1.0, 18.0], 5: [0.0, 19.0, 30.0], 6: [0.0, 19.0, 30.0], 7: [16.0, 23.0], 8: [16.0, 23.0], 9: [0.0, 9.0], 10: [0.0, 8.0]}     # the frames in which a car is heard hitting something
const SCREAMS := 5                     # after so many ticks in the air

var police: Police
var player: Skater
var kind: int
var leaving := false
var gone := false
var at: Vector3
var was: Vector3
var turn := 0
var speed := 0.0
var _numbers: Dictionary
var _wake: int
var _near: Array
var _route: Array
var _next := 1                         # +0x8C
var _does := 0                         # +0xA0
var _drive := STARTS
var _coasting := false                 # +0xCC
var _asleep := true                    # flag 1
var _to_coast := false                 # flag 0x10000
var _aloft := false                    # flag 0x80
var _walled := false                   # flag 0x200
var _gains := false                    # flag 0x40000
var _done := false                     # flag 0x80000: it stands and is solid
var _swerved := false                  # flag 0x100000
var _sliding := false                  # flag 0x800000
var _lift := 0.0                       # +0x88
var _dropped := 0                      # +0xA8
var _normal := Vector3.UP
var _goes: Vector3                     # +0x7C
var _grip := 0                         # +0xB8
var _brake_far := 0.0                  # +0x94
var _was_player: Vector3
var _state := 0
var _shown := -1
var _step := 0
var _frame := 0.0
var _cycle := 0.0
var _wheel := 0.0
var _bend := 0
var _slide := 0
var _stop := 0
var _blend := 0.0
var _yaw := 0
var _pitch := 0
var _roll := 0
var _spin := 0                         # what another car makes of it
var _rear := [Vector3.ZERO, Vector3.ZERO]
var _heights := [0.0, 0.0]
var _drops := [0.0, 0.0]
var _settled := false                  # flag 0x200000
var _placed := false
var _frames: Array
var _moved: Array
var _box: Array
var _wheels: Array
var _car: Node3D
var _wreck: Node3D
var _figure := Figure.new()
var _broken := Figure.new()
var _solids: Array
var type := 0x1E                       # of the box: a car, or a motorcycle 0x1F
var contacts: Array = []               # the others its box touched in the last tick, the nearest first
var _met: Node3D                       # +0xC8: the last one that counted
var anchor: Vector3                    # the place of the box, now and a tick ago
var anchor_was: Vector3
var _effects := {}                     # name -> {node, figure, frame, frames}
var _tail := ""
var _clanged := -1.0
var _flash_from: Vector3
var _flash_drop := 0.0

static var _poses := {}


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var enemies: Dictionary = Assets.json("enemies")
	var made: Dictionary = enemies[str(kind)]
	_numbers = made["numbers"]
	_frames = made["frames"]
	_moved = made["moved"]
	_box = [["box", made["box"]]]
	_wheels = made["wheels"].map(func(w: Array) -> Vector3: return Vector3(w[0], w[1], w[2]))
	_wake = int(data["wake"])
	_near = data["near"]
	_route = data["route"]
	at = _place(0)
	was = at
	_goes = at
	turn = Officer.bearing(_place(1 % _route.size()) - at)
	_does = int(_route[0][4])
	_next = 1 % _route.size()
	_plan()
	_was_player = player.global_position
	_car = _add(str(made["file"]), _figure, _frames)
	_wreck = _add(str(enemies["vehicles"][made["wreck"]]["file"]), _broken, [])
	_broken.use(_poses[made["file"]])
	for effect: String in made["effects"]:
		var known: Dictionary = made["effects"][effect]
		var figure := Figure.new()
		_effects[effect] = {"node": _add(str(known["file"]), figure, [int(known["frames"])]), "figure": figure, "frame": 0.0, "frames": int(known["frames"])}
	_solids = StageProps.stand(self, StageProps.solids_of(enemies["vehicles"][made["wreck"]]["hull"]), "vehicle")
	for shape: CollisionShape3D in _solids:
		shape.disabled = true
	visible = false
	if LIGHTS.has(kind):
		police.light(LIGHTS[kind][0], self, [LIGHTS[kind][1], LIGHTS[kind][2]], _light)


func _light() -> Variant:
	var skeleton := _figure.skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(1) if _car.visible else null


func _add(file: String, figure: Figure, frames: Array) -> Node3D:
	var model := Assets.model(file)
	add_child(model)
	model.visible = false
	figure.bind(model)
	if not frames.is_empty():
		if not _poses.has(file):
			_poses[file] = figure.sample(frames)
		figure.use(_poses[file])
	return model


func _place(n: int) -> Vector3:
	return Vector3(_route[n][0], _route[n][1], _route[n][2])


func dismiss() -> void:
	leaving = true


func tick() -> void:
	if leaving and (_asleep or not police.seen(at, float(_numbers["shown"]))):
		gone = true
		return
	was = at
	if _to_coast:
		_drive = COASTS
	_settle()
	match _drive:
		STARTS:
			_drive = WAITS
		WAITS:
			if police.wakes(self, _wake, _near, turn, _was_player):
				speed = float(_route[0][3])
				_asleep = false
				_drive = DRIVES
		DRIVES:
			_go()
		COASTS:
			if _coasting:
				_coast()
	_was_player = player.global_position
	if _asleep:
		return
	_tilt()
	if not _done or speed != 0.0:
		if _walled:
			_does = 13
		_act()
	_play()
	visible = true
	if _done:
		police.sign_of(self, Police.DONE)
	for shape: CollisionShape3D in _solids:
		shape.disabled = not _done


func _settle() -> void:
	# FUN_004FD9D0 with the ray of FUN_004FC130
	if not (_aloft or speed != 0.0 or _lift != 0.0):
		return
	var old := at
	var from := at + (_normal * FROM if _walled else Vector3.UP * FROM)
	var to := _goes - (_normal if _walled else Vector3.UP * BELOW)
	var probe := police._probe()
	var hit := probe.ground(from, to, NEXT_REACH)
	var ground := hit
	if not hit.is_empty():
		_walled = Officer.WALLS.has(probe.type_of(hit))
		if _walled:
			ground = probe.ground(from, to, NEXT_REACH & ~WorldProbe.LAYER_WALL)
			if not ground.is_empty() and Officer.WALLS.has(probe.type_of(ground)):
				ground = {}
	if ground.is_empty():
		_normal = Vector3.UP
		_lift = minf(_goes.y - at.y - float(_numbers["fall"]), FALL_MOST)
		at = _goes
		_aloft = true
		_dropped += 1
		if _dropped == SCREAMS and kind == Squad.PATROL:
			# FUN_00531190
			police.voices.say(self, 0xB0003, 1, true)
	else:
		at = Vector3(hit["position"].x, ground["position"].y, hit["position"].z)
		_lift = at.y - old.y
		_aloft = false
		_dropped = 0
		_normal = ground["normal"]
	if not contacts.is_empty():
		_shoved()
		return
	var moved := at - old
	if absf(moved.x) >= 0.1 or absf(moved.z) >= 0.1:
		turn = Skater.rotate_bams(turn, Officer.bearing(moved), int(_numbers["turn"]))


func _shoved() -> void:
	# FUN_004FD770 and FUN_00530580: another car makes it spin, a motorcycle only pushes it
	for other: Node3D in contacts:
		if kind == Squad.PATROL and other == _met:
			continue
		_met = other
		if other.type == 0x1F:
			_deflect(_push(other, LIGHT))
			return
		var side := _side(other, 0xAAA, 0x7C71)
		_spin = ([9, 10, 8, 7] if _state == 14 or _state == 15 else [2, 2, 6, 5])[side]
		_does = 14
		_deflect(_push(other, 0.5))
		return


## Which side another one is on: 0 ahead, 1 behind, 2 and 3 beside.
func _side(other: Node3D, ahead: int, behind: int) -> int:
	# FUN_004FD6C0
	var own := (anchor - anchor_was).normalized()
	var to: Vector3 = (other.anchor - anchor) * Vector3(1.0, 0.0, 1.0)
	var off := 0 if own.is_zero_approx() or to.is_zero_approx() else 0x7FFF if own.dot(to) < 0.0 else Skater.angle_bams(acos(minf(own.dot(to.normalized()), 1.0)))
	return 0 if off < ahead else 1 if off > behind else 2 if own.z * to.x - own.x * to.z >= 0.0 else 3


func _push(other: Node3D, part: float) -> Vector3:
	# FUN_00509AC0: the way of its own and a push away from the other, by the speeds of both
	var level := Vector3(1.0, 0.0, 1.0)
	var away: Vector3 = (anchor - other.anchor) * level
	if away == Vector3.ZERO:
		return (anchor_was - anchor) * level
	var by := lerpf((other.anchor - other.anchor_was).length(), (anchor - anchor_was).length(), part)
	return ((anchor - anchor_was) * level + away.normalized() * by) * PUSH


func _deflect(way: Vector3) -> void:
	speed = way.length()
	if absf(way.x) >= 0.1 or absf(way.z) >= 0.1:
		turn = Officer.bearing(way)


func _plan() -> void:
	# FUN_00528E90: how far before a slower place the brake begins
	var loss: float = _numbers["loss"]
	var count := ceilf((speed - float(_route[_next][3])) / loss) + 1.0
	_brake_far = (speed - loss * 0.5 * count) * count


func _go() -> void:
	# FUN_00529210
	if _walled:
		return
	var to := _place(_next) - at
	to.y = 0.0
	if not _aloft:
		_pace(to.length())
	var heads := turn
	if to.length() < float(_numbers["reach"]):
		_does = int(_route[_next][4])
		_next = (_next + 1) % _route.size()
		_plan()
	elif not _aloft:
		# FUN_00528D60
		var want := Officer.bearing(to)
		var off := absi(Skater.wrap_bams(want - turn))
		if off < _grip:
			_grip = off
		elif _grip < int(_numbers["turn"]):
			_grip = mini(_grip + mini(off - _grip, int(_numbers["grip"]) * (2 if _sliding else 1)), int(_numbers["turn"]))
		heads = Skater.rotate_bams(turn, want, _grip)
	_ahead(heads)


func _pace(far: float) -> void:
	# FUN_00528C70
	var wanted := float(_route[_next][3])
	if far <= _brake_far and wanted < speed:
		speed = maxf(speed - float(_numbers["loss"]), wanted)
	_gains = speed < wanted
	if _gains:
		speed = minf(speed + float(_numbers["gain"]), wanted)


func _ahead(way: int) -> void:
	var by := speed if _aloft else speed * float(_numbers["pace"])
	_goes = at + Officer.toward(way) * by + Vector3.UP * _lift


func _coast() -> void:
	# FUN_004FC2D0
	if _walled:
		turn = Skater.wrap_bams(turn + 0x8000)
		speed *= 0.5
	_ahead(turn)


func _slow(times := 1.0) -> void:
	speed = maxf(speed - float(_numbers["loss"]) * times, 0.0)


func _let_go() -> void:
	_to_coast = true
	_coasting = true


func _act() -> void:
	# the functions at 0x909980
	var slides := 14 if _does & 1 else 15
	match _does:
		1, 2, 3, 4, 5, 6, 7, 8:
			if _state != 14 and _state != 15:
				_sliding = true
				_state = slides
		9, 10:
			if _state == 7 or _state == 8:
				_sliding = false
				_swerved = true
				if speed != 0.0:
					_slow()
					_coasting = _coasting and speed > 0.0
			elif _state != 14 and _state != 15:
				_state = slides
				_sliding = true
				_let_go()
		11:
			_state = 12 if _state == 15 else 11 if _state == 14 else _state
		12:
			if _state == 3:
				if not _aloft:
					_state = 4
					_lift = BUMP
			elif _state == 4:
				if speed <= 0.0:
					_coasting = false
				else:
					_slow(3.0)
			else:
				_swerved = true
				_let_go()
				if _dropped > 3:
					_state = 3
		13:
			if _state == 2 or _state > 4 and _state < 11:
				_wind_down()
			else:
				if not _swerved:
					_state = 2
				_swerved = true
				_let_go()
			if _walled:
				speed = 3.0
		14:
			if _state == 2 or _state >= 5 and _state <= 10:
				_wind_down()
			else:
				_swerved = true
				_let_go()
				_state = _spin
		15:
			_to_coast = true
			if speed == 0.0:
				_done = true
				_coasting = false
			else:
				_coasting = true
				_slow()
		16:
			# FUN_00530430
			if not police.voices.speaks(self, 1):
				police.voices.say(self, (kind << 16) + randi() % 3, 1)
				_does = 0


func _wind_down() -> void:
	_slow()
	if not _aloft and speed == 0.0 and _lift == 0.0:
		_coasting = false


func _tilt() -> void:
	# FUN_004FDC70 and FUN_004FCC30
	var frame := Transform3D(_basis_of(), at)
	var falls := _done and not _settled
	if _shown < 0:
		_heights = [at.y, at.y]
		_rear = [frame * _wheels[0], frame * _wheels[1]]
	if not falls and speed == 0.0 and _lift == 0.0:
		return
	if not falls and _state == 3:
		_pitch = 0
		_roll = 0
		return
	if not falls and _state > 3 and _state < 9:
		_drops = [0.0, 0.0]
		_heights = [(frame * _wheels[0]).y, (frame * _wheels[1]).y]
		return
	var turns := not falls and _state >= 9 and _state <= 15 and _state != 13
	var probe := police._probe()
	for i in 2:
		var p: Vector3 = frame * _wheels[i]
		var height: float = _heights[i]
		var hit := probe.ground(Vector3(p.x, maxf(p.y, height) + WHEELS_FROM, p.z), Vector3(p.x, height - BELOW, p.z), NEXT_REACH)
		var y := p.y
		if not hit.is_empty():
			y = hit["position"].y
			_drops[i] = y - height
			_heights[i] = y
			_settled = _settled or falls
		elif falls:
			y = height
			_heights[i] = height + _drops[i]
			_drops[i] -= float(_numbers["fall"])
		elif not turns:
			# without ground under it the wheel goes the way the body went
			_drops[i] = minf(y - _rear[i].y - float(_numbers["fall"]), FALL_MOST)
			_heights[i] = height + y - _rear[i].y
		_rear[i] = Vector3(p.x, y, p.z)
	var middle: Vector3 = (_rear[1] if _rear[1].y <= _rear[0].y else _rear[0]) if turns else (_rear[0] + _rear[1]) * 0.5
	_pitch = _rise(at - middle)
	if not turns:
		_roll = _rise(_rear[0] - _rear[1])


static func _rise(way: Vector3) -> int:
	return Skater.angle_bams(atan2(way.y, Vector2(way.x, way.z).length()))


func _basis_of() -> Basis:
	return Basis(Vector3.UP, float(_yaw) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -float(_pitch) / 65536.0 * TAU) * Basis(Vector3.BACK, -float(_roll) / 65536.0 * TAU)


func _play() -> void:
	# FUN_004FF350 and the functions at 0x9099E0
	if _state != _shown:
		_step = 0
		_tail = ""
		var slide: Array = SLIDES.get(_does, [0, 0])
		if _state == 14 or _state == 15:
			_bend = slide[0]
			_slide = _does
		_stop = slide[1]
		_shown = _state
	var clip: int = CLIPS[_state]
	var last := float(_frames[clip] - 1)
	var rolls := 1.0
	var first := _step == 0
	_step += 1
	match _state:
		0:
			_frame = 0.0
			_yaw = turn
			_state = 1
			_wheel = randf() * float(_frames[ROLLS])
		1:
			_state = 13
		2, 3, 4, 5, 6, 7, 8:
			if first:
				_frame = 0.0
				_swerved = true
				if _state >= 7:
					_yaw = Skater.wrap_bams(_yaw + _bend)
				rolls = 0.0
			else:
				if _state == 4 and _done:
					_frame += 1.0 if _frame in SKIPS else 0.0
				elif _frame + 1.0 > last:
					_frame = last
					_done = true
				else:
					_frame += 1.0
				rolls = 1.0 if _state == 3 else -0.1
				if _frame == float(BREAKS.get(_state, -1)) and not _wreck.visible:
					_break(clip)
		9, 10:
			if first:
				_frame = 0.0
				_yaw = Skater.wrap_bams(_yaw + _bend)
				_bend = 0
				_swerved = true
			else:
				_frame = minf(_frame + 1.0, last)
				if _frame == last:
					_state = 7 if _state == 9 else 8
		11, 12:
			if first:
				_frame = 0.0
				_yaw = Skater.wrap_bams(_yaw + _bend)
				_blend = 0.0
			else:
				_frame = minf(_frame + 1.0, last)
				_yaw = Skater.wrap_bams(_yaw + int(Skater.wrap_bams(turn - _yaw) * _blend))
				_blend += 1.0 / float(_frames[clip])
				if _frame == last:
					_state = 13
		13:
			_cycle = fmod(_cycle + (0.0 if first else 1.0), float(_frames[clip]))
			_frame = _cycle
			_yaw = turn
			_tail = "dust" if _gains else ""
		14, 15:
			if first:
				_frame = 0.0
				_tail = "skid_left" if _state == 14 else "skid_right"
				_effects[_tail]["frame"] = 0.0
			elif _frame + 1.0 > float(_stop):
				_frame = float(_stop)
				if _state == 14 and _slide == 9:
					_state = 8
				elif _state == 15 and _slide == 10:
					_state = 7
			else:
				_frame += 1.0
		16:
			_done = true
	_noise(first, CLANGS, 11, 14, 4 if kind == Squad.PATROL else 0, 6 if kind == Squad.PATROL else 2, EnemyVoices.PATROLS if kind == Squad.PATROL else EnemyVoices.CHASERS)
	_wheel = fposmod(_wheel + rolls, float(_frames[ROLLS]))
	var figure := _broken if _wreck.visible else _figure
	_car.visible = not _wreck.visible
	basis = _basis_of()
	position = at
	figure.show(figure.over(figure.pose(clip, _frame), figure.pose(ROLLS, _wheel), _moved[ROLLS]))
	_stand()
	_show_effects()


## The engine, the tyres, and the body at the frames it hits something.
func _noise(first: bool, clangs: Dictionary, runs: int, slides: int, clang: int, tyres: int, engine: int) -> void:
	if _shown >= runs and _shown != 16 or type == 0x1F and _shown == 16:
		police.voices.feed(engine, at)
	if not first and _shown in [slides, slides + 1]:
		police.voices.say(self, (kind << 16) + tyres, 1)
	if (first or _frame != _clanged) and _frame in clangs.get(_shown, []) or first and _shown == 16 and type != 0x1F:
		police.voices.say(self, (kind << 16) + clang, 0, true)
	_clanged = _frame


func _break(clip: int) -> void:
	# FUN_004FF230: the car is a wreck, and a flash falls from its first part
	_wreck.visible = true
	_figure.show(_figure.pose(clip, _frame))
	_flash_from = _figure.skeleton().get_bone_pose_position(1)
	_flash_drop = 0.0
	_effects["flash"]["frame"] = 0.0
	_effects["flash"]["node"].visible = true


func _show_effects() -> void:
	for effect: String in _effects:
		var known: Dictionary = _effects[effect]
		var node: Node3D = known["node"]
		if effect == "flash":
			if not node.visible:
				continue
			node.global_transform = Transform3D(Basis(Vector3.UP, float(_yaw) / 65536.0 * TAU), at) * Transform3D(Basis.IDENTITY, _flash_from + Vector3.UP * _flash_drop)
			_flash_drop -= FLASH_FALLS
			node.visible = _flash_drop >= FLASH_GONE
			known["frame"] = minf(known["frame"] + 1.0, float(known["frames"] - 1))
		else:
			node.visible = effect == _tail
			if not node.visible:
				continue
			known["frame"] = fmod(known["frame"] + 1.0, float(known["frames"])) if effect == "dust" else minf(known["frame"] + 1.0, float(known["frames"] - 1))
		known["figure"].show(known["figure"].pose(0, known["frame"]))


func _frame_of() -> Transform3D:
	var skeleton := (_broken if _wreck.visible else _figure).skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(1)


func _stand() -> void:
	# the box and the solid body are on the first part, wherever the motion has it
	var now := _frame_of()
	anchor_was = anchor if _placed else now.origin
	anchor = now.origin
	_placed = true
	if not _done:
		return
	var skeleton := (_broken if _wreck.visible else _figure).skeleton()
	var lies := global_transform.affine_inverse() * now * skeleton.get_bone_global_rest(1).affine_inverse()
	for shape: CollisionShape3D in _solids:
		shape.get_parent().transform = lies


## The eight corners of the box, or none while it is not there.
func corners() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _asleep or _done or not _placed:
		return out
	var frame := _frame_of()
	for k in range(0, 24, 3):
		out.append(frame * Vector3(_box[0][1][k], _box[0][1][k + 1], _box[0][1][k + 2]))
	return out


## Where a sphere touches the body while the car is no wreck, or INF.
func meets(middle: Vector3, radius: float) -> Vector3:
	if _asleep or _done:
		return Vector3.INF
	var frame := _frame_of()
	var low := Vector3(_box[0][1][0], _box[0][1][1], _box[0][1][2])
	var high := low
	for k in range(3, 24, 3):
		var corner := Vector3(_box[0][1][k], _box[0][1][k + 1], _box[0][1][k + 2])
		low = low.min(corner)
		high = high.max(corner)
	var near := frame * (frame.affine_inverse() * middle).clamp(low, high)
	return near if near.distance_to(middle) <= radius else Vector3.INF
