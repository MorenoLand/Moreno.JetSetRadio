class_name GraffitiPainter
extends Control
# Paints a graffiti by hand on two layers (task 0x225: FUN_0046EFC0, FUN_0046C800, FUN_0046CC60, FUN_0046FB20). The strokes since the last
# change lie on a layer of their own until the next one is begun, so that one can be taken back.
enum {TOOLS, PAINT, ERASE, CLEAR, ZOOM, LEAVE, SAVE}
enum {DO_PAINT, DO_ERASE, DO_CLEAR, DO_ZOOM, DO_LAYER, DO_LETTERS, DO_SAVE, COLORS}     # the choices, then those of the modes
const GREYS := 0x84
const ZOOMS := 0x89
const YES := 0x8C
const NO := 0x8D
const BOTTOM := 0
const TOP := 1
const WORKING := 2
const LETTERS := 3                      # what the letters came to, between the bottom and the top
const ROW := 25
const FACTORS := [1.0, 2.0, 4.0]
const VIEW := Vector2(512.0, 256.0)     # what the enlarged picture is cut to
const MIDDLE := Vector2(320.0, 192.0)
const SPEED := 6.0
const STILL_FRAME := Rect2(272.0, 152.0, 96.0, 80.0)
const FRAME_COLOR := Color8(0x78, 0x78, 0x78)
# which points of a square of four take the colour, by how far the trigger is pressed and the pass; every pass is one point smaller
const MASKS := [[0x8020, 0xA0A0, 0xA5A5], [0xA0A0, 0xA5A5, 0xFFFF], [0xA5A5, 0xA5A5, 0xFFFF], [0xA5A5, 0xFFFF, 0xFFFF]]
const GREEN := 0xFF00DC00
const BLUE := Color8(0, 0, 0x6E)
const MARKS := {DO_PAINT: Vector2(-432.0, 0.0), DO_ERASE: Vector2(-365.0, 0.0), DO_CLEAR: Vector2(-298.0, 0.0), DO_ZOOM: Vector2(-231.0, 0.0), DO_SAVE: Vector2(67.0, 0.0),
		YES: Vector2(-239.0, 78.0), NO: Vector2(-127.0, 78.0)}
const COLOR_AT := Vector2(64.0, 376.0)
const GREY_X := 389.0
const COLOR_STEP := 13.0
const COLOR_SIZE := 12.0
const ZOOM_BOX := Rect2(228.0, 388.0, 56.0, 32.0)
const ZOOM_STEP := 60.0
const BLINK := 30
const TITLE := Vector2(368.0, 34.0)
const TITLES := {DO_PAINT: [28, 27], DO_ERASE: [29, 29], DO_CLEAR: [33, 32], DO_ZOOM: [34, 34], DO_LAYER: [35, 36], DO_LETTERS: [37, 37], DO_SAVE: [17, 17]}
const MODE_TITLES := {PAINT: [28, 27], ERASE: [31, 30], CLEAR: [33, 32], ZOOM: [34, 34]}
const LINE_END := 600.0
const HELP_COLOR := Color8(0xF0, 0xF0, 0xF0)
const ASKS := {LEAVE: [52, [53, 54, 55, 56]], SAVE: [44, [45, 46, 47, 48]]}
const ASK_Y := 162.0
const ASK_STEP := 26.0
const ASK_AT := Vector2(0.0, -94.0)
const ASK_MARKS := [Vector2(-237.0, -30.0), Vector2(-130.0, -30.0)]
const HISS := 1                         # of the garage's own effects
const STICK_KEYS := [KEY_A, KEY_D, KEY_W, KEY_S]

signal left                             # back to the garage
signal kept                             # the picture was stored
signal types                            # to the letters

