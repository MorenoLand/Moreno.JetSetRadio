class_name Captions
extends Control
# What somebody says in a scene, letter by letter, with the name over it (FUN_0045B2F0, FUN_0045B140, FUN_004A4FC0). Places are those of the
# game's 640 x 480 picture. $w waits, $f begins anew, $n breaks the line, $c[n] is a colour.
const PICTURE := Vector2(640, 480)
const WAITS := 15
const LINE := 24.0
const WIDE_LETTERS := 0xFF00           # from here on a letter takes the place of two
const DOTS := "\u2026"
const DASH := "\u2212"

var _text := ""
var _shown := 0
var _wait := 0
var _place := Vector2.ZERO
var _name := ""
var _name_place := Vector2.ZERO
var _name_ticks := -1                  # below 0 it stays
var _sheet := Node2D.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)


func say(text: String, at: Vector2) -> void:
	_text = text
	_place = at
	_shown = 0
	_wait = 0
	_fill()


func name_him(text: String, at: Vector2, ticks: int) -> void:
	_name = text
	_name_place = at
	_name_ticks = ticks
	_fill()


func tick() -> void:
	if _name != "" and _name_ticks >= 0:
		_name_ticks -= 1
		if _name_ticks <= 0:
			_name = ""
			_fill()
	if _wait > 0:
		_wait -= 1
	elif _shown < _text.length():
		_type()
		_fill()


func _type() -> void:
	while _shown < _text.length() and _text[_shown] == "$":
		match _text.substr(_shown + 1, 1):
			"c": _shown += 5
			"n": _shown += 2
			"f":
				_text = _text.substr(_shown + 2)
				_shown = 0
				return
			"w":
				_text = _text.erase(_shown, 2)
				_wait = WAITS
				return
			_: break
	_shown = mini(_shown + 1, _text.length())


func _fill() -> void:
	for line in _sheet.get_children():
		line.queue_free()
	_write(_text.substr(0, _shown), _place)
	_write(_name, _name_place)


func _write(text: String, at: Vector2) -> void:
	var rows := text.split("$n")
	for row in rows.size():
		var color := Color.WHITE
		var line: String = rows[row]
		if line.begins_with("$c["):
			color = PadText.COLORS.get(line[3], Color.WHITE)
			line = line.substr(5)
		var x := 0.0
		for run in _runs(line):
			var letters := BitmapText.new()
			letters.font = "font24"
			letters.text_scale = PadText.LETTER_SCALE
			letters.pitch = PadText.LETTER * (2.0 if run[1] == 2 else 2.0 / 3.0 if run[1] == 3 else 1.0)
			letters.tint = color
			letters.position = at + Vector2(x, row * LINE)
			letters.text = run[0]
			_sheet.add_child(letters)
			x += str(run[0]).length() * letters.pitch * letters.text_scale


# The pieces of a line by how wide their letters are: 1 half, 2 whole, 3 the three dots, which take the place of two letters together.
static func _runs(line: String) -> Array:
	var runs: Array = []
	for c in line:
		var kind := 3 if c == DOTS else 2 if c.unicode_at(0) > WIDE_LETTERS or c == DASH else 1
		var letter := "..." if kind == 3 else "-" if c == DASH else String.chr(c.unicode_at(0) - 0xFEE0) if kind == 2 else c
		if runs.is_empty() or runs[-1][1] != kind:
			runs.append(["", kind])
		runs[-1][0] += letter
	return runs


func _process(_delta: float) -> void:
	var s := size.y / PICTURE.y
	_sheet.scale = Vector2.ONE * s
	_sheet.position.x = (size.x - PICTURE.x * s) * 0.5
