extends SceneTree
# The skaters that are not the player's: each part of a recording is played with the player at its start, and has to end where the next one
# begins; then the back of a chased one is sprayed. --only=MEMBER plays one mission, --trace shows the way.
const MISSIONS := {2: "1", 14: "2", 26: "3", 9: "1", 18: "2", 30: "3", 21: "2", 33: "3"}
const NEAR := 60.0
const LIMIT := 9000

var _stage: Node
var _failed := 0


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
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = int(a.substr(7))
	for member: int in MISSIONS:
		if only < 0 or member == only:
			await _mission(member)
	print("rival_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _mission(member: int) -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": MISSIONS[member], "stage": Assets.model("models/stage%s.glb" % MISSIONS[member]), "skater": Assets.model(str(skater["file"])),
			"character": 0, "mission": member}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage.set_physics_process(false)
	var wanted: int = _stage._mission._events.filter(func(e: Array) -> bool: return int(e[0]) == Mission.RIVAL).size()
	_expect("rivals of mission %d" % member, _stage._rivals.size(), wanted)
	for slot: int in _stage._rivals:
		var rival: Rival = _stage._rivals[slot]
		await _follow(member, slot, rival)
		if is_instance_valid(rival):
			_expect("%d/%d is heard" % [member, slot], [rival.skater.heard_by == _stage._police.voices, rival.skater._said > 0], [true, true])
	_stage.queue_free()
	await process_frame


func _follow(member: int, slot: int, rival: Rival) -> void:
	var count := rival._parts.size()
	for part in count:
		var next: Array = rival._parts[(part + 1) % count][0]["start"]
		var start: Array = rival._parts[part][0]["start"]
		var last := rival.skater.global_position
		var ticks := 0
		while rival._part == part and ticks < LIMIT and (ticks == 0 or count > 1) and rival.result == 0:
			last = rival.skater.global_position
			rival.tick(Vector3(start[0], start[1], start[2]))
			ticks += 1
			await physics_frame
		var away := last.distance_to(Vector3(next[0], next[1], next[2]))
		_failed += 0 if away < NEAR else 1
		print("%s %d slot %d part %d: %d ticks, %.1f from the next start, at %s, spots %d" % ["ok  " if away < NEAR else "far ", member, slot, part, ticks, away,
				str(last.snapped(Vector3.ONE)), _stage._spots.list.filter(func(sp: Dictionary) -> bool: return sp["tagged"]).size()])
	if not rival.race:
		_spray_back(member, slot, rival)


func _spray_back(member: int, slot: int, rival: Rival) -> void:
	var player: Skater = _stage._skater
	player.global_position = rival.skater.global_transform * Vector3(0.0, 0.0, -10.0)
	_expect("behind %d/%d" % [member, slot], rival.in_reach(player.global_position), true)
	_expect("in front of %d/%d" % [member, slot], rival.in_reach(rival.skater.global_transform * Vector3(0.0, 0.0, 10.0)), false)
	_stage._tagger.cans = 12
	var score: int = _stage._tagger.score
	while rival.in_reach(player.global_position):
		_stage._tagger._spray_back(rival)
	_expect("cans for %d/%d" % [member, slot], _stage._tagger.cans, 2)
	_expect("points for %d/%d" % [member, slot], _stage._tagger.score - score, 3000)
	for i in 40:
		rival.tick(Vector3.ZERO)
	_expect("%d/%d is done" % [member, slot], rival.result, Rival.TAGGED)
