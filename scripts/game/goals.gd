class_name Goals
extends RefCounted
# What a lesson asks of a skater (FUN_004D3130 and its callers): a list of moves that count inside their boxes only, one after the other,
# and boxes that must not be entered while a move is due.
const GRIND := 0                       # so far on rails
const WALL := 2                        # so far along walls
const LONG_JUMP := 4                   # a jump with a motion of its own; any other one ends the lesson
const TAG := 5
const HOP := 6                         # the hop after the stick was thrown round
const JUMP := 7
const STAND := 8                       # on the ground for STAND_TICKS
const LAST := 9
const STAND_TICKS := 6
const DUE := 0
const PASSED := 1
const FAILED := 2

var result := DUE
var _list: Array
var _at := 0
var _way := 0.0


func _init(list: Array) -> void:
	_list = list


## The place of the skater at the start of its tick (FUN_004D31D0).
func enter(at: Vector3) -> void:
	if _inside(at, _list[_at][4]):
		result = FAILED


## A move of one of the kinds that are done at once.
func done(kind: int, at: Vector3) -> void:
	if int(_list[_at][0]) == kind and _inside(at, _list[_at][3]):
		_next()


## A tick on a rail or a wall that carried the skater so far.
func along(kind: int, at: Vector3, way: float) -> void:
	if int(_list[_at][0]) == kind and _inside(at, _list[_at][3]):
		_way += way
		if _way >= float(_list[_at][1]):
			_next()


## A take-off (FUN_004D3500); `long` when the jump has a motion of its own.
func jump(at: Vector3, long: bool) -> void:
	var kind := int(_list[_at][0])
	if kind == LONG_JUMP and not long and _inside(at, _list[_at][3]):
		result = FAILED
	elif kind in [LONG_JUMP, JUMP]:
		done(kind, at)


## A small spot counts when it is started, and the lesson is passed when it is done (FUN_004D3390, FUN_004D3400).
func spray(at: Vector3) -> void:
	if int(_list[_at][0]) == TAG and _inside(at, _list[_at][3]):
		_at += 1
		_way = 0.0


func sprayed() -> void:
	if int(_list[_at][0]) == LAST:
		result = PASSED


func _next() -> void:
	_at += 1
	_way = 0.0
	sprayed()


static func _inside(at: Vector3, boxes: Array) -> bool:
	return boxes.any(func(box: Array) -> bool: return box.all(func(side: Array) -> bool:
		return (Vector3(side[0], side[1], side[2]) - at).dot(Vector3(side[3], side[4], side[5])) >= 0.0))
