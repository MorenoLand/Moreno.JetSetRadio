class_name Practice
extends RefCounted
# The practice: a list of moves the player is asked for one after the other (FUN_004BB7E0). Each is told in the window of the police
# radio with a picture over it, and when it is made (FUN_004ECA60) the next one follows. What was done before it is asked for is left out.
enum {NOTHING, SKATES, STRAIGHT, DASH, BRAKE, JUMP, FAR_JUMP, ON_CAR, GRIND, FAST_GRIND, RAIL_JUMP, RAIL_TRICK, WALL, RAMP_JUMP, TURN, TWIST}   # +0x894
const LOOK := 4                        # the tasks that ask for something else than one of these
const CANS := 16
const SMALL := 17
const LARGE := 18
const MOVES := {2: [DASH], 3: [BRAKE], 5: [JUMP, FAR_JUMP], 6: [FAR_JUMP], 7: [ON_CAR], 8: [GRIND, FAST_GRIND], 9: [FAST_GRIND], 10: [RAIL_JUMP, RAIL_TRICK],
		11: [RAIL_TRICK], 13: [WALL], 14: [RAMP_JUMP], 20: [TURN], 21: [TWIST]}
const TRICKS := {12: 10, 15: 20, 19: 30, 22: 50}
const FAR := 100.0
const LONG := 20.0
const WAIT := 91                       # ticks before a task is told, and before it counts

signal told(text: String, stays: bool)
signal pictured(number: int)           # a task, or -1 for one that is done
signal quiet

enum {WAITS, TELLS, SHOWS, ASKS, OVER}

var state := WAITS
var _texts: Array
var _open: Array = []
var _at := 0
var _shown := 0
var _ticks := 0
var _way := 0.0
var _time := 0.0
var _got := {CANS: false, SMALL: false, LARGE: false}


func _init(texts: Array) -> void:
	_texts = texts
	_open.resize(texts.size() - 1)
	_open.fill(true)


## The task that is asked for now, -1 for none.
func asked() -> int:
	return _at if state == ASKS else -1


## A can was taken, or a graffiti of one of the two kinds is done.
func got(what: int) -> void:
	_got[what] = true


func tick(move: int, pace: float, looks: bool, tricks: int) -> void:
	if state == ASKS and _made(move, pace, looks, tricks):
		pictured.emit(-1)
		_open[_at] = false
		_next()
		quiet.emit()
	for what: int in [CANS, SMALL, LARGE]:
		if _got[what]:
			for task in range(CANS, what + 1):
				_open[task] = false
	_got = {CANS: false, SMALL: false, LARGE: false}
	match state:
		WAITS, SHOWS:
			_ticks += 1
			if _ticks >= WAIT:
				_ticks = 0
				state = TELLS if state == WAITS else ASKS
		TELLS:
			while _at < _open.size() and not _open[_at]:
				_at += 1
			if _at < _open.size():
				told.emit(_texts[_at], true)
				pictured.emit(_shown)
				_shown += 1
				state = SHOWS
			else:
				Achievements.give(Achievements.TRAINING)
				told.emit(_texts[_at], false)
				state = OVER


func _next() -> void:
	while _at < _open.size() and not _open[_at]:
		_at += 1
	_ticks = 0
	state = WAITS


func _made(move: int, pace: float, looks: bool, tricks: int) -> bool:
	if _at == 0:
		_way = _way + pace if move in [STRAIGHT, DASH] else 0.0
		return _way > FAR
	if _at == 1:
		_time = _time + 1.0 / Skater.TICK if move in [SKATES, STRAIGHT, DASH] else 0.0
		return _time > LONG
	match _at:
		LOOK: return looks
		CANS, SMALL, LARGE: return _got[_at]
	return tricks >= int(TRICKS[_at]) if TRICKS.has(_at) else move in MOVES[_at]
