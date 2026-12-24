class_name Arena
extends Node3D
# The last stage (FUN_00450C90, FUN_00450830): a record that turns faster with every tower that falls, the four towers with a spot
# each, the fire that comes up on the side the skater is on, and the figure in the middle with a spot on its back.
signal scene(number: int)
signal beaten

const LAST := "last"
const TOWERS := 4
const FALLS := 4                       # the phase after the four towers: the skater comes onto the record and a scene follows
const WRECKED := 5                     # the record is broken and its top tilts
const SPRAYED := 6
const OVER := 7
const SCENES := {FALLS: 0x5A, SPRAYED: 0x67}
const PACES := [0.5, 1.0, 1.5, 2.0, 2.0, 2.0, 0.0, 0.0]     # 0x854058: the frames of the record a tick
const TILTS := "part63"                # the part of the record the wreck stands on
const HOLDER := "part01"               # the part of a tower its spot is on
const FALL_DELAY := 91                 # the ticks from the last stroke to the fall
const FIGURE_AT := Vector3(0.0, 14.39, 0.0)
const DANCERS := [["part04", 0], ["part07", 1]]             # the parts of the stand they are on, and the motion of each
const DANCER_AT := Vector3(0.0, -0.2, 0.0)
const SIDES: Array[Vector3] = [Vector3(0, 0, -700), Vector3(-700, 0, 0), Vector3(0, 0, 700), Vector3(700, 0, 0)]
const SIDE := 350.0
const NO_SIDE := 4
const AFTER_WRECK := [Vector3(3.02, -1.55, 242.097), 0x8000]
const DROPPED := -100.0
const RETURNS := Vector3(40, 200, 40)
const FADES := 0.04
# the fire: where it waits and which way it looks, where it comes up at each side, the ticks it roars and blows at, and two points of its mouth
const WAITS := [[Vector3(-194, 93, -396), 0x127E], [Vector3(220, 93, 417), 0x93EA]]
const RISES := [[Vector3(0, -4.79, -925.19), 0], [Vector3(-959.28, -4.7, -12.01), 0x4000], [Vector3(0, -4.79, 918.37), 0x8000], [Vector3(965.36, -4.79, -12.01), 0xC000]]
const ROARS := 170
const BLOWS := 297
const MOUTH := "part03"
const MOUTH_POINTS := [Vector3(0.0, -7.5515, 17.9293), Vector3(0.0, -17.5515, 36.9)]
const BLOWS_FOR := 133
const ROAR := 0x180001
enum {STANDS, WAITING, LEAVES, COMES, BURNS, STOPS}
# the taunts: how likely the first of two is in each phase
const TAUNTS := [[0.7, 0x170001, 0x170000], [0.3, 0x170001, 0x170000], [0.5, 0x170001, 0x170003], [0.7, 0x170003, 0x170005], [0.3, 0x170003, 0x170005]]
const TAUNT_FROM := 210
const TAUNT_LESS := 21
const HUM := Sound.STAGE_SEQ << 16 | 0xD
const CRASH := Sound.STAGE_SEQ << 16 | 0xE
const HUMS := {1: Vector3(-450, 0, 0), 3: Vector3(450, 0, 0)}
const DANCES := 2                      # the motion of the figure the others lead back to
const STUMBLES := 3
const RARE := 0.1
const LIES := 4
const MIXES := 0.2


class Place:
	var at := Vector3.ZERO


