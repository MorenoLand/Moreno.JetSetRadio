class_name Crowd
extends Node3D
# The people of a stage (FUN_00535520): an event of the mission puts a crowd in a block, and it is there while the block is switched on.
# They walk around their places or stand, step around the skater, leap aside when he comes fast (FUN_00534EB0) and fall over; the
# two kinds of birds (FUN_00535330) take off instead. Whoever the camera does not see waits, and one it loses in a leap starts over.
const TURNS := 0x71C                   # of a turn towards the next place a tick
const STEPS := 0x1000                  # and around the skater,
const NEAR := 12.0                     # when he is this near
const REACHED := 10.0
const BEHIND := 8.0                    # how far behind the eye the middle of one is still seen
const MIDDLE := 8.5
const AHEAD := 15.0                    # ticks of his way within which they leap
const CONE := 0.866
const FASTER := 1.1
const LEAPS := 0.925926                # at least so far a tick
const NEXT_TO := 0.966                 # those behind one that leaps leap with it
const MOST := 10                       # that many can be the first of others
const LEAP_TICKS := 16
const FALLS := 0.25
const FALLS_MOST := 2.5
const FEET := 3.0
const BELOW := 1.0
const MASK := 99
const RISES := 0.462963
const FLIES := 1.85185
const BIRDS := [43, 44]
const LEFT := {45: 6, 46: 8}           # the leaps of two kinds that have their own, and how those lie
const RIGHT := {45: 5, 46: 7}
const LIES := {45: 23, 46: 24}
const BIRD_LEAP := 4
const FALLEN := 2                      # leaps: how one falls over and lies
const DOWN := 3
const COOS := 44                       # a bird that stands and is heard now and then
const COO := -4
const COOS_EVERY := 600
const HEARD_TO := 100.0                # ahead of the eye
const SOLID := 20.0                    # ahead of the eye: clearer when nearer, and with a flat shape for a shadow when farther
const LENS := 75.0                     # degrees; narrower ones bring these limits farther out
const BOARD := "models/enemies/board.glb"
const BOARD_CLEAR := 0.5
const POSED := 120.0                   # farther away the pose is set every fourth tick only: it cannot be seen
enum {PLACED, STARTS, WALKS, STANDS, STILL, STARTLED, LEAPS_ASIDE, FALLS_OVER, LIES_THERE}

var probe: WorldProbe
var light: StageLight
var pair: Array = []                   # the two who both have to be shoved in one mission
var _shoved: Array[int] = []
var counts := false                    # not in the demonstrations
var voices: EnemyVoices: set = _speak
var _cries: Array                      # what each kind says when it is startled,
var _talks: Array                      # and somebody who stands with a motion: [what, every so many ticks]
var _templates: Dictionary
var _board: Mesh
var _lists: Array
var _walks: Array
var _speeds: Array
var _reacts: Array
var _named := {}                       # block -> its crowd
var _live := {}                        # block -> the people that are there
var _first: Array = []
var _clock := 0


class Person:
	var node: Node3D
	var figure: Skeleton3D
	var meshes: Array = []
	var board: MeshInstance3D          # not for the birds
	var clear := 0.0
	var bones: Array = []              # in the order the motion keys them: the root first, then its parts
	var kind := 0
	var walk := 0
	var falls := false                 # byte 2 of the record
	var way: Array = []
	var angles: Array
	var state := PLACED
	var at: Vector3                    # +0x6C: where it is shown
	var next: Vector3                  # +0x78
	var pitch := 0
	var turn := 0
	var shown := 0                     # +0xAC: the turn it is shown in
	var speed := 0.0
	var fall := 0.0
	var goal := 1
	var motion: Dictionary
	var frame := 0
	var heads: Vector3                 # +0xC0
	var hidden := false
	var ahead := 0.0                   # +0xB8: how far ahead of the eye its middle is
	var quiet := randi() % 0x100       # +0xF8
	var ray: Array = []


func setup(templates: Dictionary, lists: Array) -> void:
	_templates = templates
	_lists = lists
	if _board == null:
		var model := Assets.model(BOARD)
		if model:
			_board = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
			model.free()
	var file: Dictionary = Assets.json("people")
	_walks = file.get("motions", [])
	_speeds = file.get("speeds", [])
	_reacts = Assets.json("crowds").get("reacts", [])
	_cries = Assets.json("crowds").get("cries", [])
	_talks = Assets.json("crowds").get("talks", [])


