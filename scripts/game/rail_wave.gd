class_name RailWave
extends Node3D
# A wave of current that runs along a rail (FUN_0050AFE0): it stops the player, turns them to the other side of the rail and bursts.
const STEP := 2.77778
const AHEAD := 2.0
const ABOVE := 5.0
const BELOW := 5.0
const RAILS := 4                       # the mask of the rails
const HALF := Vector3(0.0, 0.0, 20.9433)
const GIRTH := 10.0
enum {STARTS, RUNS, BURSTS, ENDS}

var gone := false
var at: Vector3
var yaw := 0
var _pitch := 0.0
var _does := STARTS
var _rail := {}
var _met := false                      # flag 1
var _frame := 0.0
var _frames: Array
var voices: EnemyVoices
var _player: Skater
var _figure := Figure.new()
var _paints: Array = []
var _pictures: Array = []
var _around: Node3D
var _shown_for := 0


func setup(made: Dictionary, player: Skater, place: Vector3, turn: int) -> void:
	_player = player
	at = place
	yaw = turn
	top_level = true
	_frames = made["wave"]["frames"]
	_pictures = made["pictures"].map(func(file: String) -> Texture2D: return Assets.texture(file))
	var model := Assets.model(str(made["wave"]["file"]))
	add_child(model)
	_figure.bind(model)
	_figure.use(_figure.sample(_frames))
	for paint: StandardMaterial3D in Spark.paints(model):
		# the larger of its two pictures is the last one of the ten
		_paints.append([paint, _pictures.size() - 1 if paint.albedo_texture and paint.albedo_texture.get_width() > _pictures[0].get_width() else 0])
	_around = Node3D.new()
	_around.top_level = true
	_around.visible = false
	add_child(_around)
	for ring in made["rings"]:
		var shape := Assets.model(str(ring["file"]))
		_around.add_child(shape)
		_paints.append_array(Spark.paints(shape).map(func(paint: StandardMaterial3D) -> Array: return [paint, int(ring["picture"])]))
	_place()


func tick(balls: Array) -> void:
	match _does:
		STARTS:
			_does = RUNS
		RUNS:
			_run()
		BURSTS:
			_frame += 1.0
			if _frame > float(int(_frames[1]) - 1):
				_frame = float(int(_frames[1]) - 1)
				_does = ENDS
		ENDS:
			gone = true
			return
	_place()
	if _does < BURSTS:
		# FUN_0050AE50
		var way := _way()
		_rail = _player.probe.ground(at + Vector3.UP * ABOVE, at + Vector3(way.x * STEP * AHEAD, way.y * STEP - BELOW, way.z * STEP * AHEAD), RAILS)
		_met = at.distance_to(_player.global_position) < Officer.STRIKES and balls.any(func(ball: Dictionary) -> bool:
			return Geometry3D.get_closest_point_to_segment(ball["now"], transform * -HALF, transform * HALF).distance_to(ball["now"]) < GIRTH + float(ball["radius"]))


func _way() -> Vector3:
	return Vector3(sin(float(yaw) / 65536.0 * TAU) * cos(_pitch), sin(_pitch), cos(float(yaw) / 65536.0 * TAU) * cos(_pitch))


func _run() -> void:
	# FUN_0050B370 and FUN_0050AD70
	_frame = fmod(_frame + 1.0, float(_frames[0]))
	voices.feed(EnemyVoices.RAILS, at)
	if not _rail.is_empty():
		var line := _player._rail_line(_rail, Officer.toward(yaw))
		at = line[0]
		yaw = Officer.bearing(line[1])
		var up := Basis(Vector3.UP, float(yaw) / 65536.0 * TAU).inverse() * (_rail["normal"] as Vector3)
		_pitch = -atan2(up.z, up.y)
	if _met:
		_does = BURSTS
		_frame = 0.0
		_around.global_position = _player.global_position
		_around.visible = true
		_player.swept()
		voices.say(self, 0x160006, 0, true)
	elif _rail.is_empty():
		_does = ENDS


func _place() -> void:
	transform = Transform3D(Basis(Vector3.UP, float(yaw) / 65536.0 * TAU) * Basis(Vector3.RIGHT, -_pitch), at)
	_figure.show(_figure.pose(1 if _does >= BURSTS else 0, _frame))
	_shown_for += 1
	for paint in _paints:
		paint[0].albedo_texture = _pictures[(int(paint[1]) + _shown_for) % _pictures.size()]
