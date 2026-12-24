class_name PracticeView
extends TextureRect
# The picture of a task of the practice, and the one when it is done: once through its motion and gone after two seconds (FUN_004F5240,
# FUN_004F52E0).
const ALL := "task_all"                # lies on every one of them, with the motion of the task
const DONE := "task_24"
const AWAY := 1.3
const SIZE := 0.03
const STAYS := 61

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _parts: Array = []                 # [node, the player of its motions]
var _frame := 0
var _last := 0
var _left := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var mix := CanvasItemMaterial.new()
	mix.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = mix
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.fov = rad_to_deg(2.0 * atan(TitleModels.HEIGHT * 0.5 / TitleModels.DISTANCE))
	_camera.near = 0.05
	_view.add_child(_camera)
	add_child(_view)
	visible = false


func _ready() -> void:
	texture = _view.get_texture()
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	_view.size = Vector2i(size.max(Vector2(2, 2)))


func show_task(number: int) -> void:
	_clear()
	if number < 0:
		_put(DONE, 0)
	else:
		_put("task_%02d" % number, 0)
		_put(ALL, number)
	_frame = 0
	_left = STAYS
	visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pose()


func _put(title: String, motion: int) -> void:
	var frames: Array = Assets.json("screens")["hud"]["sheet"][title]
	var model := Assets.model("models/sheet/%s.glb" % title)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.extra_cull_margin = 1000.0
		for i in mesh.mesh.get_surface_count():
			(mesh.mesh.surface_get_material(i) as BaseMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var holder := Node3D.new()
	holder.position.z = -AWAY
	holder.scale = Vector3.ONE * SIZE
	holder.add_child(model)
	_view.add_child(holder)
	var player := Assets.player_of(model)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play("%s_%d" % [title, motion])
	_parts.append([holder, player])
	_last = int(frames[motion]) - 1


func tick() -> void:
	if not visible:
		return
	if _frame < _last:
		_frame += 1
		_pose()
	else:
		_left -= 1
		if _left < 0:
			_clear()


func _pose() -> void:
	for part: Array in _parts:
		(part[1] as AnimationPlayer).seek(_frame / Skater.TICK, true)


func _clear() -> void:
	for part: Array in _parts:
		(part[0] as Node3D).queue_free()
	_parts.clear()
	visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
