class_name Escape
extends Node3D
# The way out after a chase (event 0x1F, FUN_004A2A00): from the moment somebody goes for the skater the sign points along the way to
# the nearest exit, and once he is through one nobody attacks him as long as he stays there.
const LASTS := 900                     # after so many ticks it is over as soon as nobody is after him
const TOLD := 150                      # so long the sign has its text
const CALM := 150                      # and so long he is left alone at least
const MOST := 15                       # places a step of the search can have (FUN_004A2390)
const CLOSE := 10.0                    # how far behind the eye the exit may be and still count as in front (DAT_00619524)
const NOBODY := 10000.0

var over := false                      # he got away (flag 1, 0x976C10)
var runs := false                      # flag 2
var kind := -1                         # who was nearest to him, and how many they are
var count := 0
var exit := -1
var _route := {}
var _chased := false
var _far := NOBODY
var _ticks := 0
var _shown := 0
var _now: Vector3
var _was: Vector3
var _path: Array[int] = []             # the places from the exit back to the one he is at (0x976BD0)
var _exit_of := {}                     # place -> exit
var _at_exit := false                  # the exit is the next place (flag 8)
var _in_front := false                 # flag 4
var _arrows := Node3D.new()
var _flare: Node3D


func _ready() -> void:
	add_child(_arrows)
	_arrows.visible = false


## Another way out, or none any more (FUN_004A18A0).
func start(route: Dictionary, signs: WaySign) -> void:
	_route = route
	for node in _arrows.get_children():
		node.queue_free()
	if _flare:
		_flare.queue_free()
		_flare = null
	if route.is_empty():
		runs = false
		exit = -1
		_arrows.visible = false
		signs.say(WaySign.GONE)
		return
	for way in route["exits"]:
		for a in way["arrows"]:
			var arrow := Assets.model("models/exit.glb")
			_arrows.add_child(arrow)
			arrow.transform = Transform3D(Basis(Vector3.BACK, -Skater.bams_rad(int(a[5]))) * Basis(Vector3.UP, Skater.bams_rad(int(a[4]))) * Basis(Vector3.RIGHT, -Skater.bams_rad(int(a[3]))) * Basis.from_scale(Vector3(a[6], a[7], a[8])), Vector3(a[0], a[1], a[2]))
			var player := Assets.player_of(arrow)
			player.get_animation(player.get_animation_list()[0]).loop_mode = Animation.LOOP_LINEAR
			player.play(player.get_animation_list()[0])
	if route["flare"]:
		_flare = Assets.model("models/flare.glb")
		add_child(_flare)


## Somebody goes for him: the nearest one counts (FUN_004A1840).
func chased_by(who: int, many: int, far: float) -> void:
	if over or far >= _far:
		return
	kind = who
	count = many
	_far = far
	_chased = true


func tick(at: Vector3, signs: WaySign, camera: Camera3D) -> void:
	if _route.is_empty():
		return
	_was = _now
	_now = at
	var said := signs.state
	if over:
		_ticks += 1
		if _ticks > CALM:
			signs.say(WaySign.GONE)
			var way: Dictionary = _route["exits"][exit] if exit >= 0 and exit < _route["exits"].size() else {}
			if way.is_empty() or way["line"] or not inside(way["corners"], _now):
				over = false
		return
	if not runs:
		if _chased:
			runs = true
			_path.clear()
			_ticks = 0
			_seek(signs, said)
	else:
		_ticks += 1
		if _ticks <= LASTS or _chased:
			if not _seek(signs, said):
				_shown = 0 if said == WaySign.GO else _shown + 1
				if said != WaySign.GO:
					signs.say(WaySign.ESCAPE if _shown < TOLD else WaySign.POINTS)
			else:
				runs = false
				over = true
				_ticks = 0
				if said != WaySign.GO:
					signs.say(WaySign.ESCAPED)
		else:
			runs = false
			signs.say(WaySign.GONE)
	_far = NOBODY
	_chased = false
	_arrows.visible = runs
	if runs and _at_exit:
		# FUN_004A1A60: over the exit when that is in front of the camera
		var to := Vector3(_route["exits"][exit]["at"][0], _route["exits"][exit]["at"][1], _route["exits"][exit]["at"][2]) - camera.global_position
		var front := to.dot(-camera.global_basis.z) >= -CLOSE
		if front != _in_front:
			_in_front = front
			signs.lead(WaySign.COMES if front else WaySign.LEAVES)


