extends SceneTree
# Everybody who joins after a won try-out: he stands there and says so, and then the next part, a scene or the garage follows. With
# -- --shots=FOLDER it saves a picture of each (needs a window, not --headless).
const PARTS := {10: [5, 9], 5: [5], 6: [2], 16: [5], 34: [5], 18: [0], 29: [5], 30: [0]}
const WHO := {"10.5": 1, "10.9": 2, "5.5": 5, "6.2": 0, "16.5": 9, "34.5": 12, "18.0": 4, "29.5": 7, "30.0": 8}

var _failed := 0
var _shots := ""
var _parts := 0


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
	Achievements.path = "user://join_check.json"
	for member: int in PARTS:
		for block: int in PARTS[member]:
			await _join(member, block)
	if FileAccess.file_exists(Achievements.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))
	_expect("scenes seen", _parts, WHO.size())
	print("join_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _join(member: int, block: int) -> void:
	Progress.game = Progress.new()
	var stage: Node = load("res://scripts/game/stage.gd").new()
	var rules: Dictionary = Assets.json("missions")["data"][member]["blocks"][block]
	var id: String = Progress.STAGES[int(rules["slot"])]
	var me := 3 if member == 6 else 0
	stage.data = {"stage_id": id, "stage": Assets.model("models/stage%s.glb" % id), "skater": Assets.model(str(Assets.json("skaters")["skaters"][me]["file"])), "character": me, "mission": member, "block": block}
	var went: Array = []
	stage.finished.connect(func(screen: String, _given: Dictionary) -> void: went.append(screen))
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	for i in 3:
		await physics_frame
	stage._skater.ending = 1
	stage._end_view = MissionEnd.new()
	stage._hud_view.get_parent().add_child(stage._end_view)
	stage._won_part()
	var name := "%d.%d" % [member, block]
	_expect("%s joins" % name, stage._joining, true)
	if not stage._joining:
		stage.free()
		return
	_expect("who", stage._scene.joiner, WHO[name])
	var longest := ""
	var ticks := 0
	while went.is_empty() and ticks < 900:
		await physics_frame
		ticks += 1
		if stage._scene:
			longest = stage._scene.captions._text.substr(0, stage._scene.captions._shown) if stage._scene.captions._shown > longest.length() else longest
			if _shots != "" and (ticks == 130 or member == 6 and ticks in [340, 480]):
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/join_%s_%d.png" % [_shots, name, ticks])
	print("   ", ticks, " ticks, \"", longest, "\", to ", went)
	_expect("it ends", went.size(), 1)
	_expect("in black", stage._curtain.color.a > 0.99, true)
	_parts += 1
	stage.free()
