class_name Paint
extends MeshInstance3D
# The picture of a graffiti spot (FUN_004A7410). Each corner has the stroke that covers it and how far into that stroke it does: the
# picture comes up under the spray, stroke by stroke. `corners` is the "quad" of a spot (tools/spots.py); the one on the back of a skater
# goes with the bones of `figure`.
const FULL := 0x120                    # the paint of a whole stroke
static var _shader: Shader
var _under: bool                       # what was on the wall before, which the picture covers


func _init(corners: Array, under := false, figure: Skeleton3D = null) -> void:
	_under = under
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var strokes := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for c in corners:
		verts.append(Vector3(c[0], c[1], c[2]))
		uvs.append(Vector2(c[3], c[4]))
		strokes.append(Vector2(c[5], c[6]))
		if figure:
			bones.append_array([_bone(figure, int(c[7])), 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = strokes
	if figure:
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		figure.add_child(self)
		skeleton = NodePath("..")
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


static func _bone(figure: Skeleton3D, node: int) -> int:
	for i in figure.get_bone_count():
		if figure.get_bone_name(i).ends_with("part%02d" % node):
			return i
	return 0


## Shows the picture with `strokes` of them done and `amount` of the next one.
func cover(strokes: int, amount: float, picture: Texture2D) -> void:
	if not material_override:
		if not _shader:
			_shader = Shader.new()
			_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform float strokes;
uniform float amount;
varying float covered;
void vertex() {
	covered = UV2.x < strokes ? 1.0 : UV2.x > strokes ? 0.0 : clamp((amount - UV2.y) * 8.0 / 255.0, 0.0, 1.0);
}
void fragment() {
	vec4 texel = texture(picture, UV);
	ALBEDO = texel.rgb;
	ALPHA = texel.a * covered;
}"""
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.render_priority = 0 if _under else 1
		material_override = material
	material_override.set_shader_parameter("picture", picture)
	material_override.set_shader_parameter("strokes", float(strokes))
	material_override.set_shader_parameter("amount", amount)
	visible = picture != null
