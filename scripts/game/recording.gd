class_name Recording
extends Pad
# A recorded pad (FUN_004E91C0): each record is [ticks it is held on top of one, buttons, angle, length of the stick].
const JUMP := 1
const SPRAY := 4
const BOOST := 8

var over := false
var _records: Array
var _at := 0
var _left := 0
var _now := 0
var _before := 0


func _init(records: Array) -> void:
	_records = records
	_left = int(records[0][0])           # FUN_004E9120: the first record is the pad at rest it starts from


func step() -> void:
	_before = _now
	if _left > 0:
		_left -= 1
	elif _at + 1 < _records.size():
		_at += 1
		_left = int(_records[_at][0])
	else:
		over = true
	_now = int(_records[_at][1]) if _at > 0 else 0


## A tick in which nothing is read: what is held stays held.
func hold() -> void:
	_before = _now


func stick() -> Vector2:
	return made(int(_records[_at][2]), int(_records[_at][3])) if _at > 0 else Vector2.ZERO


func jump_pressed() -> bool:
	return _now & JUMP != 0 and _before & JUMP == 0


func jump_down() -> bool:
	return _now & JUMP != 0


func spray_pressed() -> bool:
	return _now & SPRAY != 0 and _before & SPRAY == 0


func boost_held() -> bool:
	return _now & BOOST != 0


func boost_pressed() -> bool:
	return _now & BOOST != 0 and _before & BOOST == 0
