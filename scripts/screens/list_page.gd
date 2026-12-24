class_name ListPage
extends MenuPage
# A list of the menus on the green picture: the entries stand at an angle to the eye, grow in one below the other and the chosen one
# swells once a second. FUN_005C3120, FUN_005C2970 and FUN_005C1E40.

const COLORS := [Color8(0xFF, 0x60, 0x60), Color8(0xFF, 0xFF, 0x60), Color8(0x60, 0x60, 0xFF), Color8(0x60, 0xFF, 0x60), Color8(0x60, 0xFF, 0xFF), Color8(0xFF, 0x60, 0xFF)]
const RIGHT := 800.0                    # where the entries end
const WIDEST := 400.0                   # the first and the last entry; those between them and a single one may be wider
const WIDEST_BETWEEN := 550.0
const GROWN := 0.4                      # seconds until an entry has its size, and until it has stopped shaking
const STILL := 1.0
const SHAKE := 0.2
const SHAKES := 4.0
const SWELL := 0.1

var choice := 0
var _items: Array = []                  # the number of every entry
var _lines: Array = []
var _fits: Array = []
var _time := 0.0


func setup(title: String, items: Array, texts: Array, margin: float) -> void:
	fit(margin)
	_items = items
	_ground("BACKGROUND1.PNG")
	_title(title, true)
	_foot(true)
	for i in items.size():
		var line := _line(texts[i], "title", COLORS[int(items[i]) % COLORS.size()])
		line.middle = true
		var widest := WIDEST_BETWEEN if items.size() == 1 or i > 0 and i < items.size() - 1 else WIDEST
		_fits.append(minf(1.0, widest / line.width_of(texts[i])))
		_lines.append(line)
	_process(0.0)


func item() -> int:
	return _items[choice]


func move(way: int) -> bool:
	var before := choice
	choice = clampi(choice + way, 0, _items.size() - 1)
	return choice != before


func _process(delta: float) -> void:
	_time += delta
	var step := int(WHOLE.y) / (_items.size() + 3)
	for i in _items.size():
		var grown := Vector2.ONE * _growth()
		if _time > STILL and i == choice:
			grown.x = 1.0 + SWELL * sin(_time * TAU)
		grown.x *= _fits[i]
		if _fits[i] < 0.5:
			grown.y = _fits[i] + 0.5
		var width: float = _lines[i].width_of(_lines[i].text)
		_lines[i].bend = func(at: Vector2) -> Vector2: return _seen(at - Vector2(width, 0.0), Vector2(RIGHT, step * (2 + i)), grown, TILT)
		_lines[i].queue_redraw()


func _growth() -> float:
	if _time < GROWN:
		return pow(_time / GROWN, 2.0)
	if _time >= STILL:
		return 1.0
	var past := (_time - GROWN) / (STILL - GROWN)
	return 1.0 + SHAKE * (1.0 - past) * (1.0 + sin(past * SHAKES * TAU))
