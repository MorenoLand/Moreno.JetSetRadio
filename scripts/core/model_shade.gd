class_name ModelShade
# The ways the game shades its models (read from the drawing code), for the materials tools/rig.py names after them:
#   lit    one light and an ambient part, worked out per corner
#   toon   the light only decides on which side of a hard edge a point is: the light colour or the shade colour
#   glass  like lit; its "mirror" strips take their texture from the normal
# with "own" for strips that ignore the light, "dark" for strips without the ambient part, "flat" for corners without a normal, "painted" for corners with a colour of
# their own, and "mix" or "add" for see-through strips. A cast shadow is black laid over the picture at 127/255.
# All of it happens on the colours as they are shown, which is how the compatibility renderer works.
const SHADOW := 127.0 / 255.0
const FACTOR := {"lit": "min(max(facing, 0.0) + ambient, 1.0)", "toon": "facing + ambient", "glass": "max(min(facing, 1.0), 0.0) + ambient"}

static var _shaders := {}


static func _code(words: PackedStringArray, double_sided: bool) -> String:
	var kind := words[0]
	var clear := words.has("mix") or words.has("add")
	var factor: String = FACTOR[kind]
	if words.has("painted"):
		factor = "1.0"
	elif words.has("own"):
		factor = "1.0" if kind == "toon" else "max(min(facing, 1.0) + 1.0, 1.0)"
	elif words.has("flat"):
		factor = "1.0"
	var tint := "vec3(1.0)" if words.has("painted") or words.has("own") else "(level >= 0.0 ? color : shade)" if kind == "toon" else "color * level"
	if words.has("dark") and not words.has("own"):
		factor = factor.replace("ambient", "0.0")
	if words.has("own") and kind != "toon":
		tint = "vec3(level)"
	var modes := ["cull_disabled" if double_sided else "cull_back", "specular_disabled", "ambient_light_disabled"]
	if clear:
		modes.append_array(["unshaded", "depth_draw_never", "blend_add" if words.has("add") else "blend_mix"])
	return """shader_type spatial;
render_mode %s;
uniform sampler2D picture : filter_linear_mipmap, repeat_enable;
uniform bool textured = false;
uniform bool held = false;
uniform vec3 way = vec3(0.0, -1.0, 0.0);
uniform vec3 color = vec3(1.0);
uniform vec3 shade = vec3(1.0);
uniform float strength = 1.0;
uniform float ambient = 0.0;
varying float level;
varying vec3 corner;
void vertex() {
	float facing = -dot(normalize(mat3(MODEL_MATRIX) * NORMAL), way) * strength;
	level = %s;
	corner = clamp(COLOR.rgb * %s, 0.0, 1.0);
}
void fragment() {
	vec2 inset = 0.5 / vec2(textureSize(picture, 0));
	vec4 texel = textured ? texture(picture, held ? clamp(UV, inset, 1.0 - inset) : UV) : vec4(1.0);
	%s
	ALBEDO = texel.rgb * %s;
}
%s""" % [", ".join(modes), factor, "vec3(1.0)" if kind == "toon" else tint, "ALPHA = texel.a * COLOR.a;" if clear else "if (texel.a < 0.5) { discard; }", "clamp(COLOR.rgb * %s, 0.0, 1.0)" % tint if kind == "toon" else "corner", "" if clear else """void light() {
	DIFFUSE_LIGHT += vec3(mix(%f, 1.0, ATTENUATION));
}""" % (1.0 - SHADOW)]


# Gives every surface of a mesh its shader. `light` is {way, strength, ambient, color, shade} with colours of 0 to 255,
# `picture` takes the place of the texture of the model.
static func apply(mesh: MeshInstance3D, light: Dictionary, picture: Texture2D = null) -> void:
	for i in mesh.mesh.get_surface_count():
		var from := mesh.mesh.surface_get_material(i) as BaseMaterial3D
		var words := from.resource_name.split(" ")
		var double_sided := from.cull_mode == BaseMaterial3D.CULL_DISABLED
		var key := from.resource_name + str(double_sided)
		if not _shaders.has(key):
			_shaders[key] = Shader.new()
			_shaders[key].code = _code(words, double_sided)
		var material := ShaderMaterial.new()
		material.shader = _shaders[key]
		material.set_shader_parameter("textured", from.albedo_texture != null)
		material.set_shader_parameter("held", not from.texture_repeat)
		if from.albedo_texture:
			material.set_shader_parameter("picture", picture if picture else from.albedo_texture)
		for name in ["color", "shade"]:
			material.set_shader_parameter(name, Vector3(light[name][0], light[name][1], light[name][2]) / 255.0)
		material.set_shader_parameter("way", Vector3(light["way"][0], light["way"][1], light["way"][2]))
		material.set_shader_parameter("strength", light["strength"])
		material.set_shader_parameter("ambient", light["ambient"])
		mesh.set_surface_override_material(i, material)
