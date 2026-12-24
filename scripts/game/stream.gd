class_name Stream
extends Node3D
# What a sprayer blows (FUN_0050FF20): puffs that go out from the nozzle one behind the other and shake whoever they touch.
const MOST := 19
const PACE := 3.0
const TURN := 0x2AAA
const LOOKS := 3                       # the ticks between two looks for a wall
const REST := 30                       # and at least between two sparks where it ends
const PICTURES := 8
const MIDDLE := 3.0                    # the size of a puff that is not scaled
const ARENA_MOST := 29
const ARENA_LEAST := 1.9
const ARENA_PUSH := 1.5
const ARENA_LESS := 0.0466667
const ARENA_PACE := 0.8
const ARENA_SOUND := 0x180000
enum {STARTS, BLOWS, ENDS, GONE}

static var _radius := 3.0              # 0x90D874: how thick the puffs are felt, from the last one that was drawn
static var _known := {}                # {mesh, material} of every shape

var state := STARTS
var stops := false                     # flag 4
var police: Police                     # none in a scene, where nothing is in the way and nobody is touched
var camera: Camera3D
var _forms: Array = []
var _grows: float
var _push := 0.0                       # in the arena: how fast the puffs go out, less from tick to tick
var _pushes: PackedFloat32Array = []
var _least := 0.0
var _most := MOST
var _lasts: int
var _ticks := 0
var _looked := 0
var _rested := 0
var _first := 0                        # +0x8E and +0x8F: the first puff that is left, and the last
var _last := 0
var _blocked := false                  # flag 0x10: something is in the way,
var _walled := false                   # flag 8: or a wall
var _wall := Vector3.INF
var _pitch := 0
var _turn := 0
var _picture := 0
var _tip := 0
var _at: PackedVector3Array = []
var _way: PackedVector3Array = []
var _size: PackedFloat32Array = []
var _shape: PackedInt32Array = []
var _puffs: Array[MeshInstance3D] = []
var _pictures: Array
var _touched := -1


func setup(owner_police: Police, made: Dictionary, ticks: int) -> void:
	top_level = true
	police = owner_police
	_grows = made["grows"]
	_lasts = ticks
	for file: String in made["puffs"] if not _known.has(made["puffs"][0]) else []:
		var model := Assets.model(file)
		var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
		_known.get_or_add(made["puffs"][0], []).append({"mesh": mesh.mesh, "material": mesh.get_active_material(0)})
		model.free()
	_forms = _known[made["puffs"][0]]
	_pictures = made["pictures"].map(func(file: String) -> Texture2D: return Assets.texture(file))
	camera = police._camera if police else null
	_make_room(MOST)


## The stream of a scene goes farther and starts bigger (FUN_0041CC20).
func in_scene(seen_by: Camera3D, most: int, least: float) -> void:
	camera = seen_by
	_least = least
	_make_room(most)


## The fire of the last stage (FUN_00451910): it starts faster than it goes on, and has a sound of its own.
func in_arena() -> void:
	_least = ARENA_LEAST
	_push = ARENA_PUSH
	_make_room(ARENA_MOST)
	police.voices.say(self, ARENA_SOUND)


func _make_room(most: int) -> void:
	_most = most
	for list in [_at, _way, _size, _shape, _pushes]:
		list.resize(most + 1)


## `from` is the nozzle and `through` a point ahead of it, which give the way.
func tick(from: Vector3, through: Vector3, balls: Array) -> void:
	match state:
		STARTS:
			# FUN_0050FF90
			state = BLOWS
			_advance(from, through)
			_feel(from, balls)
		BLOWS:
			# FUN_0050FFF0
			if stops:
				state = ENDS
			_shorten(from)
			if not _blocked and not _walled and _last < _most:
				_last += 1
			_advance(from, through)
			_ticks += 1
			if _ticks > _lasts:
				stops = true
				state = ENDS
			_feel(from, balls)
		ENDS:
			# FUN_00510070
			_first += 1
			_last -= 1
			if _last <= _first:
				state = GONE
			_advance(from, through)
	_draw_puffs()


func touches() -> bool:
	return _touched >= 0


