class_name Flyer
extends Guard
# One of the flyers (FUN_00538810): it keeps its place in the squad, lies in the air to fly and stands in it to shoot, and can come down.
const TOLD_LEAVE := 1                  # flag 0x10
const TOLD_CRUISE := 2                 # flag 0x10000
const TOLD_HOVER := 4                  # flag 0x20000
const TOLD_LOOP := 8                   # flag 0x40000
const TOLD_LAND := 0x10                # flag 0x80000
const TOLD_FAST := 0x20                # flag 0x800000
const TOLD_DAZED := 0x40               # flag 0x2000
const HALF := 0x8000
const FASTEST := 4.62963
const LEANS := 0.216 * 12.8603
const LEAN_MOST := 0x4000
const LEAN_STEP := 0x4FA
const BURSTS := 1.66667
const FIDGETS := 0.001
const FLAME_PART := 6
const FLAME_FROM := Vector3(0.0, -1.053, -2.342)       # 0x91178C
const FLAME_BACK := Vector3(0.0, 11.086, -0.505)
const SWAY := 19
# clip -> motion, whether it goes round, the clip after it, the flame it starts with (FUN_00539080 and on)
const BODY := {0: [0, false, -1, 0], 1: [1, true, -1, 0], 2: [1, false, 1, 0], 3: [3, false, 1, 2], 4: [5, false, 10, 1], 5: [12, false, 9, 0], 6: [12, false, 1, 0],
	7: [13, false, 1, 0], 8: [14, false, -1, 0], 9: [15, true, -1, 0], 10: [16, true, -1, -1], 11: [18, true, -1, -1], 12: [20, true, -1, -1]}
const ARMS := {14: [6, false], 15: [7, true], 16: [8, false], 17: [9, false], 18: [10, true], 19: [11, false]}
const NO_ARMS := 13
const BACKWARDS := 6
enum {BEGINS, SLEEPS, CRUISES, HOVERS, RESTS, TUMBLES, TUMBLING, GOES, COMES_DOWN, TOUCHES, GETS_UP, TAKES_OFF, LIES_DOWN, LYING, STANDS_UP, RISING}
enum {CALM, FAST, HOVER_READY, HOVER_FIRES, HOVER_ENDS, FLY_READY, FLY_FIRES, FLY_ENDS}
enum {FLYING, GOING_OUT, STARTING}

var flock: Flock
var slot: Vector3                      # +0xB0
var told := 0
var unseen := false                    # flag 0x200000
var pitch := 0
var speed := 0.0
var _speed_was := 0.0                  # +0x100
var _to: Vector3                       # +0xCC
var _yaw_was := 0                      # +0xFC
var _shown_pitch := 0                  # +0xF0
var _shown_yaw := 0                    # +0xF4
var _shown_roll := 0                   # +0xF8
var _move := BEGINS                    # +0x114
var _arms_do := CALM                   # +0x118
var _arms := NO_ARMS                   # +0x119
var _arms_was := NO_ARMS
var _arm_frame := 0.0
var _body := 1                         # +0x116
var _body_was := 1
var _new_body := true                  # +0x115 is 0
var _new_arms := true                  # +0x11B is 0
var _base := 1                         # the motion of the body (+0x138)
var _layer := -1                       # the motion of the arms over it (+0x140)
var _sway := -1.0
var _flame := FLYING
var _flame_frame := 0.0
var _flame_node: Node3D
var _flame_figure := Figure.new()


func setup(owner_post: Post, made: Dictionary, place: Vector3, facing: int) -> void:
	super(owner_post, made, place, facing)
	flock = owner_post as Flock
	var flame: Dictionary = made["flame"]
	_flame_node = Assets.model(str(flame["file"]))
	for shape: FoeShape in find_children("*", "FoeShape", true, false):
		shape.also.append(_flame_node)
	add_child(_flame_node)
	_flame_figure.bind(_flame_node)
	if not _poses.has(flame["file"]):
		_poses[flame["file"]] = _flame_figure.sample(flame["frames"])
	_flame_figure.use(_poses[flame["file"]])


func tick() -> void:
	_far = at.distance_to(post.player.global_position)
	was = at
	if _move == BEGINS:
		at = slot
		_to = slot
		was = slot
		turn = flock.turn
		pitch = flock.pitch
		_yaw_was = turn
		_move = SLEEPS
		return
	_arrive()
	if _move != RESTS:
		_seek()
	_change()
	_fight()
	_play()
	hidden = _move == SLEEPS
	unseen = not hidden and not post.police.seen(at, float(post.numbers["shown"]))
	visible = not hidden
	position = at
	basis = Basis(Vector3.UP, _rad(_shown_yaw)) * Basis(Vector3.RIGHT, -_rad(_shown_pitch)) * Basis(Vector3.BACK, -_rad(_shown_roll))
	_fire_light.on = _fire_light.on and not _arms in [16, 19]
	_fire_light.tick(_arms in [15, 18])


static func _rad(angle: int) -> float:
	return float(angle) / 65536.0 * TAU


func on_ground() -> bool:
	return _move in [RESTS, COMES_DOWN, TOUCHES]


