extends SceneTree

# Sends the spheres of a skater through every prop of every stage and reports what does not react: a prop with a hull has to be
# hit, to play its behaviour to the end, and to ask for a sound that is there. Needs the exported assets.
const SPEED := 1.2
const TICKS := 420

var _props: StageProps
var _asked := {}
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var listing: Dictionary = Assets.json("audio/sfx")
	var starts: Dictionary = Assets.json("stages")
	var hull: Array = Assets.json("skaters")["skaters"][0]["hull"]
	for stage in ["1", "2", "3", "5", "6"]:
		var file: Dictionary = Assets.json("props/stage" + stage)
		var props := StageProps.new()
		root.add_child(props)
		_props = props
		props.setup(stage, {})
		props.ground = func(_at: Vector3, _radius: float, _mask: int) -> Vector3: return Vector3.ZERO
		props.sound = func(group: int, number: int) -> void: _asked[[stage, group, number]] = true
		var s: Array = starts[stage]["start"]
		print("stage ", stage, " start in block ", props.block_at(Vector3(s[0], s[1], s[2])))
		props._zones = []
		var silent := {}
		var stuck := {}
		var seen := {}
		var orphans := 0
		for n in file["places"].size():
			var place: Array = file["places"][n]
			var type := str(int(place[0]))
			var kind: Dictionary = file["types"][type]
			if kind["hull"].is_empty() or kind["do"] in ["still", "loop", "holder", "unseen"] or seen.get(type, 0) >= 6:
				continue
			seen[type] = seen.get(type, 0) + 1
			props._live = {n: props._make(n)}
			if props._live[n]["holder"] >= 0:
				var holder: int = props._live[n]["holder"]
				props._live[holder] = props._make(holder)
				orphans += 1
			var p: Dictionary = props._live[n]
			var state := _drive(props, p, hull)
			if state == "silent":
				silent[type] = silent.get(type, 0) + 1
			elif state == "stuck":
				stuck[type] = stuck.get(type, 0) + 1
		print("   types tried ", seen.size(), ", held ", orphans, ", never hit ", silent, ", never done ", stuck)
		_failed += silent.size() + stuck.size()
		props.free()
	for key in _asked:
		var member: int = {4: listing["common"], 0x10: listing["stages"][key[0]], 0x11: listing["characters"][0]["effects"]}[key[1]]
		if not listing["sounds"].any(func(item: Dictionary) -> bool:
				return item["uses"].any(func(use: Array) -> bool: return int(use[0]) == member and int(use[1]) == key[2])):
			print("   no sound ", key)
			_failed += 1
	print("props_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _drive(props: StageProps, p: Dictionary, hull: Array) -> String:
	# through the middle of its hull from eight sides; what it has to do has to come to its end once the skater is far away
	var middle := _middle(p)
	for turn in 8:
		var way := Vector3(sin(turn * TAU / 8.0 + 0.3), 0.0, cos(turn * TAU / 8.0 + 0.3))
		props._last = []
		for k in range(-40, 41):
			var at: Vector3 = middle - Vector3(0.0, 7.6, 0.0) + way * SPEED * k
			_tick(props, hull, at, way, SPEED)
			if p["state"] > 0 and p["kind"]["do"] != "gate":
				break
		if p["state"] > 0:
			for k in TICKS:
				_tick(props, hull, p["at"] + Vector3(5000.0, 0.0, 0.0), way, SPEED)
				if p["gone"] or p["state"] == 0 or (p["state"] == 2 and not p["kind"].has("back") and p["kind"]["do"] in ["hold", "turn"]):
					return "done"
			return "done" if p["kind"]["do"] == "gate" else "stuck"
	return "silent"


func _middle(p: Dictionary) -> Vector3:
	var shape: Array = p["kind"]["hull"][0]
	var v: Array = shape[3] if shape[0] == "mesh" else shape[1]
	var sum := Vector3.ZERO
	for i in range(0, v.size() - 2, 3):
		sum += Vector3(v[i], v[i + 1], v[i + 2])
	@warning_ignore("integer_division")
	return _props._frame_of(p) * (sum / float(v.size() / 3))


func _tick(props: StageProps, hull: Array, at: Vector3, way: Vector3, speed: float) -> void:
	var balls := []
	for i in hull.size():
		var bone := at + Vector3(0.0, float(i) * 0.8, 0.0)
		balls.append([bone, float(hull[i][4]), bone])
	props.tick(balls, at, way, speed)
