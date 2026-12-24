class_name MissionEnd
extends Control
# What comes over the picture when a mission is over: the results of a won one with the rank (FUN_004C4590, FUN_004C50C0) and the choice
# to try a lost one again (FUN_004C8FE0, FUN_004C9AC0). The display keeps running below: its clock, health and cans are counted into
# the score. Places, times and numbers are the game's, one tick is a thirtieth of a second.

signal chosen(what: int)
signal voice(number: int)
signal heard(name: String)

const GARAGE := 0
const RETRY := 1
const MENU := 2

# what the results show, by the type of the mission: the kinds of row, and in a row whether the title, the score, the health, the
# cans, the clock, the rank, the souls, the new friend and the time of the lap belong to it
const KINDS := [0, 2, 3, 0, 1, 1, 1, 0, 4]
const ROWS := [[1, 1, 1, 1, 1, 1, 1, 0, 0], [1, 0, 0, 0, 0, 0, 0, 1, 0], [1, 1, 1, 1, 1, 1, 1, 0, 0], [1, 1, 1, 1, 0, 1, 1, 0, 0], [1, 0, 1, 0, 1, 1, 0, 0, 1]]
enum { TITLE, SCORE, HEALTH, CANS, CLOCK, RANK, SOULS, FRIEND, LAP }
const RACE := 4
const RIVALS := [5, 7, 8]                     # the types won against somebody
const SURVIVE := 2
# the tick of the count at which each character speaks
const SPEAKS := [108, 142, 126, 125, 125, 123, 124, 128, 116, 120, 110, 120, 115, 120, 120]
const SPOKEN_WON := 11
const SPOKEN_LOST := 10

const TEXT := Color8(0xE6, 0xE6, 0)
const TEXT_LINE := 200.0
const TEXT_LINE_HIGH := 168.0
const TITLE_PLACE := Vector3(0.0, 0.0, -1.5)
const TITLE_SIZE := 0.025
const TITLE_HIGH := 0.08
const RECORD_PLACE := Vector3(0.0, -0.05, -1.5)
const RECORD_SIZE := 0.03
const MENU_PLACE := Vector3(0.0, 0.0, -1.1)
const MENU_TITLE_SIZE := 0.02
const MENU_SIZE := 0.022
const SPINS := 3
const COUNT_SHORTEST := 160
const COUNT_SHOWN := 200
const LEAVES := 45
const RETRY_WAIT := 46                        # the count to 91 goes on twice a tick
const RETRY_SPEAKS := 15
const PAUSE := 3                              # the ticks in which the bonuses are worked out

enum { OFF, DARKEN, COUNT, LEAVE, LOST_WAIT, LOST_DARKEN, CHOOSE, DONE }

var hud: Hud
var rank := 0
var record := false
var total := 0
var state := OFF

var _type := 0
var _story := false
var _kind := 0
var _friend := ""
var _souls := 0
var _speaks := -1
var _limits: Array = []
var _seconds := 0
var _shown := 0
var _clock_points := 0
var _health_points := 0
var _can_points := 0
var _dark := 0
var _ticks := 0
var _count := 0
var _pictures := 0
var _choice := 0
var _late := false
var _spoken := SPOKEN_LOST
var _won := false
var _models := TitleModels.new()
var _lines: Array = []
var _held := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_models)
	for i in 2:
		var line := BitmapText.new()
		line.font = "font24"
		line.pitch = Hud.LETTER
		line.tint = TEXT
		add_child(line)
		_lines.append(line)


## The results of a won mission. `friend` is the name of a skater who joins, "" for none.
func win(rules: Dictionary, character: int, score: int, souls: int, friend: String) -> void:
	_won = true
	_type = int(rules["type"])
	_kind = KINDS[_type]
	_limits = rules["ranks"]
	_seconds = int(rules["seconds"])
	_story = int(rules["chapter"]) == 0 or int(rules["chapter"]) in range(0xE, 0x15)
	_souls = souls
	_friend = friend
	_speaks = SPEAKS[character] if character < SPEAKS.size() else -1
	_shown = score
	total = score
	state = DARKEN


