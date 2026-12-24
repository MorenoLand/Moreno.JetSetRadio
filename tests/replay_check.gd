extends SceneTree
# The last three seconds once more: the skater goes through the line of a mission that asks for it, the old ticks come back in their
# order seen by the camera of the event while the clock stands, and then everything is where it was. With -- --shots=FOLDER it saves
# pictures (needs a window, not --headless).
const MEMBER := 12
var _failed := 0
var _shots := ""


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		_shots = arg.trim_prefix("--shots=") if arg.begins_with("--shots=") else _shots
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	var stage: Node = load("res://scripts/game/stage.gd").new()
	var id: String = Progress.STAGES[int(Assets.json("missions")["data"][MEMBER]["blocks"][0]["slot"])]
	stage.data = {"stage_id": id, "stage": Assets.model("models/stage%s.glb" % id), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0, "mission": MEMBER}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	var me: Skater = stage._skater
	for i in 300:
		await physics_frame
		if stage._path.is_empty() and stage._scene == null and stage._scene_due < 0:
			break
	_expect("a line may ask", stage._mission.replays(), true)
	var line: Dictionary = stage._mission._lines.filter(func(one: Dictionary) -> bool: return one["replays"])[0]
	var start: Vector3 = me.global_position
	var seen: Array[Vector3] = []
	me.pad = Forward.new()
	for i in 100:
		await physics_frame
		seen.append(me.global_position)
	var costs: Array[int] = []
	for i in 20:
		var from := Time.get_ticks_usec()
		stage._replay._taken(Vector3.ZERO)
		costs.append(Time.get_ticks_usec() - from)
	costs.sort()
	var kinds := {}
	for node: Node in stage._replay._kept[-1]["nodes"]:
		var top := node
		while top.get_parent() != stage:
			top = top.get_parent()
		var key := "%s %s" % [top.get_script().get_global_name() if top.get_script() else top.get_class(), node.get_class()]
		kinds[key] = kinds.get(key, 0) + 1
	print(kinds, stage._replay._kept[-1]["poses"].reduce(func(sum: int, pose: Array) -> int: return sum + pose.size(), 0))
	print("nodes ", stage._replay._kept[-1]["nodes"].size(), ", microseconds to keep one tick ", costs[10])
	_expect("ticks are kept", stage._replay._kept.size(), Replay.LENGTH)
	# a part that is hidden now and was seen then
	var holder := Node3D.new()
	var inner := Node3D.new()
	holder.add_child(inner)
	stage.add_child(holder)
	stage._replay.keep(Vector3.ZERO)
	inner.position = Vector3.ONE
	holder.visible = false
	stage._mission.run(line["events"])
	_expect("asked for", stage._replay_due.size(), 5)
	var place: Vector3 = me.global_position
	var left: int = stage._mission.ticks_left
	var view: Transform3D = stage._camera.transform
	var old: Array[Vector3] = []
	for i in Replay.LENGTH:
		await physics_frame
		old.append(me.global_position)
		if i == 0:
			_expect("the display is away", stage._hud_view.visible, false)
		if i in [2, 45, 88]:
			await _shot("replay_%02d" % i)
	_expect("it still plays", stage._replay.plays(), true)
	_expect("the oldest tick first", old[0].distance_to(seen[seen.size() - Replay.LENGTH + 1]) < 0.01, true)
	_expect("the newest last", old[-1].distance_to(place) < 0.01, true)
	_expect("in between", old[45].distance_to(seen[seen.size() - Replay.LENGTH + 46]) < 0.01, true)
	_expect("the clock stands", stage._mission.ticks_left, left)
	_expect("from the event's place", stage._camera.position.distance_to(Vector3(-15.0, 142.68, -98.7)) < 0.1, true)
	await physics_frame
	_expect("a hidden part is put back", [inner.position, holder.visible], [Vector3.ONE, false])
	_expect("over", stage._replay.plays(), false)
	_expect("the display is back", stage._hud_view.visible, true)
	_expect("he goes on from there", me.global_position.distance_to(place) < 6.0, true)
	_expect("the camera too", stage._camera.position.distance_to(view.origin) < 10.0, true)
	for i in Replay.SLIDES + 1:
		await physics_frame
	_expect("bars", stage._replay.bars.size(), 0)
	await _shot("replay_after")
	_expect("the line is done", line["mask"], 0)
	print("replay_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name])


class Forward extends Pad:
	func stick() -> Vector2:
		return Vector2(0.0, 1.0)