var mode := TOOLS
var choice := DO_PAINT
var layer := BOTTOM
var picture_size: Vector2
var layers: Array[Image] = []
var at: Vector2                         # the place on the picture
var _size := 0
var _info: Dictionary
var _shown: Array[ImageTexture] = []
var _of := BOTTOM                       # the layer the strokes that are not laid down belong to
var _zoom := 0
var _color := 0
var _before := TOOLS
var _yes := false
var _from_letters := false
var _guide := false
var _spraying := 0
var _last := {}
var _blink := 0
var _lines: Array = []
var _hiss := AudioStreamPlayer.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func setup(info: Dictionary, of_size: int) -> void:
	_info = info
	_size = of_size
	picture_size = GarageGraffiti.SIZES[of_size]
	at = picture_size * 0.5
	for i in 4:
		layers.append(Image.create_empty(int(picture_size.x), int(picture_size.y), false, Image.FORMAT_RGBA8))
		_shown.append(ImageTexture.create_from_image(layers[i]))
	_hiss.bus = Sound.EFFECTS_BUS
	_hiss.stream = Sound.going_on(int(Assets.json("audio/sfx")["garage"]["0"]), HISS)
	add_child(_hiss)
	_write()


static func color_of(number: int) -> Color:
	# FUN_0046EDB0
	var n := 0x7C - 0x1F * (number - GREYS) if number >= GREYS else number - COLORS
	return Color8(n / ROW * 0x38 | 0x10, n % ROW / 5 * 0x38 | 0x10, n % 5 * 0x38 | 0x10)


static func _stored(color: Color) -> Color:
	# a point keeps four bits of every part
	return Color8((color.r8 >> 4) * 17, (color.g8 >> 4) * 17, (color.b8 >> 4) * 17)


# --- what is done with the choices ----------------------------------------------------------------------------

