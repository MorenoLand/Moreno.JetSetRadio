class_name Shadows
extends Node3D
# The shadows of a scene (FUN_004872B0, FUN_005B6450): the bodies that cast them are pulled out 500 along the light, and what lies inside of
# one, whatever it is, gets one sheet of black at 127/255, after the solid things and before those that are seen through. Here a second
# camera looks along the light at these bodies, which nobody else sees, and the sheet goes over what is up to 500 behind them.

const GROUP := "casts"
const LAYER := 1 << 19
const LENGTH := 500.0
const SEEN_TO := 300.0                 # from the eye (0x61954C)
const BEHIND := 25.0
const DARK := 127.0 / 255.0
const SIZE := 2048
const REACH := 12.0                    # around the middle of who casts
const BODY := """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
varying float depth;
void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	depth = -seen.z;
	POSITION = CAMERA_VISIBLE_LAYERS == %du ? PROJECTION_MATRIX * seen : vec4(2.0, 2.0, 2.0, 1.0);
}
void fragment() {
	float part = clamp(depth / %f, 0.0, 1.0) * 255.0;
	ALBEDO = vec3(floor(part) / 255.0, fract(part), 1.0);
	ALBEDO = mix(pow((ALBEDO + 0.055) / 1.055, vec3(2.4)), ALBEDO / 12.92, lessThan(ALBEDO, vec3(0.04045)));
}"""
const SHEET := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D ahead : hint_depth_texture, filter_nearest;
uniform sampler2D bodies : filter_nearest, repeat_disable;
uniform mat4 to_light;
uniform vec2 extent;
void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}
float dark(ivec2 at, float depth) {
	vec3 body = texelFetch(bodies, clamp(at, ivec2(0), ivec2(%d)), 0).rgb;
	float first = (body.r * 255.0 + body.g) / 255.0 * %f;
	return body.b > 0.5 && depth >= first && depth <= first + %f ? 1.0 : 0.0;
}
void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, texture(ahead, SCREEN_UV).r) * 2.0 - 1.0, 1.0);
	vec3 at = (to_light * INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 place = (vec2(at.x, -at.y) / extent + 0.5) * %f - 0.5;
	if (any(lessThan(place, vec2(0.0))) || any(greaterThan(place, vec2(%f)))) {
		discard;
	}
	ivec2 corner = ivec2(floor(place));
	vec2 part = fract(place);
	float mixed = mix(mix(dark(corner, -at.z), dark(corner + ivec2(1, 0), -at.z), part.x), mix(dark(corner + ivec2(0, 1), -at.z), dark(corner + ivec2(1), -at.z), part.x), part.y);
	if (mixed < 0.5) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = %f;
}"""
const DEPTH := 2000.0                  # what the light sees

static var _body: ShaderMaterial

var way := Vector3(-1.0, -1.0, -1.0).normalized()       # 0x8FFB8C, the same in every stage
var seen_by: Camera3D
var _view := SubViewport.new()
var _light := Camera3D.new()
var _sheet := MeshInstance3D.new()
var _paint := ShaderMaterial.new()


static func casts(mesh: MeshInstance3D) -> void:
	if _body == null:
		_body = ShaderMaterial.new()
		_body.shader = Shader.new()
		_body.shader.code = BODY % [LAYER, DEPTH]
	mesh.material_override = _body
	mesh.layers = LAYER
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.add_to_group(GROUP)


func setup(camera: Camera3D) -> void:
	seen_by = camera
	process_priority = 1000
	_view.size = Vector2i.ONE * SIZE
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_light.projection = Camera3D.PROJECTION_ORTHOGONAL
	_light.near = 0.0
	_light.far = DEPTH
	_light.cull_mask = LAYER
	_light.environment = Environment.new()
	_light.environment.background_mode = Environment.BG_COLOR
	_light.environment.background_color = Color.BLACK
	_view.add_child(_light)
	add_child(_view)
	_paint.shader = Shader.new()
	_paint.shader.code = SHEET % [SIZE - 1, DEPTH, LENGTH, float(SIZE), float(SIZE - 1), DARK]
	_paint.render_priority = Material.RENDER_PRIORITY_MIN
	_paint.set_shader_parameter("bodies", _view.get_texture())
	_sheet.mesh = QuadMesh.new()
	_sheet.material_override = _paint
	_sheet.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)


func _process(_delta: float) -> void:
	var turned := Basis.looking_at(way, Vector3.UP)
	var box := AABB()
	for mesh: MeshInstance3D in get_tree().get_nodes_in_group(GROUP):
		var at := _middle(mesh)
		var ahead := (at - seen_by.global_position).dot(-seen_by.global_basis.z)
		if mesh.get_world_3d() == get_world_3d() and mesh.is_visible_in_tree() and ahead > -BEHIND and ahead < SEEN_TO:
			var around := AABB(at * turned - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
			box = box.merge(around) if box.has_volume() else around
	_sheet.visible = box.has_volume()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _sheet.visible else SubViewport.UPDATE_DISABLED
	if not _sheet.visible:
		return
	var middle := box.get_center()
	middle.z = box.end.z
	var side := maxf(box.size.x, box.size.y)
	_light.global_transform = Transform3D(turned, turned * middle)
	_light.size = side
	_paint.set_shader_parameter("to_light", _light.global_transform.affine_inverse())
	_paint.set_shader_parameter("extent", Vector2.ONE * side)


func _middle(mesh: MeshInstance3D) -> Vector3:
	var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
	return skeleton.global_transform * skeleton.get_bone_global_pose(0).origin if skeleton and skeleton.get_bone_count() > 0 else mesh.global_transform * mesh.get_aabb().get_center()
