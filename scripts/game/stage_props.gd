class_name StageProps
extends Node3D

# The props of a stage (tools/props.py, assets/props): what stands in the streets and answers to the skater. A prop is set
# up when its block is switched on and taken away with it: the block the skater is in and the ones listed as near to it are
# on. A hit is one of the spheres on the bones of the skater touching the hull of the prop; the sphere nearest to the prop
# counts. Read from the x86 code: the blocks FUN_004B1E60 and FUN_00496B60, the hits FUN_0049C130 and FUN_004999F0, the
# behaviours the update routines of the tasks (FUN_0042CB50 thrown, FUN_004344F0 and its kin swinging, FUN_0043B300 and its
# kin held, FUN_00440260 turned, FUN_00448840 doors, FUN_0040D670 the gate of the last stage).
const BAMS := TAU / 65536.0
const GRAVITY := 0.098              # a tick, 0x6195F0
const HIT_RANGE := 2500.0           # the hulls are tested when the skater is within 50 units
const TOUCH := 0.5                  # the sphere a thrown prop meets the ground with
const TOUCH_MASK := 3
const KICK := 1.5
const BOUNCE := 0.6
const PUFF_RISE := 0.5
const PUFF_LIFE := 90
const GATE_REST := 27.0
const GATE_STOP := 201.0
const GATE_NEAR := 22500.0
const GATE_HEIGHT := 50.0

var ground: Callable                # (middle, radius, mask) -> the normal of what the sphere is in, or zero
var sound: Callable                 # (group, number)
var hits := 0
var block := -1
var on: Array = []                      # the blocks that are switched on

var _kinds := {}
var _places: Array = []
var _zones: Array = []
var _groups: Array = []
var _near: Array = []
var _templates := {}
var _live := {}                     # number of the placement -> the prop
var _last: Array = []               # where the bones were a tick ago
var _puffs: Array = []
var _solids := {}                   # type -> the bodies of its hull, [layer, faces]


func setup(stage: String, templates: Dictionary, first: int = -1, swaps: int = 0) -> void:
	var file: Dictionary = Assets.json("props/stage" + stage)
	_kinds = file.get("types", {})
	_places = file.get("places", []).duplicate()
	# a bit of the mission takes some of them away
	var away: Dictionary = file.get("away", {})
	for n: String in away:
		if swaps >> int(away[n]) & 1:
			_places[int(n)] = _places[int(n)].slice(0, 11)
	_zones = file.get("zones", [])
	_groups = file.get("groups", [])
	_near = file.get("near", [])
	_templates = templates
	if first >= 0:
		_turn_on(first)


# One tick. `balls` are the spheres of the skater as [middle, radius, bone], `way` the direction he moves in, `speed` a tick.
func tick(balls: Array, at: Vector3, way: Vector3, speed: float) -> void:
	_switch(at)
	var moves: Array = []
	for i in balls.size():
		moves.append(balls[i][2] - _last[i] if _last.size() == balls.size() else Vector3.ZERO)
	_last = balls.map(func(ball: Array) -> Vector3: return ball[2])
	for n in _live:
		var p: Dictionary = _live[n]
		if not p["gone"]:
			_step(p, _hit(p, balls, moves, at), at, way, speed)
	_step_puffs()


func block_at(at: Vector3) -> int:
	for zone in _zones:
		var b: Array = zone[1]
		if at.x < b[0] or at.y < b[1] or at.z < b[2] or at.x > b[3] or at.y > b[4] or at.z > b[5]:
			continue
		if zone[2].any(_in_cell.bind(at)) and not zone[3].any(_in_cell.bind(at)):
			return int(zone[0])
	return -1


## The district of the stage the skater is in: the blocks are numbered one district after the other.
func district() -> int:
	var left := block
	for n in _groups.size():
		if left < int(_groups[n]):
			return n
		left -= int(_groups[n])
	return 0


func _in_cell(cell: Array, at: Vector3) -> bool:
	for k in range(0, 18, 3):
		if (cell[k] - at.x) * cell[k + 18] + (cell[k + 1] - at.y) * cell[k + 19] + (cell[k + 2] - at.z) * cell[k + 20] < 0.0:
			return false
	return true


