class_name EventScene
extends Node3D
# A scene a mission plays inside the stage (tools/events.py, FUN_004252A0): its commands move figures, models and the camera while
# everything else waits.
enum {WAIT = 1, UNTIL = 2, CAMERA = 0x07, SHUT = 0x0F, OPEN = 0x13, FIGURE = 0x21, WAY = 0x24, HOLDS = 0x26, ROUND = 0x28, SAYS = 0x29, GONE = 0x2C,
	MODEL = 0x2D, MODEL_WAY = 0x2F, MODEL_HOLDS = 0x31, MODEL_ROUND = 0x34, MODEL_GONE = 0x38, SKATER = 0x39, SKATER_STANDS = 0x3A, SKATER_WAY = 0x3B,
	SKATER_OWN = 0x3D, SKATER_MOTION = 0x3E, SKATER_GONE = 0x40, SKATER_SAYS = 0x43, CLOUD = 0x5B, BLAST = 0x5C, STREAM = 0x5D, SPARK = 0x5E, HANDS = 0x5F,
	SWAYS = 0x08, FROM_HERE = 0x09, TURNED = 0x0A, LINE = 0x15, NAMED = 0x18, JOINER = 0x45, JOINER_WAY = 0x48, JOINER_MOTION = 0x4B, JOINER_SAYS = 0x4D, JOINER_FACE = 0x4E,
	JOINER_GONE = 0x4F, LIGHTS_UP = 0x51, LIGHTS_OUT = 0x52, APPEARS = 0x55, NO_TUNE = 0x59}
signal appears                         # something of the stage that was not there before

const START := 0
const SCENE := 1
const END := 2
const LATE := 2                        # a command waits so many ticks less than it says, and at least as many
const STANDS := 0x70
const JUMP := 30.0                     # farther than that between two frames the camera is somewhere else
const SPRAYER := 9
const COMMON_SOUNDS := 15              # sounds of the skater from there on are of the character
# the fire and the ring of a blast by its kind: models, how long it lasts, from where on the two fade and by how much, how big it is
const BLASTS := [["burst", "burst_ring", 28, 16.0, 0.1, 4.0, 1.0], ["blast", "blast_ring", 77, 50.0, 0.0384615, 5.0, 1.0], ["blast", "blast_ring", 77, 50.0, 0.0384615, 5.0, 1.5]]
const RING_FADE := 0.142857
const BLAST_SOUND := -0xFFF0
const CLOUD_LASTS := 119
const CLOUD_FADES := 60.0
const CLOUD_FADE := 0.0169492
const CLOUD_SOUND := 0x1000D
const SPARK_TURNS := 30                # the ticks a spark keeps its shape
const STREAM_MOST := 29
const STREAM_LEAST := 0.45
const STREAM_SOUND := 0x90005
const STREAM_LASTS := 10000
const TICK := 1.0 / 30.0

var done := false
var bars: Array[ColorRect] = []
var captions := Captions.new()
var joiner := -1                       # who is new in a scene after a try-out
var dark := false                      # the picture goes black
var character := 0
var stage := "1"
var _made: Dictionary
var _list := START
var _next := 0
var _now := 0
var _due := 0
var _camera: Camera3D
var _shot := {}                        # the camera motion that goes on
var _shot_frame := 0
var _sways := false                    # the camera goes there and back
var _shot_back := false
var _from := Vector3.ZERO              # where the camera's places are counted from, and how they are turned
var _turned := Basis.IDENTITY
var _new := {}                         # the joiner
var _figures := {}                     # by their place: {node, figure, frames, way, at, motion, frame, round}
var _models := {}
var _me := {}
var _effects: Array[Dictionary] = []
var _calls: Array[Dictionary] = []     # sounds that end


func setup(made: Dictionary, seen_by: Camera3D) -> void:
	_made = made
	_camera = seen_by
	for low in [false, true]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_FULL_RECT)
		bar.anchor_top = 1.0 - Closing.BAR_LOW / Closing.HEIGHT if low else 0.0
		bar.anchor_bottom = 1.0 if low else Closing.BAR_HIGH / Closing.HEIGHT
		bars.append(bar)
	_run()
	_list = SCENE
	_next = 0


