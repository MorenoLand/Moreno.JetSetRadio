class_name GarageTunes
extends Control
# The songs of the game on a radio: the dial turns to the next one or back, the name stands in its window (FUN_0045FAB0, FUN_0045FD70).
const PICTURE := Vector2(640.0, 480.0)
const DISTANCE := 450.0
const AWAY := 45.0
const FIRST := 0x89                     # the playlist of the first song
const AFTER := 1                        # what plays when the page is left
const NAME_AT := Vector2(130.0, 135.0)
const ARTIST_AT := Vector2(130.0, 165.0)
const LETTER := 18.0
const LETTER_SCALE := 2.0 / 3.0

var song := 0
var _turning := 0
var _frame := 0
var _info: Dictionary
var _player: AnimationPlayer
var _lines: Array = []


func _init() -> void:
	size = PICTURE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(info: Dictionary, margin: float) -> void:
	_info = info["songs"]
	var ground := ColorRect.new()
	ground.color = Color.BLACK
	ground.position = Vector2(-margin, 0.0)
	ground.size = PICTURE + Vector2(margin * 2.0, 0.0)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)
	var view := ModelView.new()
	add_child(view)
	view.setup(DISTANCE, margin)
	var radio := Assets.model("models/radio.glb")
	radio.position.z = -AWAY
	view.stage.add_child(radio)
	_player = Assets.player_of(radio)
	_player.assigned_animation = "turn"
	_player.seek(0.0, true)
	for at in [NAME_AT, ARTIST_AT]:
		var line := BitmapText.new()
		line.font = "font24"
		line.pitch = LETTER
		line.text_scale = LETTER_SCALE
		line.position = at
		add_child(line)
		_lines.append(line)


## The picture is there: the first song starts.
func begin() -> void:
	_turn_to(0, 1)


func move(way: int) -> void:
	if _turning == 0:
		_turn_to(wrapi(song + way, 0, _info["names"].size()), way)


func ready_to_leave() -> bool:
	return _turning == 0


func _turn_to(number: int, way: int) -> void:
	song = number
	_turning = way
	_frame = 0 if way > 0 else int(_info["frames"]) - 1
	for line in _lines:
		line.text = ""
	Sound.tune(FIRST + song)


func tick() -> void:
	if _turning == 0:
		return
	_frame += _turning
	if _frame < 0 or _frame > int(_info["frames"]) - 1:
		_turning = 0
		_frame = 0
		for i in 2:
			_lines[i].text = str(_info["names"][song][i])
	_player.seek(_frame / 30.0, true)
