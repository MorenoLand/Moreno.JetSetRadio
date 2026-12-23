extends Screen
# The scenes of the story (tools/story.py): the talks of the DJ, the comic strips and the films between the chapters. A scene
# is a row of shots, each with a camera, a light and moving objects; the voice belongs to the shot, the text to its frames.
# Two black bars frame the picture, the text is drawn over the lower one. Read from the task FUN_00455430.
const TOP_BAR := 70.0
const BOTTOM_BAR := 90.0
const FADE := 0.04                  # a tick
const TAIL := 14                    # a shot is over this long after its last key
const AHEAD := 30                   # and the next one is brought in this long before that
const LINE_FADE := 7.5
const CLOSE := 31
const OPENING := 30
const HOLD := 100                   # the opening stays on its last picture
const MUSIC := {1: 2, 32: 198}

var _number := OPENING
var _entry: Dictionary = {}
var _scene: Dictionary = {}
var _model: Node3D
var _player: AnimationPlayer
var _camera: Camera3D
var _sun: DirectionalLight3D
var _shot := -1
var _frame := 0
var _black := 1.0
var _closing := false
var _done := false
var _language := "en"
var _subtitle: BitmapText
var _cover: ColorRect


func _ready() -> void:
	_number = int(data.get("scene", OPENING))
	var table: Array = Assets.json("story")
	_scene = Assets.json("story/%02d" % _number)
	_model = Assets.model("models/story_%02d.glb" % _number)
	if _model == null or _scene.is_empty() or table.is_empty():
		_finish()
		return
	_entry = table[_number - 1]
	if _number == OPENING:
		Sound.silence()
	elif MUSIC.has(_number):
		Sound.tune(MUSIC[_number])
	add_child(_model)
	_player = Assets.player_of(_model)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	_camera = Camera3D.new()
	_camera.near = 1.0
	_camera.far = 20000.0
	add_child(_camera)
	_camera.current = true
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_sun = DirectionalLight3D.new()
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 300.0
	add_child(_sun)
	for n in _scene["shots"].size():
		var shot: Dictionary = _scene["shots"][n]
		for object in shot["objects"]:
			var mesh := _model.find_child(str(object["node"]) + "_skin", true, false) as MeshInstance3D
			if mesh == null:
				continue
			mesh.visible = false
			var volume: bool = object["kind"] == "volume"
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if volume else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.extra_cull_margin = 10000.0
			if not volume:
				ModelShade.apply(mesh, shot["toon"] if object["kind"] == "toon" else shot["light"],
						Graffiti.picture(int(object["wall"])) if object.has("wall") else null)
			object["mesh"] = mesh
	for bar in [[0.0, TOP_BAR / PICTURE.y], [1.0 - BOTTOM_BAR / PICTURE.y, 1.0]]:
		var rect := _sheet()
		rect.anchor_top = bar[0]
		rect.anchor_bottom = bar[1]
	_subtitle = BitmapText.new()
	_subtitle.font = "font28"
	_subtitle.centered = true
	_subtitle.text_scale = 0.63
	_subtitle.pitch = 19.0
	_subtitle.position = Vector2(PICTURE.x * 0.5, 394.0)
	canvas.add_child(_subtitle)
	root_control.move_child(canvas, -1)
	_cover = _sheet()
	_enter(0)


func _sheet() -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color.BLACK
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(rect)
	return rect


func _enter(index: int) -> void:
	_shot = index
	_frame = 0
	var shots: Array = _scene["shots"]
	var casts := false
	for n in [index - 1, index]:
		for object in shots[n]["objects"] if n >= 0 else []:
			if object.has("mesh"):
				object["mesh"].visible = n == index
				casts = casts or (n == index and object["kind"] == "volume")
	_sun.shadow_enabled = casts
	var way: Array = shots[index]["toon"]["way"]
	var along := Vector3(way[0], way[1], way[2])
	_sun.basis = Basis.looking_at(along, Vector3.UP if absf(along.y) < 0.99 else Vector3.RIGHT)
	if int(shots[index]["voice"]) >= 0:
		Sound.talk(int(shots[index]["voice"]))
	_show()


func _show() -> void:
	var shot: Dictionary = _scene["shots"][_shot]
	var animation := "shot%d" % _shot
	if _player and _player.has_animation(animation):
		_player.assigned_animation = animation
		_player.seek(minf(_frame, float(shot["frames"]) - 1.0) / 30.0, true)
	var at := _key(shot["position"], 3)
	var to := _key(shot["target"], 3)
	_camera.look_at_from_position(Vector3(at[0], at[1], at[2]), Vector3(to[0], to[1], to[2]), Vector3.UP)
	_camera.rotate_object_local(Vector3.BACK, -_key(shot["roll"], 1)[0])
	_camera.fov = Assets.vertical_fov(_key(shot["fov"], 1)[0])
	var text := ""
	for line in _scene["lines"]:
		var passed := _frame - int(line["start"])
		if int(line["shot"]) == _shot and str(line["lang"]) == _language and passed >= 0 and passed < int(line["frames"]):
			text = str(line["text"])
			_subtitle.modulate.a = clampf(minf(passed, float(line["frames"]) - passed) / LINE_FADE, 0.0, 1.0)
	_subtitle.text = text
	_cover.color.a = _black


func _key(keys: Array, size: int) -> Array:
	# keys are [frame, values...]; linear between them
	var k := 0
	while k + 1 < keys.size() and float(keys[k + 1][0]) <= _frame:
		k += 1
	var a: Array = keys[k]
	var b: Array = keys[mini(k + 1, keys.size() - 1)]
	var part := clampf((_frame - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1.0), 0.0, 1.0)
	return range(size).map(func(i: int) -> float: return lerpf(a[1 + i], b[1 + i], part))


func _physics_process(_delta: float) -> void:
	if _done or _shot < 0:
		return
	_frame += 1
	_black = clampf(_black + (FADE if _closing else -FADE), 0.0, 1.0)
	var left := int(_scene["shots"][_shot]["frames"]) + TAIL - _frame
	for talk in _scene["talks"] if not _closing else []:
		if int(talk[0]) == _shot and int(talk[1]) == _frame:
			Sound.talk(int(talk[2]))
	if _shot + 1 < _scene["shots"].size():
		if left <= AHEAD and not _closing:
			_enter(_shot + 1)
			return
	else:
		left += HOLD if _number == OPENING else 0
		_closing = _closing or left < CLOSE
	if _closing and _black >= 1.0:
		_finish()
		return
	_show()


func _finish() -> void:
	if _done:
		return
	_done = true
	Sound.talk(-1)
	if int(_entry.get("next", 0)) > 0:
		var after := data.duplicate()
		after["scene"] = int(_entry["next"])
		finished.emit("cutscene", after)
		return
	finished.emit("loading", {"style": "bubble", "next": str(data.get("next", "garage")),
			"next_data": data.get("next_data", {})})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("confirm") and _entry.get("skip", false) and _black <= 0.0 and not _closing:
		Sound.sfx(Sound.BACK)
		Sound.talk(-1)
		_closing = true
