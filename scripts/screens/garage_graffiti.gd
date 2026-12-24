class_name GarageGraffiti
extends Control
# The graffiti stop: first what to do there (FUN_00464D40, FUN_004650C0), then the picture for each size out of those that were found
# (FUN_0047F740, FUN_0047DB60), or the size of a new one (FUN_00464EE0, FUN_004652A0) that is made of
# letters and painted then (FUN_004657A0).
enum {START, SIZE, PICTURE, NEW_SIZE, PAINTING}
const FRAME := Vector2(640.0, 480.0)
const START_PARTS := ["164", "168"]
const START_MARKS := ["16c", "170"]
const START_OVER := "174"
const RETURN := 70                      # texts of the pack
const SELECT := 71
const START_RETURN := Vector2(337.0, 411.0)
const NEW_PARTS := ["014", "028", "148"]
const NEW_BAR := "14c"
const NEW_STEP := 131.0
const NEW_OVER := ["154", "02c"]
const NEW_NAMES := ["15c", "158", "160"]
const NEW_TITLE := 2
const NEW_HELP := 3
const NEW_TITLE_AT := Vector2(368.0, 34.0)
const NEW_HELP_AT := Vector2(320.0, 296.0)
const NEW_RETURN := Vector2(333.0, 419.0)
const MIDDLE := Vector2(320.0, 192.0)
const PARTS := ["104", "114"]
const BAR := "118"
const ROW := 37.0
const OVER := "130"
const NAMES := ["108", "10c", "110"]
const CELL := "12c"
const RETURN_AT := Vector2(344.0, 280.0)
const SELECT_AT := Vector2(486.0, 280.0)
const OWN_CELL := "120"
const OWN_TITLE := 0                    # the texts that are stored with a picture of the player
const OWN_WORDS := 1
const OWN_LINE := 16                    # letters of the second line, the rest comes under it
const OWN_TAKEN := "sys_se_e_s010.ogg"
const LINE := 10
const FIRST := Vector2(336.0, 124.0)
const STEP := 26.0
const MARK := 22.0
const MARK_COLOR := Color8(0, 0, 0x6E)
const NEW := 0x808080   # found, but never sprayed
const EXTRA := 0x22                     # from here on a cell without its picture has a sign
const SIGN_AT := Vector2(2.0, 3.0)
const SIGN_COLOR := Color8(0x66, 0x66, 0x66)
const SIGN_SIZE := 24.0
const SIGN := 225
const WORDS_X := 464.0
const WORDS_Y := [48.0, 76.0, 100.0]
const SMALL := 0.75
const CHOSEN := Vector2(32.0, 32.0)
const CHOSEN_STEP := 144.0
const CHOSEN_COLOR := Color8(0x78, 0x78, 0x78)
const SIZES := [Vector2(128.0, 128.0), Vector2(256.0, 128.0), Vector2(512.0, 128.0)]
const HELD := 15                        # a key that is held repeats from here on, every third tick
const AGAIN := 3
const WAYS := {"left": -1, "right": 1, "up": -LINE, "down": LINE}

signal closed

var state := START
var row := 0
var makes := 0                          # 1 at the start when a new one is to be made
var new_size := 0
var painter: GraffitiPainter
var letters: GraffitiLetters
var _types := false                     # of the two the one that is seen
var marks: Array
var _info: Dictionary
var _margin := 0.0
var _held := ""
var _ticks := 0
var _lines: Array = []


func _init() -> void:
	size = FRAME
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(margin: float) -> void:
	_info = Assets.screen("graffiti")
	_margin = margin
	marks = Progress.game.chosen.duplicate()
	_show()


static func found(size_of: int, number: int) -> bool:
	return number < cells(size_of) if number >= Graffiti.COUNTS[size_of] else (Progress.game.graffiti[Progress.SIZES[size_of] + number] or Screen.debug)


static func cells(size_of: int) -> int:
	return Graffiti.COUNTS[size_of] + Graffiti.own_count(size_of)


func press(event: InputEvent) -> void:
	if painter:
		_page().press(event)
		return
	var before := [state, row, marks[row], makes, new_size]
	if event.is_action_pressed("back") and state != START:
		Sound.sfx(Sound.BACK)
		state = SIZE if state == PICTURE else START
	elif event.is_action_pressed("back") or event.is_action_pressed("pause"):
		Sound.sfx(Sound.BACK)
		closed.emit()
	elif event.is_action_pressed("confirm"):
		_choose()
	else:
		for way: String in WAYS:
			if event.is_action_pressed(way):
				_held = "" if event is InputEventJoypadMotion else way
				_ticks = 0
				_move(WAYS[way])
				break
	if before != [state, row, marks[row], makes, new_size]:
		_show()


func tick() -> void:
	if painter:
		_page().tick()
	if _held == "" or not Input.is_action_pressed(_held):
		_held = ""
		return
	_ticks += 1
	if _ticks > HELD:
		_ticks -= AGAIN
	if _ticks == HELD and state == PICTURE:
		_move(WAYS[_held])
		_show()


func _choose() -> void:
	if state == NEW_SIZE or state == START and makes == 1:
		Sound.sfx(Sound.CONFIRM)
		state = PAINTING if state == NEW_SIZE else NEW_SIZE
		if state == PAINTING:
			_paint()
	elif state != PICTURE:
		Sound.sfx(Sound.CONFIRM)
		if state == START:
			row = 0
			marks = Progress.game.chosen.duplicate()
		state += 1
	elif found(row, marks[row]):
		Sound.sfx(Sound.CONFIRM if marks[row] < Graffiti.COUNTS[row] else OWN_TAKEN)
		Progress.game.chosen[row] = marks[row]
		Progress.game.store()
		_show()


