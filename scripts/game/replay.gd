class_name Replay
extends RefCounted
# What the last three seconds looked like, to be seen once more from another place (event 0xF, FUN_004C2390). The game keeps what it drew
# in 90 lists (FUN_00493450) and draws those while nothing else moves, the oldest first; here it is where every node stood and the poses.
const LENGTH := 90
const SLIDES := 15                     # ticks the black bars take (FUN_00458680 with half a second)

var bars: Array[ColorRect] = []
var _root: Node
var _still: Array                      # what never moves
var _kept: Array[Dictionary] = []      # the newest last
var _now: Dictionary = {}
var _shot: Array = []                  # eye, roll, wide
var _left := 0
var _view: Array = []                  # the camera of the game: place, angle
var _out := 0


func _init(root: Node, still: Array) -> void:
	_root = root
	_still = still


func plays() -> bool:
	return not _shot.is_empty()


## One more tick to remember, and the point the skater was looked at.
func keep(look: Vector3) -> void:
	_kept.append(_taken(look))
	if _kept.size() > LENGTH:
		_kept.pop_front()


func begin(shot: Array, camera: Camera3D, layer: Node) -> void:
	_view = [camera.transform, camera.fov]
	_shot = shot
	_left = LENGTH
	_now = _taken(Vector3.ZERO, true)
	for bar in bars:
		bar.queue_free()
	bars.clear()
	for low in [false, true]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_FULL_RECT)
		bars.append(bar)
		layer.add_child(bar)
		layer.move_child(bar, 0)
	_slide(0)


## The next of the old ticks, seen by the camera; what is there now is put back after the last.
func tick(camera: Camera3D) -> void:
	_left -= 1
	if _left < 0:
		_show(_now)
		camera.transform = _view[0]
		camera.fov = _view[1]
		_shot = []
		_now = {}
		_out = SLIDES
		return
	_slide(mini(LENGTH - _left, SLIDES))
	# a tick that is not there yet is empty in the game; the first one that is stands for it
	var at: Dictionary = _kept[maxi(_kept.size() - 1 - _left, 0)]
	_show(at)
	camera.position = Vector3(_shot[0], _shot[1], _shot[2])
	if camera.position.distance_to(at["look"]) > 0.001:
		camera.look_at(at["look"])
	camera.rotate_object_local(Vector3.BACK, -Skater.bams_rad(int(_shot[3])))
	camera.fov = Assets.vertical_fov(Skater.bams_rad(int(_shot[4])))


## The bars leave while the game goes on.
func leave() -> void:
	if _out <= 0:
		return
	_out -= 1
	_slide(_out)
	if _out == 0:
		for bar in bars:
			bar.queue_free()
		bars.clear()


func _slide(at: int) -> void:
	var share := sin(PI * 0.5 * at / SLIDES)
	bars[0].anchor_bottom = Closing.BAR_HIGH / Closing.HEIGHT * share
	bars[1].anchor_top = 1.0 - Closing.BAR_LOW / Closing.HEIGHT * share


func _taken(look: Vector3, hidden := false) -> Dictionary:
	# with what is hidden for the present, as an old tick may still show it
	var out := {"look": look, "nodes": [], "shown": PackedByteArray(), "places": [], "poses": []}
	for node in _root.get_children():
		if node is Node3D and not node in _still and not node is Camera3D and not node is Light3D:
			_gather(node, out, hidden)
	return out


func _gather(node: Node3D, out: Dictionary, hidden: bool) -> void:
	var pose: Array[Transform3D] = []
	out["nodes"].append(node)
	out["shown"].append(int(node.visible))
	out["places"].append(node.transform)
	out["poses"].append(pose)
	if not node.visible and not hidden:
		return
	if node is Skeleton3D:
		var bones := node as Skeleton3D
		pose.resize(bones.get_bone_count())
		for bone in pose.size():
			pose[bone] = bones.get_bone_pose(bone)
		return
	for child in node.get_children():
		if child is Node3D and not child is StaticBody3D and not child is CollisionShape3D:
			_gather(child, out, hidden)


func _show(kept: Dictionary) -> void:
	var there := {}
	for node in kept["nodes"]:
		if is_instance_valid(node):
			there[node.get_instance_id()] = true
	# what has come since is not there yet
	for node in _now["nodes"]:
		if is_instance_valid(node) and not there.has(node.get_instance_id()):
			node.visible = false
	for i in kept["nodes"].size():
		if not is_instance_valid(kept["nodes"][i]):
			continue
		var node: Node3D = kept["nodes"][i]
		node.visible = kept["shown"][i] == 1
		node.transform = kept["places"][i]
		var pose: Array[Transform3D] = kept["poses"][i]
		for bone in pose.size():
			(node as Skeleton3D).set_bone_pose(bone, pose[bone])
