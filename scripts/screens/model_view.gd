class_name ModelView
extends Control
# Models in front of a still camera, laid over a page of the menus in its 640 x 480 picture and as far as the window goes beside it.
const PICTURE := Vector2(640.0, 480.0)

var stage := Node3D.new()
var _view := SubViewport.new()


func setup(distance: float, margin := 0.0) -> void:
	size = PICTURE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var whole := PICTURE + Vector2(margin * 2.0, 0.0)
	_view.size = Vector2i(whole) * 2
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	_view.add_child(stage)
	var camera := Camera3D.new()
	camera.fov = rad_to_deg(2.0 * atan(PICTURE.y * 0.5 / distance))
	_view.add_child(camera)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.5, 0.5, 0.5)
	camera.add_child(world)
	var sun := DirectionalLight3D.new()
	camera.add_child(sun)
	sun.basis = Basis.looking_at(Vector3(-1.0, -1.0, -1.0), Vector3.UP)
	var picture := TextureRect.new()
	picture.texture = _view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.position = Vector2(-margin, 0.0)
	picture.size = whole
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mix := CanvasItemMaterial.new()
	mix.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	picture.material = mix
	add_child(picture)