func _switch(at: Vector3) -> void:
	var now := block_at(at)
	if now >= 0 and now != block:
		_turn_on(now)


func _turn_on(now: int) -> void:
	block = now
	on = [now]
	if now < _near.size():
		on.append_array(_near[now].map(func(k: float) -> int: return int(k)))
	for n in _places.size():
		var shown: bool = _places[n].slice(11).any(func(k: float) -> bool: return on.has(int(k)))
		if shown and not _live.has(n):
			_live[n] = _make(n)
		elif not shown and _live.has(n):
			if _live[n]["node"]:
				_live[n]["node"].queue_free()
			_live.erase(n)


func _make(n: int) -> Dictionary:
	var place: Array = _places[n]
	var key := str(int(place[0]))
	var kind: Dictionary = _kinds[key]
	var p := {"kind": kind, "at": Vector3(place[1], place[2], place[3]), "turn": Vector3(place[4], place[5], place[6]),
			"size": Vector3(place[7], place[8], place[9]), "holder": int(place[10]), "node": null, "parts": [], "rest": [],
			"solid": [], "state": 0, "frame": 0.0, "count": 0, "v": Vector3.ZERO, "spin": Vector3.ZERO, "motion": 0,
			"touched": Vector3.ZERO, "struck": {}, "gone": false}
	var template: Node3D = _templates.get(int(place[0]))
	if template == null:
		return p
	var node: Node3D = template.duplicate()
	node.visible = kind["do"] != "puff"
	add_child(node)
	p["node"] = node
	gather(node, p["parts"])
	for part in p["parts"]:
		p["rest"].append(part.transform)
	if not _solids.has(key):
		_solids[key] = solids_of(kind["hull"])
	p["solid"] = stand(node, _solids[key], "prop " + key)
	if kind["do"] == "loop":
		_pose(p)
	elif kind["do"] == "flip":
		_flip(p)
	elif kind["do"] == "unseen":
		_there(p, false)
	_place(p)
	return p


## Puts the solids of a hull on a node.
static func stand(node: Node3D, solids: Array, what: String) -> Array:
	var shapes := []
	for solid in solids:
		var body := StaticBody3D.new()
		body.collision_layer = solid[0]
		body.collision_mask = 0
		body.set_meta("mask", solid[1])
		body.set_meta("type", solid[2])
		body.set_meta("what", what)
		var shape := CollisionShape3D.new()
		shape.shape = solid[3]
		body.add_child(shape)
		node.add_child(body)
		shapes.append(shape)
	return shapes


static func gather(node: Node, parts: Array) -> void:
	# the objects in the order of the tree, which is the order the motions have them in
	for child in node.get_children():
		if child is Node3D:
			parts.append(child)
			gather(child, parts)


static func solids_of(hull: Array) -> Array:
	var out := []
	for shape in hull:
		if shape[0] != "mesh":
			continue
		var faces := PackedVector3Array()
		var v: Array = shape[3]
		for i in range(0, v.size(), 9):
			for j in [0, 6, 3]:
				faces.append(Vector3(v[i + j], v[i + j + 1], v[i + j + 2]))
		var mesh := ConcavePolygonShape3D.new()
		mesh.backface_collision = int(shape[1]) != 1
		mesh.set_faces(faces)
		out.append([WorldProbe.layer_of(int(shape[1]), int(shape[2])), int(shape[1]), int(shape[2]), mesh])
	return out


## What a scene puts up (FUN_00449030): only if it is near, and gone again with its block.
func appear() -> void:
	for p: Dictionary in _live.values():
		if p["kind"]["do"] == "unseen" and p["node"]:
			_there(p, true)


static func _there(p: Dictionary, there: bool) -> void:
	p["node"].visible = there
	for shape: CollisionShape3D in p["solid"]:
		shape.disabled = not there


func _place(p: Dictionary) -> void:
	var node: Node3D = p["node"]
	if node:
		node.transform = _frame_of(p)