func limbs() -> Array:
	var frame := Transform3D(basis, at)
	return [[frame * Officer.LOW, frame * Officer.HIGH, Officer.GIRTH]]


func _arrive() -> void:
	# FUN_00537FA0: the faster it goes the further it leans into the turn
	at = _to
	if _move == CRUISES:
		var lean := int((FASTEST - speed) * LEANS * Skater.wrap_bams(turn - _yaw_was))
		_shown_roll = Skater.rotate_bams(_shown_roll, mini(lean, LEAN_MOST), LEAN_STEP)


func _seek() -> void:
	# FUN_00538140
	var to := slot - at
	if to == Vector3.ZERO:
		_speed_was = 0.0
		speed = 0.0
		return
	_yaw_was = turn
	var by := HALF if _move in [LIES_DOWN, STANDS_UP] else int(post.numbers["turn"])
	turn = Skater.rotate_bams(turn, Officer.bearing(to), by)
	pitch = Skater.rotate_bams(pitch, Interceptor._rise(to), by)
	if _move == CRUISES:
		_shown_pitch = pitch
		_shown_yaw = turn
	elif _move != TUMBLING:
		_shown_pitch = 0
		_shown_yaw = turn
	var far := to.length()
	var most := flock.speed + float(post.numbers["catch_up"])
	_speed_was = speed
	if far < float(post.numbers["close"]):
		placed = true
		_to = slot
		speed = flock.speed
		return
	placed = most > far
	speed = far * 0.5 if placed else most
	_to = at + Flock.toward(pitch, turn) * speed


func _hears(what: int) -> bool:
	return told & what != 0


func _forget(what: int) -> void:
	told &= ~what


func _change() -> void:
	# the functions at 0x9117D0
	match _move:
		SLEEPS:
			if not flock.asleep:
				_move = CRUISES
		CRUISES:
			_forget(TOLD_CRUISE)
			if _hears(TOLD_LEAVE | TOLD_HOVER) or not _hears(TOLD_LOOP) and _hears(TOLD_LAND):
				_move = STANDS_UP
			elif _hears(TOLD_LOOP):
				_move = TUMBLES
		HOVERS:
			_forget(TOLD_HOVER)
			if _hears(TOLD_LEAVE):
				_move = GOES
			elif _hears(TOLD_CRUISE):
				_move = LIES_DOWN
			elif _hears(TOLD_LAND):
				_move = COMES_DOWN
			if flock._near_player():
				_face_player()
		RESTS:
			_forget(TOLD_LAND)
			if _hears(TOLD_CRUISE | TOLD_HOVER):
				_move = GETS_UP
			elif _hears(TOLD_DAZED):
				_body = 12
			else:
				turn = Skater.rotate_bams(turn, flock.turn, int(post.numbers["turn"]))
				_shown_yaw = turn
				_body = 10 if turn == flock.turn else 11
		TUMBLES:
			_move = TUMBLING
			_body = 7
		TUMBLING:
			if _body != 7:
				_forget(TOLD_LOOP)
				_move = CRUISES
				_shown_pitch = pitch
				_shown_yaw = turn
				_shown_roll = 0
		GOES:
			if _body == 9:
				_body = 8
		COMES_DOWN:
			if _body == 9:
				_body = 0
			elif _body == 0 and not flock.falling:
				_body = 4
				_move = TOUCHES
		TOUCHES:
			if _body != 4:
				_move = RESTS
		GETS_UP:
			if _body in [10, 11]:
				_body = 3
				_move = TAKES_OFF
		TAKES_OFF:
			if _body != 3:
				_body = 1
				_move = CRUISES
		LIES_DOWN:
			if _body == 9:
				_body = 6
				_move = LYING
		LYING:
			if _body != 6:
				_move = CRUISES
		STANDS_UP:
			if _body == 1:
				_body = 5
				_move = RISING
		RISING:
			if _body != 5:
				_move = HOVERS


func _face_player() -> void:
	# FUN_005383E0
	_yaw_was = turn
	turn = Skater.rotate_bams(turn, Officer.bearing(post.player.global_position - at), int(post.numbers["turn"]))
	pitch = 0
	_shown_pitch = 0
	_shown_yaw = turn
	_shown_roll = 0


func _fight() -> void:
	# the functions at 0x911810
	match _arms_do:
		CALM:
			if _hears(TOLD_FAST):
				_arms_do = FAST
			elif shoots and _body == 9:
				_arms_do = HOVER_READY
			elif shoots and _body == 1:
				_arms_do = FLY_READY
		FAST:
			if not flock.fast:
				_forget(TOLD_FAST)
				_arms_do = CALM
		HOVER_READY, FLY_READY:
			_arms = 14 if _arms_do == HOVER_READY else 17
			_arms_do += 1
			_wait = int(post.numbers["first"])
			_shots = int(post.numbers["shots"])
			_asked = false
			_sure = false
			_count = 1
		HOVER_FIRES, FLY_FIRES:
			_shoot()
			if not shoots:
				_arms = 16 if _arms_do == HOVER_FIRES else 19
				_arms_do += 1
		HOVER_ENDS, FLY_ENDS:
			if _arms != (16 if _arms_do == HOVER_ENDS else 19):
				_arms_do = CALM
				_arms = NO_ARMS