## A crowd comes to a block, another one than the one there (event 6, FUN_00439B70).
func put(block: int, list: int) -> void:
	if _named.get(block, -1) != list:
		drop(block)
		_named[block] = list


func drop(block: int) -> void:
	_named.erase(block)
	_leave(block)


func _leave(block: int) -> void:
	for person: Person in _live.get(block, []):
		_first.erase(person)
		person.node.queue_free()
	_live.erase(block)


func clear() -> void:
	for block in _named.keys():
		drop(block)


func count() -> int:
	return _live.values().reduce(func(sum: int, crowd: Array) -> int: return sum + crowd.size(), 0)


func tick(on: Array, player: Skater, camera: Camera3D) -> void:
	_clock += 1
	var solid := SOLID * LENS / rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov) * 0.5) * 4.0 / 3.0))
	for block in _live.keys():
		if not on.has(block):
			_leave(block)
	for block in _named:
		if on.has(block) and not _live.has(block):
			_live[block] = _lists[_named[block]].map(_make).filter(func(p: Person) -> bool: return p != null)
	for block in _live:
		for person: Person in _live[block]:
			_step(person, player)
			_talk(person)
			person.node.transform = Transform3D(Basis(Vector3.UP, Skater.bams_rad(person.shown)), person.at)
			person.ahead = (person.at + Vector3.UP * MIDDLE - camera.global_position).dot(-camera.global_basis.z)
			person.hidden = person.ahead < -BEHIND
			_draw(person, solid)
			if not person.hidden and (_clock % 4 == 0 or person.at.distance_squared_to(player.global_position) < POSED * POSED):
				_pose(person)


func _make(record: Array) -> Person:
	var template: Skeleton3D = _templates.get(int(record[0]))
	if template == null or int(record[1]) >= _walks.size() or record[6].is_empty():
		return null
	var person := Person.new()
	person.node = Node3D.new()
	person.figure = template.duplicate()
	person.figure.visible = true
	person.node.add_child(person.figure)
	add_child(person.node)
	person.bones = range(person.figure.get_bone_count()).map(func(i: int) -> int: return person.figure.find_bone("people_%d_%d" % [int(record[0]), i]))
	person.kind = int(record[0])
	person.meshes = person.figure.find_children("*", "MeshInstance3D", true, false)
	if not person.kind in BIRDS and _board:
		person.board = MeshInstance3D.new()
		person.board.mesh = _board
		person.node.add_child(person.board)
		Fade.one(person.board, BOARD_CLEAR)
	person.walk = int(record[1])
	person.falls = int(record[2]) != 0
	person.angles = record.slice(3, 6)
	person.way = record[6].map(func(p: Array) -> Vector3: return Vector3(p[0], p[1], p[2]))
	_place(person)
	return person


func _draw(person: Person, solid: float) -> void:
	# FUN_00534420, and FUN_005346D0 for the birds
	person.node.visible = not person.hidden
	if person.board:
		person.board.visible = person.ahead > solid
		if light:
			person.board.rotation.y = atan2(light.way.x, light.way.z) - person.node.rotation.y
	var clear := 0.0 if person.ahead > solid else minf(sqrt(1.0 - person.ahead / solid), 1.0)
	if clear != person.clear:
		person.clear = clear
		for mesh: MeshInstance3D in person.meshes:
			mesh.visible = clear < 1.0
			Fade.one(mesh, clear)


func _place(person: Person) -> void:
	# FUN_005338E0
	person.at = person.way[0]
	person.next = person.at
	person.pitch = int(person.angles[0])
	person.turn = int(person.angles[1])
	person.speed = float(_speeds[person.walk])
	person.goal = 1
	person.motion = _walks[person.walk]
	person.frame = int(randf() * (int(person.motion["frames"]) - 0.5))
	person.ray = []
	person.state = STARTS


