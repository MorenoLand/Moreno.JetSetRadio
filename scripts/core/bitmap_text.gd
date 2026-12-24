class_name BitmapText
extends Control
# Text in one of the game's bitmap fonts (assets/fonts/NAME.png and NAME.json, written by tools/fnt.py). The letters
# are white with a dark edge, so `tint` colours the letters and leaves the edge.

const EDGE := 4.0             # what a line is higher than its letters (FUN_0058E450)

var font := "mainmenu":
	set(value):
		font = value
		_load()
		queue_redraw()
var text := "":
	set(value):
		text = value
		queue_redraw()
var tint := Color.WHITE:
	set(value):
		tint = value
		queue_redraw()
var text_scale := 1.0:
	set(value):
		text_scale = value
		queue_redraw()
var centered := false:
	set(value):
		centered = value
		queue_redraw()
var middle := false:         # the position is the middle of the line, not its top
	set(value):
		middle = value
		queue_redraw()
var spacing := 0.0
var pitch := 0.0             # more than 0: every letter takes this much (a fixed width font), letters centred
var bend := Callable()       # where a point of the text comes to lie, for a line that is seen at an angle

var _picture: Texture2D
var _glyphs: Dictionary = {}
var _line := 38.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_load()


func _load() -> void:
	var info: Dictionary = Assets.json("fonts/" + font)
	_glyphs = info.get("glyphs", {})
	_line = float(info.get("line", 38.0))
	_picture = Assets.texture("fonts/" + font + ".png")


func width_of(line: String) -> float:
	var w := 0.0
	for c in line:
		w += _advance(c) + spacing
	return w * text_scale


func line_height() -> float:
	return _line * text_scale


func _advance(c: String) -> float:
	if pitch > 0.0:
		return pitch
	var g: Array = _glyphs.get(str(c.unicode_at(0)), [])
	if g.is_empty():
		return _line * 0.35
	return float(g[0]) + float(g[1])


func _draw() -> void:
	if _picture == null:
		_load()
	if _picture == null:
		return
	# the letters reach out of the control, which has no size: it is not to be left out when its corner lies beside the window
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), false)
	var y := -(_line + EDGE) * 0.5 * text_scale if middle else 0.0
	for line in text.split("\n"):
		var x := -width_of(line) * 0.5 if centered else 0.0
		for c in line:
			var g: Array = _glyphs.get(str(c.unicode_at(0)), [])
			if not g.is_empty():
				var source := Rect2(g[2], g[3], g[4] - g[2], g[5] - g[3])
				if source.size.x > 0.0:
					var left := float(g[0]) if pitch <= 0.0 else (pitch - source.size.x) * 0.5
					_letter(Rect2(x + left * text_scale, y, source.size.x * text_scale, source.size.y * text_scale), source)
			x += (_advance(c) + spacing) * text_scale
		y += _line * text_scale


func _letter(place: Rect2, source: Rect2) -> void:
	if not bend.is_valid():
		draw_texture_rect_region(_picture, place, source, tint)
		return
	var corners := PackedVector2Array()
	var uvs := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(1.0, 0.0), Vector2.ONE, Vector2(0.0, 1.0)]:
		corners.append(bend.call(place.position + place.size * corner))
		uvs.append((source.position + source.size * corner) / _picture.get_size())
	draw_primitive(corners, PackedColorArray([tint, tint, tint, tint]), uvs, _picture)