func tick() -> void:
	_now += 1
	while not done and _now >= _due:
		if not _run():
			_list += 1
			_next = 0
			done = _list > END
	captions.tick()
	for one: Dictionary in _figures.values() + _models.values() + [_me, _new].filter(func(who: Dictionary) -> bool: return not who.is_empty()):
		_move(one)
	_shoot()
	for effect in _effects:
		effect["tick"].call(effect)
	for effect in _effects.filter(func(e: Dictionary) -> bool: return e["over"]):
		effect["node"].queue_free()
	_effects = _effects.filter(func(e: Dictionary) -> bool: return not e["over"])
	for call in _calls:
		call["left"] -= 1
		if call["left"] < 0 and call["player"].stream == call["stream"]:
			call["player"].stop()
	_calls = _calls.filter(func(c: Dictionary) -> bool: return c["left"] >= 0)


## Goes to the end at once.
func skip() -> void:
	if _list < END:
		_list = END
		_next = 0
		_due = _now


func finish() -> void:
	for call in _calls:
		if call["player"].stream == call["stream"]:
			call["player"].stop()
	for bar in bars:
		bar.queue_free()
	captions.queue_free()
	queue_free()


## Does what is due; whether it waits and does not end.
func _run() -> bool:
	var steps: Array = _made["steps"][_list]
	while _next < steps.size():
		var step: Array = steps[_next]
		_next += 1
		match int(step[0]):
			WAIT, UNTIL:
				_due = maxi((_now if int(step[0]) == WAIT else 0) + int(step[1]) - LATE, _now + LATE)
				return true
			CAMERA, SWAYS:
				_shot = _made["cameras"][int(step[1])]
				_shot_frame = 0
				_sways = int(step[0]) == SWAYS
				_shot_back = false
			FROM_HERE:
				_from = Vector3(step[1], step[2], step[3])
			TURNED:
				_turned = Basis.from_euler(Vector3(step[1], step[2], step[3]) / 360.0 * TAU, EULER_ORDER_ZYX)
			LINE:
				captions.say(str(step[3]), Vector2(step[1], step[2]))
			NAMED:
				captions.name_him(str(step[3]), Vector2(step[1], step[2]), int(step[4]))
			JOINER:
				_new = _skater_of(joiner)
			JOINER_WAY:
				_new.merge({"way": _made["ways"][int(step[1])], "at": 0}, true)
			JOINER_MOTION:
				_new.merge({"before": _new["anim"].pose(_new["slot"], _new["frame"]), "blend": 0, "blends": int(step[2]), "slot": _new["anim"].slot_of(int(step[1])), "frame": 0}, true)
			JOINER_SAYS:
				if Sound.main:
					_say(Sound.main._play_stream(Sound.main._stream("audio/" + _voice(joiner, int(step[1]))), _heard(_new["node"].position)), int(step[2]) if int(step[2]) > 0 else -1)
			JOINER_FACE:
				if _new["anim"].face:
					_new["anim"].face.start(int(step[1]))
			JOINER_GONE:
				_new["node"].queue_free()
				_new = {}
			APPEARS:
				appears.emit()
			LIGHTS_UP, LIGHTS_OUT:
				dark = int(step[0]) == LIGHTS_OUT
			NO_TUNE:
				Sound.silence()
			SHUT, OPEN:
				for bar in bars:
					bar.visible = int(step[0]) == SHUT
			FIGURE:
				_drop(_figures, int(step[2]))
				_figures[int(step[2])] = _stand(_made["figures"][str(int(step[1]))])
			MODEL:
				_drop(_models, int(step[1]))
				_models[int(step[1])] = _stand(_made["models"][int(step[2])])
			WAY:
				_send(_figures, step, 0)
			MODEL_WAY:
				_send(_models, step, int(step[3]))
			HOLDS, ROUND:
				_set_moving(_figures, step, int(step[3]) if int(step[0]) == ROUND else 0, int(step[0]) == ROUND)
			MODEL_HOLDS, MODEL_ROUND:
				_set_moving(_models, step, int(step[3]) if int(step[0]) == MODEL_ROUND else 0, int(step[0]) == MODEL_ROUND)
			GONE:
				_drop(_figures, int(step[1]))
			MODEL_GONE:
				_drop(_models, int(step[1]))
			SAYS:
				_say(Sound.foe(int(step[2]), _heard(_figures[int(step[1])]["node"].position)), int(step[3]))
			SKATER:
				_make_skater()
			SKATER_WAY:
				_me.merge({"way": _made["ways"][int(step[1])], "at": 0}, true)
			SKATER_STANDS:
				_me["way"] = {}
				(_me["node"] as Node3D).position = Vector3(step[1], step[2], step[3])
				_me.merge({"slot": _me["anim"].slot_of(STANDS), "own": {}, "frame": 0, "round": true}, true)
			SKATER_MOTION:
				_me.merge({"slot": _me["anim"].slot_of(int(step[1])), "own": {}, "frame": 0, "round": false}, true)
			SKATER_OWN:
				_me.merge({"own": _made["skater"][int(step[1])], "frame": 0, "round": false}, true)
			SKATER_GONE:
				_me["node"].queue_free()
				_me = {}
			SKATER_SAYS:
				if not _me.is_empty() and Sound.main:
					_say(Sound.main._play_stream(Sound.main._stream("audio/" + _voice(character, int(step[1]))), _heard(_me["node"].position)), int(step[2]) if int(step[2]) > 0 else -1)
			CLOUD:
				_cloud(Vector3(step[1], step[2], step[3]))
			BLAST:
				_blast(int(step[1]), Vector3(step[2], step[3], step[4]))
			STREAM:
				_stream(_made["ways"][int(step[1])], _made["ways"][int(step[2])])
			SPARK:
				_spark(int(step[4]), func() -> Vector3: return Vector3(step[1], step[2], step[3]))
			HANDS:
				for hand: int in Officer.SPARKS:
					_spark(int(step[2]), _hand.bind(int(step[1]), hand))
	return false


