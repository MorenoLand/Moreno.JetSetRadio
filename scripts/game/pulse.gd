class_name Pulse
# The colour of a skater swells while no hit counts, to red, and after a health item, to blue (FUN_004CE8E0): so much is added to the
# colours of its materials. A surface without a picture has its colours at the corners.
const SAFE_TICKS := 15.0
const MENDED_TICKS := 30.0
const MOST := 0.5
const CORNERS := """shader_type spatial;
render_mode diffuse_toon, specular_disabled%s;
uniform vec3 added = vec3(0.0);
void fragment() {
	ALBEDO = clamp(COLOR.rgb + added, 0.0, 1.0);
	ROUGHNESS = 0.0;
}"""

static var _shaders := {}

var _parts: Array[Dictionary] = []
var _added := Vector3.ZERO


func _init(model: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count() if not mesh.is_in_group(Shadows.GROUP) else 0:
			var paint := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if paint:
				_parts.append({"mesh": mesh, "at": i, "from": paint, "made": null})


func show(safe: int, mended: int, clock: int) -> void:
	var by := absf(sin(TAU * clock / (SAFE_TICKS if safe > 0 else MENDED_TICKS))) * MOST
	var added := Vector3(by, -by, -by) if safe > 0 else Vector3(-by, -by, by) if mended > 0 else Vector3.ZERO
	if added == _added:
		return
	_added = added
	for part in _parts:
		var from: BaseMaterial3D = part["from"]
		if part["made"] == null:
			part["made"] = from.duplicate() if from.albedo_texture else _corners(from.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
		var made: Material = part["made"]
		if made is ShaderMaterial:
			made.set_shader_parameter("added", added)
		else:
			made.albedo_texture = from.albedo_texture
			made.albedo_color = Color(clampf(from.albedo_color.r + added.x, 0.0, 1.0), clampf(from.albedo_color.g + added.y, 0.0, 1.0), clampf(from.albedo_color.b + added.z, 0.0, 1.0), from.albedo_color.a)
		part["mesh"].set_surface_override_material(part["at"], made if added != Vector3.ZERO else null)


func _corners(plain: bool) -> ShaderMaterial:
	if not _shaders.has(plain):
		_shaders[plain] = Shader.new()
		_shaders[plain].code = CORNERS % (", unshaded" if plain else "")
	var made := ShaderMaterial.new()
	made.shader = _shaders[plain]
	return made
