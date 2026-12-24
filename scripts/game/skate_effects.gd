class_name SkateEffects
extends Node3D
# What a skater leaves in the air and on the ground (FUN_004E31C0): the streaks at the heels and the small models here, strips and lines in
# skate_lines.gd. The marks of the motion that shows and the places on the figure say what comes from where.
const STREAKS := [[4, 5], [6, 7]]      # the points at the heels each streak goes between (FUN_004E1660)
const STREAK_HEAD := [Vector2(0.0, 0.5), Vector2(0.0, 1.0)]
const STREAK_TAIL := [Vector2(1.0, 0.5), Vector2(1.0, 1.0)]
const TURNS := [56, 57, 58, 59]        # motions with streaks at every speed
const RUNS := 8
enum {GRINDS = 1, LANDS = 2, BRAKES = 8, DUST_LEFT = 0x10, DUST_RIGHT = 0x20, SPRAYS = 0x80}
const RAILS := [3, 3, 3, 3, 3, 3, 3, 1, 2, 2, 2, 3, 3, 3, 3]   # 0x900EB8: under which foot a grind has sparks, by its name
const PACE := 0.432
const PUSHES := [[1, 2], [14, 15]]     # the frames of the motions 6 and 7 in which a burst has sparks (0x900DF8)
const DUST_SHORT := 6
const DUST_FADES := 15
const WATER := 8                       # the type of the ground that has rings, and how far above and below the place it is looked for
const WATER_ABOVE := 5.1
const WATER_BELOW := 2.0
const RING := 0.54
const HEAD := 28
const NEARER := 2.0                    # the sign is that much nearer to the camera than the head
const CHEST := 18
const MOUTH := [26, 27]
const HISSES := [1, 24, 60, 82]        # 0x900EA8
const LASTS := 90
const SHOCK_STEP := 1.0 / 18.0
const SHOCKS := 16
const TURN_OVER := Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD)

var sign_wanted: Callable              # the size of the picture that can be sprayed here, -1 for none and -2 while one is sprayed
var _skater: Skater
var _camera: Camera3D
var _points: Array
var _streaks: Array[Streak] = []
var _lines: SkateLines
var _spray := SkateModel.new("spray", "models/spray.glb")
var _grinds := [SkateModel.new("sparks"), SkateModel.new("sparks")]
var _brakes := [SkateModel.new("sparks"), SkateModel.new("sparks")]
var _feet := [Vector3.ZERO, Vector3.ZERO]
var _dust: Array[Dictionary] = []
var _once: Array[Dictionary] = []      # {model, way, fades}: what goes on by itself until its motion is over
var _shock: Dictionary = {}
var _hissing := 0
var _signs: Array[SkateModel] = []
var _sign := -1
var _sign_size := 0.0
var _was := Vector3.INF
var _mirror: SkateMirror


## Only the player has streaks, lines and signs, and gives the `camera`.
func _init(skater: Skater, camera: Camera3D = null) -> void:
	_skater = skater
	_camera = camera
	var character: Dictionary = Assets.json("skaters")["skaters"][skater.character]
	_points = character["points"]
	var picture := Assets.texture(str(character["streak"]))
	_mirror = SkateMirror.new(skater)
	add_child(_mirror)
	_lines = SkateLines.new(skater, picture)
	add_child(_lines)
	for model: SkateModel in [_spray] + _grinds + _brakes:
		add_child(model)
	for n in STREAKS.size() if camera else 0:
		_streaks.append(Streak.new(camera, picture, STREAK_HEAD, STREAK_TAIL))
	for n in 2:
		var model := SkateModel.new("dust")
		add_child(model)
		_dust.append({"model": model, "on": false, "left": 0, "from": Vector3.ZERO, "at": Vector3.ZERO, "shows": false})
	for n in 3 if camera else 0:
		_signs.append(SkateModel.new("sign%d" % n))
		add_child(_signs[-1])
	skater.felt.connect(_feel)


## Where a point of the figure is (+0x684).
func point(number: int) -> Vector3:
	var skeleton := _skater.anim.skeleton()
	var p: Array = _points[number]
	return skeleton.global_transform * skeleton.get_bone_global_pose(mini(int(p[0]), skeleton.get_bone_count() - 1)) * Vector3(p[1], p[2], p[3])


