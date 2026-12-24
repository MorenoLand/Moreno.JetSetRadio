class_name Post
extends Node3D
# Guards who stand at fixed places (FUN_00526180) and when they shoot (FUN_004F8370): as long as the test that wakes them holds.
const ANYWHERE := [8, 10, 24, 27]        # the kinds that shoot wherever the player is
const LIGHTS := {"patrol_car": [[Vector3(0.0, 17.48, -14.127), Vector3(0.0, 14.35, -14.127)]],     # 0x90959C, 0x9095B4 and 0x9095CC
	"wagon": [[Vector3(0.0, 34.96, 44.55), Vector3(0.0, 32.33, 44.55)], [Vector3(0.0, 34.96, -44.69), Vector3(0.0, 32.33, -44.69)]]}
enum {STARTS, HIDDEN, WATCHES, ATTACKS, ENDS, LEAVES}
enum {READY, WAITS, BEGINS, FIRES}

var player: Skater
var police: Police
var kind: int
var attacks := false                   # flag 2
var leaving := false                   # flag 0x10
var gone := false
var at: Vector3
var turn := 0
var members: Array = []
var numbers: Dictionary
var vehicles: Array = []               # what stands there with them: {node, shapes, hidden, off}
var _state := STARTS
var _attack := READY
var _wake: int
var _near: Array
var _was: Vector3
var _ticks := 0
var _between := 0
var _salvo := false                    # flag 0x80000000
var _shooters := 0                     # +0x9C
var _next := 0


func setup(owner_police: Police, data: Dictionary, skater: Skater) -> void:
	police = owner_police
	player = skater
	kind = int(data["kind"])
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	numbers = made["numbers"]
	_wake = int(data["wake"])
	_near = data["near"]
	var place: Array = data["place"]
	at = Vector3(place[0], place[1], place[2])
	turn = Skater.wrap_bams(int(data["turn"][1]) + 0x8000)
	_was = player.global_position
	for post in data["posts"]:
		if int(post[4]) != 0:
			vehicles.append(_vehicle(post))
			continue
		var guard := Guard.new()
		add_child(guard)
		guard.setup(self, made, Vector3(post[0], post[1], post[2]), Skater.wrap_bams(int(post[3]) + 0x8000))
		members.append(guard)


func _vehicle(post: Array) -> Dictionary:
	# FUN_004F9D90 and FUN_004FB240
	var what := "agent_car" if kind == 29 else "patrol_car" if int(post[4]) == 1 else "wagon"
	var made: Dictionary = Assets.json("enemies")["vehicles"][what]
	var node := Assets.model(str(made["file"]))
	add_child(node)
	node.position = Vector3(post[0], post[1], post[2])
	node.rotation.y = float(int(post[3]) + 0x8000) / 65536.0 * TAU
	var shapes := StageProps.stand(node, StageProps.solids_of(made["hull"]), "vehicle")
	for shape in shapes:
		shape.disabled = true
	node.visible = false
	for ends: Array in LIGHTS.get(what, []) if kind in [26, 27] else []:
		police.light("car", node, ends, func() -> Transform3D: return node.global_transform)
	return {"node": node, "shapes": shapes, "hidden": true, "off": false}


func _vehicle_tick(vehicle: Dictionary) -> void:
	# FUN_004F8DE0: it appears and goes away where the camera does not look
	if vehicle["off"]:
		return
	if police.seen(vehicle["node"].global_position, float(numbers["shown"])):
		vehicle["off"] = vehicle["hidden"] and leaving
	else:
		vehicle["hidden"] = false
		vehicle["off"] = leaving
	var there: bool = not (vehicle["hidden"] or vehicle["off"])
	vehicle["node"].visible = there
	for shape: CollisionShape3D in vehicle["shapes"]:
		shape.disabled = not there


func bodies() -> Array:
	return members


func dismiss() -> void:
	leaving = true


func tick() -> void:
	if leaving:
		_state = LEAVES
		if members.all(func(m: Guard) -> bool: return m.off) and vehicles.all(func(v: Dictionary) -> bool: return v["off"]):
			gone = true
			return
	_watches()
	for member in members:
		member.tick()
	for vehicle in vehicles:
		_vehicle_tick(vehicle)
	_was = player.global_position


## Where the attack is led from.
func here() -> Vector3:
	return at


func _watches() -> void:
	match _state:
		STARTS:
			_state = HIDDEN
		HIDDEN:
			if members.is_empty() or members.any(func(m: Node3D) -> bool: return not m.hidden):
				_state = WATCHES
		WATCHES:
			if police.box >= 0 and not police.escape.over and _wakes():
				attacks = true
				_state = ATTACKS
		ATTACKS:
			# FUN_00526520
			turn = Officer.bearing(player.global_position - at)
			if police.escape.over or not attacks or not _wakes():
				attacks = false
				_state = ENDS
		ENDS:
			_state = WATCHES
	_direct()
	_ticks += 1


func _wakes() -> bool:
	return police.wakes(self, _wake, _near, turn, _was)


func _direct() -> void:
	match _attack:
		READY:
			_attack = WAITS
		WAITS:
			# FUN_004F8470: one post of a kind attacks at a time
			if members.is_empty() or _ticks < int(numbers["salvo"]) or not attacks:
				return
			if police.posts.any(func(p: Post) -> bool: return p != self and p.kind == kind and p.attacks):
				attacks = false
				return
			if members.any(func(m: Node3D) -> bool: return m.shoots):
				attacks = false
				_ticks = 0
				return
			_attack = BEGINS
		BEGINS:
			_next = 0
			_between = 0
			_shooters = int(numbers["most"])
			_attack = FIRES
			police.voices.tell(self, kind, EnemyVoices.WARNS, 1, Squad.WARN_VOICE)
		FIRES:
			_fire()


func _fire() -> void:
	# FUN_004F85F0
	if leaving or not attacks:
		_attack = READY
		_salvo = false
		attacks = false
		return
	if _ticks >= int(numbers["salvo"]):
		_ticks = 0
		_salvo = true
		police.voices.tell(self, kind, EnemyVoices.SENDS, 1, Squad.SEND_VOICE)
		_shooters = int(numbers["most"])
	if not _salvo:
		var away := player.global_position - here()
		if police.escape.over or police.box < 0 and not kind in ANYWHERE or Vector2(away.x, away.z).length() > float(numbers["range"]):
			attacks = false
		return
	if _shooters < 1 or _next >= members.size():
		_salvo = false
		_next = 0
		return
	_between += 1
	if _between >= int(numbers["between"]):
		_between = 0
		if members[_next].placed:
			members[_next].shoots = true
			_shooters -= 1
		_next += 1