func _stand(made: Dictionary) -> Dictionary:
	var node := Assets.model(str(made["file"]))
	add_child(node)
	var paints: Array = Spark.paints(node) if made.has("pictures") else []
	return {"node": node, "figure": Figure.of(node, str(made["file"]), made["frames"]), "frames": made["frames"], "way": {}, "at": 0, "motion": -1, "frame": 0, "round": false,
			"paints": paints, "pictures": made.get("pictures", []).map(func(file: String) -> Texture2D: return Assets.texture(file)), "picture": 0}


func _make_skater() -> void:
	if not _me.is_empty():
		_me["node"].queue_free()
	_me = _skater_of(character)


static func _voice(who: int, number: int) -> String:
	var banks: Dictionary = Assets.json("audio/sfx")
	return Sound.of_bank(int(banks["common"] if number < COMMON_SOUNDS else banks["characters"][who]["voice"]), number if number < COMMON_SOUNDS else number - COMMON_SOUNDS)


func _skater_of(who: int) -> Dictionary:
	var node := Assets.model(str(Assets.json("skaters")["skaters"][who]["file"]))
	add_child(node)
	var anim := SkaterAnimator.new()
	anim.setup(node)
	anim.wear(who)
	return {"node": node, "anim": anim, "figure": anim, "rest": anim._read(), "way": {}, "at": 0, "slot": anim.slot_of(STANDS) if who == joiner else -1, "own": {}, "frame": 0, "round": who == joiner}


func _drop(all: Dictionary, place: int) -> void:
	if all.has(place):
		all[place]["node"].queue_free()
		all.erase(place)


func _send(all: Dictionary, step: Array, from: int) -> void:
	if all.has(int(step[1])):
		all[int(step[1])].merge({"way": _made["ways"][int(step[2])], "at": from}, true)


func _set_moving(all: Dictionary, step: Array, from: int, again: bool) -> void:
	if all.has(int(step[1])):
		all[int(step[1])].merge({"motion": int(step[2]), "frame": from, "round": again}, true)


func _move(one: Dictionary) -> void:
	# FUN_0041F790 and FUN_00420820: the place of this tick, then the next frame of the motion
	var way: Dictionary = one["way"]
	if not way.is_empty():
		_put(one["node"], way, one["at"])
		one["at"] += 1
		if one["at"] > int(way["frames"]) - 1:
			one["way"] = {}
	if one.has("anim"):
		_move_skater(one)
		return
	if not one["pictures"].is_empty():
		one["picture"] = (one["picture"] + 1) % one["pictures"].size()
		for paint in one["paints"]:
			paint.albedo_texture = one["pictures"][one["picture"]]
	if one["motion"] >= 0:
		one["frame"] = _step(one, int(one["frames"][one["motion"]]))
		one["figure"].show(one["figure"].pose(one["motion"], one["frame"]))


