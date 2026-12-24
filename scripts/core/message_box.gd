class_name MessageBox
extends Control
# A question over whatever is on the screen (FUN_005CA1D0): a board in the middle, lines of 32 letters, and the choices beside each other.
signal chosen(number: int)

const ROOM := Vector2(1280.0, 720.0)
const LETTERS := 32
const FIRST := -100.0                   # the first line from the middle, and from line to line
const LINE := 50.0
const CHOICES := 150.0
const INK := Color("606000")
const YELLOW := Color("ffff00")
const DEAF := 1.0                       # seconds before it takes an answer

var at := 0
var _texts: Array = []                  # numbers of strings.json
var _choices: Array = []
var _plates: Array[Control] = []
var _board := Control.new()
var _time := 0.0


func _init(texts: Array, choices: Array, first: int) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texts = texts
	_choices = choices
	at = first


func _ready() -> void:
	add_child(_board)
	var ground := _picture("images/msgboxbg.png", _board)
	var y := FIRST
	for number: int in _texts:
		for line in lines_of(str(Assets.json("strings")["strings"][number][0])):
			_write(line, _board).position.y = y
			y += LINE
	for i in _choices.size():
		var plate := Control.new()
		plate.position = Vector2((i - _choices.size() * 0.5 + 0.5) * floorf(ground.size.x / (_choices.size() + 1)), CHOICES)
		_board.add_child(plate)
		_picture("images/msgopt%d.png" % (i + 1), plate).modulate = YELLOW
		_write(str(Assets.json("strings")["strings"][_choices[i]][0]), plate)
		_plates.append(plate)
	resized.connect(_fit)
	_fit()


## A line ends at the last blank of its first 32 letters (FUN_005C9D60).
static func lines_of(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var from := 0
	while from < text.length():
		var to := from + LETTERS
		if to < text.length():
			while to > from and text[to] != " ":
				to -= 1
			to = from + LETTERS if to <= from else to
		out.append(text.substr(from, to - from))
		from = to
	return out


func _picture(file: String, parent: Control) -> TextureRect:
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = Assets.texture(file)
	parent.add_child(picture)
	picture.size = picture.texture.get_size() if picture.texture else Vector2.ZERO
	picture.position = -picture.size * 0.5
	return picture


func _write(line: String, parent: Control) -> BitmapText:
	var says := BitmapText.new()
	says.font = "regular24"
	says.tint = INK
	says.centered = true
	says.middle = true
	says.text = line
	parent.add_child(says)
	return says


func _fit() -> void:
	var s := minf(size.x / ROOM.x, size.y / ROOM.y)
	_board.scale = Vector2(s, s)
	_board.position = size * 0.5


func _process(delta: float) -> void:
	_time += delta
	for i in _plates.size():
		_plates[i].scale = Vector2(1.0 + 0.2 * sin(_time * TAU), 1.0 + 0.2 * cos(_time * TAU)) if i == at else Vector2.ONE


func _input(event: InputEvent) -> void:
	# nothing below it hears a key; there is no way back but an answer
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction):
		return
	get_viewport().set_input_as_handled()
	if _time <= DEAF or event.is_echo():
		return
	var to := clampi(at + int(event.is_action_pressed("right")) - int(event.is_action_pressed("left")), 0, _choices.size() - 1)
	if to != at:
		at = to
		Sound.sfx(Sound.MOVE)
	elif event.is_action_pressed("confirm"):
		Sound.sfx(Sound.CONFIRM)
		queue_free()
		chosen.emit(at)
