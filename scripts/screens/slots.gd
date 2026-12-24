extends Screen
# NEW GAME and LOAD (FUN_005CC530, FUN_005CCF60): ten places to keep a game, each with the day it was stored.

const SLOTS := 10
const FIRST := Vector2(640.0, 250.0)
const STEP := 40.0
const EMPTY := "---"
const OVERWRITE := 187
const ANSWERS := [124, 123]

var _page := MenuPage.new()
var _lines: Array[BitmapText] = []
var _choice := 0
var _left := -1
var _since := 0.0
var _loads := false


func _ready() -> void:
	_loads = str(data.get("mode", "new")) == "load"
	canvas.add_child(_page)
	_page.fit(canvas.position.x / canvas.scale.x)
	_page._ground("BACKGROUND1.PNG")
	_page._title(MenuPage.word(1 if _loads else 0), false)
	_page._foot(true)
	for i in SLOTS:
		var line := _page._line(stored(i), "pausemenu", BonusPage.YELLOW)
		line.centered = true
		line.middle = true
		line.position = FIRST + Vector2(0.0, STEP * i)
		_lines.append(line)
	_process(0.0)


## When the game of a slot was stored (FUN_00548A80).
static func stored(number: int) -> String:
	if not Progress.exists(number):
		return EMPTY
	var at := Time.get_datetime_dict_from_unix_time(Progress.stored_at(number) + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%02d/%02d/%04d %02d:%02d" % [at["day"], at["month"], at["year"], at["hour"], at["minute"]]


func _process(delta: float) -> void:
	_since += delta
	var seen := clampf(_since / BonusPage.CHANGE, 0.0, 1.0)
	for i in _lines.size():
		_lines[i].modulate.a = lerpf(BonusPage.FAINT, 1.0, seen) if i == _choice else lerpf(1.0, BonusPage.FAINT, seen) if i == _left else BonusPage.FAINT
		_lines[i].scale = Vector2.ONE * (BonusPage.CHOSEN + BonusPage.SWELL * sin(_since * TAU) if i == _choice else 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var way := int(event.is_action_pressed("down")) - int(event.is_action_pressed("up"))
	if way != 0:
		Sound.sfx(Sound.MOVE)
		_left = _choice
		_choice = posmod(_choice + way, SLOTS)
		_since = 0.0
	elif event.is_action_pressed("back"):
		Sound.sfx(Sound.BACK)
		finished.emit("title", {"menu": 1 if _loads else 0})
	elif event.is_action_pressed("confirm"):
		_choose()


func _choose() -> void:
	# FUN_005CCD90
	Sound.sfx(Sound.CONFIRM)
	if _loads:
		if Progress.exists(_choice) and Progress.restore(_choice):
			finished.emit("loading", {"style": "bubble", "next": "garage"})
	elif Progress.exists(_choice):
		var box := MessageBox.new([OVERWRITE], ANSWERS, 1)
		root_control.add_child(box)
		box.chosen.connect(func(number: int) -> void:
			if number == 0:
				_begin())
	else:
		_begin()


func _begin() -> void:
	# a new game starts with the story: the picture strip of the opening, then the first lessons
	Progress.begin(_choice)
	Achievements.give(Achievements.BEAT)
	finished.emit("cutscene", {"scene": 30, "next": "loading", "next_data": {"character": 0, "stage": "1", "mission": Progress.LESSONS}})
