extends SceneTree

# Plays the first recorded demonstration in its stage and holds the skater against what the player of it did: the jump off the end of the
# canopy, the rail it lands on, the jump off that rail with the recorded press, and that the presses after it find the skater able to jump.
# --trace prints every change. Needs the exported assets.
const TICKS := 560
const RAIL := Vector2i(58, 63)             # the ticks in which the rail is reached
const PRESSES := [31, 64, 169, 196, 381, 424, 499]
const MODES := ["ground", "air", "down", "rail", "wall", "end"]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	var stage: Node = load("res://scripts/game/stage.gd").new()
	stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(skater["file"])), "character": 0, "demo": 0}
	root.add_child(stage)
	while not stage._started:
		await physics_frame
	stage._people.clear()
	stage._traffic.clear()
	var tell := OS.get_cmdline_user_args().has("--trace")
	var failed := 0
	var rail := -1
	var before := 0
	var presses: Array = []
	var length := TICKS
	for a in OS.get_cmdline_user_args():
		length = int(a.get_slice("=", 1)) if a.begins_with("--ticks=") else length
	for n in length:
		await physics_frame
		var mode: int = stage._skater.mode
		if tell and (mode != before or stage._skater.pad.jump_pressed()):
			print("%d %s%s at %s, %.2f a tick" % [n, MODES[mode], ", jump pressed" if stage._skater.pad.jump_pressed() else "", stage._skater.global_position.snapped(Vector3.ONE * 0.1), stage._skater.speed / 30.0])
		if stage._skater.pad.jump_pressed():
			presses.append(n)
			if mode != Skater.MODE_AIR or before == Skater.MODE_AIR:
				failed += 1
				print("the jump pressed at ", n, " was not made: ", MODES[mode], " after ", MODES[before])
		if mode == Skater.MODE_GRIND and rail < 0:
			rail = n
		before = mode
	if rail < RAIL.x or rail > RAIL.y:
		failed += 1
		print("the rail was reached at ", rail, ", expected ", RAIL)
	if presses != PRESSES:
		failed += 1
		print("the presses came at ", presses, ", expected ", PRESSES)
	print("demo_check: ", "ok" if failed == 0 else "%d failed" % failed)
	quit(0 if failed == 0 else 1)