func _step(one: Dictionary, frames: int) -> int:
	return one["frame"] + 1 if one["frame"] + 1 < frames else 0 if one["round"] else maxi(frames - 1, 0)


func _move_skater(one: Dictionary) -> void:
	var anim: SkaterAnimator = one["anim"]
	if anim.face:
		anim.face.play()
	var own: Dictionary = one["own"]
	if own.is_empty():
		if int(one.get("blend", 0)) < int(one.get("blends", 0)):
			# FUN_00422760: from the pose he had to the first of the motion
			anim.show(anim._mix(one["before"], anim.pose(one["slot"], 0), float(one["blend"]) / float(one["blends"])))
			one["blend"] += 1
		elif one["slot"] >= 0:
			anim.show(anim.pose(one["slot"], one["frame"]))
			one["frame"] = _step(one, anim._frames(one["slot"]))
		return
	var pose: Dictionary = one["rest"].duplicate(true)
	for part in mini(own["parts"].size(), pose["pos"].size()):
		var made: Dictionary = own["parts"][part]
		if made.has("pos"):
			pose["pos"][part] = _vector(made["pos"][one["frame"]])
		if made.has("scl"):
			pose["scl"][part] = _vector(made["scl"][one["frame"]])
		if made.has("rot"):
			var turn: Array = made["rot"][one["frame"]]
			pose["rot"][part] = Quaternion(turn[0], turn[1], turn[2], turn[3])
	anim.show(pose)
	one["frame"] = _step(one, int(own["frames"]))


static func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


static func _put(node: Node3D, way: Dictionary, at: int) -> void:
	# a way does not use its last key (FUN_00425D30)
	if at + 1 < way["places"].size():
		node.position = _vector(way["places"][at])
	var size := _vector(way["scales"][at]) if at + 1 < way["scales"].size() else node.basis.get_scale()
	if at + 1 < way["turns"].size():
		node.basis = Basis.from_euler(_vector(way["turns"][at]) / 65536.0 * TAU, EULER_ORDER_ZYX) * Basis.from_scale(size)


func _shoot() -> void:
	# FUN_0041E800: it plays once and stays at the end
	if _shot.is_empty():
		return
	var at := _shot_frame
	var eye := _vector(_shot["eyes"][at] if at < _shot["eyes"].size() else _shot["eye"])
	var look := _vector(_shot["targets"][at]) - eye if at < _shot["targets"].size() and at < _shot["eyes"].size() else _vector(_shot["look"])
	eye = _from + _turned * eye
	look = _turned * look
	_camera.position = eye
	_camera.look_at(eye + look, Vector3.UP if absf(look.normalized().y) < 0.9999 else Vector3.BACK)
	_camera.rotate_object_local(Vector3.BACK, -Skater.bams_rad(int(_shot["rolls"][at] if at < _shot["rolls"].size() else _shot["roll"])))
	_camera.fov = Assets.vertical_fov(Skater.bams_rad(int(_shot["wides"][at] if at < _shot["wides"].size() else _shot["wide"])))
	if _sways:
		_shot_frame = maxi(at - 1, 0) if _shot_back else mini(at + 1, int(_shot["frames"]) - 1)
		_shot_back = _shot_frame > 0 if _shot_back else _shot_frame >= int(_shot["frames"]) - 1
	else:
		_shot_frame = mini(at + 1, maxi(int(_shot["frames"]) - 2, 0))


func _heard(at: Vector3) -> float:
	return Sound.loudness(at.distance_to(_camera.position))


func _say(player: AudioStreamPlayer, ticks: int) -> void:
	if player and ticks >= 0:
		_calls.append({"player": player, "stream": player.stream, "left": ticks})


func _hand(place: int, bone: int) -> Vector3:
	var skeleton: Skeleton3D = _figures[place]["figure"].skeleton() if _figures.has(place) else null
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone) * Officer.SPARK_AT if skeleton else Vector3.INF


func _part(node: Node3D, made: Dictionary) -> Dictionary:
	var model := Assets.model(str(made["file"]))
	node.add_child(model)
	return {"node": model, "frames": int(made["frames"]), "figure": Figure.of(model, str(made["file"]), [int(made["frames"])])}


static func _show_part(part: Dictionary, frame: int, clear: float) -> void:
	part["figure"].show(part["figure"].pose(0, mini(frame, part["frames"] - 1)))
	Fade.all(part["node"], clear)