func tick() -> void:
	if not _was.is_finite():
		_was = _skater.global_position
		_feet = [point(21), point(22)]
		for foot in 2:
			_dust[foot]["at"] = _feet[foot]
	var fast := absf(_skater.speed) >= _skater._cf(0x104 if _skater.anim.motion == RUNS else 0x10C) * Skater.TICK
	_lines.tick(point, _skater.pad.boost_held(), not _streaks.is_empty())
	for n in _streaks.size():
		if fast or _skater.anim.motion in TURNS:
			_streaks[n].put(point(STREAKS[n][0]), point(STREAKS[n][1]))
		_streaks[n].tick()
	var water := _skater.probe.ground(_skater.global_position + Vector3.UP * WATER_ABOVE, _skater.global_position + Vector3.DOWN * WATER_BELOW, 8) if _skater.probe.typed else {}
	var wet := not water.is_empty() and WorldProbe.type_of(water) == WATER
	var speed := _skater.speed / Skater.TICK
	_skater.wet = wet
	if wet and absf(speed) * RING > 0.5:
		# FUN_004E2EE0
		_leave("ring", water["position"], Basis(Vector3.UP, _skater.heading) * Basis.from_scale(Vector3(randf() + absf(speed) * RING, randf() + absf(speed) * RING, 1.0)))
	_spray_tick()
	_spark_tick(speed, wet)
	for foot in 2:
		_dust_tick(_dust[foot], foot, wet)
	for one in _once.duplicate():
		_go_on(one)
	_hiss_tick()
	_mirror.tick()
	_shock_tick()
	_sign_tick()
	_was = _skater.global_position


func _spray_tick() -> void:
	# FUN_004E1C90: from the can to a point before it, or to what is sprayed
	var to: Vector3 = point(17) if _skater.anim.marks & SPRAYS else _skater.sprays_at
	_spray.visible = (_skater.anim.marks & SPRAYS or _skater.anim.spraying()) and to.is_finite()
	if _spray.visible:
		var from := point(16)
		_spray.show_at(from, _turned(from - to, to.y - from.y, PI))


## A basis that looks along `way` on the ground and is tipped by a height over the length of it.
func _turned(way: Vector3, height: float, more := 0.0) -> Basis:
	return Basis(Vector3.UP, atan2(way.x, way.z)) * Basis(Vector3.RIGHT, atan2(height, Vector2(way.x, way.z).length()) + more)


func _spark_tick(speed: float, wet: bool) -> void:
	var pace := clampf(speed * PACE, -1.0, 1.0)
	var size := Basis.from_scale(Vector3(absf(pace), absf(pace), pace))
	var feet: int = RAILS[_skater.grind_name()] if _skater.anim.marks & GRINDS else 0
	for foot in 2:
		# FUN_004E1010
		_grinds[foot].visible = false
		if feet & (2 - foot):
			_grinds[foot].show_at(point(19 + foot), _skater.global_basis * size)
		# FUN_004E1200
		var now := point(21 + foot)
		var way: Vector3 = now - _feet[foot]
		_brakes[foot].visible = false
		if _skater.anim.marks & BRAKES and not wet and way.length() > 0.5:
			_brakes[foot].show_at(now, _turned(way, -way.y) * Basis.from_scale(Vector3.ONE * way.length() * 0.2))
		_feet[foot] = now
		# FUN_004E2CF0
		if _skater.anim.motion in SkateLines.STROKES and _skater.bursts() and not wet and int(_skater.anim.frame) in PUSHES[foot]:
			_leave("sparks", now, _skater.ground_basis() * size)


func _dust_tick(dust: Dictionary, foot: int, wet: bool) -> void:
	# FUN_004E28A0: a cloud from where it began to the foot, which stays and fades once it is over
	var model: SkateModel = dust["model"]
	var on: bool = _skater.anim.marks & (DUST_RIGHT if foot else DUST_LEFT) != 0
	if on and not dust["on"]:
		model.frame = 0.0
		dust["from"] = dust["at"]
		dust["left"] = DUST_SHORT if _skater.anim.marks & LANDS else -1
	dust["on"] = on
	var moves: bool = on and dust["left"] != 0 and _was.distance_to(_skater.global_position) > 0.5
	var last: Vector3 = dust["at"]
	dust["at"] = point(21 + foot)
	if moves and not wet:
		dust["from"] += _skater.moved_on
		var way: Vector3 = dust["at"] - dust["from"]
		model.show_at(dust["at"], _turned(way, -way.y) * Basis.from_scale(Vector3.ONE * way.length() * 0.05))
		dust["left"] -= int(dust["left"] > 0)
	elif dust["shows"]:
		var stays := _leave("dust", model.global_position, model.global_basis, 1.0 / DUST_FADES)
		stays["model"].frame = model.frame
	model.visible = moves and not wet
	dust["shows"] = model.visible
	if moves and wet:
		# FUN_004E2760
		var way: Vector3 = dust["at"] - last
		_leave("ring", dust["at"], Basis.IDENTITY)["way"] = way


## Puts a model somewhere that goes on by itself: until its motion is over, or while it `fades` by so much a tick.
func _leave(kind: String, at: Vector3, turned: Basis, fades := 0.0) -> Dictionary:
	var model := SkateModel.new(kind)
	add_child(model)
	_once.append({"model": model, "at": at, "basis": turned, "fades": fades, "clear": 0.0, "way": Vector3.ZERO, "follows": -1})
	return _once[-1]


