class_name Face
extends RefCounted
# The eyes and the mouth of a character, a figure of its own on the head (FUN_004CE390, FUN_004CE8E0; in the scenes FUN_00422E30, FUN_00423070).

enum {HURT, SPEAKS, EVERYDAY}

const HEAD := 11                       # the object of the body that carries it
const SPEAKS_FROM := 130               # where a scene begins the motion of somebody who speaks

var _figure: Figure
var _frames: Array = []
var _motion := -1
var _frame := 0


static func on(body: Skeleton3D, character: Dictionary) -> Face:
	var frames: Array = character.get("face", [])
	if frames.is_empty():
		return null
	var face := Face.new()
	var file := str(character["file"]).replace(".glb", "_face.glb")
	var model := Assets.model(file)
	var head := BoneAttachment3D.new()
	head.bone_idx = body.find_bone("%s_part%02d" % [character["name"], HEAD])
	head.add_child(model)
	body.add_child(head)
	face._figure = Figure.of(model, file, frames)
	face._frames = frames
	return face


## A tick of the game: a new motion begins, the one that plays goes on, and SPEAKS stays at its end.
func tick(motion: int) -> void:
	if motion != _motion:
		_motion = motion
		_frame = 0
	else:
		_frame = mini(_frame + 1, int(_frames[motion]) - 1) if motion == SPEAKS else (_frame + 1) % int(_frames[motion])
	_show()


## A tick of a scene: whatever was started ends in the everyday face.
func play() -> void:
	if _motion < 0:
		_motion = EVERYDAY
	elif _frame + 1 > int(_frames[_motion]) - 1:
		_motion = EVERYDAY
		_frame = 0
	else:
		_frame += 1
	_show()


func start(motion: int) -> void:
	_motion = motion
	_frame = SPEAKS_FROM if motion == SPEAKS else 0


func _show() -> void:
	_figure.show(_figure.pose(_motion, _frame))
