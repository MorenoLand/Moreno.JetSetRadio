extends SceneTree
# The crowds of a mission: they are there with their blocks, those with a way walk it, and whoever the skater comes at leaps aside, falls,
# lies and starts over when the camera has lost him.
const TICKS := 600

var _failed := 0
var _stage: Node


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL ", what, ": ", got, " instead of ", wanted)


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	seed(1)
	for part: Array in [[9, "1"], [19, "2"], [30, "3"], [41, "5"], [47, "6"]]:
		await _load(part[0], part[1])
		_blocks(part[1])
		if part[1] in ["1", "2"]:
			_leaps()
			_distances()
		_voices(part[1])
		_stage.free()
	await _two()
	print("crowd_check: ok" if _failed == 0 else "crowd_check: %d failed" % _failed)
	quit(1 if _failed else 0)


func _load(member: int, stage: String) -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": stage, "stage": Assets.model("models/stage%s.glb" % stage), "skater": Assets.model(str(skater["file"])), "character": 0, "mission": member}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage.set_physics_process(false)


func _distances() -> void:
	# solid with a flat shape under it from 20 ahead of the eye on, clearer and without it when nearer, not there behind the eye
	var crowd: Crowd = _stage._crowd
	for there: Array in crowd._live.values():
		for person: Crowd.Person in there:
			for part: Array in [[50.0, 0.0], [20.1, 0.0], [15.0, 0.5], [7.2, 0.8], [0.0, 1.0], [-5.0, 1.0]]:
				person.ahead = part[0]
				person.hidden = false
				crowd._draw(person, Crowd.SOLID)
				_expect("%.0f ahead" % part[0], snappedf(person.clear, 0.001), part[1])
				var paint: BaseMaterial3D = person.meshes[0].get_active_material(0)
				_expect("alpha at %.0f" % part[0], snappedf(paint.albedo_color.a, 0.001), snappedf(1.0 - part[1], 0.001))
				_expect("shape at %.0f" % part[0], person.board != null and person.board.visible, not person.kind in Crowd.BIRDS and part[0] > 20.0)
			person.ahead = 50.0
			crowd._draw(person, Crowd.SOLID)
			_expect("its own material again", person.meshes[0].get_surface_override_material(0), null)
		return


class Recorder:
	extends EnemyVoices
	var said: Array = []

	func say(who: Object, id: int, _voice := 0, _again := false) -> void:
		said.append([who, id])

	func speaks(_who: Object, _voice := 0) -> bool:
		return false


func _voices(stage: String) -> void:
	# what everybody of these crowds can say is there, a startled one cries, and those who talk do it every 300 ticks
	var crowd: Crowd = _stage._crowd
	var player: Skater = _stage._skater
	_expect("the crowd has voices", crowd.voices == _stage._police.voices, true)
	var recorder := Recorder.new()
	crowd.voices = recorder
	var silent := {}
	var talkers := 0
	for list: Array in crowd._named.values().map(func(at: int) -> Array: return crowd._lists[at]):
		for record: Array in list:
			var cry := int(crowd._cries[int(record[0])])
			var file := Sound._foe_file(Sound.STAGE_SEQ << 16 | -cry if cry < 0 else Sound.STAGE << 16 | cry)
			if file == "" or not FileAccess.file_exists(Assets.path("audio/" + file)):
				silent[int(record[0])] = file
			talkers += int(int(crowd._talks[int(record[1])][0]) != 0)
	print("stage ", stage, ": no sound for ", silent, ", ", talkers, " talk")
	for there: Array in crowd._live.values():
		for person: Crowd.Person in there:
			if person.kind in Crowd.BIRDS and person.kind != Crowd.COOS:
				continue
			recorder.said.clear()
			person.hidden = false
			person.state = Crowd.STANDS
			person.ahead = 50.0
			person.quiet = 0
			for i in 610:
				crowd._talk(person)
			var said: Array = crowd._talks[person.walk]
			var often := 1 if person.kind == Crowd.COOS else 2 if int(said[0]) != 0 and not person.kind in Crowd.BIRDS else 0
			_expect("type %d talks" % person.kind, recorder.said.size(), often)
			recorder.said.clear()
			person.ahead = 150.0
			for i in 610:
				crowd._talk(person)
			_expect("and not from afar", recorder.said.size(), 0)
			person.state = Crowd.STARTLED
			player.speed = 0.0
			player.vy = 0.0
			crowd._step(person, player)
			_expect("type %d cries" % person.kind, recorder.said.size(), 1)
			person.state = Crowd.PLACED
	crowd.voices = null
	crowd._first.clear()
	recorder.free()


