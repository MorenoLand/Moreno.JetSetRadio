class_name MenuPage
extends Control
# What the pages of the menus share: a picture of 1280 x 720, a title that stands at an angle to the eye and the bar with the buttons.

const WHOLE := Vector2(1280.0, 720.0)
const DEPTH := 720.0                    # how far the eye is from the page
const TILT := PI / 6.0
const TITLE_COLOR := Color8(0xFF, 0x40, 0x40)
const TITLE_TOP := 100.0
const TITLE_RIGHT := [950.0, 400.0]     # FUN_005CD490: on the right the middle and the widest, on the left where it begins and the widest
const TITLE_LEFT := [200.0, 600.0]
const FOOT := Rect2(0.0, 645.0, 1280.0, 30.0)
const FOOT_COLOR := Color8(0, 0, 0, 0x80)
const FOOT_PARTS := [[174, 320.0, "images/button_a.png"], [175, 960.0, "images/button_b.png"]]
const FOOT_GAP := 16.0

var _beside := Vector2.ZERO             # what the window shows around the picture


func fit(margin: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scale = Vector2.ONE * minf(Screen.PICTURE.y / WHOLE.y, (Screen.PICTURE.x + margin * 2.0) / WHOLE.x)
	position = (Screen.PICTURE - WHOLE * scale) * 0.5
	_beside = (position + Vector2(margin, 0.0)) / scale


static func word(number: int) -> String:
	return str(Assets.json("strings")["strings"][number][0])


func _line(text: String, font: String, color: Color, over: Control = self) -> BitmapText:
	var line := BitmapText.new()
	line.font = font
	line.tint = color
	over.add_child(line)
	line.text = text
	return line


func _seen(at: Vector2, place: Vector2, grown: Vector2, turn: float) -> Vector2:
	var middle := WHOLE * 0.5
	return middle + (place + Vector2(at.x * grown.x * cos(turn), at.y * grown.y) - middle) / (1.0 + at.x * grown.x * sin(turn) / DEPTH)


func _title(text: String, on_right: bool, over: Control = self) -> void:
	var line := _line(text, "title", TITLE_COLOR, over)
	line.centered = true
	line.middle = true
	var width := line.width_of(text)
	var x: float = TITLE_RIGHT[0] if on_right else TITLE_LEFT[0] + width * 0.5
	var grown := Vector2(minf(1.0, float((TITLE_RIGHT if on_right else TITLE_LEFT)[1]) / width), 1.0)
	line.bend = _seen.bind(Vector2(x, TITLE_TOP + (line.line_height() + BitmapText.EDGE) * 0.5), grown, -TILT if on_right else TILT)


func _picture(name: String, place: Rect2, over: Control = self) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = Assets.texture("images/" + name)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(picture)
	picture.position = place.position
	picture.size = place.size
	return picture


func _ground(name: String, over: Control = self) -> void:
	_picture(name, Rect2(-_beside, WHOLE + _beside * 2.0), over)


func _foot(chooses: bool, over: Control = self) -> void:
	# FUN_005CD890
	var bar := ColorRect.new()
	bar.color = FOOT_COLOR
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(bar)
	bar.position = Vector2(-_beside.x, FOOT.position.y)
	bar.size = Vector2(WHOLE.x + _beside.x * 2.0, FOOT.size.y)
	for part: Array in FOOT_PARTS.slice(0 if chooses else 1):
		var line := _line(word(part[0]), "pausemenu", Color.WHITE, over)
		line.middle = true
		var left: float = part[1] - line.width_of(line.text) * 0.5
		line.position = Vector2(left + FOOT_GAP, FOOT.get_center().y + 3.0)
		var button := Assets.texture(part[2])
		if button:
			_picture(str(part[2]).get_file(), Rect2(Vector2(left - FOOT_GAP, FOOT.get_center().y - button.get_height() * 0.5), button.get_size()), over)