func _step(person: Person, player: Skater) -> void:
	# FUN_005350F0, and FUN_00535330 for the birds
	var bird := person.kind in BIRDS
	if not person.hidden and person.state != PLACED and person.state != STARTS:
		if not bird:
			if person.state > STARTLED:
				_fall(person)
			if person.state != LEAPS_ASIDE:
				person.shown = person.turn
		if person.state != LEAPS_ASIDE:
			var pushed := _comes_at(person, player)
			if pushed and person.state > STARTS and counts:
				Achievements.add("shoved", Achievements.HUNDRED, Achievements.MENACE)
			if pushed and person.state > STARTS and person.kind in pair and not person.kind in _shoved:
				_shoved.append(person.kind)
				if _shoved.size() == pair.size():
					Achievements.give(Achievements.BULLY)
			if pushed or _follows(person):
				person.state = STARTLED
	match person.state:
		PLACED:
			_place(person)
		STARTS:
			person.state = STANDS if person.way.size() == 1 else WALKS
			person.speed = 0.0 if person.way.size() == 1 else person.speed
		WALKS:
			if not person.hidden:
				person.at = person.next
				_walk(person, player)
				_play(person)
		STANDS:
			_play(person)
		STARTLED:
			person.frame = 0
			person.state = LEAPS_ASIDE
			_say(person, int(_cries[person.kind]))
			if bird:
				# FUN_00533A60
				person.speed = FLIES
				person.heads = _ahead(person)
				return
			if _first.size() < MOST:
				_first.append(person)
			_look_below(person)
		LEAPS_ASIDE:
			if person.hidden:
				_first.erase(person)
				person.state = PLACED
			elif bird:
				# FUN_00534DD0
				person.fall = minf(person.fall + RISES, FLIES)
				person.at += Vector3(person.heads.x * person.speed, person.fall, person.heads.z * person.speed)
				_play(person)
			else:
				_leap(person)
		FALLS_OVER:
			if person.hidden:
				person.state = PLACED
			else:
				person.frame += 1
				if person.frame >= int(person.motion["frames"]):
					person.motion = _reacts[DOWN]
					person.frame = 0
					person.state = LIES_THERE
		LIES_THERE:
			if person.hidden:
				person.state = PLACED
			else:
				_play(person)


func _speak(with: EnemyVoices) -> void:
	voices = with
	if voices:
		voices.brought.merge({Sound.STAGE: true, Sound.STAGE_SEQ: true})


func _say(person: Person, what: int) -> void:
	# FUN_0050A9F0: below 0 one of the sequences of the stage, or else a voice of its bank
	if voices:
		voices.say(person, Sound.STAGE_SEQ << 16 | -what if what < 0 else Sound.STAGE << 16 | what)


func _talk(person: Person) -> void:
	# FUN_00534270, and FUN_00535330 for the bird, which waits out of sight as well
	var heard := person.ahead > 0.0 and person.ahead < HEARD_TO
	if person.kind in BIRDS:
		if person.kind != COOS or person.state != STANDS or voices and voices.speaks(person):
			return
		person.quiet += 1
		if person.quiet > COOS_EVERY + 1 and heard:
			person.quiet = 0
			_say(person, COO)
		return
	var said: Array = _talks[person.walk]
	if int(said[0]) == 0 or not heard or not person.state in [WALKS, STANDS, STILL]:
		return
	person.quiet += 1
	if person.quiet > int(said[1]):
		person.quiet = 0
		_say(person, int(said[0]))


func _play(person: Person) -> void:
	person.frame = (person.frame + 1) % int(person.motion["frames"])


func _walk(person: Person, player: Skater) -> void:
	# FUN_00534060 and FUN_00533EC0
	var to: Vector3 = person.way[person.goal] - person.at
	if absf(to.x) >= 0.1 or absf(to.z) >= 0.1:
		person.pitch = Skater.rotate_bams(person.pitch, Skater.angle_bams(atan2(to.y, Vector2(to.x, to.z).length())), TURNS)
		person.turn = Skater.rotate_bams(person.turn, Officer.bearing(to), TURNS)
	to.y = 0.0
	if person.at.distance_to(player.global_position) < NEAR:
		var his := player.global_position - person.at
		his.y = 0.0
		if his.dot(to) > 0.0:
			person.turn += -STEPS if to.cross(his).y >= 0.0 else STEPS
	if to.length_squared() <= REACHED * REACHED:
		person.goal = (person.goal + 1) % person.way.size()
	person.next += _ahead(person) * person.speed


func _ahead(person: Person) -> Vector3:
	return Basis(Vector3.UP, Skater.bams_rad(person.turn)) * Basis(Vector3.RIGHT, -Skater.bams_rad(person.pitch)) * Vector3.BACK


