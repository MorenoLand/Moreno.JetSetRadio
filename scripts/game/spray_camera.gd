class_name SprayCamera
extends RefCounted
# The camera of a large spot (FUN_004D1F30, the choice in FUN_004E4440 and FUN_004A6B50). Every step takes the next of the motions the spot
# allows, from an order shuffled when the spraying begins, and plays it about the skater in the turn of the spot. When somebody stands
# in one of the volumes round the spot as the step begins, the eye goes to the place of that volume instead and swings from them to the skater.
const FAR := 200.0                     # the angle of view that shows the one who was seen, by how far they are from the eye
const NEAR := 20.0
const NARROW := 0x71C
const WIDE := 0x4000

var others := Callable()               # who can be seen: their places
var eye := Vector3.ZERO
var look := Vector3.ZERO
var roll := 0.0
var fov := 0.0                         # across, in radians
var _order: Array = range(24)
var _at := 0
var _number := -1
var _shown := -1
var _frame := 0
var _found := {}                       # {eye, target, fov, seconds} of the volume somebody stands in
var _held := {}                        # the one this step is shown from
var _seen := {}                        # what it began with
var _way := 0.0


func begin(sp: Dictionary, at: Vector3) -> void:
	# FUN_004E4AE0
	_order = range(24)
	for i in 24:
		var other := randi() % 24
		var kept: int = _order[other]
		_order[other] = _order[i]
		_order[i] = kept
	_at = 0
	_shown = -1
	watch(sp, at)


func step(sp: Dictionary) -> void:
	var allowed := int(sp["data"]["mask"])
	for i in 24:
		_at = (_at + 1) % 24
		if allowed >> int(_order[_at]) & 1:
			_number = _order[_at]
			break
	_held = _found


## Looks for the nearest one that stands in a volume of the spot.
func watch(sp: Dictionary, at: Vector3) -> void:
	_found = {}
	if not others.is_valid() or (sp["data"].get("watch", []) as Array).is_empty():
		return
	var frame: Transform3D = sp.get("carried", Transform3D.IDENTITY)
	var back := frame.affine_inverse()
	var nearest := INF
	var places: Array = others.call()
	for view: Dictionary in sp["data"]["watch"]:
		for place: Vector3 in places:
			var here := back * place
			if place.distance_to(at) < nearest and (view["volume"] as Array).all(func(v: Array) -> bool: return Vector3(v[3], v[4], v[5]).dot(here - Vector3(v[0], v[1], v[2])) <= 0.0):
				nearest = place.distance_to(at)
				_found = {"eye": frame * Vector3(view["eye"][0], view["eye"][1], view["eye"][2]), "target": place, "fov": int(view["fov"]), "seconds": float(view["seconds"])}


func tick(sp: Dictionary, skater: Skater) -> void:
	if _shown != _number:
		_shown = _number
		_frame = 0
		if not _held.is_empty():
			var away: float = (_held["target"] as Vector3).distance_to(_held["eye"])
			_seen = {"eye": _held["eye"], "target": _held["target"], "from": NARROW if away > FAR else NARROW + int((1.0 - (away - NEAR) / (FAR - NEAR)) * (WIDE - NARROW)) if away >= NEAR else WIDE,
					"fov": _held["fov"], "pace": 1.0 / (float(_held["seconds"]) * 30.0)}
			_way = 0.0
	if not _held.is_empty():
		eye = _seen["eye"]
		look = (_seen["target"] as Vector3).lerp(skater.global_position + skater.basis.y * ChaseCamera.CHEST, _way)
		roll = 0.0
		fov = Skater.bams_rad(int((int(_seen["fov"]) - int(_seen["from"])) * _way) + int(_seen["from"]))
		_way = minf(_way + float(_seen["pace"]), 1.0)
		return
	var path: Dictionary = Assets.json("spray_views")[_number]
	var turn: Array = sp["data"]["turn"]
	var basis: Basis = (sp.get("carried", Transform3D.IDENTITY) as Transform3D).basis * Basis(Vector3(turn[0][0], turn[0][1], turn[0][2]), Vector3(turn[1][0], turn[1][1], turn[1][2]), Vector3(turn[2][0], turn[2][1], turn[2][2]))
	eye = skater.global_position + basis * at_frame(path["position"], _frame)
	look = skater.global_position + basis * at_frame(path["target"], _frame)
	roll = at_frame(path["roll"], _frame).x
	fov = at_frame(path["fov"], _frame).x
	_frame = mini(_frame + 1, int(path["frames"]) - 1)


## The value of a channel of a camera motion at a frame.
static func at_frame(keys: Array, frame: int) -> Vector3:
	var n := 0
	while n + 1 < keys.size() and float(keys[n + 1][0]) <= frame:
		n += 1
	var value := func(key: Array) -> Vector3: return Vector3(key[1], key[2], key[3]) if key.size() > 2 else Vector3(key[1], 0.0, 0.0)
	if n + 1 >= keys.size() or float(keys[n][0]) >= frame:
		return value.call(keys[n])
	return value.call(keys[n]).lerp(value.call(keys[n + 1]), (frame - float(keys[n][0])) / (float(keys[n + 1][0]) - float(keys[n][0])))
