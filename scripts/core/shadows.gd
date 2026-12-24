class_name Shadows
extends Node3D
# The shadows of a scene (FUN_004872B0, FUN_005B6450): the bodies that cast them are pulled out 500 along the light, and what lies inside of
# one, whatever it is, gets one sheet of black at 127/255, after the solid things and before those that are seen through. Here a second
# camera looks along the light at these bodies, which nobody else sees, and the sheet goes over what is up to 500 behind them. The shadows
# of the buildings (FUN_0043F240) are bodies that stand there as they are: a point is in one when more of the faces above it look up than
# down, and tools/shades.py has these faces by cells of the ground.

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
stencil_mode read, compare_not_equal, STENCIL;
uniform sampler2D ahead : hint_depth_texture, filter_nearest;
COMMON
void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}
void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, texture(ahead, SCREEN_UV).r) * 2.0 - 1.0, 1.0);
	vec4 at = INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0);
	if (!inside(bodies, (to_light * at).xyz, extent) && !inside(bodies_large, (to_light_large * at).xyz, extent_large) && !covered(at.xyz) && !shaded(at.xyz)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = DARK;
}"""
# and once more over what is seen through, where only buildings, helicopters and tanks count (0x2000 of FUN_005B4EF0)
const SHEER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D picture : source_color, repeat_enable;
uniform bool held;
COMMON
varying vec3 place;
void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 inset = 0.5 / vec2(textureSize(picture, 0));
	if (texture(picture, held ? clamp(UV, inset, 1.0 - inset) : UV).a * COLOR.a < 0.01 || !inside(bodies_large, (to_light_large * vec4(place, 1.0)).xyz, extent_large) && !shaded(place)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = DARK;
}"""
const COMMON := """uniform sampler2D bodies : filter_nearest, repeat_disable;
uniform sampler2D bodies_large : filter_nearest, repeat_disable;
uniform mat4 to_light;
uniform mat4 to_light_large;
uniform float extent = 0.0;
uniform float extent_large = 0.0;
uniform sampler2D faces : filter_nearest, repeat_disable;
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform sampler2D entries : filter_nearest, repeat_disable;
uniform sampler2D foes : filter_nearest, repeat_disable;
uniform int count_of_foes = 0;
uniform vec3 corner_of_cells;
uniform ivec2 count_of_cells = ivec2(0);
float dark(sampler2D from, ivec2 at, float depth) {
	ivec3 body = ivec3(round(texelFetch(from, clamp(at, ivec2(0), ivec2(LAST)), 0).rgb * 255.0)) - 128;
	float first = float(body.r << 14 | body.g << 7 | body.b) / 2097151.0 * DEEPEST;
	return body.r >= 0 && depth >= first && depth <= first + LONG ? 1.0 : 0.0;
}
bool inside(sampler2D from, vec3 at, float wide) {
	vec2 place = (vec2(at.x, -at.y) / max(wide, 1.0) + 0.5) * WIDTH - 0.5;
	if (wide == 0.0 || any(lessThan(place, vec2(0.0))) || any(greaterThan(place, vec2(float(LAST))))) {
		return false;
	}
	ivec2 corner = ivec2(floor(place));
	vec2 part = fract(place);
	return mix(mix(dark(from, corner, -at.z), dark(from, corner + ivec2(1, 0), -at.z), part.x), mix(dark(from, corner + ivec2(0, 1), -at.z), dark(from, corner + ivec2(1), -at.z), part.x), part.y) >= 0.5;
}
bool crosses(vec2 at, vec2 a, vec2 b) {
	// two faces that share an edge see it the same way
	if ((a.y > at.y) == (b.y > at.y)) {
		return false;
	}
	vec2 low = a.y < b.y ? a : b;
	vec2 high = a.y < b.y ? b : a;
	return at.x < low.x + (high.x - low.x) * (at.y - low.y) / (high.y - low.y);
}
bool covered(vec3 at) {
	// in one of the closed bodies of the enemies: an odd number of its faces is above
	for (int n = 0; n < count_of_foes; n++) {
		vec4 ball = texelFetch(foes, ivec2(FACES * 3, n), 0);
		if (distance(at, ball.xyz) > ball.w) {
			continue;
		}
		int above = 0;
		for (int k = 0; k < int(texelFetch(foes, ivec2(0, n), 0).w) * 3; k += 3) {
			vec3 a = texelFetch(foes, ivec2(k, n), 0).xyz;
			vec3 b = texelFetch(foes, ivec2(k + 1, n), 0).xyz;
			vec3 c = texelFetch(foes, ivec2(k + 2, n), 0).xyz;
			if ((crosses(at.xz, a.xz, b.xz) != crosses(at.xz, b.xz, c.xz)) != crosses(at.xz, c.xz, a.xz)) {
				vec3 out_of = cross(b - a, c - a);
				above += a.y - (out_of.x * (at.x - a.x) + out_of.z * (at.z - a.z)) / out_of.y > at.y ? 1 : 0;
			}
		}
		if ((above & 1) == 1) {
			return true;
		}
	}
	return false;
}
bool shaded(vec3 at) {
	ivec2 cell = ivec2(floor((at.xz - corner_of_cells.xy) / corner_of_cells.z));
	if (any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, count_of_cells))) {
		return false;
	}
	vec2 listed = texelFetch(cells, cell, 0).rg;
	int inside_of = 0;
	for (int n = int(listed.x); n < int(listed.x + listed.y); n++) {
		int face = int(texelFetch(entries, ivec2(n % WIDE, n / WIDE), 0).r) * 3;
		vec4 first = texelFetch(faces, ivec2(face % WIDE, face / WIDE), 0);
		if (first.w <= at.y) {
			break;
		}
		vec3 a = first.xyz;
		vec3 b = texelFetch(faces, ivec2((face + 1) % WIDE, (face + 1) / WIDE), 0).xyz;
		vec3 c = texelFetch(faces, ivec2((face + 2) % WIDE, (face + 2) / WIDE), 0).xyz;
		if ((crosses(at.xz, a.xz, b.xz) != crosses(at.xz, b.xz, c.xz)) != crosses(at.xz, c.xz, a.xz)) {
			vec3 out_of = cross(b - a, c - a);
			float up = a.y - (out_of.x * (at.x - a.x) + out_of.z * (at.z - a.z)) / out_of.y;
			inside_of += up > at.y ? (out_of.y > 0.0 ? 1 : -1) : 0;
		}
	}
	return inside_of > 0;
}"""
const SPARED := 1                      # in the stencil: helicopters and tanks are not darkened themselves (0x400 of FUN_005B4EF0 is not set)
const WIDE := 1020                     # of the pictures with the faces
const FOES := 32                       # enemies whose shadow is drawn, the nearest,
const FACES := 16                      # and the faces of the body of each
const DEPTH := 2000.0                  # what the light sees

