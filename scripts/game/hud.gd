class_name Hud
extends Control
# The heads-up display: the health bar with the score under it, the clock, the spray cans and the messages of the police radio.
# Places and sizes are those of the game's 640 x 480 picture, the pictures come from its own table (assets/screens.json, written by
# tools/interface.py). In a window wider than 4:3 the picture stays in the middle, the left part moves 100 pixels out and the clock too.
const PICTURE := Vector2(640, 480)
const WIDE := 100.0
const TICK := 30.0

const FRONT := Color8(0xFF, 0xAA, 0x00)       # FUN_004C7970: the bar, 240 wide for a health of 150
const BACK := Color8(0x25, 0x27, 0x3B)
const BAR := [Vector2(34, 36), Vector2(20, 50)]
const BAR_WIDTH := 240.0 / 150.0
const PULSE := 0x71C / 65536.0 * TAU          # a tick, while the bar grows or is low

const SCORE := Vector2(200, 65)               # the right edges of the numbers
const CLOCK := Vector2(600, 32)
const CANS := Vector2(50, 448)

const MESSAGE := Rect2(192, 415, 256, 32)     # the window of the radio's text (FUN_004F18C0)
const MESSAGE_WAIT := 30                      # the lamp flashes before the text runs, and the end of the text stays
const MESSAGE_STAY := 60
const MESSAGE_STEP := 6.0
const FONT_SCALE := 1.0 / 1.5                 # the font is drawn for a picture 720 high
const LETTER := 18.0

# parts a mission can leave out (the flags of its rules)
const NO_BAR := 2
const NO_SCORE := 4
const NO_CLOCK := 8
const NO_CANS := 0x10

signal spoken(number: int)

var health := 110
var health_full := 110
var health_low := 22
var score := 0
var cans := 0
var cans_full := 20
var ticks_left := 0
var left_out := 0

var _pictures: Dictionary
var _texts: Array
var _shown := -1
var _growing := false
var _pulse := 0.0
var _clip := Control.new()
var _message := BitmapText.new()
var _signs: PadText                    # the message when it has pictures of buttons in it
var _number := BitmapText.new()
var _notice := BitmapText.new()
var _hint := BitmapText.new()
var hint := ""                          # the button that does something here
var _state := 0                               # of the message: 0 none, 1 the lamp flashes, 2 the text runs, 3 it stays
var _voice := 0
var _holds := false                    # the text stays until it is taken away
var _wait := 0
var _at := 0.0
var _sliding := 30


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_clip.add_child(_message)
	add_child(_number)
	add_child(_notice)
	add_child(_hint)
	_hint.centered = true
	for text in [_message, _number, _notice, _hint]:
		text.font = "font24"
		text.pitch = LETTER


func _ready() -> void:
	var info: Dictionary = Assets.json("screens").get("hud", {})
	_pictures = info.get("pictures", {})
	_texts = info.get("texts", [])


## A message of the police radio: its voice and the text that runs through the window.
func say(voice: int, text: String, holds := false) -> void:
	_voice = voice
	_holds = holds
	_message.text = text
	if _signs:
		_signs.queue_free()
	_signs = PadText.of(text, Vector2.ZERO) if text.contains("$b") else null
	if _signs:
		_clip.add_child(_signs)
	_message.visible = _signs == null
	_state = 1
	_wait = 0
	_at = MESSAGE.end.x


func hush() -> void:
	# FUN_004F16E0
	_holds = false
	_state = 0


## The notice that slides through when the piece of a graffiti is taken; the pictures nobody can take are not counted.
func got(piece: int) -> void:
	_notice.text = str(_texts[12] if _texts.size() > 12 else "%s") % str(piece - 6 if piece >= 75 else piece - 3 if piece > 37 else piece)
	_sliding = -30


func tick() -> void:
	_shown = health if _shown < 0 else _shown
	_growing = _shown < health
	_shown = move_toward(_shown, health, 1)
	_pulse = _pulse + PULSE if _growing or health < health_low else _pulse
	_sliding = mini(_sliding + 1, 30)
	_tick_message()
	queue_redraw()


func _tick_message() -> void:
	var width := PadText.width_of(_message.text) if _signs else _message.text.length() * 12.0
	if _state == 1:
		_wait += 1
		if _wait > MESSAGE_WAIT:
			if _voice >= 0:
				spoken.emit(_voice)
			_state = 2
			_wait = 0
	elif _state == 2:
		# a text that fits comes to the left side of the window, a longer one runs until its end is in it
		_at -= MESSAGE_STEP
		var stop := MESSAGE.position.x + 4.0 if width <= MESSAGE.size.x else MESSAGE.end.x - 4.0 - width
		if _at < stop:
			_at = stop
			_state = 3
	elif _state == 3 and not _holds:
		_wait += 1
		if _wait >= MESSAGE_STAY:
			_state = 0


