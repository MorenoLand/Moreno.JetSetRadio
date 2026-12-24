class_name GestureView
extends Control
# What the spraying asks for: an arrow for every gesture of the point with what it is worth under it (FUN_004E4D70, FUN_004E4EF0,
# FUN_004E5850), the numbers that fly to the score (FUN_004E5480, FUN_004E56D0) and the sums that wait there (FUN_004E5210,
# FUN_004E5BD0). Places are those of the game's 640 x 480 picture.
const PICTURE := Vector2(640, 480)
const PLACES := [[Vector2(320.0, 360.0)], [Vector2(269.6, 360.0), Vector2(370.4, 360.0)], [Vector2(219.2, 360.0), Vector2(320.0, 360.0), Vector2(420.8, 360.0)]]
const ABOVE := 42.0                    # the arrow over its number
const APART := 6                       # ticks between one arrow and the next
const GROWS := 1.0 / 12.0
const PHASE := 0x38E
const FRAMES := 30
const FALLS := 6                       # ticks of the way down after a miss
const FALL := 200.0
const FLIES := 20
const SUM_X := 200.0
const SUM_Y := 96.0
const LINE := 32.0
const WAITS := 20
const DEPTH := 500.0
const LENS := 320.0 / 0.0436476 / 1000.9     # the arrows stand 1000.9 away behind a lens of 0x38E

var _pictures: Dictionary
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _shown := TextureRect.new()
var _arrows: Array[Dictionary] = []    # {gesture, worth, at, wait, grown, hides, gone, frame, node, figure, y}
var _phase := 0
var _missed := false
var _worth_shown := true
var _numbers: Array[Dictionary] = []   # {at, step, rise, bend, left, worth, total, extra}
var _sums: Array[int] = []
var _due: Array[Vector2i] = []         # the points of a step and its extra
var _line := SUM_Y
var _wait := WAITS
var _banks := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shown.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shown.show_behind_parent = true
	var mix := CanvasItemMaterial.new()
	mix.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_shown.material = mix
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = PICTURE.y
	_camera.position.z = DEPTH
	_camera.far = DEPTH * 2.0
	_view.add_child(_camera)
	add_child(_view)
	add_child(_shown)


func _ready() -> void:
	_pictures = Assets.json("screens").get("hud", {}).get("pictures", {})
	_shown.texture = _view.get_texture()
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	_view.size = Vector2i(size.max(Vector2(2, 2)))


## The arrows of a point: the numbers of its gestures and what each is worth.
func ask(gestures: Array, worth: Array) -> void:
	_clear()
	_phase = 0
	_missed = false
	_worth_shown = true
	for i in gestures.size():
		var arrow := {"gesture": int(gestures[i]), "worth": int(worth[i]), "at": PLACES[gestures.size() - 1][i], "wait": i * APART, "grown": 0.0,
				"hides": false, "gone": false, "frame": 0, "y": 0.0}
		_arrows.append(arrow)
		_put(arrow, "gesture")


## The point is done: its numbers fly to the sums. `extra` is what a quick first gesture adds.
func done(extra: int) -> void:
	# FUN_004E5EB0: the first one carries the points of all of them
	_worth_shown = false
	var total := 0
	for arrow in _arrows:
		total += int(arrow["worth"])
	for i in range(1, _arrows.size()):
		_fly(_arrows[i], 0, 0)
	if not _arrows.is_empty():
		_fly(_arrows[0], total, extra)


func missed() -> void:
	# FUN_004E4CE0
	_banks = true
	_missed = true
	_phase = 0
	for arrow in _arrows:
		arrow["frame"] = 0
		_put(arrow, "missed")


## The skater turns away from the spot.
func leave() -> void:
	_clear()
	_banks = true
	for number in _numbers:
		_land(number)
	_numbers.clear()


## Points that go straight to the score: a small spot, or a piece on somebody's back (FUN_004E55D0).
func fly(worth: int) -> void:
	var from := Vector2(320.0 + _width(worth) * 0.5, 360.0)
	_numbers.append({"at": from, "step": (SUM_X - from.x) / FLIES, "rise": -44.0, "bend": 22.0 / 7.0, "left": FLIES, "worth": worth, "total": 0, "extra": 0, "straight": worth})


## The points that have not reached the score yet.
func pending() -> int:
	var sum := 0
	for number in _numbers:
		sum += int(number["total"]) + int(number["extra"]) + int(number.get("straight", 0))
	for due in _due:
		sum += due.x + due.y
	for line in _sums:
		sum += line
	return sum


## `at` is the gesture that is asked for now.
func tick(at: int) -> void:
	_tick_arrows(at)
	for i in range(_numbers.size() - 1, -1, -1):
		var number := _numbers[i]
		number["left"] = int(number["left"]) - 1
		number["at"] += Vector2(number["step"], number["rise"])
		number["rise"] = float(number["rise"]) + float(number["bend"])
		if int(number["left"]) < 1:
			_land(number)
			_numbers.remove_at(i)
	_tick_sums()
	_shown.visible = not _arrows.is_empty()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _shown.visible else SubViewport.UPDATE_DISABLED
	queue_redraw()