func press(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return
	if mode in [PAINT, ERASE] and (event is InputEventJoypadMotion or event is InputEventKey and event.physical_keycode in STICK_KEYS):
		return
	var way := Vector2i(int(event.is_action_pressed("right")) - int(event.is_action_pressed("left")), int(event.is_action_pressed("down")) - int(event.is_action_pressed("up")))
	if mode in [LEAVE, SAVE]:
		_answer(event, way.x)
	elif way != Vector2i.ZERO:
		step(way)
	elif event.is_action_pressed("boost"):
		_to_erasing()
	elif event.is_action_pressed("map"):
		_take_back()
	elif event.is_action_pressed("back"):
		_back()
	elif event.is_action_pressed("pause"):
		_guide = _guide or _size == Graffiti.SMALL and Input.is_action_pressed("boost")
	elif event.is_action_pressed("confirm"):
		_choose()
	_write()


func step(way: Vector2i) -> void:
	var before := choice
	if choice < COLORS:
		choice = clampi(choice + way.x, DO_PAINT, DO_SAVE) if mode == TOOLS else choice
	elif choice < GREYS:
		var column := (choice - COLORS) % ROW
		var row := (choice - COLORS) / ROW
		if way.x != 0 and column + way.x in [-1, ROW]:
			choice = GREYS + row
		else:
			choice = COLORS + column + way.x + posmod(row + way.y, 5) * ROW
	elif choice < ZOOMS:
		if way.x != 0:
			choice = COLORS + (choice - GREYS) * ROW + (0 if way.x > 0 else ROW - 1)
		else:
			choice = GREYS + posmod(choice - GREYS + way.y, 5)
	elif choice < YES:
		choice = clampi(choice + way.x, ZOOMS, YES - 1)
		_zoom = choice - ZOOMS
	else:
		choice = clampi(choice + way.x, YES, NO)
	if choice != before:
		Sound.sfx(Sound.MOVE)
	if choice >= COLORS and choice < ZOOMS:
		_color = choice


func _choose() -> void:
	match choice:
		DO_PAINT:
			mode = PAINT
			choice = maxi(_color, COLORS)
		DO_ERASE:
			if mode == ERASE:
				_back()
				return
			mode = ERASE
			_begin_erasing()
		DO_CLEAR:
			mode = CLEAR
			choice = NO
		DO_ZOOM:
			mode = ZOOM
			choice = ZOOMS + _zoom
		DO_LAYER:
			layer = BOTTOM if layer == TOP else TOP
			_lay_down()
		DO_LETTERS:
			types.emit()
		DO_SAVE:
			_zoom = 0
			_ask(SAVE)
		YES, NO:
			if choice == YES:
				layers[layer].fill(Color.TRANSPARENT)
				layers[WORKING].fill(Color.TRANSPARENT)
				_refresh()
			mode = TOOLS
			choice = DO_CLEAR
			return
		_:
			if choice < ZOOMS:
				_lay_down()
				choice = DO_PAINT
			else:
				choice = DO_ZOOM
			mode = TOOLS
	Sound.sfx(Sound.CONFIRM)


func _back() -> void:
	match mode:
		TOOLS:
			Sound.sfx(Sound.BACK)
			_ask(LEAVE)
		PAINT:
			_lay_down()
			choice = DO_PAINT
			mode = TOOLS
		ERASE:
			mode = TOOLS
			_end_erasing()
		CLEAR:
			choice = DO_CLEAR
			mode = TOOLS
		ZOOM:
			choice = DO_ZOOM
			mode = TOOLS


func _to_erasing() -> void:
	if mode == PAINT:
		_lay_down()
	if mode != ERASE:
		mode = ERASE
		choice = DO_ERASE
		_begin_erasing()


func _ask(what: int) -> void:
	_before = mode
	mode = what
	_yes = what == SAVE


## Goes on with the letters in this shape; `keeps` asks whether to store it at once.
func take(letters: Image, keeps: bool) -> void:
	layers[LETTERS] = letters
	_from_letters = keeps
	if keeps:
		_ask(SAVE)
	elif mode == SAVE:
		mode = TOOLS
	_refresh()
	_write()


func _answer(event: InputEvent, way: int) -> void:
	# FUN_0046CB40, FUN_00471CC0
	if way != 0:
		_yes = way < 0
		Sound.sfx(Sound.MOVE)
	elif event.is_action_pressed("back") and _yes:
		_yes = false
	elif event.is_action_pressed("confirm") and _yes:
		if mode == LEAVE:
			Sound.sfx(Sound.CONFIRM)
			left.emit()
		elif Graffiti.keep(_size, finished_picture()):
			Sound.sfx(Sound.CONFIRM)
			kept.emit()
		else:
			Sound.sfx(Sound.BACK)
	elif event.is_action_pressed("confirm") or event.is_action_pressed("back"):
		Sound.sfx(Sound.BACK)
		mode = _before
		if _from_letters:
			_from_letters = false
			types.emit()


# --- the layers -----------------------------------------------------------------------------------------------

func _whole() -> Rect2i:
	return Rect2i(Vector2i.ZERO, Vector2i(picture_size))


func _lay_down() -> void:
	# FUN_0046E9D0
	if mode == ERASE:
		layers[_of].copy_from(layers[WORKING])
		layers[WORKING].copy_from(layers[layer])
	else:
		_merge()
	_of = layer
	_refresh()


func _merge() -> void:
	layers[_of].blit_rect_mask(layers[WORKING], layers[WORKING], _whole(), Vector2i.ZERO)
	layers[WORKING].fill(Color.TRANSPARENT)


func _begin_erasing() -> void:
	# FUN_0046EBC0: the working layer becomes the layer that is erased
	_merge()
	layers[WORKING].copy_from(layers[_of])
	_of = layer
	_refresh()


func _end_erasing() -> void:
	layers[_of].copy_from(layers[WORKING])
	layers[WORKING].fill(Color.TRANSPARENT)
	_of = layer
	_refresh()


func _take_back() -> void:
	if mode == PAINT:
		layers[WORKING].fill(Color.TRANSPARENT)
	elif mode == ERASE:
		layers[WORKING].copy_from(layers[_of])
	else:
		return
	_spraying = 0
	_refresh()


func _refresh() -> void:
	for i in layers.size():
		_shown[i].update(layers[i])


## What lies under and over the letters.
func painted() -> Array:
	return [_shown[BOTTOM], _shown[TOP]]


## The layers in one picture.
func finished_picture() -> Image:
	var whole := layers[BOTTOM].duplicate() as Image
	for i in [WORKING, LETTERS, TOP] if _of == BOTTOM else [LETTERS, TOP, WORKING]:
		whole.blit_rect_mask(layers[i], layers[i], _whole(), Vector2i.ZERO)
	return whole


# --- the can --------------------------------------------------------------------------------------------------

func tick() -> void:
	_blink = (_blink + 1) % BLINK
	if mode in [PAINT, ERASE]:
		var pull := pulled()
		at = (at + tilted() * SPEED / FACTORS[_zoom]).clamp(Vector2.ZERO, picture_size)
		_spray(pull)
		if _spraying == 0:
			_hiss.stop()
		elif not _hiss.playing:
			_hiss.play()
	else:
		_spraying = 0
		_hiss.stop()
	queue_redraw()


static func tilted() -> Vector2:
	var held := func(key: Key) -> float: return float(Input.is_physical_key_pressed(key))
	var way := Vector2(held.call(KEY_D) - held.call(KEY_A), held.call(KEY_S) - held.call(KEY_W))
	for pad in Input.get_connected_joypads():
		var axis := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		way += axis if axis.length() > InputMap.action_get_deadzone("left") else Vector2.ZERO
	return way.limit_length()


## How far the triggers are pressed, 0 to 255: thick and thin.
static func pulled() -> Vector2i:
	var pull := Vector2(float(Input.is_physical_key_pressed(KEY_C)), float(Input.is_physical_key_pressed(KEY_Z)))
	for pad in Input.get_connected_joypads():
		pull = pull.max(Vector2(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT), Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)))
	return Vector2i(pull * 255.0)


