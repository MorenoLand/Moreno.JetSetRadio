extends SceneTree

# Takes every kind of item of a stage: what it gives, that a can is back after 3600 updates and the rest is not, that a thrown one is
# taken once; and looks at the markers over the spots. Needs the exported assets.
const MEMBER := 8                      # a mission with small and large ones of every kind

var _stage: Node
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _pulses() -> void:
	# red while safe, blue after a health item, its own colour again when both are over; the black lines around the figure as well
	var pulse: Pulse = _stage._skater.pulse
	var paint := func(lines: bool) -> Variant:
		var part: Dictionary = pulse._parts.filter(func(p: Dictionary) -> bool: return (p["from"].albedo_texture == null) == lines).front()
		var worn: Material = part["mesh"].get_active_material(part["at"])
		return worn.get_shader_parameter("added") if worn is ShaderMaterial else worn.albedo_color
	var by := absf(sin(TAU * 4.0 / 15.0)) * 0.5
	pulse.show(10, 0, 4)
	_expect("red when safe", paint.call(false).is_equal_approx(Color(1.0, 1.0 - by, 1.0 - by)), true)
	_expect("the lines too", paint.call(true).is_equal_approx(Vector3(by, -by, -by)), true)
	pulse.show(0, 10, 8)
	_expect("blue after a health item", paint.call(true).is_equal_approx(Vector3(-by, -by, by)), true)
	pulse.show(0, 0, 9)
	_expect("and as before", pulse._parts.all(func(p: Dictionary) -> bool: return p["mesh"].get_surface_override_material(p["at"]) == null), true)


func _run() -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": "1", "stage": Assets.model("models/stage1.glb"), "skater": Assets.model(str(skater["file"])), "character": 0, "mission": MEMBER}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage.set_physics_process(false)
	var step := 1.0 / Skater.TICK
	var full: int = _stage._hud_view.health_full
	var kinds := {}
	for can in _stage._cans:
		kinds[can["kind"]] = int(kinds.get(can["kind"], 0)) + 1
	print("items by kind ", kinds, ", spots ", _stage._spots.list.size())
	for kind: int in 4:
		if not kinds.has(kind):
			_stage._drop_item(Vector3(0.0, 5000.0 + kind * 100.0, 0.0), kind)
		var can: Dictionary = _stage._cans.filter(func(c: Dictionary) -> bool: return c["kind"] == kind).front()
		_stage._health = 10
		_stage._tagger.cans = 0
		_stage._skater.global_position = can["pos"] - Vector3.UP * 7.0
		_stage._update_cans(step)
		_expect("kind %d gives" % kind, [_stage._tagger.cans, _stage._health], [[1, 10], [5, 10], [0, 10 + full * 20 / 100], [0, 10 + full * 50 / 100]][kind])
		_expect("and is gone", can["node"].visible, false)
		_stage._skater.global_position = Vector3(0.0, 9000.0, 0.0)
		for i in 3590:
			_stage._update_cans(step)
		_expect("and still is", can["node"].visible, false)
		for i in 40:
			_stage._update_cans(step)
		_expect("and comes back", can["node"].visible, kind < 2 and not can.has("thrown"))
	_souls(step)
	_flight(step)
	_pulses()
	for kind: int in 4:
		var at := Vector3(100.0 * kind, 8000.0, 0.0)
		_stage._drop_item(at, kind)
		_stage._health = full - 1
		_stage._tagger.cans = 0
		_stage._skater.global_position = at - Vector3.UP * 7.0
		_stage._update_cans(step)
		_expect("a thrown %d gives" % kind, [_stage._tagger.cans, _stage._health], [[1, full - 1], [5, full - 1], [0, full], [0, full]][kind])
		_stage._skater.global_position = Vector3(0.0, 9000.0, 0.0)
		for i in 3700:
			_stage._update_cans(step)
		_expect("once", _stage._cans[-1]["node"].visible, false)
	var spots: Spots = _stage._spots
	spots.busy = 0
	spots.tick()
	var there: Array = spots.list[1]["data"]["marker"]
	var icon: Node3D = spots.list[1]["icon"]
	_expect("no marker over the one that is sprayed", [spots.list[0]["icon"].visible, icon.visible], [false, true])
	_expect("the place and the scale of a marker", [icon.global_position.distance_to(Vector3(there[0], there[1], there[2])) < 0.01, icon.global_basis.get_scale().is_equal_approx(Vector3(there[3], there[4], there[5]))], [true, true])
	spots.finish(spots.list[1])
	spots.tick()
	_expect("none over one that is done", icon.visible, false)
	print("item_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if str(got) != str(wanted):
		_failed += 1
		print("FAIL ", what, ": ", got, " instead of ", wanted)


func _souls(step: float) -> void:
	# a graffiti soul is counted when it is taken, the player's when the mission is won, and not placed in the next one
	var there: Array = _stage._cans.filter(func(c: Dictionary) -> bool: return c["kind"] == 4)
	_expect("souls", there.size(), 17)
	var soul: Dictionary = there[0]
	_stage._skater.global_position = soul["pos"] - Vector3.UP * 7.0
	_stage._update_cans(step)
	var picture := Progress.soul(soul["soul"])
	_expect("taken", [_stage._souls, _stage._hud_view._sliding], [[picture], -30])
	_expect("not the player's yet", Progress.game.graffiti[picture], false)
	Progress.game.finish(MEMBER, _stage._mission.rules, _stage._souls)
	_expect("the player's", Progress.game.graffiti[picture], true)
	_expect("pictures of the sizes", [Progress.soul(10), Progress.soul(44), Progress.soul(78)], [10, 0x25 + 10, 0x4A + 10])
	var before: int = _stage._cans.size()
	_stage._load_cans()
	_expect("one less", _stage._cans.slice(before).filter(func(c: Dictionary) -> bool: return c["kind"] == 4).size(), 16)
	_stage._cans = _stage._cans.slice(0, before)


func _flight(step: float) -> void:
	# a health item flies to the corner and is gone within a second
	var flying: FlyingItems = _stage._flying
	while not flying._flights.is_empty():
		flying.tick()
	_stage._drop_item(Vector3(0.0, 8500.0, 0.0), 2)
	_stage._skater.global_position = Vector3(0.0, 8493.0, 0.0)
	_stage._update_cans(step)
	_expect("it flies", flying._flights.size(), 1)
	flying._flights[0]["at"] = Vector3(320.0, 240.0, FlyingItems.FAR)
	var ticks := 0
	var last := Vector3.ZERO
	while not flying._flights.is_empty() and ticks < 60:
		last = flying._flights[0]["at"]
		flying.tick()
		ticks += 1
	print("   flew ", ticks, " ticks to ", last)
	_expect("for about a second", ticks in range(26, 34), true)
	_expect("to the corner", Vector2(last.x - flying._corner(), last.y).length() < 90.0, true)