static var _body: ShaderMaterial

var light: RefCounted                  # which has the way it goes
var seen_by: Camera3D
var _wide := false                     # a helicopter or a tank was there in the last picture
var _stands := false                   # there are shadows of buildings
var _views: Array[SubViewport] = []
var _lights: Array[Camera3D] = []
var _sheet := MeshInstance3D.new()
var _foes_picture: ImageTexture
var _foes := 0
var _paint := ShaderMaterial.new()
var _over: Array[ShaderMaterial] = []  # one for every material that is seen through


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
		spare(body)


## A figure that no shadow falls on.
static func spare(body: MeshInstance3D) -> void:
	for i in body.mesh.get_surface_count():
		var paint := body.mesh.surface_get_material(i) as BaseMaterial3D
		paint.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		paint.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
		paint.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
		paint.stencil_reference = SPARED


func setup(camera: Camera3D, from: RefCounted, stage := "", length := LENGTH) -> void:
	seen_by = camera
	light = from
	process_priority = 1000
	for layer: int in [LAYER, LAYER_LARGE]:
		var view := SubViewport.new()
		view.size = Vector2i.ONE * SIZE
		view.msaa_3d = Viewport.MSAA_DISABLED
		var eye := Camera3D.new()
		eye.projection = Camera3D.PROJECTION_ORTHOGONAL
		eye.near = 0.0
		eye.far = DEPTH
		eye.cull_mask = layer
		eye.environment = Environment.new()
		eye.environment.background_mode = Environment.BG_COLOR
		eye.environment.background_color = Color.BLACK
		view.add_child(eye)
		add_child(view)
		_views.append(view)
		_lights.append(eye)
	_paint.shader = _drawn(SHEET, length)
	_paint.render_priority = Material.RENDER_PRIORITY_MIN
	_give("bodies", _views[0].get_texture())
	_give("bodies_large", _views[1].get_texture())
	_foes_picture = ImageTexture.create_from_image(Image.create_empty(FACES * 3 + 1, FOES, false, Image.FORMAT_RGBAF))
	_give("foes", _foes_picture)
	_sheet.mesh = QuadMesh.new()
	_sheet.material_override = _paint
	_sheet.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	_stand("shades/stage%s.bin" % stage)


func _drawn(code: String, length: float) -> Shader:
	var shader := Shader.new()
	var words := {"COMMON": COMMON, "STENCIL": SPARED, "WIDTH": float(SIZE), "WIDE": WIDE, "FACES": FACES, "DEEPEST": DEPTH, "LONG": length, "LAST": SIZE - 1, "DARK": DARK}
	for word: String in words:
		code = code.replace(word, str(words[word]))
	shader.code = code
	return shader


func _give(name_of: String, value: Variant) -> void:
	_paint.set_shader_parameter(name_of, value)
	for one in _over:
		one.set_shader_parameter(name_of, value)