func _frame_of(p: Dictionary) -> Transform3D:
	return Transform3D(Basis.from_euler(p["turn"] * BAMS, EULER_ORDER_ZYX) * Basis.from_scale(p["size"]), p["at"])


# The hit of this tick: {way, speed} of the bone that touched the prop and is nearest to it, or nothing.
func _hit(p: Dictionary, balls: Array, moves: Array, at: Vector3) -> Dictionary:
	var hull: Array = p["kind"]["hull"]
	p["struck"] = {}
	if hull.is_empty() or (p["state"] != 0 and p["kind"]["do"] != "gate") or at.distance_squared_to(p["at"]) >= HIT_RANGE:
		return {}
	var frame := _frame_of(p)
	if absf(frame.basis.determinant()) < 1e-9:
		return {}
	var back := frame.affine_inverse()
	var best := INF
	for i in balls.size():
		var far: float = (balls[i][2] as Vector3).distance_to(p["at"])
		if far < best and _touches(hull, frame, back, balls[i][0], balls[i][1]):
			best = far
			var move: Vector3 = moves[i]
			p["struck"] = {"way": move.normalized(), "speed": move.length()}
	return p["struck"]


func _touches(hull: Array, frame: Transform3D, back: Transform3D, middle: Vector3, radius: float) -> bool:
	var local := back * middle
	for shape in hull:
		match shape[0]:
			"box":
				var low := Vector3.INF
				var high := -Vector3.INF
				for k in range(0, 24, 3):
					var corner := Vector3(shape[1][k], shape[1][k + 1], shape[1][k + 2])
					low = low.min(corner)
					high = high.max(corner)
				if (frame * local.clamp(low, high)).distance_squared_to(middle) <= radius * radius:
					return true
			"ball":
				var other := frame * Vector3(shape[1][0], shape[1][1], shape[1][2])
				if other.distance_to(middle) <= radius + float(shape[2]) * frame.basis.x.length():
					return true
			"mesh":
				var v: Array = shape[3]
				for i in range(0, v.size(), 9):
					var a := Vector3(v[i], v[i + 1], v[i + 2])
					var b := Vector3(v[i + 3], v[i + 4], v[i + 5])
					var c := Vector3(v[i + 6], v[i + 7], v[i + 8])
					if (frame * _nearest(local, a, b, c)).distance_squared_to(middle) <= radius * radius:
						return true
	return false


func _nearest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() > 1e-12:
		normal = normal.normalized()
		var flat := p - normal * normal.dot(p - a)
		if normal.dot((b - a).cross(flat - a)) >= 0.0 and normal.dot((c - b).cross(flat - b)) >= 0.0 \
				and normal.dot((a - c).cross(flat - c)) >= 0.0:
			return flat
	var best := a
	for edge in [[a, b], [b, c], [c, a]]:
		var on := Geometry3D.get_closest_point_to_segment(p, edge[0], edge[1])
		if on.distance_squared_to(p) < best.distance_squared_to(p):
			best = on
	return best


func _step(p: Dictionary, hit: Dictionary, at: Vector3, way: Vector3, speed: float) -> void:
	match p["kind"]["do"]:
		"throw":
			_throw(p, hit)
		"swing":
			_swing(p, hit, way, speed)
		"hold":
			_hold(p, hit, at, way)
		"turn":
			_turn(p, hit, way, speed)
		"door":
			_door(p, at)
		"loop":
			_roll(p)
			_pose(p)
		"gate":
			_gate(p, hit, at)
		"puff":
			p["count"] += 1
			if p["count"] % int(p["kind"]["every"]) == 0:
				_puff(p)
		"flip":
			p["frame"] = 0.0 if p["frame"] + 1.0 > 15.0 else p["frame"] + 1.0
			_flip(p)


func _start(p: Dictionary) -> void:
	p["state"] = 1
	p["frame"] = 0.0
	p["count"] = 0
	hits += 1
	for shape in p["solid"]:
		shape.disabled = true
	if p["kind"].has("sound"):
		sound.call(int(p["kind"]["sound"][0]), int(p["kind"]["sound"][1]))


