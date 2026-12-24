class_name Caster
extends Post
# One who stands at a rail with current around the hands and sends three waves along it, rests, and begins again (FUN_0050C3B0).
const SHOWN := 500.0
const MIDDLE := Vector3(0.0, 10.342, 0.0)
const GIRTH := 10.0                    # of the current that throws who comes near
const TRUNK_LOW := Vector3(0.0, 2.7153, 0.4149)
const TRUNK_HIGH := Vector3(0.0, 17.6098, 0.1778)
const TRUNK_GIRTH := 2.628
const HANDS := {9: Vector3(-0.1384, -7.4792, -0.1086), 11: Vector3(0.1384, -7.4792, -0.1086)}
const FEET := 1
const WAVES := 3
const APART := 60
const RESTS := 120
const RESTS_MORE := 60.0
const RING_LASTS := 9
const RINGS_APART := 60
const BIG := 1.5
const SMALL := 0.1
enum {COMES, UNSEEN, RESTING, RAISES, CASTS, SINKS}
# the clip after each motion that ends
const THEN := {0: 1, 2: 3, 4: 0}
const GOES := 2
const SINKS_CLIP := 4

var was: Vector3
var off := false
var hidden := true                     # flag 0x100
var _does := COMES
var _seen := false
var _wait := 0
var _cast := 0
var _size := SMALL
var _apart := RINGS_APART
var _rings: Array[int] = [-20, -40, -60]
var _ring_models: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _hand_figures: Array[Figure] = []
var _hand_frame := 0.0
var _hand_frames := 1
var _paints: Array = []
var _pictures: Array = []
var _shown_for := 0
var _figure := Figure.new()
var _frames: Array
var _clip := 0
var _played := 0
var _started := false
var _frame := 0.0


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	_wake = int(data["wake"])
	_near = data["near"]
	at = Vector3(data["place"][0], data["place"][1], data["place"][2])
	was = at
	turn = Skater.wrap_bams(int(data["turn"][1]))
	_was = player.global_position
	_frames = made["frames"]
	_pictures = made["pictures"].map(func(file: String) -> Texture2D: return Assets.texture(file))
	var model := Assets.model(str(made["file"]))
	add_child(model)
	_figure.bind(model)
	_figure.use(_figure.sample(_frames))
	for ring in made["rings"]:
		var shape := Assets.model(str(ring["file"]))
		add_child(shape)
		_ring_models.append(shape)
		_paints.append_array(Spark.paints(shape).map(func(paint: StandardMaterial3D) -> Array: return [paint, int(ring["picture"])]))
	_hand_frames = int(made["hand"]["frames"])
	for i in HANDS.size():
		var glow := Assets.model(str(made["hand"]["file"]))
		var figure := Figure.new()
		add_child(glow)
		figure.bind(glow)
		figure.use(figure.sample([_hand_frames]))
		_hands.append(glow)
		_hand_figures.append(figure)
	position = at
	rotation.y = float(turn) / 65536.0 * TAU
	visible = false


func bodies() -> Array:
	return [self]


func strikes() -> bool:
	return not hidden and _seen and at.distance_to(player.global_position) < Officer.STRIKES


func limbs() -> Array:
	return [[transform * TRUNK_LOW, transform * TRUNK_HIGH, TRUNK_GIRTH]]


## The middle of the current that throws the player, or Vector3.INF.
func current() -> Vector3:
	return transform * MIDDLE if strikes() and _does != SINKS else Vector3.INF


func tick() -> void:
	_seen = police.seen(at + MIDDLE, SHOWN)
	_act()
	if gone:
		return
	visible = not hidden
	if not hidden:
		_animate()
		_show_current()
	_was = player.global_position


func _act() -> void:
	match _does:
		COMES:
			_does = UNSEEN
		UNSEEN:
			# FUN_0050BBD0: nobody appears where the camera looks
			if not _seen:
				hidden = false
				_does = RESTING
				_wait = RESTS
			elif leaving:
				gone = true
		RESTING:
			# FUN_0050BC40
			_turn_rings()
			police.voices.feed(EnemyVoices.CURRENTS, at)
			_apart = maxi(_apart - 1, 0)
			_size = minf(_size + BIG / RESTS, BIG)
			_wait -= 1
			if _wait < 0:
				_wait = 0
				if _wakes():
					_does = RAISES
					police.voices.say(self, 0x160000, 0, true)
					_wait = APART
					_rings.assign([1, 1, 1])
					_clip = GOES
					_cast = 0
					_apart = 0
					_size = BIG
		RAISES:
			if _clip != GOES:
				_does = CASTS
				_rings.assign([0, 15, 30])
		CASTS:
			# FUN_0050BE60
			_turn_rings()
			_apart = mini(_apart + 1, RINGS_APART)
			_size = maxf(_size - BIG / (WAVES * APART), SMALL)
			_wait += 1
			if _wait > APART:
				police.sweep((_hand(0) + _hand(1)) * 0.5, turn)
				police.voices.say(self, 0x160001, 0, true)
				_wait = 0
				_cast += 1
				if _cast >= WAVES:
					_does = SINKS
					_clip = SINKS_CLIP
					_apart = RINGS_APART
					_size = SMALL
		SINKS:
			if _clip != SINKS_CLIP:
				_does = RESTING
				_wait = int(RESTS + randf() * RESTS_MORE)


func _turn_rings() -> void:
	for n in _rings.size():
		_rings[n] -= 1
		if _rings[n] < -_apart:
			_rings[n] = RING_LASTS
			_ring_models[n].rotation.y = randf() * TAU


func _hand(n: int) -> Vector3:
	var skeleton := _figure.skeleton()
	var part: int = HANDS.keys()[n]
	return skeleton.global_transform * skeleton.get_bone_global_pose(part) * (HANDS[part] as Vector3)


func _animate() -> void:
	# FUN_0050C410 with the functions at 0x90CF84
	if _clip != _played:
		_played = _clip
		_started = false
	if not _started:
		_frame = 0.0
		_started = true
	else:
		_frame += 1.0
		if _frame > float(int(_frames[_clip]) - 1):
			if THEN.has(_clip):
				_frame = float(int(_frames[_clip]) - 1)
				_figure.show(_figure.pose(_clip, _frame))
				_clip = THEN[_clip]
				return
			_frame = fmod(_frame, float(_frames[_clip]))
	_figure.show(_figure.pose(_clip, _frame))


func _show_current() -> void:
	# the end of FUN_0050B7C0: every picture goes on by one in a tick
	_shown_for += 1
	for paint in _paints:
		paint[0].albedo_texture = _pictures[(int(paint[1]) + _shown_for) % _pictures.size()]
	var skeleton := _figure.skeleton()
	var feet := global_transform.affine_inverse() * (skeleton.global_transform * skeleton.get_bone_global_pose(FEET).origin)
	for n in _ring_models.size():
		_ring_models[n].visible = _rings[n] > 0
		_ring_models[n].position = Vector3(feet.x, 0.0, feet.z)
	_hand_frame = fmod(_hand_frame + 1.0, float(_hand_frames))
	for n in _hands.size():
		_hands[n].visible = _does != SINKS
		_hands[n].position = global_transform.affine_inverse() * _hand(n)
		_hands[n].scale = Vector3.ONE * _size
		_hand_figures[n].show(_hand_figures[n].pose(0, _hand_frame))
