class_name TitleModels
extends TextureRect
# The solid titles of the game (CLEARED, RETRY, the ranks ...) over a picture. Each is one object of models/titles.glb with motions of
# its own, seen from the origin of a scene of its own by a camera 500 away from a picture 480 high.
const DISTANCE := 500.0
const HEIGHT := 480.0
const FPS := 30.0

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _bodies: Dictionary = {}                  # name: [mesh, bone, material for a dimmed one]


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
	add_child(_view)
	_camera.fov = rad_to_deg(2.0 * atan(HEIGHT * 0.5 / DISTANCE))
	_camera.near = 0.05
	_camera.far = 100.0
	_view.add_child(_camera)


func _ready() -> void:
	texture = _view.get_texture()
	resized.connect(_fit)
	_fit()
	var model := Assets.model("models/titles.glb")
	if model == null:
		return
	_view.add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_player = Assets.player_of(model)
	for title in Assets.json("screens")["hud"]["titles"]:
		var mesh: MeshInstance3D = model.find_child(title + "_skin", true, false)
		mesh.extra_cull_margin = 1000.0
		var lit: BaseMaterial3D = mesh.get_active_material(0).duplicate()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material_override = lit
		_bodies[title] = [mesh, _skeleton.find_bone(title), lit]
	clear()


## The place of the picture (640 by 480) the camera looks straight at, and how far it is from it.
func look(at: Vector2, distance: float) -> void:
	_camera.set_frustum(HEIGHT / distance * _camera.near, Vector2(320.0 - at.x, at.y - 240.0) / distance * _camera.near, _camera.near, _camera.far)


func _fit() -> void:
	_view.size = Vector2i(size.max(Vector2(2, 2)))


func clear() -> void:
	for title in _bodies:
		_bodies[title][0].visible = false
	visible = false


func frames(title: String, motion := 0) -> int:
	return int(Assets.json("screens")["hud"]["titles"][title][motion])


## Show a title in a frame of one of its motions; a motion of -1 is the title at rest.
func pose(title: String, motion: int, frame: int, at: Vector3, scale_by: float, light := 1.0, turn_by := Basis.IDENTITY) -> void:
	if not _bodies.has(title):
		return
	var bone: int = _bodies[title][1]
	var place := _skeleton.get_bone_rest(bone)
	if motion >= 0:
		var clip := _player.get_animation("%s_%d" % [title, motion])
		var turn := place.basis.get_rotation_quaternion()
		var grown := place.basis.get_scale()
		for track in clip.get_track_count():
			match clip.track_get_type(track):
				Animation.TYPE_POSITION_3D:
					place.origin = clip.position_track_interpolate(track, frame / FPS)
				Animation.TYPE_ROTATION_3D:
					turn = clip.rotation_track_interpolate(track, frame / FPS)
				Animation.TYPE_SCALE_3D:
					grown = clip.scale_track_interpolate(track, frame / FPS)
		place.basis = Basis(turn) * Basis.from_scale(grown)
	_skeleton.set_bone_pose(bone, Transform3D(turn_by * Basis.from_scale(Vector3.ONE * scale_by), at) * place)
	_bodies[title][0].visible = true
	_bodies[title][2].albedo_color = Color(light, light, light)
	visible = true