func _rest(p: Dictionary) -> void:
	p["state"] = 0
	p["frame"] = 0.0
	for shape in p["solid"]:
		shape.disabled = false
	for i in p["parts"].size():
		p["parts"][i].transform = p["rest"][i]


func _remove(p: Dictionary) -> void:
	p["gone"] = true
	if p["node"]:
		p["node"].queue_free()
		p["node"] = null


func _throw(p: Dictionary, hit: Dictionary) -> void:
	var kind: Dictionary = p["kind"]
	if not kind["motions"].is_empty():
		_roll(p)
		_pose(p)
	if p["state"] == 0:
		var by := hit
		if p["holder"] >= 0:
			by = _live[p["holder"]]["struck"] if _live.has(p["holder"]) else {}
		if by.is_empty():
			return
		var shown: float = p["frame"]
		_start(p)
		p["frame"] = shown
		var fast: float = by["speed"] * float(kind["gain"])
		p["v"] = Vector3(by["way"].x * fast, fast * float(kind["up"]), by["way"].z * fast)
		var spin: Array = kind["spin"]
		p["spin"] = Vector3(spin[0], spin[1], spin[2])
		if kind.get("random", false):
			p["spin"] = Vector3(int(randf() * spin[0]), int(randf() * spin[1]), int(randf() * spin[2]))
		return
	var v: Vector3 = p["v"]
	v.y -= GRAVITY
	p["turn"] += p["spin"]
	p["at"] += v
	p["count"] += 1
	var normal: Vector3 = p["touched"]
	if v.y < 0.0 and normal != Vector3.ZERO and p["state"] == 1:
		if kind.get("bounce", "") == "kick":
			v += v.abs() * normal * KICK
			p["spin"] = Vector3(-500.0, 200.0, -500.0)
		elif kind.get("bounce", "") == "flat":
			v.y = -v.y * BOUNCE
			p["spin"] = Vector3(-200.0, 200.0, -300.0)
			p["state"] = 2
	p["v"] = v
	p["touched"] = ground.call(p["at"], TOUCH, TOUCH_MASK) if kind.has("bounce") else Vector3.ZERO
	_place(p)
	if p["count"] > int(kind["ticks"]):
		_remove(p)


# Which side of the prop a direction comes from: positive on the one, negative on the other side of its x axis.
func _side(p: Dictionary, way: Vector3) -> float:
	var yaw: float = p["turn"].y * BAMS
	return way.z * cos(yaw) + way.x * sin(yaw)


func _swing(p: Dictionary, hit: Dictionary, way: Vector3, speed: float) -> void:
	var kind: Dictionary = p["kind"]
	if p["state"] == 0:
		if hit.is_empty() or speed <= float(kind.get("speed", -1.0)):
			return
		if kind.has("slant") and absf(_side(p, way)) <= sin(float(kind["slant"]) * BAMS):
			return
		match kind["side"]:
			"front":
				if _side(p, way) >= 0.0:
					return
			"mirror":
				if not kind.get("plain", false):
					p["size"].z = 1.0 if _side(p, way) < 0.0 else -1.0
			"pair":
				p["motion"] = 0 if _side(p, hit["way"]) <= 0.0 else 1
			"camera":
				p["turn"].y = int(atan2(way.z, -way.x) / BAMS)
		_start(p)
		_place(p)
		return
	p["frame"] += 1.0
	if p["frame"] > _frames(p) - 1:
		_rest(p)
	else:
		_pose(p)


