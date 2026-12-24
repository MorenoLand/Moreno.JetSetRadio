class_name PadText
extends Control
# A line of the game's fixed letters with its signs: $bX is the picture of a button, $c[n] a colour (FUN_004A4FC0, FUN_004A3890).
const LETTER := 18.0
const LETTER_SCALE := 2.0 / 3.0
const WIDE := 24.0                      # a picture takes the place of two letters
const CELL := Vector2(28.0, 26.0)
const ROW := 21
const BUTTONS := {"a": 196, "l": 197, "r": 198, "1": 199, "2": 200, "b": 201, "y": 202, "x": 203, "d": 205}
const KEYS := {"a": "ENTER", "l": "Z", "r": "C", "1": "W A S D", "b": "ESC", "y": "M", "x": "SHIFT", "d": "ARROWS"}      # what stands there without a pad
const COLORS := {"1": Color.BLACK, "2": Color8(0xC8, 0, 0), "3": Color8(0, 0xFF, 0), "4": Color8(0x40, 0x40, 0xFF), "5": Color8(0xFF, 0xFF, 0), "6": Color8(0xFF, 0x2E, 0)}


static func of(text: String, at: Vector2, grown := 1.0, color := Color.WHITE) -> PadText:
	var line := PadText.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = at
	line._fill(text, grown, color)
	return line


static func width_of(text: String, grown := 1.0) -> float:
	var width := 0.0
	for part in _parts(text):
		width += WIDE if part[0] == "b" else 0.0 if part[0] == "c" else str(part[1]).length() * LETTER * LETTER_SCALE
	return width * grown


## The pieces of a line: a kind (b, c or t) and what it says.
static func _parts(text: String) -> Array:
	var parts: Array = []
	var at := 0
	text = text if not Input.get_connected_joypads().is_empty() else text.replace("$b1 Pad", "$b1")
	while at < text.length():
		if text[at] == "$" and at + 1 < text.length() and text[at + 1] in "bc":
			var colors := text[at + 1] == "c"
			var what := text[at + 3] if colors else text[at + 2]
			parts.append([text[at + 1], what] if colors or not Input.get_connected_joypads().is_empty() else ["t", KEYS[what]])
			at += 5 if colors else 3
			continue
		var next := text.find("$", at + 1)
		next = text.length() if next < 0 else next
		parts.append(["t", text.substr(at, next - at)])
		at = next
	return parts


func _fill(text: String, grown: float, color: Color) -> void:
	var x := 0.0
	for part in _parts(text):
		match part[0]:
			"c": color = COLORS.get(part[1], Color.WHITE)
			"b":
				var cut := AtlasTexture.new()
				cut.atlas = Assets.texture("ui/signs.png")
				cut.region = cell(BUTTONS[part[1]])
				var button := TextureRect.new()
				button.texture = cut
				button.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				button.mouse_filter = Control.MOUSE_FILTER_IGNORE
				button.position.x = x
				button.size = Vector2.ONE * WIDE * grown
				add_child(button)
				x += WIDE * grown
			_:
				var letters := BitmapText.new()
				letters.font = "font24"
				letters.pitch = LETTER
				letters.text_scale = LETTER_SCALE * grown
				letters.tint = color
				letters.position.x = x
				letters.text = part[1]
				add_child(letters)
				x += width_of(part[1], grown)


static func cell(number: int) -> Rect2:
	return Rect2(Vector2(number % ROW, number / ROW) * CELL, CELL)
