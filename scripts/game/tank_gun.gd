class_name TankGun
extends Node3D
# The small gun on a tank (FUN_005432C0): it comes out of the hatch, turns to the player and fires in bursts, and goes in when he is away.
const WAIT := 120
const NEAR := 150.0
const STAYS := 150
const BURST := 5                       # how many more follow the first
const REST := 3
const ASKS := 45
const TURNS := 0x1555
const READY := 20.0                    # the frame it stands in when it is out
const FRAMES := [21, 18, 27]
const NOTHING := 0                     # what it asks of the hatch
const TO_OPEN := 1
const TO_CLOSE := 2
enum {OPENS, RISES, WATCHES, FIRES, SINKS}

var asks := NOTHING
var done := false
var _police: Police
var _player: Skater
var _does := OPENS
var _began := false
var _clip := 0
var _frame := 0.0
var _wait := 0
var _left := 0
var _age := 0
var _yaw := 0                          # +0x80
var _asked := false
var _sure := false
var _muzzle: Vector3
var _figure := Figure.new()
var _fire_light: MuzzleFlash


func setup(police: Police, player: Skater, kind: int) -> void:
	_police = police
	_player = player
	var made: Dictionary = Assets.json("enemies")[str(kind)]["gun"]
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_figure.bind(model)
	_figure.use(_figure.sample(made["frames"]))
	_fire_light = MuzzleFlash.of(kind, _figure)
	add_child(_fire_light)
	top_level = true
	visible = false


func tick(place: Vector3, frame: Basis, angle: int) -> void:
	match _does:
		OPENS:
			asks = TO_OPEN
			_wait = WAIT
			_go(RISES)
		RISES:
			visible = true
			if _plays(0):
				_go(WATCHES)
		WATCHES:
			_watch(place, angle)
		FIRES:
			_fire(place, angle)
		SINKS:
			# FUN_00542B70
			done = _plays(2)
			_yaw = Skater.rotate_bams(_yaw, 0, TURNS)
	_age += 1
	global_transform = Transform3D(frame * Basis(Vector3.UP, float(_yaw) / 65536.0 * TAU), place)
	_figure.show(_figure.pose(_clip, _frame))
	_muzzle = _fire_light.end()
	_fire_light.tick(_does == FIRES)


func _go(does: int) -> void:
	_does = does
	_began = false


func _plays(clip: int) -> bool:
	if not _began:
		_began = true
		_clip = clip
		_frame = 0.0
	_frame += 1.0
	var last := float(int(FRAMES[clip]) - 1)
	var over := _frame > last
	_frame = minf(_frame, last)
	return over


func _watch(place: Vector3, angle: int) -> void:
	# FUN_00542EB0
	if not _began:
		_began = true
		_asked = false
		_sure = false
		_clip = 0
		_frame = READY
	_aim(place, angle)
	_wait -= 1
	if _wait < 0:
		if place.distance_to(_player.global_position) <= NEAR:
			_left = BURST
			_go(FIRES)
		elif _age > STAYS:
			asks = TO_CLOSE
			_go(SINKS)
	elif _wait <= ASKS:
		if not _asked:
			_asked = true
			_sure = _police.clear(_muzzle)
		elif _sure:
			_sure = _player.can_be_shot()


func _fire(place: Vector3, angle: int) -> void:
	# FUN_005430B0
	if not _began:
		_wait = REST
		_police.fire(_muzzle, _sure)
		if not _fire_light.on:
			_fire_light.start()
			_police.voices.say(self, 0xA0003)
	if _plays(1):
		_wait -= 1
		if _wait > 0:
			return
		if _left < 1:
			_go(WATCHES)
			_wait = WAIT
			_fire_light.on = false
		else:
			_began = false
			_left -= 1
	_aim(place, angle)


func _aim(place: Vector3, angle: int) -> void:
	# FUN_00542C20
	var to := _police.trail_at(0) - place
	if absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
		_yaw = Skater.rotate_bams(_yaw, Skater.wrap_bams(Officer.bearing(to) - angle), TURNS)