func _hold(p: Dictionary, hit: Dictionary, at: Vector3, way: Vector3) -> void:
	var kind: Dictionary = p["kind"]
	var rate := float(kind.get("rate", 1.0))
	var last := float(_frames(p) - 1)
	match p["state"]:
		0:
			if hit.is_empty():
				return
			var depth: float = absf(p["size"].z)
			var yaw: float = p["turn"].y * BAMS
			match kind["side"]:
				"pair":
					p["motion"] = 0 if _side(p, hit["way"]) <= 0.0 else 1
				"mirror":
					p["size"].z = -1.0 if (_side(p, hit["way"]) > 0.0) != kind.get("flip", false) else 1.0
				"facing":
					p["size"].z = -depth if way.x * sin(yaw) + way.z * cos(yaw) > 0.0 else depth
				"behind":
					p["size"].z = -depth if way.x * sin(yaw) + way.z * cos(yaw) <= 0.0 else depth
			_start(p)
			_place(p)
		1:
			p["frame"] += rate
			if p["frame"] >= last:
				p["frame"] = 0.0 if kind.get("rest", false) else last
				p["state"] = 2
			_pose(p)
		2:
			p["count"] += 1
			if kind.has("back") and at.distance_squared_to(p["at"]) > float(kind["back"]):
				p["state"] = 3
			elif kind.has("gone"):
				_fade(p)
		3:
			p["frame"] = maxf(p["frame"] - rate, 0.0)
			_pose(p)
			if p["frame"] <= 0.0:
				_rest(p)


func _fade(p: Dictionary) -> void:
	var kind: Dictionary = p["kind"]
	var left := int(kind["gone"]) - int(p["count"])
	if left < 0:
		_remove(p)
	elif kind.has("blink") and left < int(kind["blink"]):
		p["node"].visible = (int(kind["blink"]) - left) % 7 >= 3
	elif kind.has("fade"):
		_clear(p["parts"], clampf(1.0 - float(p["count"]) / float(kind["fade"]), 0.0, 1.0))


func _clear(parts: Array, alpha: float) -> void:
	for part in parts:
		if part is MeshInstance3D:
			Fade.one(part, 1.0 - alpha)


func _turn(p: Dictionary, hit: Dictionary, way: Vector3, speed: float) -> void:
	var kind: Dictionary = p["kind"]
	if p["state"] == 0 and not hit.is_empty() and speed > float(kind.get("speed", -1.0)) \
			and absf(_side(p, way)) > sin(float(kind["slant"]) * BAMS):
		p["spin"] = Vector3(0.0, float(kind["step"]) * (-1.0 if _side(p, way) < 0.0 else 1.0), 0.0)
		_start(p)
	elif p["state"] == 1:
		p["turn"] += p["spin"]
		p["count"] += 1
		_place(p)
		if p["count"] >= int(kind["ticks"]):
			p["state"] = 2


func _door(p: Dictionary, at: Vector3) -> void:
	var near: bool = at.distance_squared_to(p["at"]) < float(p["kind"]["near"])
	match p["state"]:
		0:
			if near:
				_start(p)
		1:
			p["frame"] = minf(p["frame"] + 1.0, _frames(p) - 1)
			_pose(p)
			if p["frame"] >= _frames(p) - 1:
				p["state"] = 2
		2:
			if at.distance_squared_to(p["at"]) > float(p["kind"]["near"]):
				p["state"] = 3
		3:
			p["frame"] = maxf(p["frame"] - 1.0, 0.0)
			_pose(p)
			if p["frame"] <= 0.0:
				_rest(p)


func _gate(p: Dictionary, hit: Dictionary, at: Vector3) -> void:
	# opens towards the skater when he comes near below it, and wide when he touches it
	var low := at.y < GATE_HEIGHT
	var flat := Vector2(at.x - p["at"].x, at.z - p["at"].z).length_squared()
	var last := float(_frames(p) - 1)
	var touched := not hit.is_empty()
	match p["state"]:
		0:
			p["frame"] = GATE_REST
			p["state"] = 1
		1:
			if touched:
				_gate_sound(p, "open")
				p["state"] = 5
			elif low and flat < GATE_NEAR:
				_gate_sound(p, "slide")
				p["state"] = 2
		2:
			p["frame"] = maxf(p["frame"] - 1.0, 0.0)
			if p["frame"] <= 0.0:
				p["state"] = 3
		3:
			if touched or flat > GATE_NEAR:
				_gate_sound(p, "slide")
				p["state"] = 4
		4:
			p["frame"] += 1.0
			if p["frame"] > GATE_REST:
				p["frame"] = GATE_REST
				_gate_sound(p, "shut")
				p["state"] = 1
		5:
			p["frame"] += 1.0
			if p["frame"] >= GATE_STOP and p["frame"] - 1.0 < GATE_STOP:
				_gate_sound(p, "stop")
			if p["frame"] > last:
				p["frame"] = last
				p["state"] = 6
		6:
			if low:
				_gate_sound(p, "open")
				p["state"] = 7
		7:
			p["frame"] -= 2.0
			if p["frame"] < GATE_REST:
				p["frame"] = GATE_REST
				_gate_sound(p, "stop")
				p["state"] = 1
	_pose(p)