## The end of a lost mission: `late` when the time ran out, `spoken` what the skater says.
func lose(rules: Dictionary, late: bool, spoken := SPOKEN_LOST) -> void:
	_spoken = spoken
	_type = int(rules["type"])
	_story = int(rules["chapter"]) == 0
	_late = late
	_choice = RETRY
	state = LOST_WAIT


## The titles for a lost mission, by its type and whether the time ran out.
static func lost_title(type: int, late: bool) -> String:
	if type in RIVALS:
		return "you_lost"
	return "game_over" if not late or type == 6 else "time_up" if type == SURVIVE else "time_over"


static func won_title(type: int) -> String:
	return "you_won" if type in RIVALS else "time_up" if KINDS[type] == 3 else "cleared"


static func rank_of(value: int, limits: Array, race: bool) -> int:
	# how many of the limits are reached: points to have, or seconds to stay within
	var found := 0
	for limit in limits:
		if value > int(limit) * 30 if race else value < int(limit):
			break
		found += 1
	return mini(found, 5)


func tick() -> void:
	_ticks += 1
	match state:
		DARKEN:
			_dark = mini(_dark + 8, 0x80) if _ticks > 2 else 0
			if _dark == 0x80 and _ticks >= 17 + PAUSE:
				_begin_count()
				state = COUNT
		COUNT:
			_count_up()
		LEAVE:
			_count += 1
			if _count > LEAVES:
				_done(GARAGE)
		LOST_WAIT:
			if _ticks == RETRY_SPEAKS + 1:
				voice.emit(_spoken)
			if _ticks > RETRY_WAIT:
				state = LOST_DARKEN
		LOST_DARKEN:
			_dark += 4
			if _dark > 0x7B:
				_dark = 0x80
				_open_choice()
		CHOOSE:
			_choose()
	_show()
	queue_redraw()


func _begin_count() -> void:
	var row: Array = ROWS[_kind]
	# the parts of the display that are counted are there even when the mission left them out
	hud.left_out &= ~((Hud.NO_CLOCK if row[CLOCK] else 0) | (Hud.NO_BAR if row[HEALTH] and _kind != RACE else 0) | (Hud.NO_CANS if row[CANS] else 0))
	if _kind == RACE:
		# the clock shows the time the race took, and the rank goes by it
		total = _seconds * 30 - hud.ticks_left
		hud.ticks_left = total
		rank = rank_of(total, _limits, true)
		return
	if row[CLOCK]:
		_clock_points = hud.ticks_left / 30 * 30
	if row[HEALTH]:
		_health_points = int(float(hud.health) / hud.health_full * 100.0) * 30 + (3000 if hud.health == hud.health_full else 0)
	if row[CANS]:
		_can_points = hud.cans * 100
	total += _clock_points + _health_points + _can_points
	rank = rank_of(total, _limits, false)


func _count_up() -> void:
	if _count == _speaks:
		voice.emit(SPOKEN_WON)
	var ended := true
	if _kind != RACE:
		if _health_points > 0:
			var step := mini(_health_points, 60)
			_shown += step
			_health_points -= step
			ended = false
		if hud.health > 0:
			hud.health -= 1
			ended = false
		if _clock_points > 0:
			var step := mini(_clock_points, 90)
			_shown += step
			_clock_points -= step
		if hud.ticks_left > 150:
			hud.ticks_left -= 150
			ended = false
		else:
			hud.ticks_left = 0
		if _can_points > 0 and _count % 5 == 0:
			_shown += 100
			_can_points -= 100
			hud.cans = maxi(hud.cans - 1, 0)
			ended = false
	_count += 1
	_pictures += 1
	if _count > COUNT_SHORTEST and ended:
		_shown = total
		if _kind != RACE:
			hud.health = 0
			hud.cans = 0
			hud.ticks_left = 0
		_pictures = COUNT_SHOWN
		_count = 0
		_choice = GARAGE
		if _story:
			state = LEAVE
		else:
			_open_choice()


func _open_choice() -> void:
	state = CHOOSE
	_ticks = 0


