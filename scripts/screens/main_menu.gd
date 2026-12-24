class_name MainMenu
extends MenuPage
# The menu of the title (FUN_005C8200, FUN_005C9840 and FUN_005C80D0): the chosen line is bright, the others are faint, and all of them fade in and out.
signal opened(number: int)
const ENTRIES := [0, 1, 2, 3, 4, 5, 6, 8]    # numbers of strings.json
const FIRST := Vector2(640.0, 320.0)
const STEP := 40.0
const COLOR := Color8(0xFF, 0xFF, 0)
const FAINT := 0.65
const CHANGE := 0.3
const FADE := 0.5

var choice := 0
var _lines: Array[BitmapText] = []
var _changed: Array[float] = []         # how long ago each line was chosen or left
var _time := 0.0
var leaves := false


func setup(chosen: int, margin: float) -> void:
	fit(margin)
	choice = chosen
	for i in ENTRIES.size():
		var line := _line(word(ENTRIES[i]), "mainmenu", COLOR)
		line.centered = true
		line.middle = true
		line.position = FIRST + Vector2(0.0, STEP * i)
		_lines.append(line)
		_changed.append(0.0 if i == choice else CHANGE)
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	modulate.a = clampf(1.0 - _time / FADE if leaves else _time / FADE, 0.0, 1.0)
	for i in _lines.size():
		_changed[i] += delta
		var seen := clampf(_changed[i] / CHANGE, 0.0, 1.0)
		_lines[i].modulate.a = lerpf(FAINT, 1.0, seen if i == choice else 1.0 - seen)
	if leaves and _time > FADE:
		set_process(false)
		opened.emit(choice)


func press(event: InputEvent) -> void:
	if leaves or _time <= FADE:
		return
	var way := int(event.is_action_pressed("down")) - int(event.is_action_pressed("up"))
	if way != 0:
		Sound.sfx(Sound.MOVE)
		_changed[choice] = 0.0
		choice = posmod(choice + way, _lines.size())
		_changed[choice] = 0.0
	elif event.is_action_pressed("confirm"):
		Sound.sfx(Sound.CONFIRM)
		leaves = true
		_time = 0.0
