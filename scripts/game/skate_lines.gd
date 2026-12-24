class_name SkateLines
extends MeshInstance3D
# The strips a skater draws with its skates: two short ones while it boosts (FUN_004DF4E0), and the black lines of the wheels, which stay
# on the ground for a while (FUN_004E1E90, FUN_004E0660).
const BOOSTS := [[0, 1], [2, 3]]
const BOOST_PLACES := 3
const BOOST_MARK := 0x40
const BOOST_CORNER := 127.0 / 255.0
const WHEELS := [[8, 9, 10, 11], [12, 13, 14, 15]]
const STROKES := [6, 7]                # the motions whose skates press lines, and in which frames each of them does (0x900E30)
const PRESSES := [[[1, 17]], [[0, 2], [14, 27]]]
const STROKE_SPEED := 0.925926
const PLACES := 17
const LASTS := 90
const FADES := 30
const LIFT := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
void vertex() {
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.998, 1.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}"""

static var _lift: ShaderMaterial

var _skater: Skater
var _boosts: MeshInstance3D
var _boost := 0
var _kept := [[], []]                  # the last places of the two edges of each strip
var _lines := [[], []]                 # {from, to, alpha} the newest first
var _left: Array[Dictionary] = []


func _init(skater: Skater, picture: Texture2D) -> void:
	_skater = skater
	top_level = true
	if _lift == null:
		_lift = ShaderMaterial.new()
		_lift.shader = Shader.new()
		_lift.shader.code = LIFT
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.albedo_texture = picture
	_boosts = MeshInstance3D.new()
	_boosts.material_override = paint
	material_override = _lift
	add_child(_boosts)
	for one: MeshInstance3D in [self, _boosts]:
		one.mesh = ArrayMesh.new()
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func tick(point: Callable, boosts: bool, player: bool) -> void:
	_draw_boosts(point, boosts)
	if player:
		_press(point)
	for line: Dictionary in _left.duplicate():
		_move(line["places"])
		line["left"] -= 1
		if line["left"] < 0:
			_left.erase(line)
	var made: ArrayMesh = mesh
	made.clear_surfaces()
	for foot in 2:
		if _lines[foot]:
			var at: Array = WHEELS[foot].map(point)
			_strip(made, [{"from": at[0], "to": at[3], "alpha": 1.0}, {"from": at[1], "to": at[2], "alpha": 1.0}])
			_strip(made, _lines[foot])
	for line in _left:
		_strip(made, line["places"], minf(float(line["left"] + 1) / FADES, 1.0))


func _move(places: Array) -> void:
	for place: Dictionary in places:
		place["from"] += _skater.moved_on
		place["to"] += _skater.moved_on


func _draw_boosts(point: Callable, boosts: bool) -> void:
	_boost = clampi(_boost + (1 if boosts and _skater.anim.marks & BOOST_MARK else -1), 0, BOOST_PLACES)
	var made: ArrayMesh = _boosts.mesh
	made.clear_surfaces()
	for n in 2:
		_move(_kept[n])
		_kept[n].push_front({"from": point.call(BOOSTS[n][0]), "to": point.call(BOOSTS[n][1])})
		_kept[n].resize(mini(_kept[n].size(), BOOST_PLACES))
		var places: Array = _kept[n].slice(0, _boost)
		for i in places.size():
			places[i] = places[i].merged({"alpha": float(i) / maxi(_boost - 1, 1), "u": float(i) / maxi(_boost - 1, 1) * BOOST_CORNER})
		_strip(made, places)


func _press(point: Callable) -> void:
	var stroke := STROKES.has(_skater.anim.motion) and _skater.speed > STROKE_SPEED * Skater.TICK
	var frame := int(_skater.anim.frame)
	for foot in 2:
		var presses: bool = stroke and PRESSES[foot].any(func(part: Array) -> bool: return frame >= part[0] and frame <= part[1])
		if presses and _lines[foot].size() < PLACES:
			_move(_lines[foot])
			var alpha := minf(absf(_skater.lean) * 48.0 + 16.0, 255.0) / 255.0 if _lines[foot] else 0.0
			_lines[foot].push_front({"from": point.call(WHEELS[foot][1]), "to": point.call(WHEELS[foot][2]), "alpha": alpha})
			continue
		if _lines[foot].size() > 1:
			_left.append({"places": _lines[foot], "left": LASTS})
		_lines[foot] = []


func _strip(made: ArrayMesh, places: Array, by := 1.0) -> void:
	if places.size() < 2:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var corners: PackedVector3Array = []
	var colors: PackedColorArray = []
	var marks: PackedVector2Array = []
	for place: Dictionary in places:
		var color := Color(1.0, 1.0, 1.0, place["alpha"]) if place.has("u") else Color(0.0, 0.0, 0.0, place["alpha"] * by)
		corners.append_array([place["from"], place["to"]])
		colors.append_array([color, color])
		marks.append_array([Vector2(place.get("u", 0.0), 0.0), Vector2(place.get("u", 0.0), BOOST_CORNER)])
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = marks
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
