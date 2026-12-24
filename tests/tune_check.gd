extends SceneTree
# What plays from the title to the lessons: the tune of the practice over its loading screen, and that a lesson goes on with what plays.
# Run: redot --headless --audio-driver Dummy --path . -s res://tests/tune_check.gd

var _failed := 0


func _initialize() -> void:
	var sound := Sound.new()
	root.add_child(sound)
	await process_frame
	var title: Screen = load("res://scripts/screens/title.gd").new()
	title.data = {}
	root.add_child(title)
	await process_frame
	var left: Array = []
	title.finished.connect(func(screen: String, given: Dictionary) -> void: left.append([screen, given]))
	title._choice = 2
	title._choose()
	title.queue_free()
	_expect("the practice", [left[0][0], Sound.number()], ["loading", 0xB0])
	await _part("loading", left[0][1], func() -> void: _expect("over the loading screen", Sound.number(), 0xB0))
	await _part("stage", {"mission": 4, "block": 0}, func() -> void: _expect("the practice has its own", Sound.number() in MissionMusic.RIVALS[0], true))
	Sound.tune(62)
	await _part("stage", {"mission": 10, "block": 1}, func() -> void: _expect("a lesson goes on", Sound.number(), 62))
	Sound.tune(107)
	await _part("stage", {"mission": 10, "block": 2, "places": 1}, func() -> void: _expect("and the part that shows the next", Sound.number(), 107))
	print("tune_check: ok" if _failed == 0 else "tune_check: %d failed" % _failed)
	quit(int(_failed > 0))


func _part(name: String, given: Dictionary, asks: Callable) -> void:
	var screen: Screen = load("res://scripts/%s.gd" % ("screens/loading" if name == "loading" else "game/stage")).new()
	screen.data = given if name == "loading" else {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(Assets.json("skaters")["skaters"][0]["file"])), "character": 0, "places": 0}.merged(given, true)
	root.add_child(screen)
	for i in 5:
		await physics_frame
	asks.call()
	screen.queue_free()
	await process_frame


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL %s: %s instead of %s" % [what, got, wanted])