func _add(node: Node3D, at: Vector3, tick_of: Callable, more := {}) -> Dictionary:
	add_child(node)
	node.position = at
	_effects.append({"node": node, "tick": tick_of, "over": false, "ticks": 0}.merged(more))
	return _effects[-1]


func _blast(kind: int, at: Vector3) -> void:
	# FUN_0041B770, FUN_0041BAC0
	var look: Array = BLASTS[clampi(kind, 0, 2)]
	var made: Dictionary = Assets.json("enemies")["effects"]
	var node := Node3D.new()
	node.rotation.y = randf() * TAU
	node.scale = Vector3.ONE * float(look[6])
	var parts := [_part(node, made[look[0]]), _part(node, made[look[1]])]
	_add(node, at, func(e: Dictionary) -> void:
		var frame := maxi(int(e["ticks"]) - 2, 0)
		_show_part(parts[0], frame, (float(frame) - float(look[3])) * float(look[4]))
		_show_part(parts[1], frame, (float(frame) - float(look[5])) * RING_FADE)
		e["ticks"] += 1
		e["over"] = e["ticks"] > int(look[2]))
	Sound.foe(BLAST_SOUND, _heard(at))


func _cloud(at: Vector3) -> void:
	# FUN_0041D0C0, FUN_0041D1F0, FUN_0041D3A0
	var made: Array = Assets.json("enemies")["clouds"][2 if stage == "2" else 0]
	var node := Node3D.new()
	var parts := [_part(node, made[0]), _part(node, made[1])]
	_add(node, at, func(e: Dictionary) -> void:
		var frame := maxi(int(e["ticks"]) - 2, 0)
		node.rotation.y = _camera.global_rotation.y
		parts[0]["node"].visible = float(frame) <= float(parts[0]["frames"]) - 1.5
		_show_part(parts[0], frame, 0.0)
		_show_part(parts[1], frame, (float(frame) - CLOUD_FADES) * CLOUD_FADE)
		e["ticks"] += 1
		e["over"] = e["ticks"] > CLOUD_LASTS)
	Sound.foe(CLOUD_SOUND, _heard(at))


func _spark(lasts: int, where: Callable) -> void:
	# FUN_0041C2F0: the picture of every tick, and the other shape after a while
	var made: Dictionary = Assets.json("enemies")["effects"]
	var node := Node3D.new()
	var shapes: Array = []
	var paints: Array = []
	for name: String in ["spark0", "spark1"]:
		shapes.append(Assets.model(str(made[name]["file"])))
		node.add_child(shapes[-1])
		paints.append_array(Spark.paints(shapes[-1]))
	var pictures: Array = made["sparks"].map(func(file: String) -> Texture2D: return Assets.texture(file))
	_add(node, Vector3.ZERO, func(e: Dictionary) -> void:
		var at: Vector3 = where.call()
		node.visible = at != Vector3.INF
		if node.visible:
			node.global_transform = Transform3D(_camera.global_basis.orthonormalized(), at)
		e["ticks"] += 1
		e["left"] -= 1
		for i in 2:
			shapes[i].visible = i == (e["ticks"] / SPARK_TURNS) % 2
		for paint in paints:
			paint.albedo_texture = pictures[e["ticks"] % pictures.size()]
		e["over"] = lasts >= 0 and e["left"] < 0, {"ticks": randi() % SPARK_TURNS, "left": lasts})


func _stream(from: Dictionary, through: Dictionary) -> void:
	# FUN_0041CF10
	var stream := Stream.new()
	stream.setup(null, Assets.json("enemies")[str(SPRAYER)], STREAM_LASTS)
	stream.in_scene(_camera, STREAM_MOST, STREAM_LEAST)
	_add(stream, Vector3.ZERO, func(e: Dictionary) -> void:
		var at := int(e["ticks"])
		var ends := [mini(at, from["places"].size() - 1), mini(at, through["places"].size() - 1)]
		stream.tick(_vector(from["places"][ends[0]]), _vector(through["places"][ends[1]]), [])
		e["ticks"] += 1
		e["over"] = at >= int(from["frames"]) - 1 and at >= int(through["frames"]) - 1)
	_say(Sound.foe(STREAM_SOUND, _heard(_vector(from["places"][0]))), maxi(int(from["frames"]), int(through["frames"])))
