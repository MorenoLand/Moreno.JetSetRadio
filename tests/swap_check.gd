extends SceneTree
# What the missions put into the stages and take away: each mission is loaded, and only the objects of its bits are drawn and solid.
# Run: redot --headless --path . --fixed-fps 30 -s res://tests/swap_check.gd

# stage, mission
const CASES := [
	["1", 0], ["1", 3], ["1", 1], ["2", 13], ["2", 14], ["2", 21], ["3", 25], ["3", 26], ["5", 40], ["5", 43],
]
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good: bool = str(got) == str(wanted)
	_failed += 0 if good else 1
	print("%s %s: %s%s" % ["ok  " if good else "FAIL", what, got, "" if good else " instead of %s" % wanted])


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	for row: Array in CASES:
		var stage: Node = load("res://scripts/game/stage.gd").new()
		stage.data = {"stage_id": row[0], "mission": row[1], "stage": Assets.model("models/stage%s.glb" % row[0]),
				"skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0}
		root.add_child(stage)
		while not stage._started:
			await physics_frame
		var bits := int(stage._mission.rules["swaps"])
		var drawn := []
		var solid := []
		var wanted := []
		for n: Node3D in stage._swaps:
			var bit := int(str(n.name).get_slice("_", 1))
			if (bits >> bit & 1 == 1) == str(n.name).begins_with("on"):
				wanted.append(str(n.name))
			if n.visible:
				drawn.append(str(n.name))
			if stage.has_node("collision_" + str(n.name)):
				solid.append(str(n.name))
		var known := wanted.filter(func(n: String) -> bool: return FileAccess.file_exists(Assets.path("collision/stage%s_%s.bin" % [row[0], n])))
		_expect("stage %s mission %d flags %d drawn" % [row[0], row[1], bits], drawn, wanted)
		_expect("stage %s mission %d solid" % [row[0], row[1]], solid, known)
		if row[0] == "2":
			var piled: int = Assets.json("props/stage2")["away"].keys().filter(func(n: String) -> bool: return stage._props._places[int(n)].size() > 11).size()
			_expect("the pile of nine things", piled, 0 if bits & 1 else 9)
		stage.queue_free()
		await physics_frame
	print("swap_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)