func _advance(from: Vector3, through: Vector3) -> void:
	# FUN_0050F8B0
	for i in range(_last, 0, -1):
		_way[i] = _way[i - 1]
		_size[i] = _size[i - 1]
		_shape[i] = _shape[i - 1]
		_pushes[i] = _pushes[i - 1]
		_at[i] = _at[i - 1] + _way[i] * (_pushes[i] if _push > 0.0 else _size[i]) * (_least + float(i + 1) * _grows)
	_push = _push - ARENA_LESS if _push > ARENA_PACE else _push
	_pushes[0] = _push
	var to := through - from
	_pitch = Skater.rotate_bams(_pitch, Skater.angle_bams(-atan2(to.y, Vector2(to.x, to.z).length())), TURN)
	_turn = Skater.rotate_bams(_turn, Officer.bearing(to), TURN)
	_at[0] = from
	if police and _push == 0.0:
		police.voices.feed(EnemyVoices.STREAMS, from)
	_way[0] = Basis.from_euler(Vector3(float(_pitch), float(_turn), 0.0) / 65536.0 * TAU) * Vector3(0.0, 0.0, PACE)
	_size[0] = (randf() + 1.0) * 0.5
	_shape[0] = 2 if randf() >= 0.5 else 0
	_picture = (_picture + 2) % PICTURES
	_tip = (_tip + 1) % PICTURES


func _feel(from: Vector3, balls: Array) -> void:
	# FUN_0050FBB0
	if police == null:
		return
	_touched = -1
	for i in range(_first, _last + 1):
		if balls.any(func(ball: Dictionary) -> bool: return ball["now"].distance_to(_at[i]) < _radius + float(ball["radius"])):
			_touched = i
			break
	_looked += 1
	if _looked >= LOOKS:
		var hit := police._probe().ground(from, _at[_last], 3)
		ParkedCar.feels(hit, ParkedCar.FIRE)
		_wall = hit["position"] if not hit.is_empty() else Vector3.INF


func _shorten(from: Vector3) -> void:
	# FUN_0050FD30
	if police == null:
		return
	_rested += 1
	_blocked = _touched >= 0 and _touched < _last
	if _blocked:
		_last = _touched
	if _looked < LOOKS:
		return
	_looked = 0
	_walled = _wall != Vector3.INF
	if not _walled:
		return
	while _last > _first and from.distance_to(_at[_last]) > from.distance_to(_wall):
		_last -= 1
	if _rested > REST and _push == 0.0:
		police.spark(_wall)
		_rested = 0


func _draw_puffs() -> void:
	# FUN_0050F540: they lie along the way, those farther out bigger, and the one at the end shows whether something is in the way
	var facing := camera.global_basis.orthonormalized() * Basis(Vector3.UP, PI)
	var side := 0 if Skater.wrap_bams(Officer.bearing(_way[maxi(_last - 1, 0)]) - Officer.bearing(-camera.global_basis.z)) < 0 else 1
	var tip := maxi(_last - 1, 0)
	_radius = MIDDLE
	while _puffs.size() <= tip:
		var puff := MeshInstance3D.new()
		add_child(puff)
		_puffs.append(puff)
	for i in _puffs.size():
		var ends := i == tip
		_puffs[i].visible = state != GONE and (ends or i >= _first and i < tip)
		if not _puffs[i].visible:
			continue
		var form: Dictionary = _forms[(4 if _blocked or _walled else 6) + side if ends else _shape[i] + side]
		var big := (_least + float(i + 1) * _grows) * (1.0 if ends else _size[i])
		_radius = _radius if ends else big * MIDDLE
		if _puffs[i].mesh != form["mesh"]:
			_puffs[i].mesh = form["mesh"]
			_puffs[i].material_override = form["material"].duplicate()
			_puffs[i].material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puffs[i].global_transform = Transform3D(facing.scaled(Vector3.ONE * big), _at[i])
		(_puffs[i].material_override as BaseMaterial3D).albedo_texture = _pictures[_tip if ends else posmod(_picture - i, PICTURES)]
		(_puffs[i].material_override as BaseMaterial3D).albedo_color.a = 1.0 if ends else _size[i]
