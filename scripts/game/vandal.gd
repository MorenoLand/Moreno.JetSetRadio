class_name Vandal
extends Squad
# A rival who sprays a wall (FUN_005369D0). He runs when the player comes near, and throws down what he has with him when he is touched.
const FELT := 50.0                     # how near the player has to be to touch him
const SHOWN := 400.0
const WRIST := 15
const HEAD := 11
const OUT := 0.4                       # the can sprays while it points at the wall
const RUNNING := 1.38889               # below it the legs go faster
const HANDS := 10.0                    # from where he throws
const MODELS := [["models/items.glb", "piece0"], ["models/items.glb", "piece1"], ["models/items.glb", "item_b1"], ["models/items.glb", "item_b1"]]
enum {SPRAYS, TURNS, RUNS, CAUGHT}
enum {STANDS, GOES, THROWS}

var was: Vector3
var _figures: Array[Figure] = []       # the one with the can and the one that runs
var _models: Array[Node3D] = []
var _shown := 0
var _frames: Array
var _nozzle: Array
var _throws: Array
var _home: Vector3
var _facing: Vector3
var _wall := Vector3.INF               # the way out of the wall he sprays
var _to := 0                           # +0xB0
var _pitch := 0
var _thrown := false                   # flag 0x20000: he has nothing more to throw
var _startled := false                 # flag 0x40000
var _touched := false
var _leaves := false
var _clip: int = STANDS
var _frame := 0.0
var _stride := 0.0
var _cloud: Node3D
var _cloud_figure: Figure
var _cloud_frame := 0
var _mark: Node3D                      # what jumps up over him
var _mark_figure: Figure
var _mark_frames: int
var _mark_frame := -1


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	_numbers = made["numbers"]
	_frames = made["frames"]
	_nozzle = made["nozzle"]
	_throws = data["throws"]
	_wake = int(data["wake"])
	_near = data["near"]
	probe.world = skater.probe.world
	probe.typed = skater.probe.typed
	probe.body = skater.probe.body
	at = Vector3(data["place"][0], data["place"][1], data["place"][2])
	turn = int(data["turn"][1])
	_facing = Officer.toward(turn)
	_home = at
	_next = at
	was = at
	_was = player.global_position
	state = SPRAYS
	hidden = false
	for file: String in made["looks"][int(data["look"])]:
		var model := Assets.model(file)
		add_child(model)
		_models.append(model)
		_figures.append(Figure.of(model, file, _frames))
	_models[1].visible = false
	_cloud = Assets.model("models/spray.glb")
	add_child(_cloud)
	_cloud.top_level = true
	_cloud_figure = Figure.of(_cloud, "models/spray.glb", [10])
	var mark: Dictionary = Assets.json("enemies")["effects"]["startled"]
	_mark = Assets.model(str(mark["file"]))
	_mark_frames = int(mark["frames"])
	add_child(_mark)
	_mark.top_level = true
	_mark.visible = false
	_mark_figure = Figure.of(_mark, str(mark["file"]), [_mark_frames])
	_frame = float(randi_range(0, int(_frames[0]) - 1))
	var spot := police.spots.near(at) if police.spots else -1
	if spot >= 0:
		var front: Array = police.spots.list[spot]["data"]["front"]
		_wall = Vector3(front[0], front[1], front[2])


func bodies() -> Array:
	return []


func carry(_mark_of: Dictionary) -> void:
	pass


func strikes() -> bool:
	return not gone and at.distance_to(player.global_position) < FELT


func limbs() -> Array:
	var frame := Transform3D(basis, at)
	return [[frame * Officer.LOW, frame * Officer.HIGH, Officer.GIRTH]]


func dismiss() -> void:
	_leaves = true


func tick() -> void:
	was = at
	if _mark_frame >= 0:
		_mark_frame = _mark_frame + 1 if _mark_frame + 1 < _mark_frames else -1
	if state >= RUNS:
		_step()
	if state != CAUGHT and not _thrown and _touched:
		# FUN_005368C0
		state = CAUGHT
		_begin(THROWS)
		if not _startled:
			_startle()
		_throw_down()
	match state:
		SPRAYS:
			# FUN_00536740
			if _leaves or _wakes():
				state = TURNS
				_begin(GOES)
				_startle()
				_pitch = 0
		TURNS:
			# FUN_00536820
			turn = Skater.rotate_bams(turn, _to, int(_numbers["turn"]))
			state = RUNS if turn == _to else TURNS
			_run()
		RUNS:
			# FUN_00536880
			if not police.seen(at, SHOWN):
				gone = true
				return
			_run()
		CAUGHT:
			# FUN_00535F20
			turn = Skater.rotate_bams(turn, _to, int(_numbers["turn"]))
			state = RUNS if _clip != THROWS else CAUGHT
	_animate()
	position = at
	basis = Basis(Vector3.UP, float(turn) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -float(_pitch) / 65536.0 * TAU)
	visible = at.distance_to(police._camera.global_position) < SHOWN
	_effects()
	_touched = strikes() and balls.any(func(ball: Dictionary) -> bool:
		var body: Array = limbs()[0]
		return Geometry3D.get_closest_point_to_segment(ball["now"], body[0], body[1]).distance_to(ball["now"]) < float(body[2]) + float(ball["radius"]))
	_was = player.global_position


