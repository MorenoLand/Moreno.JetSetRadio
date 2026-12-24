class_name Guard
extends Node3D
# One of those who stand at a fixed place (FUN_004F8940): it watches, takes aim, shoots, and lowers its arm.
const ASIDE := {26: 3}                 # the kinds that have a second set of motions for the other side, and how far behind the first it is
const CLIPS := {26: {"rest": 9, "aim": 26, "fire": 27, "lower": 28, "turn": [33, 34]}, 27: {"rest": 9, "aim": 26, "fire": 28, "lower": 30, "turn": [34, 35]},
	28: {"rest": 25, "aim": 25, "fire": 30, "lower": 25, "turn": []}, 29: {"rest": 9, "aim": 26, "fire": 27, "lower": 28, "turn": [31, 32]}}
const LOOKS := 2                       # the motion of a look up or down: frame 6 is level
const LEVEL := 6.0
const LOWEST := 10.0
const ABOVE := 10.0                    # where a shot begins
const GRENADES := 27
const CLOUDS := 3
enum {STARTS, WATCHES, RETURNS, READIES, AIMS, ENDS}
enum {REST, AIM, FIRE, LOWER}

static var _poses := {}

var post: Post
var at: Vector3
var was: Vector3
var turn := 0
var hidden := true                     # flag 0x100
var placed := false                    # flag 0x40
var off := false                       # flag 0x20
var shoots := false                    # flag 2
var holds := -1
var _pitch := 0
var _first: int                        # the way it was put
var _state := STARTS
var _ready := false                    # flag 0x40000: the arm is up
var _asked := false                    # flag 0x40000000
var _sure := false                     # flag 0x20000000: the next shot is no miss
var _wait := 0
var _shots := 0
var _count := 0                        # +0xE0
var _aside := 0
var _off_to: Vector3
var _far := INF
var _motion := REST
var _played := -1
var _clip := 0
var _frame := 0.0
var _scratch := -1.0
var _turn_was := 0
var _turned := 0.0
var _clips: Dictionary
var _frames: Array
var _moved: Array
var _figure := Figure.new()
var _fire_light: MuzzleFlash


func setup(owner_post: Post, made: Dictionary, place: Vector3, facing: int) -> void:
	post = owner_post
	at = place
	was = place
	turn = facing
	_first = facing
	_clips = CLIPS.get(post.kind, {})
	_frames = made["frames"]
	_moved = made["moved"]
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_figure.bind(model)
	if not _poses.has(made["file"]):
		_poses[made["file"]] = _figure.sample(_frames)
	_figure.use(_poses[made["file"]])
	_fire_light = MuzzleFlash.of(post.kind, _figure)
	if _fire_light:
		add_child(_fire_light)
	visible = false


func strikes() -> bool:
	return not (off or hidden) and _far <= Officer.STRIKES


func limbs() -> Array:
	var frame := Transform3D(Basis(Vector3.UP, float(turn) / 65536.0 * TAU), at)
	return [[frame * Officer.LOW, frame * Officer.HIGH, Officer.GIRTH]]


func tick() -> void:
	if off:
		return
	# FUN_004F8AD0: nobody appears or goes away where the camera looks
	if post.police.seen(at, float(post.numbers["shown"])):
		off = hidden and post.leaving
	else:
		hidden = false
		placed = true
		off = post.leaving
	visible = not (hidden or off)
	if off:
		return
	_far = at.distance_to(post.player.global_position)
	_turn_was = turn
	match _state:
		STARTS:
			var out := at - post.at
			_off_to = Vector3(out.x, 0.0, out.z).normalized()
			turn = _first
			_state = WATCHES
		WATCHES, RETURNS:
			if shoots:
				_state = READIES
				_motion = AIM
			elif _state == RETURNS:
				turn = Skater.rotate_bams(turn, post.turn, int(post.numbers["turn"]))
		READIES:
			# FUN_004F9550 and FUN_004FA950
			_state = AIMS
			_shots = int(post.numbers["shots"])
			_wait = 1 if post.kind == GRENADES else int(post.numbers["first"])
			_count = randi_range(0, CLOUDS - 1) if post.kind == GRENADES else 1
			_look()
		AIMS:
			_look()
			_aim_tick()
		ENDS:
			shoots = false
			post.police.voices.hush(self)
			if _motion != FIRE and _motion != LOWER:
				_state = RETURNS
	if not hidden:
		position = at
		rotation.y = float(turn) / 65536.0 * TAU
		_animate()
		_fire_light.tick(_motion == FIRE)
	if _state == READIES:
		_choose_side()