# a tree of solids that moves (tools/arena.py)
class Solid:
	var root: Node3D
	var nodes: Array[Node3D] = []
	var shapes: Array[CollisionShape3D] = []
	var movers := {}                   # node -> {was, now}
	var rails: Array = []              # [body, its own corners]
	var tracks: Array = []             # per motion [node, path, values]

	func _init(made: Dictionary, what: String, parent: Node3D) -> void:
		root = Assets.model(made["file"])
		parent.add_child(root)
		for n in made["shapes"].size():
			var node: Node3D = root.find_child("hull_%d" % n, true, false)
			nodes.append(node)
			var stood := StageProps.stand(node, StageProps.solids_of(made["shapes"][n]), what)
			movers[node] = {"was": node.global_transform, "now": node.global_transform}
			for shape: CollisionShape3D in stood:
				var body := shape.get_parent()
				body.set_meta("mover", movers[node])
				if int(body.get_meta("mask")) in [4, 0x10]:
					rails.append([body, (shape.shape as ConcavePolygonShape3D).get_faces()])
			shapes.append_array(stood)
		var player := Assets.player_of(root)
		for k in made["frames"].size():
			tracks.append(_read(player.get_animation("m%03d" % k), int(made["frames"][k])))
		if player:
			player.queue_free()
		settle()

	func _read(clip: Animation, frames: int) -> Array:
		var out := []
		for t in clip.get_track_count():
			var node := root.get_node(NodePath(str(clip.track_get_path(t)).get_slice(":", 0))) as Node3D
			var kind := clip.track_get_type(t)
			var values := range(frames if clip.track_get_key_count(t) > 2 else 1).map(func(f: int) -> Variant:
				var when := float(f) / Skater.TICK
				return clip.position_track_interpolate(t, when) if kind == Animation.TYPE_POSITION_3D else clip.rotation_track_interpolate(t, when) if kind == Animation.TYPE_ROTATION_3D else clip.scale_track_interpolate(t, when))
			out.append([node, {Animation.TYPE_POSITION_3D: "position", Animation.TYPE_ROTATION_3D: "quaternion", Animation.TYPE_SCALE_3D: "scale"}[kind], values])
		return out

	func pose(motion: int, frame: int) -> void:
		for track: Array in tracks[motion]:
			var values: Array = track[2]
			track[0].set(track[1], values[mini(frame, values.size() - 1)])

	func settle() -> void:
		for node: Node3D in movers:
			movers[node]["was"] = movers[node]["now"]
			movers[node]["now"] = node.global_transform
		for rail: Array in rails:
			rail[0].set_meta("faces", (rail[0] as Node3D).global_transform * (rail[1] as PackedVector3Array))

	func solid(on: bool) -> void:
		for shape in shapes:
			shape.disabled = not on


var phase := 0
var fade := 0.0                        # how black the picture is while who fell is brought back
var _due := false                      # 0x95D2BC
var _made: Dictionary
var _skater: Skater
var _police: Police
var _spots: Spots
var _parts := {}                       # name -> {node, figure}
var _solids := {}
var _towers: Array[Dictionary] = []
var _spin := 0.0
var _sky := 0
var _stand := 0
var _dance := [0, 0]
var _flames := STANDS
var _flame_frame := 0
var _flame_side := NO_SIDE
var _flame_place := 0
var _fires: Array[Stream] = []
var _roar := Place.new()
var _taunter := Place.new()
var _taunt := 210
var _motion := 0
var _frame := 0.0
var _mix := 1.0
var _from := {}
var _back := {}
var _turning := 0
var _boards := {}                      # model -> [materials, pictures]
var _bringing := 0


func setup(skater: Skater, police: Police, spots: Spots) -> void:
	_made = Assets.json("arena")
	_skater = skater
	_police = police
	_spots = spots
	for kind in [0x17, 0x18, Sound.STAGE_SEQ]:
		_police.voices.brought[kind] = true
	for name: String in _made["models"]:
		if not name.begins_with("chaser"):
			_parts[name] = _bring(name)
	_parts["dancer1"] = _bring("dancer")
	_parts["dancer_glow1"] = _bring("dancer_glow")
	for name: String in ["wreck", "wreck_top", "broken"]:
		_parts[name]["node"].visible = false
	for name in ["record", "record_broken", "stand", "wreck"]:
		_solids[name] = Solid.new(_made["solids"][name], name, self)
	for name in ["record_broken", "wreck"]:
		_solids[name].solid(false)
	for n in TOWERS:
		var name := "tower%d" % n
		var spot := _spots.carry(_made["spots"][n], null)
		_towers.append({"part": _parts[name], "solid": Solid.new(_made["solids"][name], name, self), "spot": spot, "count": 0, "frame": 0, "held": 0, "falls": -1, "at": Place.new(), "hum": Place.new()})
		_spots.add_child(spot["decal"])
		_towers[n]["hum"].at = HUMS.get(n, Vector3.ZERO)
	for name in ["stand_top", "wreck_top"]:
		_boards[name] = _pictures_of(_parts[name]["node"])
	tick(false)


func _bring(name: String) -> Dictionary:
	var made: Dictionary = _made["models"][name]
	var node := Assets.model(made["file"])
	add_child(node)
	return {"node": node, "figure": Figure.of(node, made["file"], made["frames"])}