func _shoot() -> void:
	# FUN_00538520
	var from := at + Vector3.UP * ABOVE
	_wait -= 1
	if _wait >= 1:
		if _wait > int(post.numbers["asks"]):
			return
		if not _asked:
			_asked = true
			_sure = post.police.clear(from)
		elif _sure:
			_sure = post.player.can_be_shot()
		return
	_new_body = true
	post.police.fire(from, _sure and _count != 1)
	_count = 0
	if _shots == int(post.numbers["shots"]):
		_arms = 15 if _arms == 14 else 18
		_fire_light.start()
		post.police.voices.say(self, 0x80004)
	_shots -= 1
	_wait = int(post.numbers["pause"])
	if _shots < 1:
		post.police.voices.hush(self)
		shoots = false
		_asked = false
		_sure = false
		_wait = 0


func _forward(motion: int, frame: float, goes_round: bool) -> Array:
	# FUN_00489DF0: the next frame, and whether it was at the end
	var last := float(int(_frames[motion]) - 1)
	if frame + 1.0 <= last:
		return [frame + 1.0, false]
	return [fmod(frame + 1.0, float(_frames[motion])) if goes_round else last, true]


func _play() -> void:
	# FUN_00538E00
	if _body != _body_was:
		_new_body = true
		_body_was = _body
		_sway = -1.0
	if _arms != _arms_was:
		_new_arms = true
		_arms_was = _arms
	if not _arms in [14, 15, 16]:
		_play_body()
	if _arms != NO_ARMS:
		_play_arms()
	var pose := _figure.pose(_base, _frame)
	if _layer >= 0:
		pose = _figure.over(pose, _figure.pose(_layer, _arm_frame), _moved[_layer])
	if _sway >= 0.0:
		pose = _figure.over(pose, _figure.pose(SWAY, _sway), _moved[SWAY])
		_sway = _forward(SWAY, _sway, true)[0]
	_figure.show(pose)
	_play_flame()
	if _flame >= 0:
		post.police.voices.feed(EnemyVoices.FLIERS, at)


func _play_body() -> void:
	var clip: Array = BODY[_body]
	if _new_body:
		_new_body = false
		_base = clip[0]
		_frame = float(int(_frames[_base]) - 1) if _body == BACKWARDS else 0.0
		if clip[3] >= 0:
			_flame = clip[3]
		if clip[3] > 0:
			_flame_frame = 0.0
		if _body == 9:
			_sway = 0.0
		return
	var ended := _frame - 1.0 < 0.0
	if _body == BACKWARDS:
		_frame = maxf(_frame - 1.0, 0.0)
	else:
		var next := _forward(_base, _frame, clip[1])
		_frame = next[0]
		ended = next[1]
	if ended and int(clip[2]) >= 0:
		_body = clip[2]
	if _body == 1 and randf() < FIDGETS:
		_body = 2
	if _body_was == 3 and _flame == STARTING and _flame_frame >= _flame_last():
		_flame = FLYING
	elif _body_was == 4 and _flame == GOING_OUT and _flame_frame >= _flame_last():
		_flame = -1


func _play_arms() -> void:
	if not ARMS.has(_arms):
		return
	var clip: Array = ARMS[_arms]
	var over := _arms >= 17
	if _new_arms:
		_new_arms = false
		if over:
			_layer = clip[0]
			_arm_frame = 0.0
		else:
			_base = clip[0]
			_frame = 0.0
		return
	var next := _forward(clip[0], _arm_frame if over else _frame, clip[1])
	if over:
		_arm_frame = next[0]
	else:
		_frame = next[0]
	if next[1] and _arms == 16:
		_arms = 9
	elif next[1] and _arms == 19:
		_arms = 1
		_layer = -1


func _flame_last() -> float:
	return float(int(Assets.json("enemies")[str(post.kind)]["flame"]["frames"][_flame]) - 1)


func _play_flame() -> void:
	_flame_node.visible = _flame >= 0
	if _flame < 0:
		return
	if _flame != STARTING and speed - _speed_was > BURSTS:
		_flame = STARTING
		_flame_frame = 0.0
	if _flame_frame + 1.0 > _flame_last():
		_flame = FLYING
		_flame_frame = 0.0
	else:
		_flame_frame += 1.0
	_flame_figure.show(_flame_figure.pose(_flame, _flame_frame))
	burn(_flame_node, _figure.skeleton())


## The flame of the pack goes along it (FUN_00509F20).
static func burn(flame: Node3D, skeleton: Skeleton3D) -> void:
	var bone := skeleton.get_bone_global_pose(FLAME_PART)
	var along := (bone * FLAME_FROM) - (bone * FLAME_BACK)
	flame.position = bone * FLAME_FROM
	flame.basis = Basis(Vector3.UP, atan2(along.x, along.z)) * Basis(Vector3.RIGHT, -atan2(along.y, Vector2(along.x, along.z).length())) * Basis(Vector3.BACK, PI)
