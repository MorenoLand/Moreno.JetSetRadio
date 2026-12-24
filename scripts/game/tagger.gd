class_name Tagger
extends RefCounted
# Spraying. Read from the x86 code (`FUN_004E4440`, the tagging state of the player; `FUN_004E4000`, one gesture of the
# tables in assets/gestures.json): the skater is put on the first standing point of the spot, faces the wall, and has to
# perform the gestures of the step with the stick; a step done moves him to the next point; after a missed gesture he tries
# the same point again, with the first gestures of the chain. A small spot is sprayed in passing. The stick angle is the game's: 0 up, 65536 a turn, growing towards the left, kept in
# the top byte; the length is a byte over 255.
const SMALL_SCORE := 500
const BACK_SCORE := 300
const FAST_SCORE := 50                 # the first gesture of a point thrown from a stick at rest (+0x37C)
const MISSED_TICKS := 7
const DONE_TICKS := 21                 # the points of a step are shown for 20 ticks (FUN_004E56D0), the display of the gestures goes a tick later
const STICK_DEAD := 0.1
const STICK_FLICK := 0.8

signal heard(sound: String)
signal finished                        # a spot of the stage is done

var cans := 0                          # spray cans carried (the game starts a mission with none unless a flag is set)
var score := 0
var tag: Dictionary = {}               # the spot being sprayed
var sprayed := {}                      # the small spot whose motion is playing: its place and the way it faces
var camera := SprayCamera.new()
var rivals: Array = []                 # the skaters with a piece on the back
var view: GestureView                  # shows what is asked for, to the player alone
var _skater: Skater
var _spots: Spots


func _init(skater: Skater, spots: Spots) -> void:
	_skater = skater
	_spots = spots


func goals() -> Goals:
	return _skater.goals


func _angle_diff(a: float, b: float) -> int:
	# FUN_00486870: b - a taken into -32768 .. 32767
	var d := (int(b) & 0xFFFF) - (int(a) & 0xFFFF)
	if d > 0x7FFF:
		d -= 0x10000
	if d < -0x8000:
		d += 0x10000
	return d


func _tag_class() -> int:
	var characters: Array = Assets.json("gestures").get("characters", [])
	var id := _skater.character
	if id >= 0 and id < characters.size():
		return clampi(int(characters[id][2]), 0, 2)
	return 0


func max_cans() -> int:
	var characters: Array = Assets.json("gestures").get("characters", [])
	var id := _skater.character
	if id >= 0 and id < characters.size():
		return int(characters[id][3])
	return 20


func spray() -> void:
	# FUN_004CEFE0, asked in every state of the skater: a small spot is sprayed in passing, on a rail or in the air as well, a large one
	# only from the ground
	if not _skater.pad.spray_pressed() or not _skater.mode in [Skater.MODE_GROUND, Skater.MODE_GRIND, Skater.MODE_AIR, Skater.MODE_WALL]:
		return
	for rival: Rival in rivals:
		if rival.in_reach(_skater.global_position):
			_spray_back(rival)
			return
	var near := _within()
	if near >= 0:
		start(near)


func _within() -> int:
	var near := _spots.near(_skater.global_position)
	return near if near >= 0 and (_skater.mode == Skater.MODE_GROUND or (_spots.list[near]["data"]["points"] as Array).is_empty()) else -1


## Whether the spray button would paint something where the skater is.
func offers() -> bool:
	return tag.is_empty() and cans > 0 and _skater.ending == 0 and at_spot()


## The size of the picture that can be sprayed here (FUN_004CCF00), -1 for none and -2 while one is sprayed.
func sign_size() -> int:
	return -2 if not tag.is_empty() else int(_spots.list[_within()]["size"]) if cans > 0 and _within() >= 0 else -1


func at_spot() -> bool:
	return _within() >= 0 or rivals.any(func(rival: Rival) -> bool: return rival.in_reach(_skater.global_position))


func _spray_back(rival: Rival) -> void:
	# FUN_004CEFE0: a can and 300 points a press
	if cans < 1:
		heard.emit(Sound.TAG_EMPTY)
		return
	cans -= 1
	score += BACK_SCORE
	if view:
		view.fly(BACK_SCORE)
	_skater.cry(0)
	heard.emit(Sound.TAG_SMALL)
	_skater.anim.spray(_skater.spray_motion(rival.back()))
	rival.press()