func _move(way: int) -> void:
	if state in [START, NEW_SIZE] and absi(way) == 1:
		var was := makes if state == START else new_size
		if state == START:
			makes = clampi(makes + way, 0, 1)
		else:
			new_size = clampi(new_size + way, 0, SIZES.size() - 1)
		if was != (makes if state == START else new_size):
			Sound.sfx(Sound.MOVE)
	elif state == SIZE and absi(way) == LINE:
		var to := clampi(row + signi(way), 0, SIZES.size() - 1)
		if to != row:
			row = to
			Sound.sfx(Sound.MOVE)
	elif state == PICTURE and marks[row] + way >= 0 and marks[row] + way < cells(row):
		marks[row] += way
		Sound.sfx(Sound.MOVE)


func _page() -> Control:
	return letters if _types else painter


func _turn_to(types: bool) -> void:
	_types = types
	letters.visible = types
	painter.visible = not types
	_page().tick()


func _end_paint(next: int) -> void:
	painter.queue_free()
	letters.queue_free()
	painter = null
	letters = null
	state = next
	_show()


func _paint() -> void:
	painter = GraffitiPainter.new()
	letters = GraffitiLetters.new()
	add_child(painter)
	add_child(letters)
	painter.setup(_info, new_size)
	letters.painted = painter.painted
	letters.setup(_info, new_size)
	_turn_to(true)
	letters.over.connect(func() -> void: _end_paint(NEW_SIZE))
	letters.paints.connect(func(made: Image) -> void:
		painter.take(made, false)
		_turn_to(false))
	letters.keeps.connect(func(made: Image) -> void:
		painter.take(made, true)
		_turn_to(false))
	painter.types.connect(func() -> void: _turn_to(true))
	painter.left.connect(func() -> void: closed.emit())
	painter.kept.connect(func() -> void: _end_paint(START))


func _show() -> void:
	for line in _lines:
		line.queue_free()
	_lines.clear()
	var texts: Array = _info["texts"]
	if state == START:
		_says(texts[RETURN], START_RETURN, 1.0)
	elif state == NEW_SIZE:
		_says(texts[NEW_TITLE], _centred(texts[NEW_TITLE], NEW_TITLE_AT, 1.0), 1.0)
		_says(texts[NEW_HELP], _centred(texts[NEW_HELP], NEW_HELP_AT, SMALL), SMALL)
		_says(texts[RETURN], NEW_RETURN, SMALL)
	elif state != PAINTING:
		_says(texts[SELECT], RETURN_AT, SMALL)
		_says(texts[RETURN], SELECT_AT, SMALL)
	if state == PICTURE and found(row, marks[row]):
		var number: int = Progress.SIZES[row] + marks[row]
		var said: String = texts[OWN_WORDS]
		var words: Array = [_info["names"][number]] + _info["titles"][number] if marks[row] < Graffiti.COUNTS[row] else [texts[OWN_TITLE], said.left(OWN_LINE), said.substr(OWN_LINE)]
		for i in words.size():
			_says(words[i], _centred(words[i], Vector2(WORDS_X, WORDS_Y[i]), SMALL), SMALL)
	queue_redraw()


func _centred(text: String, at: Vector2, grown: float) -> Vector2:
	return Vector2(at.x - PadText.width_of(text, grown) * 0.5, at.y).floor()


func _says(text: String, at: Vector2, grown: float) -> void:
	_lines.append(PadText.of(text, at, grown))
	add_child(_lines.back())


func _part(slot: String, at := Vector2.ZERO) -> void:
	PictureParts.draw(self, _info["pictures"][slot], at)


func _cell(number: int) -> Vector2:
	return Vector2(number % LINE, number / LINE) * STEP


func _draw() -> void:
	draw_rect(Rect2(-_margin, 0.0, FRAME.x + _margin * 2.0, FRAME.y), Color.BLACK)
	if state == START:
		for slot in START_PARTS + [START_MARKS[makes], START_OVER]:
			_part(slot)
		return
	if state == PAINTING:
		return
	if state == NEW_SIZE:
		for slot in NEW_PARTS:
			_part(slot)
		_part(NEW_BAR, Vector2(NEW_STEP * new_size, 0.0))
		for slot in NEW_OVER + [NEW_NAMES[new_size]]:
			_part(slot)
		draw_rect(Rect2(MIDDLE - SIZES[new_size] * 0.5, SIZES[new_size]), CHOSEN_COLOR, false, 1.0)
		return
	for slot in PARTS:
		_part(slot)
	_part(BAR, Vector2(0.0, ROW * row))
	_part(OVER)
	_part(NAMES[row])
	for i in cells(row):
		if i >= Graffiti.COUNTS[row]:
			_part(OWN_CELL, _cell(i))
		elif found(row, i):
			var cell: Array = _info["pictures"][CELL]
			PictureParts.draw(self, cell if Progress.game.sprayed[Progress.SIZES[row] + i] else PictureParts.tinted(cell, NEW), _cell(i))
		elif i >= EXTRA:
			draw_texture_rect_region(Assets.texture("ui/signs.png"), Rect2(FIRST + _cell(i) + SIGN_AT, Vector2.ONE * SIGN_SIZE * SMALL),
					PadText.cell(SIGN), SIGN_COLOR)
	if state == PICTURE:
		draw_rect(Rect2(FIRST + _cell(marks[row]), Vector2.ONE * MARK), MARK_COLOR, false, 1.0)
	for i in SIZES.size():
		var place := Rect2(CHOSEN + Vector2(0.0, CHOSEN_STEP * i), SIZES[i])
		var picture := Graffiti.picture(i)
		if picture:
			draw_texture_rect(picture, place, false)
		draw_rect(place, CHOSEN_COLOR, false, 1.0)
