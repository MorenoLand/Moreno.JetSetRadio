extends SceneTree
# Two skaters that run into each other, and what a hit does while a spot is sprayed.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/bump_check.gd
var _stage: Node
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	_failed += 0 if str(got) == str(wanted) else 1
	print("%s %s: %s%s" % ["ok  " if str(got) == str(wanted) else "FAIL", what, got, "" if str(got) == str(wanted) else " instead of %s" % str(wanted)])


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	await _load(2)
	var player: Skater = _stage._skater
	var police: Police = _stage._police
	var rival: Rival = _stage._rivals.values()[0]
	player.ending = 0
	player.waiting = false
	rival.skater.waiting = false
	for one: Rival in _stage._rivals.values():
		one.skater.global_position += Vector3(0.0, 5000.0, 0.0) if one != rival else Vector3.ZERO
	player.global_position = rival.skater.global_position + Vector3(400.0, 0.0, 0.0)
	for i in 3:
		police.tick(0)
	_expect("nobody is touched from afar", [player.struck.is_empty(), rival.touched], [true, 0])
	player.mode = Skater.MODE_GROUND
	player.safe = 0
	rival.skater.safe = 0
	player.global_position = rival.skater.global_position + Vector3(3.0, 0.0, 0.0)
	police.tick(0)
	_expect("each touches the other", [player.struck.has("part"), rival.touched > 0], [true, true])
	var health: int = _stage._health
	rival.skater.mode = Skater.MODE_GROUND
	rival.tick(Vector3.ZERO)
	_expect("the other one is pushed, and safe for a while", [rival.skater.safe > 100, rival.skater.anim._overlay >= 0, rival.touched], [true, true, 0])
	player._struck()
	_expect("the player loses health", _stage._health < health, true)
	_expect("and is safe for a while", player.safe > 100, true)
	_stage.queue_free()
	await physics_frame
	await _load(1)
	_stage._skater.ending = 0
	_spraying(_stage._skater)
	print("bump_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _load(mission: int) -> void:
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": "1", "mission": mission, "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage.set_physics_process(false)


func _spraying(player: Skater) -> void:
	var tagger: Tagger = _stage._tagger
	var spots: Array = _stage._spots.list
	var large := range(spots.size()).filter(func(i: int) -> bool: return not (spots[i]["data"]["points"] as Array).is_empty())
	var blow := {"own": player.global_position, "own_was": player.global_position, "was": player.global_position + Vector3(0.0, 0.0, 5.0), "moved": Vector3(0.0, 0.0, -1.0), "pace": 1.0, "part": 1}
	tagger.cans = 20
	_begin(tagger, player, large[0])
	player.struck = blow.duplicate()
	player.safe = 5
	tagger.tick()
	_expect("a hit while safe is forgotten", [tagger.tag.is_empty(), player.struck.is_empty(), player.safe], [false, true, 4])
	player.safe = 0
	player.struck = blow.duplicate()
	tagger.tick()
	_expect("a hit ends the spraying", [tagger.tag.is_empty(), player.struck.is_empty(), bool(spots[large[0]]["tagged"])], [true, true, false])
	player.safe = 0
	_begin(tagger, player, large[0])
	player.holders = 1
	tagger.tick()
	_expect("so does somebody holding on", tagger.tag.is_empty(), true)
	player.holders = 0
	_begin(tagger, player, large[0])
	spots[large[0]]["next"] = (spots[large[0]]["data"]["points"] as Array).size()
	tagger.tag["pause"] = 10
	tagger.leave()
	_expect("a spot left after its last gesture is done", bool(spots[large[0]]["tagged"]), true)


func _begin(tagger: Tagger, player: Skater, spot: int) -> void:
	player.mode = Skater.MODE_GROUND
	player.struck = {}
	tagger.start(spot)
	_expect("spraying", tagger.tag.is_empty(), false)
