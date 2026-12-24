extends SceneTree

# Sprays in a loaded stage with the stick: a small spot, then one of every other class, with one gesture missed on purpose. Checks the
# cans, the points and that the mission counts the spots. Needs the exported assets.
const STAGE := "1"
const STEP := 2500                     # how far the stick turns in a tick, 65536 a turn

var _stage: Node
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": STAGE, "stage": Assets.model("models/stage%s.glb" % STAGE), "skater": Assets.model(str(skater["file"])), "character": 0}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage._tagger.cans = 20
	for level in [1, 2, 3]:
		var index: int = range(_stage._spots.list.size()).filter(func(i: int) -> bool:
			var sp: Dictionary = _stage._spots.list[i]
			return sp["counts"] and int(sp["data"]["level"]) == level).front()
		await _spray(index, level)
	var tags: Array = _stage._mission._tags_seen
	_expect("spots the mission counts", tags[Mission.ALL], 3)
	print("tag_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _spray(index: int, level: int) -> void:
	var sp: Dictionary = _stage._spots.list[index]
	var cans: int = _stage._tagger.cans
	var score: int = _stage._tagger.score
	var wanted := 0
	var used := 1
	var inside := Vector3.ZERO
	for v in sp["data"]["volume"]:
		inside += Vector3(v[0], v[1], v[2]) / 6.0
	_stage._place(inside, 0.0)
	_stage._skater.mode = Skater.MODE_GROUND
	_expect("the spot found at class %d" % level, _stage._spots.near(_stage._skater.global_position), index)
	_stage._skater.safe = 100000        # nobody may end it
	_stage._tagger.start(index)
	if level == 1:
		wanted = Tagger.SMALL_SCORE
	else:
		var table: Dictionary = Assets.json("gestures")
		var points: int = sp["data"]["points"].size()
		used = points + 1
		_expect("signs of class %d" % level, _stage._gestures._arrows.map(func(arrow: Dictionary) -> int: return arrow["gesture"]), _asked(table))
		await _miss(table)
		for step in points:
			var seq: Dictionary = table["sequences"][_stage._tagger.tag["size"]][step]
			await _stick(0, 0.0)
			for i in int(seq["count"]):
				wanted += int(table["gestures"][int(seq["list"][i])][5])
				await _gesture(table["gestures"][int(seq["list"][i])])
			wanted += Tagger.FAST_SCORE
			await _stick(0, 0.0)
			while int(_stage._tagger.tag.get("pause", 0)) > 0:
				await physics_frame
	await _stick(0, 0.0)
	for i in 45:
		await physics_frame
	_expect("class %d done" % level, sp["tagged"], true)
	_expect("cans of class %d" % level, cans - _stage._tagger.cans, used)
	_expect("points of class %d" % level, _stage._tagger.score - score, wanted)
	for i in 200:
		if _stage._gestures.pending() == 0:
			break
		await physics_frame
	await physics_frame
	_expect("the points of class %d have come to the score" % level, [_stage._gestures.pending(), _stage._gestures._arrows.size(), _stage._hud_view.score], [0, 0, _stage._tagger.score])


func _asked(table: Dictionary) -> Array:
	var seq: Dictionary = table["sequences"][_stage._tagger.tag["size"]][_stage._tagger.tag["chain"]]
	return seq["list"].slice(0, int(seq["count"])).map(func(n: float) -> int: return int(n))


func _miss(table: Dictionary) -> void:
	# the first gesture of the chain begun and let go; one that is a single throw cannot be missed, so a turning one is put in its place
	var tag: Dictionary = _stage._tagger.tag
	tag["chain"] = range(7).filter(func(i: int) -> bool: return int(table["gestures"][int(table["sequences"][tag["size"]][i]["list"][0])][6]) != 0).front()
	var g: Array = table["gestures"][int(table["sequences"][tag["size"]][tag["chain"]]["list"][0])]
	await _stick(int(g[2]) - _way(g) * 600, 1.0)
	await _stick(int(g[2]) + _way(g) * 1200, 1.0)
	await _stick(0, 0.0)
	_expect("a missed gesture stands still", _stage._tagger.tag.get("pause", 0) > 0, true)
	for i in Tagger.MISSED_TICKS:
		await physics_frame
	_expect("the chain starts again", [_stage._tagger.tag.get("chain", -1), _stage._tagger.tag.get("step", -1)], [0, 0])


func _way(g: Array) -> int:
	return 1 if int(g[6]) == 1 else -1


func _gesture(g: Array) -> void:
	if int(g[6]) == 0:
		await _stick(0, 0.0)
		await _stick((int(g[0]) + int(g[1])) / 2, 1.0)
		return
	var at := int(g[2]) - _way(g) * 600
	while (int(g[4]) - at) * _way(g) > -STEP:
		await _stick(at, 1.0)
		at += STEP * _way(g)


func _stick(angle: int, length: float) -> void:
	var way := Vector2(sin(angle / 65536.0 * TAU), -cos(angle / 65536.0 * TAU)) * length
	for pair in [["right", way.x], ["left", -way.x], ["down", way.y], ["up", -way.y]]:
		if pair[1] > 0.0:
			Input.action_press(pair[0], pair[1])
		else:
			Input.action_release(pair[0])
	await physics_frame


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		print("   ", what, ": ", got, " instead of ", wanted)
		_failed += 1