func _pictures_of(node: Node) -> Array:
	# the surfaces by the place of their picture in the list
	var out := []
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as BaseMaterial3D
			if material and material.resource_name.begins_with("slot_"):
				out.append([material, int(material.resource_name.substr(5)), material.albedo_texture])
	return out


func side() -> int:
	for i in SIDES.size():
		if Vector2(SIDES[i].x - _skater.global_position.x, SIDES[i].z - _skater.global_position.z).length() < SIDE:
			return i
	return NO_SIDE


## One tick. In a scene the solids rest, and what the scene shows by itself is hidden.
func tick(in_scene: bool) -> void:
	_turn_record(in_scene)
	for n in TOWERS:
		_move_tower(n, in_scene)
	_move_figure(in_scene)
	if phase < WRECKED and not _due:
		_burn(in_scene)
	_sky = (_sky + 1) % int(_made["models"]["surroundings"]["frames"][0])
	_show("surroundings", 0, _sky)
	if not in_scene:
		_bring_back()


## A scene that was asked for is over.
func resume() -> void:
	# FUN_00450830
	if phase == FALLS:
		_skater.place(AFTER_WRECK[0], Skater.facing(AFTER_WRECK[1]))
		phase = WRECKED
		_due = false
	elif phase == SPRAYED:
		phase = OVER
		beaten.emit()


func _show(name: String, motion: int, frame: float) -> void:
	var figure: Figure = _parts[name]["figure"]
	figure.show(figure.pose(motion, frame))


func _part(name: String, part: String) -> Transform3D:
	var bones: Skeleton3D = _parts[name]["figure"].skeleton()
	for i in bones.get_bone_count():
		if bones.get_bone_name(i).ends_with(part):
			return bones.global_transform * bones.get_bone_global_pose(i)
	return bones.global_transform


func _turn_record(in_scene: bool) -> void:
	# FUN_00451140
	var last := float(_made["models"]["record"]["frames"][0])
	_spin = fmod(_spin + PACES[phase], last)
	_show("record", 0, _spin)
	var broken := phase >= WRECKED
	_parts["broken"]["node"].visible = broken
	if broken:
		_parts["broken"]["node"].global_transform = _part("record", TILTS)
	_solids["record"].solid(not in_scene and not broken)
	_solids["record_broken"].solid(not in_scene and broken)
	if in_scene:
		return
	var solid: Solid = _solids["record_broken" if broken else "record"]
	solid.pose(0, int(_spin))
	solid.settle()
	if phase == FALLS and not _due and _on_record():
		_due = true
		for fire in _fires:
			fire.queue_free()
		_fires.clear()
		_parts["flames"]["node"].visible = false
		_parts["flames_glow"]["node"].visible = false
		scene.emit(SCENES[FALLS])


func _on_record() -> bool:
	if _skater.mode != Skater.MODE_GROUND:
		return false
	var at := _skater.global_position
	var hit := _skater.probe.ground(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0)
	return not hit.is_empty() and (hit["collider"] as Node).get_meta("what", "") == "record"


func _move_tower(n: int, in_scene: bool) -> void:
	# FUN_00452F60
	var tower := _towers[n]
	if tower.is_empty():
		return
	var name := "tower%d" % n
	var frames: Array = _made["models"][name]["frames"]
	var solid: Solid = tower["solid"]
	var figure: Figure = tower["part"]["figure"]
	var spot: Dictionary = tower["spot"]
	var voices := _police.voices
	if HUMS.has(n) and int(tower["falls"]) < 259:
		voices.say(tower["hum"], HUM)
	elif HUMS.has(n):
		voices.hush(tower["hum"])
	if int(tower["falls"]) < 0:
		tower["frame"] = (int(tower["frame"]) + 1) % int(frames[0])
		figure.show(figure.pose(0, float(tower["frame"])))
		solid.pose(0, int(tower["frame"]))
	else:
		tower["frame"] = (int(tower["frame"]) + 1) % int(frames[0])
		tower["falls"] = int(tower["falls"]) + 1
		if int(tower["falls"]) >= int(frames[1]) or phase >= WRECKED:
			_take_away(n)
			return
		figure.show(_over(figure, name, float(tower["frame"]), float(tower["falls"])))
		solid.pose(0, int(tower["frame"]))
		solid.pose(1, int(tower["falls"]))
	solid.solid(not in_scene)
	solid.settle()
	var frame := _part(name, HOLDER)
	_spots.move(spot, frame, not in_scene)
	tower["at"].at = spot["first"]
	(spot["decal"] as Node3D).global_transform = frame
	spot["node"].visible = not in_scene
	(spot["decal"] as Node3D).visible = not in_scene and (spot["tagged"] or (spot["decal"] as Paint).material_override != null)
	if in_scene or not spot["tagged"] or int(tower["falls"]) >= 0:
		return
	tower["count"] = int(tower["count"]) + 1
	if int(tower["count"]) >= FALL_DELAY:
		tower["falls"] = 0
		phase += 1
		voices.say(tower["at"], CRASH)


