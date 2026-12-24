class_name Basher
extends Officer
# The big one itself (FUN_005186B0): it swings low at somebody who stands on its ground and high at somebody above, and its arm is another
# one while it does.
const BODY_LOW := Vector3(0.0, 4.5315, 0.9078)
const BODY_HIGH := Vector3(0.0, 23.8153, 0.8321)
const BODY_GIRTH := 4.4665
const FIST := 8.6
const FISTS := [[5, Vector3(0.0, -13.5, 0.0)], [10, Vector3(0.0, -8.91, 0.0)], [13, Vector3(0.0, -8.91, 0.0)]]
const WINDS_UP := 15
const ABOVE := 5.0
const HIGH_BLOW := 27                  # its motions
const LOW_BLOW := 28
# what happens at a frame of a blow: the shape of the arm, what flashes (its motion), and the hand that strikes
const HIGH_AT := {20: [1, 0, -1], 40: [-1, -1, 2], 47: [-1, 1, -1], 63: [0, -1, -1]}
const LOW_AT := {14: [2, 2, -1], 33: [0, -1, -1]}
enum {WINDS = 50, SWINGS}

var _bodies: Array[Figure] = []
var _shapes: Array[Node3D] = []
var _flash: Figure
var _flash_model: Node3D
var _flash_frames: Array
var _flashes := {}                     # motion of what flashes -> its frame
var _hand := 0
var _wound := 0
var _blow_was := Vector3.INF
var blow_from := Vector3.INF           # where its hand was a tick ago


func setup(owner_squad: Squad, kind: Dictionary, place: Vector3, facing: int) -> void:
	super(owner_squad, kind, place, facing)
	_bodies.append(_figure)
	_shapes.append(_model)
	for file: String in kind["forms"]:
		var model := Assets.model(file)
		add_child(model)
		model.visible = false
		_shapes.append(model)
		var figure := Figure.new()
		figure.bind(model)
		_bodies.append(figure)
	_flash_model = Assets.model(str(kind["flash"]["file"]))
	add_child(_flash_model)
	_flash_model.visible = false
	_flash_frames = kind["flash"]["frames"]
	_flash = Figure.of(_flash_model, str(kind["flash"]["file"]), _flash_frames)


func limbs() -> Array:
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), at)
	return [[frame * BODY_LOW, frame * BODY_HIGH, BODY_GIRTH]]


## Where its hand strikes, or Vector3.INF while it does not (FUN_005185A0).
func blow() -> Vector3:
	if off or squad.hidden or _flashes.is_empty():
		return Vector3.INF
	var skeleton := _figure.skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(FISTS[_hand][0]) * (FISTS[_hand][1] as Vector3)


func tick() -> void:
	blow_from = _blow_was
	super()
	_blow_was = blow()
	blow_from = _blow_was if blow_from == Vector3.INF else blow_from


func _meet() -> void:
	pass


func _acts() -> bool:
	match state:
		KEEP:
			# FUN_005184C0
			_go()
			if squad.attacks:
				state = WINDS
				_wound = 0
		WINDS:
			# FUN_00518510
			_wound += 1
			if _wound > WINDS_UP:
				state = SWINGS
				_enter(LOW_BLOW if squad.player.global_position.y - at.y <= ABOVE else HIGH_BLOW)
				_hand = 0 if _motion == LOW_BLOW else 1
				squad.police.voices.say(self, 0x60003 if _motion == LOW_BLOW else 0x60002)
			_face_him()
		SWINGS:
			# FUN_00518570
			if not squad.attacks:
				state = KEEP
		_:
			return false
	return true


func _animate() -> void:
	# FUN_00518E60 and FUN_00519030
	super()
	if _motion == 1 and _played == 1 and (int(_frame) == 4 or int(_frame) == 16):
		squad.police.voices.tell(self, squad.kind, EnemyVoices.STEPS, 1, 1)
	for motion: int in _flashes.keys():
		_flashes[motion] += 1.0
		if _flashes[motion] > float(_flash_frames[motion]) - 1.0:
			_flashes.erase(motion)
	if state == SWINGS and _motion == _played and _motion in [HIGH_BLOW, LOW_BLOW]:
		var now: Array = (HIGH_AT if _motion == HIGH_BLOW else LOW_AT).get(int(_frame), [-1, -1, -1])
		if now[0] >= 0:
			for i in _shapes.size():
				_shapes[i].visible = i == now[0]
		if now[1] >= 0:
			_flashes[now[1]] = 0.0
		_hand = now[2] if now[2] >= 0 else _hand
		if _frame >= int(_frames[MOTIONS[_motion][0]]) - 1:
			_enter(0)
			squad.attacks = false
	for i in range(1, _bodies.size()):
		if _shapes[i].visible:
			_bodies[i].show(_figure.shown)
	_flash_model.visible = not _flashes.is_empty()
	for motion: int in _flashes:
		_flash.show(_flash.pose(motion, _flashes[motion]))