func start(index: int) -> void:
	var sp: Dictionary = _spots.list[index]
	if Assets.json("gestures").is_empty():
		return
	# FUN_004CEFE0: with no spray can left the spot cannot be started
	if cans < 1:
		heard.emit(Sound.TAG_EMPTY)
		return
	if (sp["data"]["points"] as Array).is_empty():
		# a small spot is sprayed in passing: one can, and it is done Spots.SMALL_TICKS later (FUN_004E3920)
		cans -= 1
		score += SMALL_SCORE
		if view:
			view.fly(SMALL_SCORE)
		_skater.cry(0)
		heard.emit(Sound.TAG_SMALL)
		sp["count"] = Spots.SMALL_TICKS
		sp["by"] = self
		_skater.anim.spray(_skater.spray_motion(sp["first"]))
		var front: Array = sp["data"]["front"]
		Graffiti.used(Graffiti.SMALL)
		sprayed = {"at": sp["first"], "front": Vector3(front[0], front[1], front[2])}
		if _skater.goals:
			_skater.goals.spray(_skater.global_position)
		return
	var st := _skater.pad.stick()
	tag = {"spot": index, "step": int(sp["next"]), "k": 0, "state": 0, "prev_angle": st.x, "prev_mag": st.y,
			"pause": 0, "size": _tag_class(), "chain": 0, "fast": 0}
	_skater.flat = Vector3.ZERO
	_skater.speed = 0.0
	_skater.velocity = Vector3.ZERO
	camera.begin(sp, _skater.global_position)
	_place_at_point()


func _place_at_point() -> void:
	# FUN_004E4440 case 0: the skater stands on the point of the step, turned to the wall
	var sp: Dictionary = _spots.list[tag["spot"]]
	var pts: Array = sp["data"]["points"]
	var step: int = tag["step"]
	_skater.global_position = Vector3(pts[step][0], pts[step][1], pts[step][2])
	_skater.heading = float(sp["face"])
	_skater.rotation.y = _skater.heading
	camera.step(sp)
	tag["state"] = 0
	tag["k"] = 0
	tag["fast"] = 0
	tag["pace"] = 0.0
	tag["paint"] = 0.0
	var start: Array = Assets.json("gestures").get("start", [128])
	_skater.motion_goal = int(start[randi() % start.size()])
	var table: Dictionary = Assets.json("gestures")
	var seq: Dictionary = table["sequences"][tag["size"]][tag["chain"]]
	var asked: Array = (seq["list"] as Array).slice(0, int(seq["count"]))
	if view:
		view.ask(asked, asked.map(func(g: float) -> int: return int(table["gestures"][int(g)][5])))


func _gesture_motion(g: int) -> int:
	# FUN_004E3A30: one of the motions the mask of the gesture allows (the list of the second set is for three
	# entries of the pointer table that are not used here). FUN_004E3AD0: its share of the stroke is painted while it plays
	var table: Dictionary = Assets.json("gestures")
	var mask := int((table.get("masks", []) as Array)[g])
	var bits: Array = []
	for b in 32:
		if (mask >> b) & 1:
			bits.append(b)
	if bits.is_empty():
		return Skater.MOTION_IDLE
	var list: Array = table["motions_a"]
	var motion := int(list[mini(int(bits[randi() % bits.size()]), list.size() - 1)])
	tag["pace"] = float(Paint.FULL / int(table["sequences"][tag["size"]][tag["chain"]]["count"])) / maxi(_skater.anim.frames_of(motion), 1)
	return motion


func _gesture() -> int:
	# FUN_004E4000: 0 nothing yet, 1 going on, 2 the step is done, 3 failed
	var table: Dictionary = Assets.json("gestures")
	var seq: Dictionary = table["sequences"][tag["size"]][tag["chain"]]
	var count: int = seq["count"]
	var gid: int = int(seq["list"][mini(int(tag["k"]), 2)])
	var g: Array = table["gestures"][gid]
	var a: int = g[0]
	var b: int = g[1]
	var c: int = g[2]
	var e: int = g[4]
	var kind: int = g[6]
	var st := _skater.pad.stick()
	var cur: float = st.x
	var mag: float = st.y
	var prev: float = tag["prev_angle"]
	var prev_mag: float = tag["prev_mag"]
	var fail := false
	if kind == 1 and _angle_diff(prev, cur) < 0:
		fail = true
	elif kind == 2 and _angle_diff(prev, cur) > 0:
		fail = true
	if mag <= STICK_DEAD:
		fail = true
	if int(tag["state"]) == 0:
		if int(tag["k"]) == 0 and prev_mag <= STICK_DEAD and mag > STICK_DEAD and _angle_diff(a, cur) > 0 and _angle_diff(b, cur) < 0:
			tag["fast"] = FAST_SCORE
		if kind == 0:
			if mag <= STICK_FLICK or prev_mag > STICK_FLICK:
				return 1
			if _angle_diff(a, cur) <= 0 or _angle_diff(b, cur) >= 0:
				return 1
			_skater.motion_goal = _gesture_motion(gid)
			_gesture_done(count)
			if int(tag["k"]) < count:
				return 1
			return 2
		if _angle_diff(a, prev) <= 0 or _angle_diff(b, prev) >= 0 or mag <= STICK_DEAD:
			return 0
		if kind == 1:
			if _angle_diff(c, prev) > 0 or _angle_diff(c, cur) < 0:
				return 0
		else:
			if _angle_diff(c, prev) < 0 or _angle_diff(c, cur) > 0:
				return 0
		_skater.motion_goal = _gesture_motion(gid)
		tag["state"] = 1
	elif int(tag["state"]) != 1:
		return 1
	if fail:
		return 3
	if kind == 1:
		if _angle_diff(e, prev) <= 0 and _angle_diff(e, cur) >= 0:
			_gesture_done(count)
			tag["state"] = 0
			if count <= int(tag["k"]):
				return 2
	elif kind == 2:
		if _angle_diff(e, prev) >= 0 and _angle_diff(e, cur) <= 0:
			_gesture_done(count)
			tag["state"] = 0
			if count <= int(tag["k"]):
				return 2
	return 1


