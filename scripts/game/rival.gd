class_name Rival
extends Node3D
# A skater that plays recordings (FUN_00439E20, FUN_004E91C0 case 3). In a race it sprays the spots of the stage itself and has won when one is
# done; in a chase it goes round until the piece on its back is sprayed.
signal won

const RACES := [4, 5, 7, 8]            # the types of mission that are races
const WAITS := 1                       # a part starts when the player is near
const LOOPS := 2                       # and the first part comes after it
const LAST := 4
const TAGGED := 1
const GONE := 2
const MOTION_TAGGED := 0x13
const PRESS := 29                      # what a press paints of the piece on the back (FUN_004CEFE0)
const DRIES := 9                       # and what is added a tick once it is full (FUN_004E38A0)

const SIMPLE := 500.0                  # from here ahead of the eye it is drawn with the simpler body and without a face (FUN_004CE8E0)
const SHADOW := 300.0                  # and to here with its shadow
const FADES := {"ball": [0.0, 0.0, 0.0], "near": 750.0, "far": 1000.0}   # FUN_004CE8E0

var skater := Skater.new()
var _trails: SkateEffects
var tagger: Tagger
var result := 0
var balls: Array = []                  # the spheres it is touched with, as those of the player (Police)
var touched := 0                       # the part another skater has run into since the last tick
var race: bool
var _camera: ChaseCamera
var _hull: Array
var _parts: Array
var _part := 0
var _goes := false
var _back: Dictionary = {}
var _picture: Paint
var _paint := 0
var _full := false


func setup(parts: Array, type: int, slot: int, spots: Spots, player: Skater, sight: Callable) -> void:
	_parts = parts
	race = type in RACES
	var id := int(parts[0][0]["scene"])
	var figure: Dictionary = Assets.json("skaters")["skaters"][id]
	_hull = figure["hull"]
	skater.silent = true
	add_child(skater)
	skater.setup(id, Assets.model(str(figure["file"])), player.probe.typed)
	skater.pulse = null                 # only the player shows it
	_simplify(FoeShape.far(skater.model, FADES), str(figure["file"]))
	_trails = SkateEffects.new(skater)
	add_child(_trails)
	skater.anim.look(id, slot)
	skater.doorways = player.doorways
	skater.bounds = player.bounds
	_camera = ChaseCamera.new(skater, sight)
	tagger = Tagger.new(skater, spots)
	if race:
		# flag 0x4000 of FUN_004E9990: the cans are full from the start
		tagger.cans = tagger.max_cans()
		tagger.finished.connect(won.emit)
	else:
		_back = figure["back"]
		_picture = Paint.new(_back["quad"], false, skater.anim.skeleton())
	_enter(0)
	skater.animate()
	skater.show_orientation()
	_trails.tick()


func _simplify(shape: FoeShape, file: String) -> void:
	var skeleton := skater.anim.skeleton()
	for part: Node3D in skeleton.get_children():
		if part is MeshInstance3D or part is BoneAttachment3D:
			shape.limits.append([part, -INF, SHADOW if part.is_in_group(Shadows.GROUP) else SIMPLE])
	var other := Assets.model(file.replace(".glb", "_far.glb"))
	for body: MeshInstance3D in other.find_children("*_skin", "MeshInstance3D", true, false):
		body.owner = null
		body.reparent(skeleton, false)
		body.name = "far"
		body.skeleton = NodePath("..")
		shape.limits.append([body, SIMPLE, INF])
	other.free()


func _enter(part: int) -> void:
	# FUN_004CF2F0: every part puts the skater where its recording begins
	_part = part
	var recording: Dictionary = _parts[part][0]
	var at: Array = recording["start"]
	_goes = int(_parts[part][2]) & WAITS == 0
	skater.pad = Recording.new(recording["records"])
	skater.global_position = Vector3(at[0], at[1], at[2])
	var followed := skater.followed
	skater.place(skater.global_position, Skater.facing(int(recording["heading"])))
	skater.tilt_to(recording["tilt"])
	skater.followed = followed     # FUN_004CCFF0 leaves the camera as it is
	skater.speed = float(recording["speed"]) * Skater.TICK
	skater.waiting = not _goes
	skater.ground_y = skater.global_position.y
	tagger.tag = {}
	_camera.snap()
	_camera.tick()


func tick(player: Vector3, go := false) -> void:
	_steer(player, go)
	if result == GONE:
		return
	if _full:
		_dry()
	if _full and skater.mode == Skater.MODE_GROUND:
		# FUN_004E3840: sprayed, it stands where it comes to the ground
		skater.mode = Skater.MODE_END
		skater.motion_goal = MOTION_TAGGED
		skater.speed = 0.0
		skater.flat = Vector3.ZERO
	if touched > 0 and tagger.tag.is_empty():
		skater.pushed(touched)
	touched = 0
	var sprays := not tagger.tag.is_empty()
	if not sprays:
		skater.tick(_camera.yaw)
		if race:
			tagger.spray()
	else:
		tagger.tick()
	skater.animate()
	skater.show_orientation()
	_trails.tick()
	# the camera of the spraying leaves off behind the skater (FUN_004D1680)
	if skater.pad.spray_pressed() or sprays and tagger.tag.is_empty():
		_camera.snap()
	if tagger.tag.is_empty():
		_camera.tick()


func _steer(player: Vector3, go: bool) -> void:
	var recording: Dictionary = _parts[_part][0]
	if result == TAGGED:
		(skater.pad as Recording).hold()
		return
	if not _goes:
		var at: Array = recording["start"]
		if not go and Vector2(player.x - float(at[0]), player.z - float(at[2])).length() >= float(_parts[_part][1]):
			return
		_enter(_part)
		_goes = true
		skater.waiting = false
	var pad: Recording = skater.pad
	pad.step()
	if pad.over:
		var flags := int(_parts[_part][2])
		if flags & LAST:
			result = GONE
		else:
			_enter(0 if flags & LOOPS else _part + 1)


## The spheres go where the bones are.
func follow() -> void:
	Police.follow(balls, skater.anim.balls(_hull), _hull)


## Whether the player stands behind it, close enough for its back (FUN_004A6B50 on the volume that goes with the figure).
func in_reach(at: Vector3) -> bool:
	if _back.is_empty() or _full:
		return false
	var here := skater.global_transform.affine_inverse() * at
	return _back["volume"].all(func(side: Array) -> bool: return Vector3(side[3], side[4], side[5]).dot(here - Vector3(side[0], side[1], side[2])) <= 0.0)


func back() -> Vector3:
	var at: Array = _back["at"]
	return skater.global_transform * Vector3(at[0], at[1], at[2])


func press() -> void:
	_paint += PRESS
	if _paint >= Paint.FULL:
		_paint = 0
		_full = true
	_picture.cover(1 if _full else 0, _paint, Graffiti.picture(0))


func _dry() -> void:
	if result == 0:
		_paint += DRIES
		if _paint >= Paint.FULL:
			result = TAGGED