func _tick_arrows(now: int) -> void:
	for i in _arrows.size():
		var arrow := _arrows[i]
		var over := 0.0
		if _missed:
			arrow["y"] = sin(_phase * PI * 0.5 / FALLS) * FALL
			arrow["frame"] = mini(int(arrow["frame"]) + 1, FRAMES - 1)
		else:
			arrow["wait"] = maxi(int(arrow["wait"]) - 1, 0)
			if int(arrow["wait"]) == 0:
				if arrow["hides"]:
					arrow["gone"] = arrow["gone"] or arrow["grown"] <= 0.0
					arrow["grown"] = maxf(float(arrow["grown"]) - GROWS, 0.0)
				else:
					arrow["grown"] = minf(float(arrow["grown"]) + GROWS, 1.0)
				if now >= i:
					arrow["frame"] = (int(arrow["frame"]) + 1) % FRAMES
			arrow["hides"] = arrow["hides"] or i < now
			if i == now and int(arrow["wait"]) == 0 and arrow["grown"] >= 1.0:
				over = sin(Skater.bams_rad(_phase)) * 5.0 - 10.0
		var place: Vector2 = arrow["at"]
		var node: Node3D = arrow["node"]
		var figure: Figure = arrow["figure"]
		figure.show(figure.pose(0, float(arrow["frame"])))
		node.position = Vector3(place.x - PICTURE.x * 0.5, PICTURE.y * 0.5 - (place.y - ABOVE + over + float(arrow["y"])), 0.0)
		node.scale = Vector3.ONE * maxf(sin(float(arrow["grown"]) * PI * 0.5), 0.0001) * LENS
		node.visible = arrow["grown"] > 0.0
	if _missed:
		_phase += 1
		if _phase > FALLS:
			_clear()
	else:
		_phase += PHASE
		if not _arrows.is_empty() and _numbers.is_empty() and _arrows.all(func(arrow: Dictionary) -> bool: return arrow["gone"]):
			_clear()


func _tick_sums() -> void:
	if not _banks or not _numbers.is_empty():
		_wait = WAITS
		return
	_wait -= 1
	if _wait >= 0:
		return
	if _due.is_empty():
		_sums.clear()
		_line = SUM_Y
		_banks = false
		return
	var sum := 0
	for due in _due:
		sum += due.x + due.y
	_due.clear()
	_sums.append(sum)
	_line = SUM_Y + LINE * _sums.size()
	_wait = WAITS


func _fly(arrow: Dictionary, total: int, extra: int) -> void:
	var from: Vector2 = arrow["at"] + Vector2(_width(arrow["worth"]) * 0.5, 0.0)
	var bend := (from.y - _line) / 84.0
	_numbers.append({"at": from, "step": (SUM_X - from.x) / FLIES, "rise": bend * -14.0, "bend": bend, "left": FLIES, "worth": arrow["worth"], "total": total, "extra": extra})
	if total != 0:
		_line += LINE


func _land(number: Dictionary) -> void:
	# FUN_004E5760
	if int(number["total"]) != 0:
		_due.append(Vector2i(number["total"], number["extra"]))


func _put(arrow: Dictionary, kind: String) -> void:
	if arrow.has("node"):
		(arrow["node"] as Node3D).queue_free()
	var file := "models/gestures/%s%d.glb" % [kind, arrow["gesture"]]
	var holder := Node3D.new()
	var model := Assets.model(file)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			# the light of its own (FUN_00599580, FUN_00599510) falls straight on it, at more than full strength
			(mesh.mesh.surface_get_material(i) as BaseMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holder.add_child(model)
	_view.add_child(holder)
	arrow["node"] = holder
	arrow["figure"] = Figure.of(model, file, [FRAMES])


func _clear() -> void:
	for arrow in _arrows:
		(arrow["node"] as Node3D).queue_free()
	_arrows.clear()


func _width(number: int) -> float:
	return str(number).length() * float(_pictures["points"][0][0]["place"][2])


func _draw() -> void:
	if _pictures.is_empty():
		return
	var s := size.y / PICTURE.y
	draw_set_transform(Vector2((size.x - PICTURE.x * s) * 0.5, 0.0), 0.0, Vector2(s, s))
	if _worth_shown:
		for arrow in _arrows:
			_digits(arrow["worth"], arrow["at"] + Vector2(_width(arrow["worth"]) * 0.5, 0.0))
	for number in _numbers:
		_digits(number["worth"], number["at"])
	var at := Vector2(SUM_X, SUM_Y)
	for line in _sums:
		_digits(line, at)
		at.y += LINE
	for due in _due:
		_digits(due.x, at)
		if due.y != 0:
			PictureParts.draw(self, _pictures["plus"][0], at)
			_digits(due.y, at + Vector2(float(_pictures["plus"][0][0]["place"][2]) + _width(due.y), 0.0))
		at.y += LINE


## A number that ends at the place.
func _digits(number: int, at: Vector2) -> void:
	var text := str(number)
	for i in range(text.length() - 1, -1, -1):
		at.x -= float(_pictures["points"][0][0]["place"][2])
		PictureParts.draw(self, _pictures["points"][int(text[i])], at)