func _blocks(stage: String) -> void:
	var crowd: Crowd = _stage._crowd
	var player: Skater = _stage._skater
	_expect("crowds are named", crowd._named.size() > 0, true)
	player.global_position = Vector3(0.0, 5000.0, 0.0)
	player.speed = 0.0
	player.vy = 0.0
	var people := 0
	var walkers := 0
	var leapt := 0
	for block: int in crowd._named:
		_stage._props._turn_on(block)
		crowd.tick(_stage._props.on, player, _stage._camera)
		_expect("the crowd of block %d" % block, crowd._live.has(block), true)
		_expect("only blocks that are on", crowd._live.keys().all(func(b: int) -> bool: return _stage._props.on.has(b)), true)
		var there: Array = crowd._live[block]
		people += there.size()
		var was := there.map(func(p: Crowd.Person) -> Vector3: return p.at)
		var goals := {}
		for i in TICKS:
			for n in there.size():
				there[n].hidden = false
				crowd._step(there[n], player)
				if there[n].way.size() > 1:
					if there[n].at.distance_to(was[n]) > there[n].speed + 0.01:
						leapt += 1
					goals[n] = goals.get(n, false) or there[n].goal != 1
					was[n] = there[n].at
		for n in goals:
			walkers += 1
			var one: Crowd.Person = there[n]
			_expect("one of kind %d in block %d gets on" % [one.kind, block], goals[n] or one.way[0].distance_to(one.way[1]) > one.speed * TICKS - Crowd.REACHED, true)
	_expect("nobody jumps ahead", leapt, 0)
	print("stage ", stage, ": ", crowd._named.size(), " blocks, ", people, " people, ", walkers, " walk")
	var last: int = crowd._named.keys()[0]
	crowd.drop(last)
	_expect("sent away", crowd._live.has(last), false)


func _two() -> void:
	# the two people of the second mission of stage 2: shoving both brings an achievement, one of them does not
	Achievements.path = "user://crowd_check.json"
	Achievements._got = []
	await _load(13, "2")
	var crowd: Crowd = _stage._crowd
	var player: Skater = _stage._skater
	_expect("the pair", crowd.pair, [26, 27])
	for kind: int in crowd.pair:
		_expect("not yet", Achievements.has(Achievements.BULLY), false)
		var one: Crowd.Person = null
		for list: Array in crowd._lists:
			for record: Array in list:
				if one == null and int(record[0]) == kind:
					one = crowd._make(record)
		for i in 3:
			crowd._step(one, player)
		one.hidden = false
		player.heading = 0.0
		player.speed = 60.0
		player.flat = Vector3(0.0, 0.0, 60.0)
		player.global_position = one.at - Vector3(0.0, 0.0, 25.0)
		crowd._step(one, player)
		_expect("one of kind %d leaps" % kind, one.state, Crowd.LEAPS_ASIDE)
	_expect("both shoved", Achievements.has(Achievements.BULLY), true)
	_stage.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))


func _leaps() -> void:
	var crowd: Crowd = _stage._crowd
	var player: Skater = _stage._skater
	var tried := 0
	for block: int in crowd._named.keys():
		_stage._props._turn_on(block)
		player.speed = 0.0
		player.global_position = Vector3(0.0, 5000.0, 0.0)
		crowd.tick(_stage._props.on, player, _stage._camera)
		for one: Crowd.Person in crowd._live[block]:
			for i in 3:
				crowd._step(one, player)
			if one.state != Crowd.WALKS and one.state != Crowd.STANDS or tried > 60:
				continue
			tried += 1
			one.hidden = false
			player.heading = 0.0
			player.speed = 60.0
			player.flat = Vector3(0.0, 0.0, 60.0)
			player.global_position = one.at - Vector3(0.0, 0.0, 25.0)
			var from := one.at
			crowd._step(one, player)
			_expect("one of kind %d leaps" % one.kind, one.state, Crowd.LEAPS_ASIDE)
			player.speed = 0.0
			player.global_position = Vector3(0.0, 5000.0, 0.0)
			var states := {}
			for i in 90:
				crowd._step(one, player)
				states[one.state] = true
			if one.kind in Crowd.BIRDS:
				_expect("the bird is up", one.at.y - from.y > 100.0, true)
			else:
				_expect("one of kind %d lies" % one.kind, [one.state, one.speed], [Crowd.LIES_THERE, 0.0])
				_expect("falls over first when it should", states.has(Crowd.FALLS_OVER), one.falls and not Crowd.LIES.has(one.kind))
				var aside := one.at - from
				_expect("on the ground %s from %s" % [one.at, from], absf(aside.y) < 30.0, true)
				_expect("aside", Vector2(aside.x, aside.z).length() < 16.0 * 2.3, true)
			one.hidden = true
			for i in 3:
				crowd._step(one, player)
			_expect("starts over", [one.at, one.state in [Crowd.WALKS, Crowd.STANDS]], [one.way[0], true])
			one.hidden = false
	print("leapt ", tried)