func _startle() -> void:
	_startled = true
	_to = Skater.wrap_bams(turn + 0x4000)
	_mark_frame = 0
	_shown = 1
	_models[0].visible = false
	_models[1].visible = true


func _throw_down() -> void:
	# FUN_00536520
	_thrown = true
	for piece: Array in _throws:
		police.throw_down(at + Vector3.UP * HANDS, Vector3(piece[0], piece[1], piece[2]), int(piece[3]))


func _step() -> void:
	# FUN_005360C0
	if speed == 0.0 and _fall == 0.0:
		return
	var before := at
	var rose := _fall
	_ground()
	if _aloft:
		_pitch = 0
		_fall = 0.0 if rose > 0.0 else _fall
	else:
		var went := at - before
		if absf(went.x) >= 0.1 or absf(went.z) >= 0.1:
			_pitch = Skater.rotate_bams(_pitch, Interceptor._rise(went), int(_numbers["turn"]))
			turn = Skater.rotate_bams(turn, Officer.bearing(went), int(_numbers["turn"]))
	if _blocked != Vector3.ZERO:
		_begin(THROWS)


func _run() -> void:
	# FUN_00536370
	speed = minf(speed + float(_numbers["gain"]), float(_numbers["pace"])) if speed < float(_numbers["pace"]) else speed
	if _blocked != Vector3.ZERO:
		turn = Officer.along_wall(_blocked, turn, randi() % 2)
		_blocked = Vector3.ZERO
	_next += Officer.toward(turn) * speed + Vector3.UP * _fall
	_thrown = _thrown or at.distance_to(_home) > float(_numbers["strays"])


func _begin(clip: int) -> void:
	if _clip != clip:
		if clip == THROWS:
			police.voices.say(self, (kind << 16) + 5)
		_clip = clip
		_frame = 0.0 if clip == THROWS else _stride


func _animate() -> void:
	# FUN_005372B0, FUN_005373F0 and FUN_005374F0
	var frames := float(_frames[_clip])
	if _clip == THROWS:
		_frame += 1.0
		if _frame >= frames - 1.0:
			_frame = frames - 1.0
			_figures[_shown].show(_figures[_shown].pose(_clip, roundf(_frame)))
			_begin(GOES)
			return
	else:
		_frame = fposmod(_frame + (minf(2.0 - speed * 0.72, 1.7) if _clip == GOES and speed < RUNNING else 1.0), frames)
		_stride = _frame if _clip == GOES else _stride
	_figures[_shown].show(_figures[_shown].pose(_clip, float(int(roundf(_frame)) % int(frames))))


func _effects() -> void:
	# FUN_005365F0 and FUN_00535B90
	_cloud.visible = false
	if state == SPRAYS and visible:
		var hand := _figures[0].skeleton().global_transform * _figures[0].skeleton().get_bone_global_pose(WRIST)
		var from := hand * Vector3(_nozzle[0], _nozzle[1], _nozzle[2])
		var to := hand * Vector3(_nozzle[3], _nozzle[4], _nozzle[5])
		var way := to - from
		_cloud_frame = (_cloud_frame + 1) % 10
		if way.dot(_facing) > OUT if _wall == Vector3.INF else way.dot(_wall) < -OUT:
			_cloud.visible = true
			police.voices.feed(EnemyVoices.CANS, at)
			_cloud_figure.show(_cloud_figure.pose(0, float(_cloud_frame)))
			_cloud.global_transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)) * Basis(Vector3.RIGHT, -atan2(way.y, Vector2(way.x, way.z).length())), to)
	_mark.visible = _mark_frame >= 0 and visible
	if _mark.visible:
		_mark_figure.show(_mark_figure.pose(0, float(_mark_frame)))
		_mark.global_transform = Transform3D(Basis.IDENTITY, (_figures[_shown].skeleton().global_transform * _figures[_shown].skeleton().get_bone_global_pose(HEAD)).origin)