func _seek(signs: WaySign, said: int) -> bool:
	# FUN_004A2890: whether he is through an exit; if not the sign points to the next place
	var exits: Array = _route["exits"]
	for n in exits.size():
		if _crosses(exits[n]["corners"]) if exits[n]["line"] else inside(exits[n]["corners"], _now):
			exit = n
			return true
	var next := _next()
	_at_exit = next[1] and next[0] >= 0
	if next[0] < 0:
		return false
	if _at_exit:
		exit = _exit_of[next[0]]
	var to: Array = exits[exit]["at"] if _at_exit else _route["places"][next[0]]["at"]
	var goal := Vector3(to[0], to[1], to[2])
	if said == WaySign.GONE:
		signs.point(WaySign.ESCAPE, goal)
	elif said != WaySign.GO:
		signs.target = goal
	return false


## Whether a place is over an area of four corners, between the heights of its first two (FUN_004A1C30).
static func inside(corners: Array, at: Vector3) -> bool:
	if corners[0][1] != corners[1][1] and (at.y < corners[0][1] or at.y > corners[1][1]):
		return false
	return _over(corners[0], corners[1], corners[2], at) or _over(corners[3], corners[1], corners[2], at)


static func _over(a: Array, b: Array, c: Array, at: Vector3) -> bool:
	var to := [a, b, c].map(func(p: Array) -> Vector2: return Vector2(p[0] - at.x, p[2] - at.z))
	var sides := [to[0].cross(to[1]), to[1].cross(to[2]), to[2].cross(to[0])]
	return sides.min() >= 0.0 or sides.max() <= 0.0


func _crosses(corners: Array) -> bool:
	# FUN_004A21A0: over the line between the first two corners, one way only
	if corners[0][1] != corners[1][1] and (_now.y < corners[0][1] or _now.y > corners[1][1]):
		return false
	var a := Vector2(corners[0][0], corners[0][2])
	var b := Vector2(corners[1][0], corners[1][2])
	var from := Vector2(_was.x, _was.z)
	var to := Vector2(_now.x, _now.z)
	return Geometry2D.segment_intersects_segment(a, b, from, to) != null and (b - a).cross(to - from) <= 0.0


func _within(record: Dictionary) -> bool:
	return Vector2(_now.x - record["at"][0], _now.z - record["at"][2]).length_squared() <= float(record["reach"]) and inside(record["corners"], _now)


func _next() -> Array:
	# FUN_004A2750: the next place on the way, and whether it is the last one
	if _path.is_empty():
		_find(-1)
	else:
		var here := _place_here()
		if here >= 0 and here != _path[-1]:
			if _path.size() > 1 and here == _path[-2]:
				_path.pop_back()
			else:
				_find(here)
	return [_path[-2], false] if _path.size() > 1 else [_path[0], true]


func _place_here() -> int:
	var places: Array = _route["places"]
	for n in places.size():
		if _within(places[n]):
			return n
	return -1


func _around() -> Array[int]:
	# FUN_004A2010: the place he is at, or the two he is between, or the nearest one
	var here := _place_here()
	if here >= 0:
		return [here]
	for way in _route["between"]:
		if _within(way):
			var ends: Array[int] = [int(way["ends"][0])]
			if int(way["ends"][1]) >= 0:
				ends.append(int(way["ends"][1]))
			return ends
	var far: Array = _route["places"].map(func(p: Dictionary) -> float: return Vector2(_now.x - p["at"][0], _now.z - p["at"][2]).length_squared())
	return [far.find(far.min())]


func _find(start: int) -> void:
	# FUN_004A2390: the shortest way to an exit, all the ways a step at a time
	var places: Array = _route["places"]
	_exit_of.clear()
	for n in _route["exits"].size():
		_exit_of[int(_route["exits"][n]["place"])] = n
	var level: Array[int] = [start]
	if start < 0:
		level = _around()
	var first := level[0]
	var other := level[1] if level.size() > 1 else -1
	var far := {first: 0.0}
	var from := {}
	if other >= 0:
		for n in level:
			far[n] = _now.distance_to(Vector3(places[n]["at"][0], places[n]["at"][1], places[n]["at"][2]))
	var least := -1.0
	while true:
		var next: Array[int] = []
		for n in level:
			if _exit_of.has(n):
				if far[n] <= least:
					_path = [n]
					while _path[-1] != first and _path[-1] != other:
						_path.append(from[_path[-1]])
					if other >= 0:
						_path.append(other if _path[-1] == first else first)
					return
				next.append(n)
				continue
			for link in places[n]["links"]:
				var to := int(link[0])
				if not far.has(to) or far[n] + float(link[1]) < far[to]:
					far[to] = far[n] + float(link[1])
					from[to] = n
					next.append(to)
		if next.is_empty() or next.size() > MOST:
			_path = [-1]
			return
		least = next.map(func(n: int) -> float: return far[n]).min()
		level = next