func _spray(pull: Vector2i) -> void:
	var before := _last
	var share := (pull.x if pull.x > 0 else pull.y) / 256.0
	_last = {"at": at, "reach": (int(share * 12.0) + 4) * 0.5 if pull.x > 0 else (int(share * 4.0) + 1) * 0.5}
	if pull == Vector2i.ZERO:
		_spraying = 0
		return
	_spraying = mini(_spraying + 1, 2)
	if _spraying == 1:
		before = _last
		if mode == PAINT:
			_merge()
		else:
			layers[_of].copy_from(layers[WORKING])
		_of = layer
	var old := Rect2(before["at"] - Vector2.ONE * before["reach"], Vector2.ONE * before["reach"] * 2.0)
	var new := Rect2(at - Vector2.ONE * _last["reach"], Vector2.ONE * _last["reach"] * 2.0)
	if mode == ERASE:
		_stroke(old, new, before["at"], Color.TRANSPARENT, 0xFFFF)
	else:
		for mask: int in MASKS[int(share * 4.0)]:
			_stroke(old, new, before["at"], _stored(color_of(maxi(_color, COLORS))), mask)
			old = _smaller(old)
			new = _smaller(new)
	_refresh()


static func _smaller(box: Rect2) -> Rect2:
	var from := box.position
	var to := box.end
	for i in 2:
		from[i] += 1.0 if from[i] + 1.0 < to[i] else 0.0
		to[i] -= 1.0 if from[i] < to[i] - 1.0 else 0.0
	return Rect2(from, to - from)