func _over(figure: Figure, name: String, held: float, falls: float) -> Dictionary:
	# FUN_004884A0: the second motion where it has something to say, the first one goes on in the rest
	var moved: Array = _made["models"][name]["moved"]
	var first := figure.pose(0, held)
	var out := figure.pose(1, falls).duplicate(true)
	for channel in 3:
		for part in moved[0][channel]:
			if not part in moved[1][channel]:
				var key: String = ["pos", "rot", "scl"][channel]
				out[key][int(part)] = first[key][int(part)]
	return out


func _take_away(n: int) -> void:
	var tower := _towers[n]
	_police.voices.hush(tower["hum"])
	_spots.drop(tower["spot"])
	if is_instance_valid(tower["spot"]["decal"]):
		tower["spot"]["decal"].queue_free()
	tower["part"]["node"].queue_free()
	tower["solid"].root.queue_free()
	_towers[n] = {}


func _move_figure(in_scene: bool) -> void:
	# FUN_00452D80
	var wrecked := phase >= WRECKED
	var node: Node3D = _parts["figure"]["node"]
	node.visible = not in_scene or not wrecked and phase > 0
	_parts["wreck"]["node"].visible = wrecked
	_parts["wreck_top"]["node"].visible = wrecked
	for name: String in ["stand", "stand_top", "dancer", "dancer_glow", "dancer1", "dancer_glow1"]:
		_parts[name]["node"].visible = not wrecked
	_solids["stand"].solid(not in_scene and not wrecked)
	_solids["wreck"].solid(not in_scene and wrecked)
	_turning += 1
	if wrecked:
		# FUN_00452C30
		if _turning > 30:
			_cycle("wreck_top", 2)
		_motion = LIES
		var frame := _part("record", TILTS)
		_parts["wreck"]["node"].global_transform = frame
		_parts["wreck_top"]["node"].global_transform = frame
		node.global_transform = frame * Transform3D(Basis.IDENTITY, FIGURE_AT)
		if not in_scene:
			_solids["wreck"].root.global_transform = frame
			_solids["wreck"].settle()
			if _back.is_empty():
				_back = _spots.carry(_made["spots"][TOWERS], _parts["figure"]["figure"].skeleton())
			_spots.move(_back, frame, true)
			if phase == WRECKED and _back["tagged"]:
				phase = SPRAYED
				scene.emit(SCENES[SPRAYED])
	else:
		# FUN_00452A90
		if _turning > 10:
			_cycle("stand_top", 16)
		_stand = (_stand + 1) % int(_made["models"]["stand"]["frames"][0]) if not in_scene or phase < 1 else 0
		_show("stand", 0, _stand)
		node.position = FIGURE_AT
		if not in_scene:
			_solids["stand"].pose(0, _stand)
			_solids["stand"].settle()
		for i in DANCERS.size():
			_dance[i] = (_dance[i] + 1) % int(_made["models"]["dancer"]["frames"][i])
			var frame := _part("stand", DANCERS[i][0]) * Transform3D(Basis.IDENTITY, DANCER_AT)
			for name: String in ["dancer", "dancer_glow"]:
				var one: String = name + ("" if i == 0 else "1")
				_parts[one]["node"].global_transform = frame
				_show(one, int(DANCERS[i][1]), _dance[i])
	if not in_scene:
		_say(node.global_position)
	_act()