func _gate_sound(p: Dictionary, name: String) -> void:
	var which: Array = p["kind"]["sounds"][name]
	sound.call(int(which[0]), int(which[1]))


func _frames(p: Dictionary) -> int:
	var motions: Array = p["kind"]["motions"]
	return int(motions[p["motion"]]["frames"]) if p["motion"] < motions.size() else 1


func _roll(p: Dictionary) -> void:
	p["frame"] = 0.0 if p["frame"] + 1.0 > _frames(p) - 1 else p["frame"] + 1.0


func _pose(p: Dictionary) -> void:
	# a channel the motion leaves out keeps the value of the object; half frames lie between two keys
	var motions: Array = p["kind"]["motions"]
	if p["motion"] >= motions.size() or p["node"] == null:
		return
	var nodes: Array = motions[p["motion"]]["nodes"]
	pose(p["parts"], p["rest"], nodes, p["frame"])


## Puts the parts of a model as a motion has them at a frame.
static func pose(parts: Array, rests: Array, nodes: Array, frame: float) -> void:
	for i in mini(nodes.size(), parts.size()):
		var entry: Dictionary = nodes[i]
		if entry.is_empty():
			continue
		var rest: Transform3D = rests[i]
		var basis := rest.basis.orthonormalized() if not entry.has("ang") else Basis.from_euler(_key(entry["ang"], frame, true) * BAMS, EULER_ORDER_ZYX)
		var size := rest.basis.get_scale() if not entry.has("scl") else _key(entry["scl"], frame, false)
		parts[i].transform = Transform3D(basis * Basis.from_scale(size), rest.origin if not entry.has("pos") else _key(entry["pos"], frame, false))


static func _key(keys: Array, frame: float, angles: bool) -> Vector3:
	var k := clampi(int(frame), 0, keys.size() - 1)
	var a := Vector3(keys[k][0], keys[k][1], keys[k][2])
	var part := frame - k
	if part <= 0.0 or k + 1 >= keys.size():
		return a
	var b := Vector3(keys[k + 1][0], keys[k + 1][1], keys[k + 1][2])
	if angles:
		for axis in 3:
			b[axis] = a[axis] + wrapf(b[axis] - a[axis], -32768.0, 32768.0)
	return a.lerp(b, part)


func _flip(p: Dictionary) -> void:
	var pictures := int(p["kind"]["pictures"])
	for i in p["node"].get_child_count():
		p["node"].get_child(i).visible = i % pictures == int(p["frame"])


func _puff(p: Dictionary) -> void:
	var node: Node3D = _templates[int(_places[_live.find_key(p)][0])].duplicate()
	node.visible = true
	add_child(node)
	var parts: Array = []
	gather(node, parts)
	_puffs.append({"node": node, "parts": parts, "at": p["at"], "size": 0.5, "age": 0, "kind": p["kind"]})
	_show_puff(_puffs.back())


func _step_puffs() -> void:
	for puff in _puffs:
		puff["age"] += 1
		puff["at"].y += PUFF_RISE
		puff["size"] += float(puff["kind"]["grow"])
		_show_puff(puff)
		if puff["age"] >= PUFF_LIFE:
			puff["node"].queue_free()
	_puffs = _puffs.filter(func(puff: Dictionary) -> bool: return puff["age"] < PUFF_LIFE)


func _show_puff(puff: Dictionary) -> void:
	var camera := get_viewport().get_camera_3d()
	var basis := camera.global_basis.orthonormalized() if camera else Basis.IDENTITY
	puff["node"].transform = Transform3D(basis * Basis.from_scale(Vector3.ONE * puff["size"]), puff["at"])
	_clear(puff["parts"], 1.0 - puff["age"] * float(puff["kind"]["fade"]))
