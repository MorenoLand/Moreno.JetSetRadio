class_name Gunman
extends Officer
# One of those who come down by parachute (FUN_0052E390) and shoot from where they stand.
const GUN_VOICE := 1
const SINKS := 1.38889
const GLIDES := 0.925926
const TOUCHES := 0.648148
const ABOVE := 10.0
const FOLLOWS := 14                    # the parachute stays with it for so many frames once it falls together
const CHUTE_SHOWN := 400.0
enum {DROPS = 40, LANDED, AIMS, LOWERS}
enum {HANGS = 30, LANDING, AIMING, FIRING, LOWERING}

var _made: Dictionary
var _ticks := 0                        # +0xF8
var _left := 0                         # +0x118: shots
var _wild := false                     # +0x114: the next shot goes by
var _asked := false                    # flag 0x40000000
var _sure := false                     # flag 0x20000000
var _chute: Node3D
var _chute_falls: Node3D
var _chute_figure: Figure
var _chute_frame := -1.0


func setup(owner_squad: Squad, kind: Dictionary, place: Vector3, facing: int) -> void:
	super(owner_squad, kind, place, facing)
	_made = kind
	drops = true
	_motion = HANGS


func strikes() -> bool:
	return state != REST and state != WAIT and super()


func tick() -> void:
	super()
	visible = not off and state != REST and state != WAIT
	if _chute:
		_chute_tick()


func _face_him() -> void:
	_faced = turn
	super()
	if leaps or squad.attacks:
		_pitch = Skater.rotate_bams(_pitch, pitch_of(squad.player.global_position - at, _pitch), int(_numbers["turn"]))


func _acts() -> bool:
	match state:
		REST:
			# FUN_0052DCC0
			_face_him()
			state = WAIT
		WAIT:
			_waits()
		DROPS:
			# FUN_0052DE10
			if not _aloft:
				state = LANDED
				_enter(LANDING)
				speed = TOUCHES
			_fall = -SINKS
			_go()
			in_place = true
		LANDED:
			# FUN_0052DE80
			if _played == LANDING and _frame >= int(_frames[MOTIONS[LANDING][0]]) - 1:
				drops = false
				state = KEEP
				_enter(1)
			speed = maxf(speed - SLIDE, 0.0)
			_go()
		CROUCH:
			# FUN_0052DF20
			_load()
			squad.police.voices.say(self, 0x7000C)
			_enter(AIMING)
			state = AIMS
			_wild = true
			_face_him()
		AIMS:
			_aims()
		LOWERS:
			# FUN_0052E310
			squad.police.voices.hush(self, GUN_VOICE)
			if _motion == FIRING:
				_enter(LOWERING)
			elif _motion != LOWERING:
				state = KEEP
				_enter(0)
		_:
			return false
	return true


func _waits() -> void:
	# FUN_0052DD70
	if leaving:
		leaving = false
		asleep = false
		drops = false
	elif not asleep:
		state = DROPS
		_enter(HANGS)
		_fall = -SINKS
		speed = GLIDES
		_open()


func _load() -> void:
	_ticks = int(_numbers["first"])
	_left = int(_numbers["shots"])
	_asked = false
	_sure = false


func _aims() -> void:
	# FUN_0052DFC0
	_face_him()
	_ticks -= 1
	var from := at + Vector3.UP * ABOVE
	if _ticks >= 1:
		if _ticks > int(_numbers["asks"]):
			return
		if not _asked:
			_asked = true
			_sure = squad.police.clear(from)
		elif _sure:
			_sure = squad.player.can_be_shot()
		return
	if returning:
		squad.police.fire(from, _sure and not _wild)
		_wild = false
		if _left == int(_numbers["shots"]):
			_enter(FIRING)
			_frame = 0.0
			_fire_light.start()
			squad.police.voices.say(self, 0x7000D, GUN_VOICE)
		_left -= 1
		_ticks = int(_numbers["pause"])
		if _left < 1:
			returning = false
			_load()
	elif not squad.attacks:
		state = LOWERS
		_ticks = 0
		leaps = false


func _open() -> void:
	# FUN_0052E9F0
	_chute = Node3D.new()
	add_child(_chute)
	_chute.top_level = true
	_chute.add_child(Assets.model(str(_made["chute"]["file"])))
	_chute_falls = Assets.model(str(_made["chute_falls"]["file"]))
	_chute.add_child(_chute_falls)
	_chute_falls.visible = false
	_chute_figure = Figure.of(_chute_falls, str(_made["chute_falls"]["file"]), [int(_made["chute_falls"]["frames"])])


func _chute_tick() -> void:
	# FUN_0052E870 and FUN_0052E950
	_chute.visible = visible
	if state == LANDED and _chute_frame < 0.0:
		_chute_frame = 0.0
		_chute.get_child(0).visible = false
		_chute_falls.visible = true
	elif _chute_frame >= 0.0:
		_chute_frame = minf(_chute_frame + 1.0, float(int(_made["chute_falls"]["frames"]) - 1))
	if _chute_frame < FOLLOWS:
		_chute.global_transform = Transform3D(Basis(Vector3.UP, float(turn) / 65536.0 * TAU), at)
	if _chute_frame < 0.0:
		return
	_chute_figure.show(_chute_figure.pose(0, _chute_frame))
	if _chute_frame >= float(int(_made["chute_falls"]["frames"]) - 1) and not squad.police.seen(_chute.global_position, CHUTE_SHOWN):
		_chute.queue_free()
		_chute = null
