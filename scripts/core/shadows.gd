class_name Shadows
extends Node3D
# The shadows of a scene (FUN_004872B0, FUN_005B6450): the bodies that cast them are pulled out 500 along the light, and what lies inside of
# one, whatever it is, gets one sheet of black at 127/255, after the solid things and before those that are seen through. Here a second
# camera looks along the light at these bodies, which nobody else sees, and the sheet goes over what is up to 500 behind them.

const GROUP := "casts"
const LAYER := 1 << 19                 # those who skate,
const LAYER_LARGE := 1 << 18           # and helicopters and tanks, whatever their distance
const LENGTH := 500.0
const SEEN_TO := 300.0                 # from the eye (0x61954C)
const BEHIND := 25.0
const DARK := 127.0 / 255.0
const SIZE := 2048
const REACH := 12.0                    # around the middle of who skates
const BODY := """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
varying float depth;
void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	depth = -seen.z;
	POSITION = CAMERA_VISIBLE_LAYERS == %du || CAMERA_VISIBLE_LAYERS == %du ? PROJECTION_MATRIX * seen : vec4(2.0, 2.0, 2.0, 1.0);
}
void fragment() {
	// three digits of 0 to 127 in the upper half of the colours, as the dark ones do not come out the way they go in
	int part = int(clamp(depth / %f, 0.0, 1.0) * 2097151.0);
	ALBEDO = vec3(ivec3(part >> 14, part >> 7 & 127, part & 127) + 128) / 255.0;
}"""
const SHEET := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
stencil_mode read, compare_not_equal, %d;
uniform sampler2D ahead : hint_depth_texture, filter_nearest;
uniform sampler2D bodies : filter_nearest, repeat_disable;
uniform sampler2D bodies_large : filter_nearest, repeat_disable;
uniform mat4 to_light;
uniform mat4 to_light_large;
uniform float extent = 0.0;
uniform float extent_large = 0.0;
void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}
float dark(sampler2D from, ivec2 at, float depth) {
	ivec3 body = ivec3(round(texelFetch(from, clamp(at, ivec2(0), ivec2(%d)), 0).rgb * 255.0)) - 128;
	float first = float(body.r << 14 | body.g << 7 | body.b) / 2097151.0 * %f;
	return body.r >= 0 && depth >= first && depth <= first + %f ? 1.0 : 0.0;
}
bool inside(sampler2D from, vec3 at, float wide) {
	vec2 place = (vec2(at.x, -at.y) / max(wide, 1.0) + 0.5) * %f - 0.5;
	if (wide == 0.0 || any(lessThan(place, vec2(0.0))) || any(greaterThan(place, vec2(%f)))) {
		return false;
	}
	ivec2 corner = ivec2(floor(place));
	vec2 part = fract(place);
	return mix(mix(dark(from, corner, -at.z), dark(from, corner + ivec2(1, 0), -at.z), part.x), mix(dark(from, corner + ivec2(0, 1), -at.z), dark(from, corner + ivec2(1), -at.z), part.x), part.y) >= 0.5;
}
void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, texture(ahead, SCREEN_UV).r) * 2.0 - 1.0, 1.0);
	vec4 at = INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0);
	if (!inside(bodies, (to_light * at).xyz, extent) && !inside(bodies_large, (to_light_large * at).xyz, extent_large)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = %f;
}"""
const SPARED := 1                      # in the stencil: helicopters and tanks are not darkened themselves (0x400 of FUN_005B4EF0 is not set)
const DEPTH := 2000.0                  # what the light sees

static var _body: ShaderMaterial

var way := Vector3(-1.0, -1.0, -1.0).normalized()       # 0x8FFB8C, the same in every stage
var seen_by: Camera3D
var _views: Array[SubViewport] = []
var _lights: Array[Camera3D] = []
var _sheet := MeshInstance3D.new()
var _paint := ShaderMaterial.new()


static func casts(mesh: MeshInstance3D, large := false) -> void:
	if _body == null:
		_body = ShaderMaterial.new()
		_body.shader = Shader.new()
		_body.shader.code = BODY % [LAYER, LAYER_LARGE, DEPTH]
	mesh.material_override = _body
	mesh.layers = LAYER_LARGE if large else LAYER
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.add_to_group(GROUP)
	for body: MeshInstance3D in mesh.get_parent().find_children("*_skin", "MeshInstance3D", true, false) if large else []:
		for i in body.mesh.get_surface_count():
			var paint := body.mesh.surface_get_material(i) as BaseMaterial3D
			paint.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
			paint.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
			paint.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
			paint.stencil_reference = SPARED


func setup(camera: Camera3D) -> void:
	seen_by = camera
	process_priority = 1000
	for layer: int in [LAYER, LAYER_LARGE]:
		var view := SubViewport.new()
		view.size = Vector2i.ONE * SIZE
		view.msaa_3d = Viewport.MSAA_DISABLED
		var light := Camera3D.new()
		light.projection = Camera3D.PROJECTION_ORTHOGONAL
		light.near = 0.0
		light.far = DEPTH
		light.cull_mask = layer
		light.environment = Environment.new()
		light.environment.background_mode = Environment.BG_COLOR
		light.environment.background_color = Color.BLACK
		view.add_child(light)
		add_child(view)
		_views.append(view)
		_lights.append(light)
	_paint.shader = Shader.new()
	_paint.shader.code = SHEET % [SPARED, SIZE - 1, DEPTH, LENGTH, float(SIZE), float(SIZE - 1), DARK]
	_paint.render_priority = Material.RENDER_PRIORITY_MIN
	_paint.set_shader_parameter("bodies", _views[0].get_texture())
	_paint.set_shader_parameter("bodies_large", _views[1].get_texture())
	_sheet.mesh = QuadMesh.new()
	_sheet.material_override = _paint
	_sheet.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)


func _process(_delta: float) -> void:
	var turned := Basis.looking_at(way, Vector3.UP)
	var boxes: Array[AABB] = [AABB(), AABB()]
	for mesh: MeshInstance3D in get_tree().get_nodes_in_group(GROUP):
		var at := _middle(mesh)
		var ahead := (at - seen_by.global_position).dot(-seen_by.global_basis.z)
		if mesh.get_world_3d() == get_world_3d() and mesh.is_visible_in_tree() and (mesh.layers == LAYER_LARGE or ahead > -BEHIND and ahead < SEEN_TO):
			var large := int(mesh.layers == LAYER_LARGE)
			var reach := mesh.get_aabb().size.length() if large else REACH
			var around := AABB(at * turned - Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
			boxes[large] = boxes[large].merge(around) if boxes[large].has_volume() else around
	_sheet.visible = boxes[0].has_volume() or boxes[1].has_volume()
	for n in boxes.size():
		var there := boxes[n].has_volume()
		var side := maxf(boxes[n].size.x, boxes[n].size.y)
		_views[n].render_target_update_mode = SubViewport.UPDATE_ALWAYS if there else SubViewport.UPDATE_DISABLED
		_paint.set_shader_parameter(["extent", "extent_large"][n], side)
		if there:
			var middle := boxes[n].get_center()
			middle.z = boxes[n].end.z
			_lights[n].global_transform = Transform3D(turned, turned * middle)
			_lights[n].size = side
			_paint.set_shader_parameter(["to_light", "to_light_large"][n], _lights[n].global_transform.affine_inverse())


func _middle(mesh: MeshInstance3D) -> Vector3:
	var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
	return skeleton.global_transform * skeleton.get_bone_global_pose(0).origin if skeleton and skeleton.get_bone_count() > 0 else mesh.global_transform * mesh.get_aabb().get_center()