func _choose() -> void:
	if _won:
		_pictures += 1
	var side := absf(Input.get_axis("left", "right")) > 0.5
	if Input.is_action_just_pressed("confirm"):
		heard.emit(Sound.CONFIRM)
		_done(_choice)
	elif side and not _held:
		_choice = RETRY if _choice != RETRY else MENU if _story and not _won else GARAGE
		heard.emit(Sound.MOVE)
	_held = side


func _done(what: int) -> void:
	state = DONE
	chosen.emit(what)


func _show() -> void:
	_models.clear()
	if _won and state >= COUNT:
		_show_results()
	if state == CHOOSE or (state == DONE and not (_won and _story)):
		_show_choice()


func _show_results() -> void:
	var row: Array = ROWS[_kind]
	var spin := _models.frames("rank_0") * SPINS
	if row[TITLE] and _pictures >= spin:
		var name := won_title(_type)
		var frame := _pictures - spin
		_models.pose(name, 0 if frame < _models.frames(name) else -1, frame, TITLE_PLACE + Vector3.UP * (TITLE_HIGH if row[SOULS] and row[SCORE] and _souls > 0 else 0.0), TITLE_SIZE)
	if row[RANK]:
		for i in 6:
			var name := "rank_%d" % i
			if _pictures < spin:
				_models.pose(name, 0, _pictures % _models.frames(name), TITLE_PLACE, TITLE_SIZE)
			elif i == rank:
				# the one that was reached comes nearer and moves on
				_models.pose(name, 1, mini(_pictures - spin, _models.frames(name, 1) - 1), TITLE_PLACE + Vector3.BACK * TITLE_SIZE, TITLE_SIZE)
			else:
				_models.pose(name, -1, 0, TITLE_PLACE, TITLE_SIZE, 0.5)
	if record and state > COUNT:
		_models.pose("new_record", 0 if _pictures - COUNT_SHOWN < _models.frames("new_record") else -1, maxi(_pictures - COUNT_SHOWN, 0), RECORD_PLACE, RECORD_SIZE)


func _show_choice() -> void:
	if not _won:
		var name := lost_title(_type, _late)
		_models.pose(name, 0 if _ticks < _models.frames(name) else -1, _ticks, MENU_PLACE, MENU_TITLE_SIZE)
	# RETRY and the other word come in together; then the one that is chosen moves
	var first := _models.frames("retry")
	var comes := _ticks < first
	var other := "to_menu" if _story and not _won else "to_garage"
	var step := _ticks if comes else (_ticks - first)
	var part := 0 if comes else 1
	_models.pose(other, -1 if _choice == RETRY and not comes else part, step % _models.frames(other, part), MENU_PLACE, MENU_SIZE)
	_models.pose("retry", part if comes or _choice == RETRY else -1, step % _models.frames("retry", part), MENU_PLACE, MENU_SIZE)


func _draw() -> void:
	if _dark > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color8(0, 0, 0, _dark))
	var texts: Array = Assets.json("screens")["hud"]["texts"]
	var row: Array = ROWS[_kind]
	var shown: Array = []
	if _won and state >= COUNT:
		if row[SOULS] and _souls > 0:
			shown.append([texts[1] % str(_souls), TEXT_LINE])
		if row[SCORE]:
			shown.append([texts[0] % str(_shown), TEXT_LINE if shown.is_empty() else TEXT_LINE_HIGH])
		if row[FRIEND] and _friend != "":
			shown.append([texts[2] % _friend, TEXT_LINE])
		if row[LAP]:
			shown.append([texts[3], TEXT_LINE])
	var s := size.y / Hud.PICTURE.y
	var margin := (size.x - Hud.PICTURE.x * s) * 0.5
	for i in _lines.size():
		var line: BitmapText = _lines[i]
		line.visible = i < shown.size()
		if line.visible:
			line.text = shown[i][0]
			line.scale = Vector2.ONE * Hud.FONT_SCALE * s
			line.position = Vector2(margin + (200.0 if row[LAP] else 320.0 - line.text.length() * Hud.LETTER * Hud.FONT_SCALE * 0.5) * s, shown[i][1] * s)