func _go_on(one: Dictionary) -> void:
	var model: SkateModel = one["model"]
	if one["follows"] >= 0:
		one["at"] = point(one["follows"])
	var turned: Basis = one["basis"]
	if one["way"] != Vector3.ZERO:
		# FUN_004E1B60
		turned = Basis.from_scale(Vector3.ONE * (randf() * 0.5 + (one["way"] as Vector3).length() * RING))
	if one.get("faces", false):
		turned = _camera.global_basis.orthonormalized() * TURN_OVER if _camera else turned
	if one.get("mouth", false):
		# FUN_004E0E50: it fades in the last four frames
		one["at"] = point(MOUTH[0])
		var way := point(MOUTH[1]) - point(MOUTH[0])
		turned = _turned(way, -way.y) * Basis.from_scale(Vector3.ONE * 0.5)
		one["clear"] = clampf(1.0 - (model.last - model.frame) * 0.25, 0.0, 1.0)
	var over := model.show_at(one["at"], turned, one["fades"] == 0.0)
	one["at"] += one["way"]
	one["clear"] += one["fades"]
	Fade.all(model, minf(one["clear"], 1.0))
	if over or one["fades"] > 0.0 and one["clear"] >= 1.0:
		_once.erase(one)
		model.queue_free()


func _feel(what: String) -> void:
	# the end of FUN_004D6280, and FUN_004E23A0 for a fall
	if what in ["heavy", "blast"]:
		_leave("heavy", point(CHEST), Basis.IDENTITY)["follows"] = CHEST
	if what in ["shock", "blast"]:
		_end_shock()
		_shock = {"life": 5.0, "at": 0, "place": point(CHEST), "models": []}
	if what == "star":
		_leave("star", point(CHEST), Basis.IDENTITY).merge({"follows": CHEST, "faces": true}, true)
	if what == "gas":
		_hissing = LASTS


func _hiss_tick() -> void:
	# FUN_004E27D0
	_hissing = 0 if _hissing <= 1 or _wanted() == -2 else _hissing - 1
	if _hissing > 0 and LASTS - 1 - _hissing in HISSES:
		_leave("hiss", point(MOUTH[0]), Basis.IDENTITY)["mouth"] = true


func _end_shock() -> void:
	for model: SkateModel in _shock.get("models", []):
		model.queue_free()
	_shock = {}


func _shock_tick() -> void:
	# FUN_004E0CD0: sixteen pictures of the current on two shapes
	if _shock.is_empty():
		return
	_shock["life"] -= SHOCK_STEP
	if _shock["life"] <= 0.0 or _camera == null or _wanted() == -2:
		_end_shock()
		return
	if _shock["models"].is_empty():
		for n in 2:
			_shock["models"].append(SkateModel.new("shock%d" % n))
			add_child(_shock["models"][n])
	var pictures: Array = Assets.json("skates")["shocks"]
	var shape: int = _shock["at"] / pictures.size()
	for n in 2:
		_shock["models"][n].visible = false
	var model: SkateModel = _shock["models"][shape]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		(mesh.get_active_material(0) as BaseMaterial3D).albedo_texture = Assets.texture(str(pictures[_shock["at"] % pictures.size()]))
	model.show_at(_shock["place"], _camera.global_basis.orthonormalized() * TURN_OVER * Basis(Vector3.BACK, PI) * Basis.from_scale(Vector3.ONE * (minf(_shock["life"], 1.0) + randf() * 0.5)))
	_shock["at"] = (_shock["at"] + 1) % SHOCKS
	_shock["place"] = point(CHEST)


func _sign_tick() -> void:
	# FUN_004DE390 and FUN_004DE580: the picture that can be sprayed here comes up over the head
	if _signs.is_empty():
		return
	var wanted := _wanted()
	if wanted == -2:
		_sign_size = 0.0
	elif wanted >= 0 and wanted == _sign:
		_sign_size = minf(_sign_size + 1.0 / 6.0, 1.0)
	else:
		_sign_size -= 1.0 / 6.0
		if _sign_size <= 0.0:
			_sign_size = 0.0
			_sign = wanted
	for n in _signs.size():
		_signs[n].visible = n == _sign and _sign_size > 0.0
		if _signs[n].visible:
			_picture_on(_signs[n], Graffiti.picture(n))
			_signs[n].show_at(point(HEAD) + _camera.global_basis.z.normalized() * NEARER, _camera.global_basis.orthonormalized() * Basis.from_scale(Vector3(_sign_size, _sign_size, 1.0)))


func _wanted() -> int:
	return sign_wanted.call() if sign_wanted.is_valid() else -1


func _picture_on(model: SkateModel, picture: Texture2D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var paint := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if paint and paint.albedo_texture:
				paint.albedo_texture = picture