## What lies between the square at the last place and the one at this place.
func _stroke(old: Rect2, new: Rect2, before: Vector2, color: Color, mask: int) -> void:
	if before == at:
		var from := new.position.clamp(Vector2.ZERO, picture_size).round()
		var to := new.end.clamp(Vector2.ZERO, picture_size).round()
		for y in range(int(from.y), int(to.y)):
			for x in range(int(from.x), int(to.x)):
				_point(x, y, color, mask)
		return
	var a := old.position
	var b := old.end
	var c := new.position
	var d := new.end
	var corners: Array = []
	if at.x <= before.x:
		corners = [c, Vector2(d.x, c.y), Vector2(b.x, a.y), b, Vector2(a.x, b.y), Vector2(c.x, d.y)] if before.y >= at.y \
				else [c, a, Vector2(b.x, a.y), b, d, Vector2(c.x, d.y)]
	else:
		corners = [a, c, Vector2(d.x, c.y), d, b, Vector2(a.x, b.y)] if before.y >= at.y else [a, Vector2(b.x, a.y), Vector2(d.x, c.y), d, Vector2(c.x, d.y), Vector2(a.x, b.y)]
	for i in range(1, corners.size() - 1):
		_triangle([corners[0], corners[i], corners[i + 1]], color, mask)


func _triangle(corners: Array, color: Color, mask: int) -> void:
	# FUN_004AA990: line by line between the long edge and the two short ones, both ends included
	corners.sort_custom(func(one: Vector2, other: Vector2) -> bool: return one.y < other.y)
	var from := maxf(minf(minf(corners[0].x, corners[1].x), corners[2].x), 0.0)
	var to := minf(maxf(maxf(corners[0].x, corners[1].x), corners[2].x), picture_size.x - 1.0)
	for part in 2:
		var top: Vector2 = corners[part]
		var bottom: Vector2 = corners[part + 1]
		if bottom.y == top.y or bottom.y < 0.0 or top.y >= picture_size.y:
			continue
		for y in range(roundi(clampf(top.y, 0.0, picture_size.y - 1.0)), roundi(clampf(bottom.y, 0.0, picture_size.y - 1.0)) + 1):
			var short: float = top.x + (y - top.y) * (bottom.x - top.x) / (bottom.y - top.y)
			var long: float = corners[0].x + (y - corners[0].y) * (corners[2].x - corners[0].x) / (corners[2].y - corners[0].y)
			for x in range(roundi(clampf(minf(short, long), from, picture_size.x)), roundi(clampf(maxf(short, long), -1.0, to)) + 1):
				_point(x, y, color, mask)


func _point(x: int, y: int, color: Color, mask: int) -> void:
	if mask & (0x8000 >> ((x & 3) + (y & 3) * 4)):
		layers[WORKING].set_pixel(x, y, color)


# --- what is seen ---------------------------------------------------------------------------------------------

func _write() -> void:
	for line in _lines:
		line.queue_free()
	_lines.clear()
	var texts: Array = _info["texts"]
	if mode in ASKS:
		_center(texts[ASKS[mode][0]], TITLE)
		var y := ASK_Y
		for number in ASKS[mode][1]:
			_center(texts[number], Vector2(MIDDLE.x, y), 1.0, HELP_COLOR)
			y += ASK_STEP
		return
	var title: Array = MODE_TITLES.get(mode, TITLES.get(choice, []))
	_center(texts[title[layer]], TITLE)
	if _zoom != 0:
		return
	if mode in [PAINT, ERASE]:
		_say(texts[38], Vector2(50.0, 74.0), 0.75, HELP_COLOR)
		_say(texts[39 if mode == PAINT else 40], Vector2(320.0, 74.0), 0.7, HELP_COLOR)
	if mode != ERASE:
		_center(texts[41], Vector2(184.0, 296.0), 0.75)
		_say(texts[42], Vector2(336.0, 296.0), 0.7)


func _say(text: String, place: Vector2, grown := 1.0, color := Color.WHITE) -> void:
	grown = minf(grown, (LINE_END - place.x) / PadText.width_of(text))       # the names of keys are longer than the pictures of the buttons
	_lines.append(PadText.of(text, place, grown, color))
	add_child(_lines.back())


func _center(text: String, place: Vector2, grown := 1.0, color := Color.WHITE) -> void:
	_say(text, Vector2(place.x - PadText.width_of(text, grown) * 0.5, place.y).floor(), grown, color)


