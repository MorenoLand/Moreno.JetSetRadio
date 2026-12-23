class_name GarageMap
extends Control
# A map of the garage: a sign for every mission it offers, the chosen one large and moving, its name in a bubble (FUN_0046A5C0 for the
# town, FUN_0046B5C0 for the uptown). The signs are models, drawn at a distance where a unit is a dot of the 640 x 480 picture.
const DISTANCE := 500.0
const PICTURE := Vector2(640.0, 480.0)
const SMALL := 7.5
const LARGE := 11.25
const FORWARD := 2.0
const FAR := 1280.0
const DIRECTIONS := {"right": 0.0, "up": 90.0, "left": 180.0, "down": -90.0}
const NARROW := 45.0                    # the two cones a stick direction looks for a sign in, half their width
const WIDE := 67.5
const BUBBLES := {Vector2i(0, 0): ["384", Vector2(148.0, -82.0)], Vector2i(0, 1): ["388", Vector2(148.0, 82.0)],
		Vector2i(1, 0): ["38c", Vector2(-146.0, -82.0)], Vector2i(1, 1): ["390", Vector2(-145.0, 82.0)]}
const NAME_RAISED := 9.0
const NAME_SCALE := 0.75
const LETTER := 18.0
# the text of a sign and the line at the foot of the screen, numbers of the texts of the garage
const PICK := 7
const RACES := [[22, 23], [24, 25], [26, 27]]
const TO_UPTOWN := [65, 67]
const TO_TOWN := [66, 68]

var town := true
var open: Array = []
var choice := -1
var notice := false                     # somebody wants to join: the map only shows that
var _marks: Array = []
var _nodes: Array = []
var _clock := 0
var _info: Dictionary
var _view := SubViewport.new()
var _front := Control.new()
var _name := BitmapText.new()


func _init() -> void:
	size = PICTURE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(info: Dictionary, of_town: bool, offered: Array, waiting: bool) -> void:
	_info = info
	town = of_town
	open = offered
	notice = waiting
	_marks = info["marks"]["town" if town else "uptown"]
	choice = -1 if notice else open.find(true)
	_view.size = Vector2i(PICTURE) * 2
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var camera := Camera3D.new()
	camera.fov = rad_to_deg(2.0 * atan(PICTURE.y * 0.5 / DISTANCE))
	camera.far = DISTANCE * 2.0
	_view.add_child(camera)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.5, 0.5, 0.5)
	camera.add_child(world)
	var sun := DirectionalLight3D.new()
	camera.add_child(sun)
	sun.basis = Basis.looking_at(Vector3(-1.0, -1.0, -1.0), Vector3.UP)
	for i in _marks.size():
		_nodes.append(_sign(str(_marks[i]["model"]), Vector3(_marks[i]["at"][0] - PICTURE.x * 0.5, _marks[i]["at"][1] + PICTURE.y * 0.5, -DISTANCE), SMALL) if open[i] and not notice else null)
	if notice:
		_sign("waiting", Vector3(0.0, 0.0, -2.0), 0.0525)
	var picture := TextureRect.new()
	picture.texture = _view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.size = PICTURE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mix := CanvasItemMaterial.new()
	mix.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	picture.material = mix
	add_child(picture)
	_front.size = PICTURE
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)
	_name.font = "font24"
	_name.pitch = LETTER
	_name.text_scale = NAME_SCALE
	_name.tint = Color.BLACK
	add_child(_name)
	_show_choice()


func _sign(model: String, at: Vector3, grown: float) -> Node3D:
	var node := Assets.model("models/marks.glb")
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = mesh.name == model + "_skin"
		mesh.extra_cull_margin = 1000.0
	node.position = at
	node.scale = Vector3.ONE * grown
	_view.add_child(node)
	return node


## The sign the stick finds in a direction, -1 when there is none.
func find(direction: String) -> int:
	for cone in [NARROW, WIDE]:
		var found := -1
		var nearest := FAR
		for i in _marks.size():
			if i == choice or not open[i]:
				continue
			var way := Vector2(_marks[i]["at"][0] - _marks[choice]["at"][0], _marks[i]["at"][1] - _marks[choice]["at"][1])
			if absf(wrapf(rad_to_deg(way.angle()) - DIRECTIONS[direction], -180.0, 180.0)) < cone and way.length() < nearest:
				found = i
				nearest = way.length()
		if found >= 0:
			return found
	return -1


func move(direction: String) -> bool:
	var found := find(direction) if choice >= 0 else -1
	if found < 0:
		return false
	choice = found
	_show_choice()
	return true


func leads_across() -> bool:
	return choice == _marks.size() - 1


func _texts() -> Array:
	# the name of a sign and the line below, FUN_0046A5C0
	if choice < 0:
		return [-1, PICK]
	if leads_across():
		return TO_UPTOWN if town else TO_TOWN
	if town:
		return [8 + choice, PICK] if choice < 14 else RACES[(choice - 14) % 3]
	return [63 + choice, PICK] if choice < 2 else RACES[(choice - 2) % 3]


func line() -> String:
	return str(_info["texts"][_texts()[1]])


func _show_choice() -> void:
	_clock = 0
	for i in _nodes.size():
		if _nodes[i] == null:
			continue
		var large := i == choice
		_nodes[i].scale = Vector3.ONE * (LARGE if large else SMALL)
		_nodes[i].position.z = -DISTANCE + (FORWARD if large else 0.0)
		_pose(i, 0)
	_name.text = str(_info["texts"][_texts()[0]]) if choice >= 0 else ""
	if choice >= 0:
		var at := _place()
		_name.position = Vector2(at.x + _bubble()[1].x - _name.text.length() * LETTER * NAME_SCALE * 0.5, at.y + _bubble()[1].y - NAME_RAISED)
	_front.queue_redraw()


func _pose(index: int, frame: int) -> void:
	var player := Assets.player_of(_nodes[index])
	player.assigned_animation = str(_marks[index]["model"]) + "_0"
	player.seek(frame / 30.0, true)


func _place() -> Vector2:
	return Vector2(_marks[choice]["at"][0], -_marks[choice]["at"][1])


func _bubble() -> Array:
	return BUBBLES[Vector2i(int(_place().x >= PICTURE.x * 0.5), int(_place().y <= PICTURE.y * 0.5))]


func tick() -> void:
	if choice >= 0:
		_clock = (_clock + 1) % int(_info["marks"]["frames"][_marks[choice]["model"]])
		_pose(choice, _clock)


func _draw() -> void:
	PictureParts.draw(self, _info["pictures"]["478" if town else "47c"])


func _draw_front() -> void:
	if choice >= 0:
		PictureParts.draw(_front, _info["pictures"][_bubble()[0]], _place())
