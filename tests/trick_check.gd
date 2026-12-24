extends SceneTree
# The tricks: what a row of them brings and how it ends, the name of the first recorded grind, a long jump, and the fall from very high.
# With -- --shots=FOLDER it saves pictures (needs a window, not --headless). Needs the exported assets.
var _failed := 0
var _shots := ""
var _stage: Node


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		_shots = arg.trim_prefix("--shots=") if arg.begins_with("--shots=") else _shots
	Achievements.path = "user://trick_check.json"
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	await _count()
	await _play()
	if FileAccess.file_exists(Achievements.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))
	print("trick_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _count() -> void:
	var view := TrickView.new()
	root.add_child(view)
	await process_frame
	var got := [0]
	view.scored.connect(func(points: int) -> void: got[0] += points)
	view.shout(TrickView.GRIND, 1)
	_expect("the name", view._name["text"], "Acid Soul")
	view.shout(TrickView.GRIND, 1, true)
	view.shout(TrickView.TURN, 0)
	_expect("the turn does not count", view.count, 2)
	view.shout(TrickView.JUMP_BACK, 3)
	_expect("the name of the jump", view._name["text"], "720")
	for i in 60:
		view.tick()
	_expect("10, 10 twice, 10 twice, 10 six times", got[0], 110)
	view.finish()
	for i in 60:
		view.tick()
	_expect("three bring 50", [got[0], view.count], [160, 0])
	view.shout(TrickView.WALL, 0)
	view.drop()
	_expect("a broken row", [view.count, view._name], [0, {}])
	for i in 60:
		view.tick()
	_expect("what was shown still counts", got[0], 170)
	for i in TrickView.MANY:
		view.shout(TrickView.WALL, 0)
	_expect("a hundred", Achievements.has(Achievements.COMBO), true)
	view.queue_free()


func _play() -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(skater["file"])), "character": 0, "demo": 0}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage._crowd.clear()
	_stage._traffic.clear()
	var me: Skater = _stage._skater
	var view: TrickView = _stage._tricks
	var names := {}
	var most := 0
	for i in 200:
		await physics_frame
		if not view._name.is_empty() and not names.has(view._name["text"]):
			names[view._name["text"]] = me.mode
			if _shots != "":
				for k in 13:
					await physics_frame
				await _shot("trick_%d" % names.size())
		most = maxi(most, view.count)
	print("recorded: ", names, ", at most ", most, ", score ", _stage._tagger.score)
	_expect("tricks are called", names.size() > 0 and most > 0, true)
	_expect("they bring points", _stage._tagger.score > 0, true)
	_stage._demo = {}
	me.pad = Pad.new()
	me._drop_off(false, false)
	me.place(me.global_position + Vector3.UP * 150.0, me.heading)
	me.ledge_fall(me.global_position)
	var lost := []
	me.hurt.connect(func(cost: int) -> void: lost.append(cost))
	me._rail_free = false
	for i in 200:
		await physics_frame
		if me.motion_goal == 77:
			break
	_expect("down hard", [me.mode, me.motion_goal, lost], [Skater.MODE_CRASH, 77, [me._ci(0x3C)]])
	_expect("the fall is an achievement", Achievements.has(Achievements.FALL), true)
	_expect("rails can be ridden again", me._rail_free, true)
	await _shot("crash")
	for i in 200:
		await physics_frame
		if me.mode == Skater.MODE_GROUND:
			break
	_expect("gets up", me.mode, Skater.MODE_GROUND)


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