func _part(slot: String, place := Vector2.ZERO, color := -1) -> void:
	var parts: Array = _info["pictures"][slot]
	PictureParts.draw(self, parts if color < 0 else PictureParts.tinted(parts, color), place)


func _draw() -> void:
	_part("014")
	if mode in ASKS:
		_part("018" if mode == LEAVE else "030")
		_draw_picture()
		_part("04c")
		_part("134", ASK_AT)
		_part("068", ASK_MARKS[0 if _yes else 1], GREEN)
		_part("13c", ASK_AT)
		return
	_part("030")
	_part("0c0" if mode == TOOLS else "0c4")
	if mode == CLEAR:
		for number in [DO_CLEAR, YES, NO]:
			_part("068", MARKS[number], 0xFFFFFFFF)
	elif mode in [PAINT, ZOOM]:
		_part("068", MARKS[DO_PAINT if mode == PAINT else DO_ZOOM], 0xFFFFFFFF)
	if MARKS.has(choice):
		_part("068", MARKS[choice], GREEN)
	elif choice == DO_LETTERS:
		_part("06c", Vector2.ZERO, GREEN)
	_part("0e0")
	if choice == DO_LAYER:
		_part("0d0" if layer == BOTTOM else "0dc", Vector2(-1.0 if layer == BOTTOM else 0.0, 0.0))
	elif layer == BOTTOM:
		_part("0c8" if mode == TOOLS else "0cc")
	else:
		_part("0d4" if mode == TOOLS else "0d8")
	if mode == ZOOM:
		_part("0f8")
		_part("0f4")
		draw_rect(Rect2(ZOOM_BOX.position + Vector2(ZOOM_STEP * _zoom, 0.0), ZOOM_BOX.size), BLUE, false, 1.0)
	_draw_picture()
	if _zoom == 0:
		_part("034")
	if mode == PAINT:
		_draw_colors()
	elif mode == CLEAR:
		_part("0f0")


func _draw_colors() -> void:
	for number in range(COLORS, ZOOMS):
		draw_rect(Rect2(_color_at(number), Vector2.ONE * COLOR_SIZE), color_of(number))
	draw_rect(Rect2(432.0, 389.0, 38.0, 38.0), BLUE)
	draw_rect(Rect2(433.0, 390.0, 36.0, 36.0), color_of(choice))
	# FUN_0046EE20: two corners of the frame go from black to white and back
	var light := int(absf(_blink * 2.0 / BLINK - 1.0) * 255.0)
	var bright := Color8(light / 2, light / 2, light)
	var box := Rect2(_color_at(choice), Vector2.ONE * COLOR_SIZE)
	draw_polyline_colors([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), box.position], [BLUE, bright, BLUE, bright, BLUE], 1.0)


func _color_at(number: int) -> Vector2:
	return Vector2(GREY_X, COLOR_AT.y + (number - GREYS) * COLOR_STEP) if number >= GREYS else COLOR_AT + Vector2((number - COLORS) % ROW, (number - COLORS) / ROW) * COLOR_STEP


func _draw_picture() -> void:
	var factor: float = FACTORS[_zoom]
	var view := (picture_size * factor).min(VIEW)
	var seen := view / factor
	var source := Rect2((at - seen * 0.5).clamp(Vector2.ZERO, picture_size - seen), seen)
	var place := Rect2(MIDDLE - view * 0.5, view)
	var erases := mode == ERASE or mode == LEAVE and _before == ERASE
	for i in [BOTTOM, LETTERS, TOP]:
		if not erases or i != _of:
			draw_texture_rect_region(_shown[i], place, source)
		if i == _of:
			draw_texture_rect_region(_shown[WORKING], place, source)
	for i in int(factor):
		draw_rect(place.grow(-i), FRAME_COLOR, false, 1.0)
	if _guide and _zoom == 0 and mode != SAVE:
		draw_rect(STILL_FRAME, FRAME_COLOR, false, 1.0)
	if mode in [PAINT, ERASE]:
		_part("0e8" if mode == PAINT else "0ec", place.position + (at - source.position) * factor)