func _gesture_done(count: int) -> void:
	# FUN_004E3EA0: a cry at every gesture, another one at the last of the spot
	tag["k"] = int(tag["k"]) + 1
	var points: Array = _spots.list[tag["spot"]]["data"]["points"]
	_skater.cry(randi() % 2 if int(tag["k"]) >= count and int(tag["step"]) + 1 >= points.size() else 7 + randi() % 3)


## The skater turns away from the spot (FUN_004E3D30).
func leave(counts := true) -> void:
	var sp: Dictionary = _spots.list[tag["spot"]] if counts and not tag.is_empty() else {}
	tag = {}
	if view:
		view.leave()
	if not sp.is_empty() and int(sp["next"]) >= (sp["data"]["points"] as Array).size():
		_spots.finish(sp)
		Graffiti.used(sp["size"])
		finished.emit()
		if _skater.goals:
			_skater.goals.done(Goals.TAG, _skater.global_position)


func tick() -> void:
	var sp: Dictionary = _spots.list[tag["spot"]]
	_skater.velocity = Vector3.ZERO
	_skater.flat = Vector3.ZERO
	_skater.speed = 0.0
	_skater._held_tick()
	# a hit or somebody holding on ends it
	var hit := _skater.feels()
	if hit or _skater.holders > 0:
		leave()
	if not _skater._struck() and hit:
		_skater.motion_goal = 1            # FUN_004ED990
		_skater._skid_latch = false
	if tag.is_empty():
		return
	if _skater.pad.spray_pressed():
		leave()
		return
	if _skater.pad.jump_pressed():
		leave()
		_skater.start_jump()
		return
	if _skater.anim.ended:
		# FUN_004E3B80: a motion that has ended gives way to one of waiting
		var idle: Array = Assets.json("gestures")["idle"]
		_skater.motion_goal = int(idle[randi() % idle.size()])
	if int(tag["pause"]) > 0:
		# the state after a gesture: the skater stands until the display of the gestures is gone, then goes on at the next point, or at
		# the same one after a miss (FUN_004E3BE0 plays pose 0x85 / 0x84)
		tag["pause"] = int(tag["pause"]) - 1
		if int(tag["pause"]) == 0:
			_next_step(sp)
		return
	if tag["pace"] > 0.0:
		tag["paint"] = float(tag["paint"]) + float(tag["pace"])
		(sp["decal"] as Paint).cover(int(tag["step"]), tag["paint"], Graffiti.picture(sp["size"]))
	var result := _gesture()
	if result == 2 or result == 3:
		cans = maxi(cans - 1, 0)       # FUN_004E3C40 and FUN_004E3BE0 take one can
	if result == 2:
		# FUN_004E3C40: the next point; after the last one the spot is done. FUN_004E5EB0 counts the points of the gestures
		var table: Dictionary = Assets.json("gestures")
		var seq: Dictionary = table["sequences"][tag["size"]][tag["chain"]]
		for i in int(seq["count"]):
			score += int(table["gestures"][int(seq["list"][i])][5])
		score += int(tag["fast"])
		sp["next"] = int(tag["step"]) + 1
		(sp["decal"] as Paint).cover(int(sp["next"]), 0.0, Graffiti.picture(sp["size"]))
		heard.emit(Sound.TAG_DONE if int(sp["next"]) >= (sp["data"]["points"] as Array).size() else Sound.TAG_STEPS[mini(int(tag["chain"]), Sound.TAG_STEPS.size() - 1)])
		if view:
			view.done(int(tag["fast"]))
		tag["pause"] = DONE_TICKS
		tag["chain"] = int(tag["chain"]) + 1
		tag["step"] = int(sp["next"])
	elif result == 3:
		heard.emit(Sound.TAG_MISSED)
		if view:
			view.missed()
		tag["pause"] = MISSED_TICKS
		tag["chain"] = 0
		_skater.motion_goal = 133
	if not tag.is_empty():
		var st := _skater.pad.stick()
		tag["prev_angle"] = st.x
		tag["prev_mag"] = st.y


func _next_step(sp: Dictionary) -> void:
	# FUN_004E4440 case 0: the spot is done, there is no can for the next point, or the skater goes to it
	if int(sp["next"]) >= (sp["data"]["points"] as Array).size():
		leave()
	elif cans < 1:
		heard.emit(Sound.TAG_EMPTY)
		leave()
	else:
		_place_at_point()
