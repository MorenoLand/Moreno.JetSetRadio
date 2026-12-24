class_name AchievementsPage
extends MenuPage
# The achievements (FUN_005BAC40): three rows of pictures, the chosen one larger, with what it is called and asks for above them.
signal closed
const ACROSS := 10
const FIRST := Vector2(180.0, 300.0)
const STEP := 100.0
const SMALL := 0.3
const SWELL := 0.2
const NAMES := 31
const ASKS := 61
const TALLY := 91
const NAME_AT := Vector2(150.0, 170.0)
const ASKS_AT := Vector2(150.0, 210.0)
const TALLY_AT := Vector2(150.0, 600.0)
const ASKS_SIZE := 0.7
const CYAN := Color8(0, 0xFF, 0xFF)
const YELLOW := Color8(0xFF, 0xFF, 0)

var choice := 0
var _icons: Array = []
var _name: BitmapText
var _asks: BitmapText
var _time := 0.0


func setup(margin: float) -> void:
	fit(margin)
	_ground("BACKGROUND1.PNG")
	_title(word(3), false)
	for i in Achievements.COUNT:
		var icon := _picture("TROP%03d.PNG" % (i + 1) if Achievements.has(i) else "TROPLOCK.PNG", Rect2())
		icon.size = icon.texture.get_size()
		icon.pivot_offset = icon.size * 0.5
		icon.position = FIRST + Vector2(i % ACROSS, i / ACROSS) * STEP - icon.pivot_offset
		_icons.append(icon)
	_foot(false)
	_name = _line("", "pausemenu", CYAN)
	_name.position = NAME_AT
	_asks = _line("", "pausemenu", YELLOW)
	_asks.position = ASKS_AT
	_asks.text_scale = ASKS_SIZE
	_line((word(TALLY) % [Achievements.count(), Achievements.COUNT]), "pausemenu", CYAN).position = TALLY_AT
	_choose(0)
	_process(0.0)


func _choose(which: int) -> void:
	choice = which
	_name.text = word(NAMES + which)
	_asks.text = word(ASKS + which)


func _process(delta: float) -> void:
	_time += delta
	for i in _icons.size():
		var chosen := i == choice and _time > 1.0
		_icons[i].scale = Vector2(1.0 + SWELL * sin(_time * TAU), 1.0 + SWELL * cos(_time * TAU)) * SMALL if chosen else Vector2.ONE * SMALL * minf(_time / 0.4, 1.0)


func press(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("back"):
		Sound.sfx(Sound.BACK)
		closed.emit()
		return
	var to := choice + int(event.is_action_pressed("right")) - int(event.is_action_pressed("left")) + ACROSS * (int(event.is_action_pressed("down")) - int(event.is_action_pressed("up")))
	if to != choice and to >= 0 and to < _icons.size():
		Sound.sfx(Sound.MOVE)
		_choose(to)
