class_name SkateMirror
extends Node3D
# The figure of a skater once more, upside down below a floor that mirrors (FUN_004E18E0).
const DEEP := 100.0                    # how far down such a floor is looked for (FUN_004DFCE0)
const LAYER := 8
const KINDS := [7]                     # 0x900374

var _skater: Skater
var _twin: Node3D
var _bones: Skeleton3D


func _init(skater: Skater) -> void:
	_skater = skater
	top_level = true
	visible = false


func tick() -> void:
	var at := _skater.global_position
	var hit := _skater.probe.ground(at + Vector3.UP * SkateEffects.WATER_ABOVE, at + Vector3.UP * (SkateEffects.WATER_ABOVE - DEEP), LAYER) if _skater.probe.typed else {}
	visible = not hit.is_empty() and WorldProbe.type_of(hit) in KINDS
	if not visible:
		return
	if _twin == null:
		_twin = Assets.model(str(Assets.json("skaters")["skaters"][_skater.character]["file"]))
		add_child(_twin)
		_bones = _twin.find_children("*", "Skeleton3D", true, false)[0]
	var floor_at: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var turn := _skater.shown_turn()
	var flip := Basis(Vector3.RIGHT - 2.0 * normal.x * normal, Vector3.UP - 2.0 * normal.y * normal, Vector3.BACK - 2.0 * normal.z * normal)
	global_transform = Transform3D(flip * turn, Vector3(floor_at.x, 2.0 * floor_at.y - at.y, floor_at.z))
	_twin.transform = _skater.model.transform
	var from := _skater.anim.skeleton()
	for i in from.get_bone_count():
		_bones.set_bone_pose(i, from.get_bone_pose(i))