## What is seen through in a model gets its shadows on top.
func over(root: Node, length := LENGTH) -> void:
	var shader := _drawn(SHEER, length)
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		for i in mesh.mesh.get_surface_count() if mesh.mesh else 0:
			var under := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if under == null or not under.resource_name.begins_with("sheer") or under.next_pass and under.next_pass in _over:
				continue
			var paint := ShaderMaterial.new()
			paint.shader = shader
			paint.render_priority = mini(under.render_priority + 1, Material.RENDER_PRIORITY_MAX)  # after all that is seen through
			for known: Dictionary in _paint.shader.get_shader_uniform_list():
				paint.set_shader_parameter(known["name"], _paint.get_shader_parameter(known["name"]))
			paint.set_shader_parameter("picture", under.albedo_texture)
			paint.set_shader_parameter("held", not under.texture_repeat)
			under.next_pass = paint
			_over.append(paint)


func _process(_delta: float) -> void:
	var turned := Basis.looking_at(light.way, Vector3.UP)
	var boxes: Array[AABB] = [AABB(), AABB()]
	for mesh: MeshInstance3D in get_tree().get_nodes_in_group(GROUP):
		var at := _middle(mesh)
		var ahead := (at - seen_by.global_position).dot(-seen_by.global_basis.z)
		if mesh.get_world_3d() == get_world_3d() and mesh.is_visible_in_tree() and (mesh.layers == LAYER_LARGE or ahead > -BEHIND and ahead < SEEN_TO):
			var large := int(mesh.layers == LAYER_LARGE)
			var reach := mesh.get_aabb().size.length() if large else REACH
			var around := AABB(at * turned - Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
			boxes[large] = boxes[large].merge(around) if boxes[large].has_volume() else around
	_cover()
	_sheet.visible = _stands or _foes > 0 or boxes[0].has_volume() or boxes[1].has_volume()
	for n in boxes.size():
		var there := boxes[n].has_volume()
		var side := maxf(boxes[n].size.x, boxes[n].size.y)
		_views[n].render_target_update_mode = SubViewport.UPDATE_ALWAYS if there else SubViewport.UPDATE_DISABLED
		if n == 0 or side > 0.0 or _wide:
			_give(["extent", "extent_large"][n], side)
		_wide = side > 0.0 if n == 1 else _wide
		if there:
			var middle := boxes[n].get_center()
			middle.z = boxes[n].end.z
			_lights[n].global_transform = Transform3D(turned, turned * middle)
			_lights[n].size = side
			_give(["to_light", "to_light_large"][n], _lights[n].global_transform.affine_inverse())


func _cover() -> void:
	var foes := get_tree().get_nodes_in_group(FoeShape.GROUP).filter(func(foe: FoeShape) -> bool: return foe.get_world_3d() == get_world_3d() and foe.casts())
	var eye := seen_by.global_position
	if foes.size() > FOES:
		foes.sort_custom(func(a: FoeShape, b: FoeShape) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	_foes = mini(foes.size(), FOES)
	_give("count_of_foes", _foes)
	if _foes == 0:
		return
	var row := (FACES * 3 + 1) * 4
	var values: PackedFloat32Array = []
	values.resize(row * FOES)
	for n in _foes:
		var corners: PackedVector3Array = foes[n].faces(light.way, seen_by.global_basis.orthonormalized())
		var box := AABB(corners[0], Vector3.ZERO)
		for i in corners.size():
			box = box.expand(corners[i])
			for axis in 3:
				values[n * row + i * 4 + axis] = corners[i][axis]
		values[n * row + 3] = corners.size() / 3.0
		var middle := box.get_center()
		for axis in 3:
			values[(n + 1) * row - 4 + axis] = middle[axis]
		values[(n + 1) * row - 1] = box.size.length() * 0.5
	_foes_picture.update(Image.create_from_data(FACES * 3 + 1, FOES, false, Image.FORMAT_RGBAF, values.to_byte_array()))


func _stand(file: String) -> void:
	if not FileAccess.file_exists(Assets.path(file)):
		return
	var data := FileAccess.get_file_as_bytes(Assets.path(file))
	var count := data.slice(0, 16).to_int32_array()
	var place := data.slice(16, 28).to_float32_array()
	var cells := 28 + count[0] * 48
	_give("faces", _picture(data.slice(28, cells), Image.FORMAT_RGBAF, 16))
	_give("cells", ImageTexture.create_from_image(Image.create_from_data(count[1], count[2], false, Image.FORMAT_RGF, data.slice(cells, cells + count[1] * count[2] * 8))))
	_give("entries", _picture(data.slice(cells + count[1] * count[2] * 8), Image.FORMAT_RF, 4))
	_give("corner_of_cells", Vector3(place[0], place[1], place[2]))
	_give("count_of_cells", Vector2i(count[1], count[2]))
	_stands = true


func _picture(data: PackedByteArray, format: Image.Format, size: int) -> ImageTexture:
	var rows := ceili(float(data.size()) / size / WIDE)
	data.resize(rows * WIDE * size)
	return ImageTexture.create_from_image(Image.create_from_data(WIDE, rows, false, format, data))


func _middle(mesh: MeshInstance3D) -> Vector3:
	var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
	return skeleton.global_transform * skeleton.get_bone_global_pose(0).origin if skeleton and skeleton.get_bone_count() > 0 else mesh.global_transform * mesh.get_aabb().get_center()
