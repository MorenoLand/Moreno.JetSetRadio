extends SceneTree

# The last stage from the start to the fall of the figure: what turns and carries, the fire, the towers, both scenes and the end.
# --shots=FOLDER saves pictures of the steps (not with --headless). Needs the exported assets.
var _failed := 0
var _shots := ""
var _stage: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		_shots = arg.trim_prefix("--shots=") if arg.begins_with("--shots=") else _shots
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": Arena.LAST, "stage": null, "skater": Assets.model(str(skater["file"])), "character": 0, "mission": 36}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	var arena: Arena = _stage._arena
	var me: Skater = _stage._skater
	_expect("the arena is there", arena != null and arena._towers.size() == 4, true)
	await _wait(60)
	await _shot("begins")
	while not _stage._path.is_empty():
		await physics_frame
	await _wait(60)
	await _shot("plays")
	_expect("the skater stands", me.mode, Skater.MODE_GROUND)
	await _wait(1)
	var was := me.global_position
	var spun := arena._spin
	await _wait(20)
	_expect("the record turns by half a frame", snappedf(fposmod(arena._spin - spun, 500.0), 0.01), 10.0)
	print("carried from ", was, " to ", me.global_position, " on ", arena._on_record())
	# out to a side: the fire comes there
	me.place(Vector3(0, 60, -640), 0.0)
	await _wait(30)
	_expect("the side", arena.side(), 0)
	print("stands at ", me.global_position, " mode ", me.mode)
	for i in 700:
		if arena._flames == Arena.BURNS and arena._flame_frame >= Arena.BLOWS + 40:
			break
		await physics_frame
	_expect("the fire blows", [arena._flames, arena._flame_side, arena._fires.size()], [Arena.BURNS, 0, 1])
	await _shot("fire")
	me.place(Vector3(0, -120, 0), 0.0)
	await _wait(30)
	_expect("who falls is brought back", me.global_position.y > 100.0, true)
	await _wait(60)
	for n in 4:
		var spot: Dictionary = arena._towers[n]["spot"]
		_expect("tower %d can be sprayed" % n, [spot["open"], (spot["data"]["points"] as Array).size()], [true, 7])
		if n == 0:
			me.place(Vector3(spot["data"]["points"][0][0], spot["data"]["points"][0][1], spot["data"]["points"][0][2]), spot["face"])
			await _wait(3)
			await _shot("spot")
		_stage._spots.finish(spot)
		await _wait(Arena.FALL_DELAY + 2)
		_expect("the phase after tower %d" % n, arena.phase, n + 1)
		await _wait(200 if n == 0 else 5)
		await _shot("tower%d" % n)
	me.place(Vector3(0, 40, 230), 0.0)
	for i in 300:
		if _stage._scene:
			break
		await physics_frame
	_expect("the record is reached: a scene", _stage._scene != null, true)
	await _wait(100)
	await _shot("scene_90")
	while _stage._scene:
		await physics_frame
	_expect("the record is broken", arena.phase, Arena.WRECKED)
	await _wait(30)
	await _shot("wreck")
	_expect("the spot on the back", [arena._back.is_empty(), arena._back.get("open", false)], [false, true])
	print("back at ", arena._back["first"], " towers left ", arena._towers.filter(func(t: Dictionary) -> bool: return not t.is_empty()).size())
	me.place((arena._back["first"] as Vector3) + Vector3(0, 0, 8), PI)
	await _wait(2)
	await _shot("back")
	_stage._spots.finish(arena._back)
	for i in 100:
		if _stage._scene:
			break
		await physics_frame
	_expect("the last scene", [_stage._scene != null, arena.phase], [true, Arena.SPRAYED])
	await _wait(120)
	await _shot("scene_103")
	while _stage._scene:
		await physics_frame
	await _wait(10)
	_expect("won", [arena.phase, me.ending], [Arena.OVER, 1])
	await _wait(60)
	await _shot("won")
	print("arena_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/arena_%s.png" % [_shots, name])


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL ", what, ": got ", got, ", expected ", wanted)