func _act() -> void:
	# FUN_004521D0: what comes next starts from the pose of the last
	var figure: Figure = _parts["figure"]["figure"]
	var frames: Array = _made["models"]["figure"]["frames"]
	if _frame < 0.0 or int(_from.get("motion", _motion)) != _motion:
		_from = {"motion": _motion, "pose": figure.shown}
		_frame = 0.0
		_mix = 0.0
	_from["motion"] = _motion
	if _mix < 1.0:
		_mix += MIXES
		figure.show(figure.mix(_from.get("pose", {}), figure.pose(_motion, _frame), minf(_mix, 1.0)))
		return
	figure.show(figure.pose(_motion, _frame))
	_frame += 1.0
	if _frame <= float(frames[_motion]) - 1.0:
		return
	_frame = float(frames[_motion]) - 1.0
	if _motion in [DANCES, LIES]:
		if _motion == DANCES and randf() < RARE:
			_motion = STUMBLES
		else:
			_frame = 0.0
	else:
		_motion = DANCES


func _cycle(name: String, count: int) -> void:
	# FUN_004523D0: every picture moves on by one place
	_turning = 0
	var pictures := {}
	for one: Array in _boards[name]:
		pictures[int(one[1])] = (one[0] as BaseMaterial3D).albedo_texture
	for one: Array in _boards[name]:
		var next := (int(one[1]) + 1) % count
		if int(one[1]) < count and pictures.has(next):
			(one[0] as BaseMaterial3D).albedo_texture = pictures[next]


func _say(at: Vector3) -> void:
	# FUN_004528D0
	_taunter.at = at
	if _police.voices.speaks(_taunter):
		return
	_taunt -= 1
	if _taunt >= 0:
		return
	_taunt = TAUNT_FROM - TAUNT_LESS * phase
	var row: Array = TAUNTS[mini(phase, TAUNTS.size() - 1)]
	_police.voices.say(_taunter, row[1] if randf() < float(row[0]) else row[2])


func _burn(in_scene: bool) -> void:
	# FUN_004536B0
	var frames: Array = _made["models"]["flames"]["frames"]
	var here := NO_SIDE if in_scene else side()
	var burns := _flames in [BURNS, STOPS]
	_flame_frame += 1
	match _flames:
		STANDS:
			_flame_frame = 0
			_flames = WAITING
		WAITING:
			if here != NO_SIDE:
				_flames = LEAVES
				_flame_side = here
			if _flame_frame >= int(frames[0]):
				_flame_frame = 0
				_flame_place = 1 - _flame_place
		LEAVES:
			if _flame_frame >= int(frames[0]):
				_flame_frame = 0
				_flames = BURNS
				burns = true
		BURNS, STOPS:
			_flames = STOPS if here == NO_SIDE else _flames
			if _flame_frame >= int(frames[1]):
				_flame_frame = 0
				_flames = STANDS if _flames == STOPS else _flames
				burns = _flames != STANDS
	var place: Array = RISES[_flame_side] if burns else WAITS[_flame_place]
	for name: String in ["flames", "flames_glow"]:
		var node: Node3D = _parts[name]["node"]
		node.global_transform = Transform3D(Basis(Vector3.UP, float(place[1]) / 65536.0 * TAU), place[0])
		_show(name, 1 if burns else 0, _flame_frame)
	_roar.at = place[0]
	if burns and _flame_frame == ROARS:
		_police.voices.say(_roar, ROAR, 0, true)
	if burns and _flame_frame == BLOWS:
		var fire := Stream.new()
		add_child(fire)
		var chasers := range(8).map(func(n: int) -> String: return _made["models"]["chaser%d" % n]["file"])
		fire.setup(_police, {"grows": 0.6, "puffs": chasers, "pictures": _made["smoke"]}, BLOWS_FOR)
		fire.in_arena()
		_fires.append(fire)
	var mouth := _part("flames", MOUTH)
	var balls := _skater.anim.balls(_police._hull).map(func(ball: Array) -> Dictionary: return {"now": ball[0], "radius": ball[1]}) if not _fires.is_empty() else []
	for fire: Stream in _fires.duplicate():
		fire.tick(mouth * MOUTH_POINTS[0], mouth * MOUTH_POINTS[1], balls)
		if fire.touches():
			_skater.shocked = true
		if fire.state == Stream.GONE:
			_fires.erase(fire)
			fire.queue_free()


func _bring_back() -> void:
	# the fade of FUN_00450830
	if _bringing == 0 and _skater.global_position.y < DROPPED:
		_bringing = 1
	if _bringing == 1:
		fade = minf(fade + FADES, 1.0)
		if fade >= 1.0:
			_skater.place(RETURNS, _skater.heading)
			_bringing = 2
	elif _bringing == 2:
		fade = maxf(fade - FADES, 0.0)
		_bringing = 0 if fade <= 0.0 else 2