func _choose_side() -> void:
	# FUN_004F9F80
	_aside = int(ASIDE.get(post.kind, 0)) if Officer.toward(post.turn).dot(_off_to) >= 0.0 else 0


func _look() -> void:
	# FUN_005091A0
	if not (shoots or post.attacks):
		return
	var to := post.player.global_position - at
	if absf(to.x) < 0.1 and absf(to.z) < 0.1:
		return
	turn = Skater.rotate_bams(turn, Officer.bearing(to), int(post.numbers["turn"]))
	_pitch = Skater.rotate_bams(_pitch, Skater.angle_bams(atan2(to.y, Vector2(to.x, to.z).length())), int(post.numbers["turn"]))


func _aim_tick() -> void:
	# FUN_004F9640 and FUN_004FA9F0
	var from := at + Vector3.UP * ABOVE
	_wait -= 1
	if _wait >= 1:
		if post.kind == GRENADES or _wait > int(post.numbers["asks"]):
			return
		if not _asked:
			_asked = true
			_sure = post.police.clear(from)
		elif _sure:
			_sure = post.player.can_be_shot()
		return
	if not _ready:
		return
	if post.kind == GRENADES:
		post.police.shoot(at, _count)
		_count = (_count + 1) % CLOUDS
		post.police.voices.say(self, 0x1000C)
	else:
		post.police.fire(from, _sure and _count != 1)
		_count = 0
		post.police.voices.tell(self, post.kind, EnemyVoices.ATTACKS)
	_motion = FIRE
	_played = -1
	_shots -= 1
	_wait = int(post.numbers["pause"])
	if _shots < 1:
		shoots = false
		_ready = false
		_asked = false
		_sure = false
		_wait = 0
		_state = ENDS


func _animate() -> void:
	# FUN_004F99A0 and FUN_004F9AE0
	if _played != _motion:
		_clip = int(_clips[["rest", "aim", "fire", "lower"][_motion]]) + (0 if _motion == REST else _aside)
		_played = _motion
		_frame = 0.0
		_scratch = -1.0
		_turned = 0.0
		if _motion == AIM and _clips["aim"] == _clips["rest"]:
			_ready = true
		if _motion == FIRE:
			_fire_light.start()
	else:
		_frame += 1.0
		var stays: bool = _motion != REST and not (_motion == AIM and _clips["aim"] == _clips["rest"])
		if _frame > int(_frames[_clip]) - 1:
			_frame = float(int(_frames[_clip]) - 1) if stays else fmod(_frame, float(_frames[_clip]))
			if stays and _motion == AIM:
				_ready = true
			elif _motion == FIRE and not shoots:
				_motion = LOWER
			elif _motion == LOWER:
				_motion = REST
	var pose := _figure.pose(_clip, _frame)
	if _played == REST and _clips["rest"] == 9:
		if _scratch >= 0.0:
			pose = _figure.over(pose, _figure.pose(Officer.SCRATCH, _scratch), _moved[Officer.SCRATCH])
			_scratch = _scratch + 1.0 if _scratch + 1.0 <= int(_frames[Officer.SCRATCH]) - 1 else -1.0
		elif randf() < Officer.SCRATCHES:
			_scratch = 0.0
	elif _played == FIRE and not _clips["turn"].is_empty():
		var by := Skater.wrap_bams(_turn_was - turn)
		if by == 0:
			_turned = 0.0
		else:
			var over := int(_clips["turn"][0 if by < 0 else 1]) + (2 if _aside else 0)
			_turned = fmod(_turned + 1.0, float(_frames[over]))
			pose = _figure.over(pose, _figure.pose(over, _turned), _moved[over])
	if _pitch != 0:
		pose = _figure.over(pose, _figure.pose(LOOKS, _look_frame()), _moved[LOOKS])
	_figure.show(pose)


func _look_frame() -> float:
	var up := _pitch & 0xFFFF
	if up < 0x8001:
		return maxf(float(0x2000 - up) / 0x2000 * LEVEL, 0.0)
	return clampf(LOWEST - float(up - 0xEE39) * 4.0 * 0.000219732, LEVEL, LOWEST)