func _comes_at(person: Person, player: Skater) -> bool:
	# FUN_00534EB0
	var pace := player.speed / Skater.TICK
	if pace == 0.0 and player.vy == 0.0:
		return false
	var from := person.at - player.global_position
	if from.length() > NEAR and (from.length() > pace * AHEAD or from.normalized().dot(player.flat.normalized()) < CONE):
		return false
	_turn_aside(person, Officer.bearing(Vector3(sin(player.heading), 0.0, cos(player.heading))))
	person.speed = maxf(pace * FASTER, LEAPS)
	return true


func _follows(person: Person) -> bool:
	# FUN_00535010: on the way it leapt last itself
	for first: Person in _first:
		var from := person.at - first.at
		if from.length() < NEAR and person.heads.dot(from.normalized()) > NEXT_TO:
			_turn_aside(person, first.turn)
			person.speed = first.speed
			return true
	return false


func _turn_aside(person: Person, angle: int) -> void:
	# FUN_00534110
	person.shown = angle
	if person.kind in BIRDS:
		person.motion = _reacts[BIRD_LEAP]
		return
	var left := randf() < 0.5
	person.turn = angle + (-0x4000 if left else 0x4000)
	person.motion = _reacts[(LEFT if left else RIGHT).get(person.kind, 0 if left else 1)]


func _leap(person: Person) -> void:
	# FUN_00534B50
	person.heads = _ahead(person)
	person.frame += 1
	person.next += Vector3(person.heads.x * person.speed, person.fall, person.heads.z * person.speed)
	if person.frame >= LEAP_TICKS:
		_first.erase(person)
		person.speed = 0.0
		person.turn = person.shown
		person.frame = 0
		person.state = LIES_THERE
		if LIES.has(person.kind):
			person.motion = _walks[LIES[person.kind]]
		else:
			person.motion = _reacts[FALLEN if person.falls else DOWN]
			person.state = FALLS_OVER if person.falls else LIES_THERE
	_look_below(person)


func _look_below(person: Person) -> void:
	# FUN_00533DE0: what it meets is read a tick later
	person.ray = [person.at + Vector3.UP * FEET, person.next + Vector3.DOWN * BELOW] if (person.speed != 0.0 or person.fall != 0.0) and not person.hidden else []


func _fall(person: Person) -> void:
	# FUN_00533AF0: along the ground, or off a wall and on
	if person.speed == 0.0 and person.fall == 0.0:
		return
	var hit := probe.ground(person.ray[0], person.ray[1], MASK) if not person.ray.is_empty() else {}
	person.ray = []
	if not hit.is_empty() and Officer.WALLS.has(probe.type_of(hit)):
		var normal: Vector3 = hit["normal"]
		person.next = hit["position"] + Vector3(normal.x, 0.0, normal.z) * FEET
		var along := Officer.bearing(normal)
		person.turn = along + (-0x4000 if Skater.wrap_bams(Officer.bearing(_ahead(person)) - along) < 0 else 0x4000)
		hit = probe.ground(person.at + Vector3.UP * FEET, person.next + Vector3.DOWN * BELOW, MASK & ~WorldProbe.LAYER_WALL)
	if not hit.is_empty() and not Officer.WALLS.has(probe.type_of(hit)):
		person.next = hit["position"]
		person.fall = person.next.y - person.at.y
	else:
		person.fall = maxf(minf(person.fall, 0.0) - FALLS, -FALLS_MOST)
	person.pitch = 0
	person.at = person.next


func _pose(person: Person) -> void:
	var parts: Array = person.motion["nodes"]
	for k in mini(person.bones.size(), parts.size()):
		var part: Dictionary = parts[k]
		var bone: int = person.bones[k]
		# a keyed channel replaces the value of the object; the rest pose stays where the motion has no keys
		var a: Variant = part.get("ang")
		if a != null and person.frame < a.size():
			person.figure.set_bone_pose_rotation(bone, Quaternion(Basis.from_euler(Vector3(a[person.frame][0], a[person.frame][1], a[person.frame][2]) / 65536.0 * TAU, EULER_ORDER_ZYX)))
		var p: Variant = part.get("pos")
		if p != null and person.frame < p.size():
			person.figure.set_bone_pose_position(bone, Vector3(p[person.frame][0], p[person.frame][1], p[person.frame][2]))
		var s: Variant = part.get("scl")
		if s != null and person.frame < s.size():
			person.figure.set_bone_pose_scale(bone, Vector3(s[person.frame][0], s[person.frame][1], s[person.frame][2]))