func _draw() -> void:
	if _pictures.is_empty():
		return
	var s := size.y / PICTURE.y
	var margin := (size.x - PICTURE.x * s) * 0.5
	var out := minf(WIDE, margin) if margin > 1.0 else 0.0
	var origin := Vector2(margin, 0.0)
	draw_set_transform(origin - Vector2(out, 0.0), 0.0, Vector2(s, s))
	if left_out & NO_BAR == 0:
		_picture("frame", 0, Vector2.ZERO)
		_bar(health_full, BACK)
		_bar(_shown, _bar_color())
	if left_out & NO_SCORE == 0:
		_digits("score", str(score), SCORE)
	_cans(origin - Vector2(out, 0.0), s)
	draw_set_transform(origin + Vector2(out, 0.0), 0.0, Vector2(s, s))
	if left_out & NO_CLOCK == 0:
		_clock()
	draw_set_transform(origin, 0.0, Vector2(s, s))
	_radio(origin, s)
	_slide(origin, s)
	_hint.text = hint
	_put(_hint, origin, s, Vector2(320.0, 436.0))


func _picture(name: String, index: int, at: Vector2, scale_by := 1.0) -> void:
	PictureParts.draw(self, _pictures[name][index], at, scale_by)


func _bar(value: int, color: Color) -> void:
	var along := Vector2(value * BAR_WIDTH, 0.0)
	if value > 0:
		draw_colored_polygon(PackedVector2Array([BAR[0], BAR[0] + along, BAR[1] + along, BAR[1]]), color)


func _bar_color() -> Color:
	var wave := int(absf(sin(_pulse)) * 255.0)
	return Color8(0xFF, wave, 0) if health < health_low else Color8(0xFF, 0xAA, wave) if _growing else FRONT


func _digits(name: String, text: String, at: Vector2) -> void:
	for i in range(text.length() - 1, -1, -1):
		at.x -= _width(name)
		_picture(name, int(text[i]), at)


func _width(name: String) -> float:
	return float(_pictures[name][0][0]["place"][2])


func _clock() -> void:
	# FUN_004C89C0: the hundredths three quarters as large and on the same line, the point, the seconds; the digits overlap by 16
	var step := _width("clock") - 16.0
	var at := CLOCK
	var hundredths := "%02d" % int((ticks_left % int(TICK)) * 100 / TICK)
	for i in [1, 0]:
		at.x -= step * 0.75
		_picture("clock", int(hundredths[i]), at + Vector2(0.0, 14.0), 0.75)
	at.x -= step * 0.6
	_picture("clock", 10, at + Vector2(10.0, 44.0))
	var seconds := str(ticks_left / int(TICK))
	for i in range(seconds.length() - 1, -1, -1):
		at.x -= step
		_picture("clock", int(seconds[i]), at)


func _cans(origin: Vector2, s: float) -> void:
	# FUN_004F33B0: up to nine cans in rows of five, from ten on a large one with the number, which turns red towards the most he carries
	var many := cans >= 10 and left_out & NO_CANS == 0
	_number.visible = many
	if left_out & NO_CANS != 0:
		return
	if not many:
		for i in cans:
			_picture("can", 0, CANS + Vector2((i % 5) * 18.0, -28.0 if i < 5 else -56.0))
		return
	_picture("can_big", 0, CANS - Vector2(0.0, 51.0))
	_number.text = str(cans)
	_number.tint = Color(1.0, 0.0, 0.0) if cans >= cans_full else Color8(0xFF, 0xFF - cans * 0xFF / cans_full, 0xFF - cans * 0xFF / cans_full)
	_put(_number, origin, s, CANS + Vector2(34.0, -24.0))


func _put(text: BitmapText, origin: Vector2, s: float, at: Vector2, narrow := 1.0) -> void:
	text.position = origin + at * s
	text.scale = Vector2(narrow, 1.0) * FONT_SCALE * s


func _radio(origin: Vector2, s: float) -> void:
	_clip.visible = _state > 1
	if _state == 0:
		return
	if _state > 1:
		_picture("box", 0, Vector2.ZERO)
		_clip.position = origin + MESSAGE.position * s
		_clip.size = MESSAGE.size * s
		var at := Vector2(_at, MESSAGE.position.y + 4.0) - MESSAGE.position
		_put(_message, Vector2.ZERO, s, at)
		if _signs:
			_signs.position = at * s
			_signs.scale = Vector2.ONE * s
	if _state > 1 or _wait % 15 < 8:
		_picture("lamp", 0, Vector2.ZERO)
	_picture("sign", 0, Vector2.ZERO)


func _slide(origin: Vector2, s: float) -> void:
	_notice.visible = _sliding < 30
	if _sliding < 30:
		var far := maxi(absi(_sliding) - 20, 0) if _sliding < -20 or _sliding > 20 else 0
		_notice.tint = Color(1.0, 1.0, 0.0)
		_put(_notice, origin, s, Vector2(450.0 + far * far * 2.0, 400.0), 0.5)
