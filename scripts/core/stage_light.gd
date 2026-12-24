class_name StageLight
extends RefCounted
# The light of a stage: a colour for the lit side of the figures, one for the other side, and the way it goes, which the shadows follow.
# Every block of a stage has its own (tools/lights.py); it goes over to that of another block when the skater comes into it.

var way := Vector3(-1.0, -1.0, -1.0)
var color := Vector3.ONE * 255.0
var shade := Vector3(138.0, 138.0, 170.0)

var _blocks: Array = []
var _ticks := 0
var _left := 0
var _step: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func _init(stage: String, block: int) -> void:
	var known: Dictionary = Assets.json("lights").get(stage, {})
	_blocks = known.get("blocks", [])
	_ticks = int(known.get("ticks", 0))
	if known:
		var at := _parts(_blocks[block] if block >= 0 and block < _blocks.size() else known["start"])
		color = at[0]
		shade = at[1]
		way = at[2]


## FUN_004B5910: from what it is now to the light of the block.
func enter(block: int) -> void:
	if block < 0 or block >= _blocks.size():
		return
	var to := _parts(_blocks[block])
	_left = _ticks
	_step = [(to[0] - color) / _ticks, (to[1] - shade) / _ticks, (to[2] - way) / _ticks]


## FUN_004B59B0
func tick() -> void:
	if _left > 0:
		_left -= 1
		color += _step[0]
		shade += _step[1]
		way += _step[2]


func _parts(from: Array) -> Array[Vector3]:
	return [Vector3(from[0], from[1], from[2]), Vector3(from[3], from[4], from[5]), Vector3(from[6], from[7], from[8])]
