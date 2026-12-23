extends Screen
# A stage with the chosen character skating in it.
#
# Ground and walls are the stage's own triangles, seen from both sides (without the cut-out leaves of trees). The
# collision of the fine meshes is not decoded: the volume chunks of the stage data turned out to be zones, not walls
# (F1 shows them). The skater itself is in Skater.

# the two playlists of each stage in free play, one of them at random (FUN_00413EC0)
const MUSIC := {"1": [5, 6], "2": [13, 14], "3": [21, 22], "5": [120, 121], "6": [122, 123]}
const TIME_LIMIT := 60.0             # the countdown of the HUD without a mission
const SCENELESS := [1, 2, 8]            # the types of mission no scene follows
const RACE_TYPE := 8
const PAIR_SCENE := 0x1C                # Combo and Cube come one after the other, and the second part is skated with Combo (FUN_004F21E0)
const PAIR_FIRST := 3
# the first chapter of each stage: the member of MISSIONDATA (assets/missions.json)
const FIRST_MISSION := {"1": 0, "2": 12, "3": 24, "5": 40, "6": 46}
const CAN_RADIUS := [5.0, 7.5]            # pickup spheres of the small and the large can
const CAN_RESPAWN := 60.0                 # seconds until a small can is back
const CAN_VIEW := 900.0
const BODY_HEIGHT := 10.0
const BODY_RADIUS := 2.2
const BODY_TALL := 14.0
const STEP := 2.2
const CAM_NEAR := 30.0                 # the camera is kept at least this far from the skater (DAT_00618DF8)
const CAM_FAR := 43.0                  # and at most this far (DAT_0061D0E0), which is also how far ahead of it the point looked at is
const CAM_HEIGHT := 18.0               # the eye is this far above the ground the skater last stood on (DAT_0061A280)
const CAM_LOOK := 14.0                 # and the point looked at this far above it (DAT_0061D0CC)
const CAM_CHEST := 10.0                # the point the camera keeps in view from (DAT_00619524, +0x854 of the player)
const CAM_CLEAR := 4.0                 # the distance the camera stands off a wall that is in the way (DAT_006194F0)
const CAM_SMOOTH := 0.3                # the picture moves this much of the way to the wanted view a tick (DAT_006196D4)
const CAM_FOV := 59.7                  # 0x3555 of 65536 is 75 degrees: taken as the width of a 4:3 picture, a height of 59.7
const SPRAY_OUT := 30.0
const SPRAY_FOV := 73.7                # 0x4000, 90 degrees across
const SKY_SCALE := 4.0

const CAMERA_WON := 0                         # the camera motions of a character (assets/skaters.json)
const CAMERA_LOST := 1
const CAMERA_BEGINS := 2
const VOICE_GROUP := 6                        # of FUN_00416290: the first bank of the character

var _world: Node3D
var _stage_nodes: Array = []
var _sky: Array = []
var _zone_nodes: Array = []
var _camera: Camera3D
var _camera_yaw := 0.0
var _cam_eye := Vector3.ZERO            # +0x88: where the camera wants its eye
var _cam_look := Vector3.ZERO           # +0xA0: the point it wants to look at
var _cam_eye_shown := Vector3.ZERO      # +0x7C: where they are on the screen
var _cam_look_shown := Vector3.ZERO     # +0x94
var _sprayed := {}                     # the small spot whose motion is playing: its place and the way it faces
var _cam_lift := 0.0                    # +0xD0
var _cam_roll := 0                      # +0xC8: the camera turned about the way it looks, 1/65536 of a turn
var _typed := false                 # the stage is solid by the game's own collision data (assets/collision)
var _collision_views: Array = []    # what F1 draws of it
var _hud: Label
var _effects: Array = []           # sound test: every effect file, stepped through with , and . (F1)
var _effect_labels: Array = []     # what the sound test shows for each of them
var _effect_index := -1
var _demo: Dictionary = {}          # a recorded demonstration that plays instead of the pad (attract mode)
var _skater := Skater.new()
var _cans: Array = []              # {node, pos, radius, kind, wait, grow}
var _can_count := 0
var _item_count := 0
var _can_label: Label
var _hud_view: Hud
var _car_templates := {}           # vehicle type -> the mesh instance of the stage file that is copied per parked car
var _traffic_templates := {}       # vehicle type -> the mesh instance of the stage file that is copied per car
var _traffic: Array = []           # driving vehicles: {node, route, frame, speed, end, box, now, was}
var _traffic_solids := {}          # type -> the solids of its hull
var _people_templates := {}        # people type -> the node tree of the stage file that is copied per person
var _people: Array = []            # walking people: {node, bones, scales, motion, way, count, wp, at, ang, speed, frame}
var _people_clock := 0.0
var _people_tick := 0
var _people_motions: Array = []    # the walk cycles of the variants (assets/people.json)
var _people_speeds: Array = []
var _spots: Array = []             # graffiti spots: {data, node, decal, tagged, centre, yaw}
var _tag: Dictionary = {}          # the spot being sprayed
var _cans_left := 0                # spray cans carried (the game starts a mission with none unless a flag is set)
var _tag_hint: BitmapText
var _props: StageProps              # what stands in the streets and answers to the skater
var _prop_templates := {}         # prop type -> the node tree of the stage file
var _hull: Array = []              # the spheres on the bones of the skater (assets/skaters.json)
var _clock_left := TIME_LIMIT
var _score := 0
var _mission: Mission
var _health := 110
var _souls := 0                         # pieces of graffiti taken in this mission
var _late := false
var _end_view: MissionEnd
var _path: Dictionary = {}              # the camera motion that plays: the beginning and the end of a mission have one
var _path_frame := 0
var _tune := -1
var _tune_due := 0                          # which tune of the mission is due (FUN_00413EC0): 0 none yet, 1 or 2, 3 or 4 after a lost one
var _points_view: MeshInstance3D
var _scripted: Array = []              # the presses of --keys= and the holds of --hold=, on the stage's own ticks
var _ticks := 0                        # the ticks the stage has run: the times of those presses count in them
var _close_up := 0.0
var _start := Vector3.ZERO
var _started := false
var _trace_ticks := OS.get_cmdline_user_args().has("--trace-ticks")
var _background := false          # played behind the title screen: no sound, no HUD, no input, the demonstration repeats


func _sfx(name: String) -> void:
	if not _background:
		Sound.sfx(name)


func _ready() -> void:
	_background = bool(data.get("background", false))
	_skater.debug_motion = int(data.get("motion", -1))
	_skater.debug_clip = int(data.get("clip", -1))
	_scripted = _script_input(_argument("--keys="), false) + _script_input(_argument("--hold="), true)
	_close_up = float(data.get("closeup", 0.0))
	var audio: Dictionary = Assets.json("audio")
	_add_bank_sounds()
	for entry in audio.get("sounds", []):
		_effects.append(entry["name"])
		_effect_labels.append(entry["name"])
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.74, 0.95)
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	_typed = _load_collision()
	_world = data.get("stage") as Node3D
	if _world:
		add_child(_world)
		_collect_stage(_world)
	# the zone volumes of the stage data: not solid, only drawn with F1
	var zones := data.get("zones") as Node3D
	if zones:
		add_child(zones)
		_collect_zones(zones)

	add_child(_skater)
	_skater.silent = _background
	_skater.setup(int(data.get("figure", data.get("character", 0))), data.get("skater") as Node3D, _typed)

	_camera = Camera3D.new()
	_camera.near = 0.5
	_camera.far = 24000.0
	_camera.fov = 70.0
	add_child(_camera)
	_camera.current = true
	light_scene(env, _camera)

	_hud = Label.new()
	_hud.position = Vector2(12, 48)
	_hud.add_theme_color_override("font_color", Color.WHITE)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 4)
	_hud.visible = Screen.debug
	layer.add_child(_hud)

	_can_label = Label.new()
	_can_label.position = Vector2(12, 8)
	_can_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.1))
	_can_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_can_label.add_theme_constant_override("outline_size", 4)
	_can_label.add_theme_font_size_override("font_size", 28)
	_can_label.visible = false
	layer.add_child(_can_label)
	_hud_view = Hud.new()
	var values: Array = Assets.json("gestures").get("characters", [])
	var id := _skater.character
	if id >= 0 and id < values.size():
		_health = int(values[id][0])
		_hud_view.health_full = _health
		_hud_view.health_low = int(values[id][4])
		_hud_view.cans_full = int(values[id][3])
	_hud_view.spoken.connect(Sound.radio)
	layer.add_child(_hud_view)
	_tag_hint = BitmapText.new()
	_tag_hint.font = "mainmenu"
	_tag_hint.text = "SPRAY"
	_tag_hint.text_scale = 0.6
	_tag_hint.tint = Color(1.0, 0.92, 0.1)
	_tag_hint.visible = false
	canvas.add_child(_tag_hint)
	_tag_hint.position = Vector2(290.0, 340.0)
	if _background:
		layer.visible = false
		set_process_unhandled_input(false)
	_load_demo()
	_load_mission()
	_load_cars()
	_load_cans()
	_load_points()
	_load_spots()
	_load_people()
	_load_props()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_spawn()
	if _mission:
		_mission.begin(_skater.global_position)
		if _demo.is_empty() and int(_mission.rules["intro"]) >= 0 and _argument("--spawn=") == "" and _close_up == 0.0:
			_follow_path(CAMERA_BEGINS + int(_mission.rules["intro"]))


func _add_bank_sounds() -> void:
	# the sounds of the common bank and of this character's two banks, for the sound test
	var listing: Dictionary = Assets.json("audio/sfx")
	var members: Array = [listing.get("common", -1)]
	var characters: Array = listing.get("characters", [])
	var id := _skater.character
	if id >= 0 and id < characters.size():
		members.append(characters[id]["voice"])
		members.append(characters[id]["effects"])
	var shown := {}
	for member in members:
		for sound in listing.get("sounds", []):
			if shown.has(sound["file"]):
				continue
			for use in sound["uses"]:
				if int(use[0]) == int(member):
					shown[sound["file"]] = true
					_effects.append("sfx/" + sound["file"])
					_effect_labels.append("bank %d sound %d  %.2f s%s" % [use[0], use[1], sound["seconds"],
							"  loops" if sound["looping"] else ""])
					break


func _ground_mask() -> int:
	return WorldProbe.RAY_GROUND if _typed else 0xFFFFFFFF


func _load_collision() -> bool:
	# tools/collision.py: the triangles of the game's collision grid in groups of one mask and type. The mask says
	# which tests see them and is kept as the collision layer (the ground ray of the skater carries 0x81, its spheres 2);
	# the layers above 20 split the wall tests the way the type lists of the player code do: ceilings (type 11) on their
	# own, and the surfaces of type 10, 55 and 56, which the body meets as walls in the air only
	var path := Assets.path("collision/stage%s.bin" % str(data.get("stage_id", "1")))
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var holder := Node3D.new()
	holder.name = "collision"
	add_child(holder)
	var groups := file.get_32()
	var low := Vector3(INF, INF, INF)
	var high := Vector3(-INF, -INF, -INF)
	for g in groups:
		var mask := file.get_16()
		var kind := file.get_16()
		var count := file.get_32()
		if count == 0:
			continue
		var floats := file.get_buffer(count * 36).to_float32_array()
		var faces := PackedVector3Array()
		faces.resize(count * 3)
		for i in count * 3:
			# the game winds the front of a triangle the other way round from the engine: the second and third swap
			var j := i - i % 3 + (0 if i % 3 == 0 else (2 if i % 3 == 1 else 1))
			var v := Vector3(floats[j * 3], floats[j * 3 + 1], floats[j * 3 + 2])
			faces[i] = v
			low = low.min(v)
			high = high.max(v)
		var body := StaticBody3D.new()
		body.collision_layer = WorldProbe.layer_of(mask, kind)
		body.collision_mask = 0
		body.set_meta("what", "collision mask %d type %d" % [mask, kind])
		body.set_meta("mask", mask)
		body.set_meta("type", kind)
		if mask == 4:
			body.set_meta("faces", faces)
		holder.add_child(body)
		var shape := CollisionShape3D.new()
		var trimesh := ConcavePolygonShape3D.new()
		# floors face up and are seen from above only; everything else is solid from either side
		trimesh.backface_collision = mask != 1
		trimesh.set_faces(faces)
		shape.shape = trimesh
		body.add_child(shape)
		# F1 shows what the skater is tested against: floors green, walls red, ceilings blue, the rest yellow
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var shade := Color(0.2, 0.8, 0.2, 0.5)
		if mask == 2 and kind == 11:
			shade = Color(0.3, 0.4, 1.0, 0.5)
		elif mask == 2:
			shade = Color(0.9, 0.2, 0.2, 0.5)
		elif mask != 1:
			shade = Color(0.95, 0.85, 0.2, 0.6)
		material.albedo_color = shade
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.material_override = material
		view.visible = Screen.debug
		holder.add_child(view)
		_collision_views.append(view)
	_skater.bounds = AABB(low, high - low)
	return true


func _collect_stage(node: Node) -> void:
	var stack: Array = [node]
	var foliage := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.get_parent() != null and (str(n.get_parent().name).begins_with("prop_")
				or str(n.get_parent().name).begins_with("people_")):
			pass
		elif n is Node3D and str(n.name).begins_with("people_"):
			n.visible = false
			_people_templates[int(str(n.name).substr(7))] = n
		elif n is MeshInstance3D and str(n.name).begins_with("traffic_"):
			n.visible = false
			_traffic_templates[int(str(n.name).substr(8))] = n
		elif n is MeshInstance3D and str(n.name).begins_with("car_"):
			n.visible = false
			_car_templates[int(str(n.name).substr(4))] = n
		elif n is Node3D and str(n.name).begins_with("prop_"):
			n.visible = false
			_prop_templates[int(str(n.name).substr(5))] = n
		elif n is MeshInstance3D and str(n.name).begins_with("backdrop"):
			_make_sky(n)
		elif n is MeshInstance3D:
			# one solid per surface: the leaves of trees are cut-out cards that nothing should bump into. A stage with
			# the collision data of the game (tools/collision.py) is not made solid from what is drawn
			for surface in (0 if _typed else n.mesh.get_surface_count()):
				var material: Material = n.mesh.surface_get_material(surface)
				if not foliage.has(material):
					foliage[material] = _is_foliage(material)
				if foliage[material]:
					continue
				var arrays: Array = n.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var faces := PackedVector3Array()
				faces.resize(indices.size())
				for i in indices.size():
					faces[i] = vertices[indices[i]]
				var body := StaticBody3D.new()
				body.set_meta("what", "stage surface %d" % surface)
				n.add_child(body)
				var shape := CollisionShape3D.new()
				var trimesh := ConcavePolygonShape3D.new()
				trimesh.backface_collision = true      # many surfaces are single sided and face either way
				trimesh.set_faces(faces)
				shape.shape = trimesh
				body.add_child(shape)
			var box: AABB = n.global_transform * n.get_aabb()
			_skater.bounds = box if _stage_nodes.is_empty() else _skater.bounds.merge(box)
			_stage_nodes.append(n)


func _is_foliage(material: Material) -> bool:
	# a cut-out texture whose opaque pixels are green: the leaves of the trees
	if not material is BaseMaterial3D:
		return false
	var m: BaseMaterial3D = material
	if m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or m.albedo_texture == null:
		return false
	var image: Image = m.albedo_texture.get_image()
	if image == null:
		return false
	var sum := Vector3.ZERO
	var count := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c: Color = image.get_pixel(x, y)
			if c.a > 0.5:
				sum += Vector3(c.r, c.g, c.b)
				count += 1
	if count < 16:
		return false
	sum /= count
	return sum.y >= sum.x and sum.y > sum.z * 1.25


func _collect_zones(node: Node) -> void:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			# F1 shows them, as see-through red
			var ghost := StandardMaterial3D.new()
			ghost.albedo_color = Color(1.0, 0.15, 0.1, 0.22)
			ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ghost.cull_mode = BaseMaterial3D.CULL_DISABLED
			(n as MeshInstance3D).material_override = ghost
			n.visible = Screen.debug
			_zone_nodes.append(n)


func _make_sky(node: MeshInstance3D) -> void:
	# the far scenery (a dome with the sky and a shell behind it) follows the camera and is scaled up so that it
	# lies behind everything the stage has. A flat sheet that is not centred on the dome (stage 2 has one at
	# height -10, 70 times the picture across) is ground: it stays where the stage puts it.
	var sky_mesh := ArrayMesh.new()
	var ground_mesh := ArrayMesh.new()
	var mesh: ArrayMesh = node.mesh
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var low := Vector3(INF, INF, INF)
		var high := Vector3(-INF, -INF, -INF)
		for v in vertices:
			low = low.min(v)
			high = high.max(v)
		var flat := high.y - low.y < 0.01 and absf((low.x + high.x) * 0.5) + absf((low.z + high.z) * 0.5) > 100.0
		var target := ground_mesh if flat else sky_mesh
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := mesh.surface_get_material(i)
		if material is BaseMaterial3D:
			var copy: BaseMaterial3D = material.duplicate()
			copy.cull_mode = BaseMaterial3D.CULL_BACK if flat else BaseMaterial3D.CULL_DISABLED
			copy.disable_fog = not flat
			material = copy
		target.surface_set_material(target.get_surface_count() - 1, material)
	node.mesh = sky_mesh
	node.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3.ONE * SKY_SCALE
	_sky.append(node)
	if ground_mesh.get_surface_count() > 0:
		var ground := MeshInstance3D.new()
		ground.mesh = ground_mesh
		ground.global_transform = node.get_parent().global_transform if node.get_parent() is Node3D else Transform3D.IDENTITY
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.get_parent().add_child(ground)


func _cast(from: Vector3, to: Vector3, mask: int = 0xFFFFFFFF) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return _skater.get_world_3d().direct_space_state.intersect_ray(query)


func _script_input(text: String, hold: bool) -> Array:
	# the test presses of --keys=ACTION@SECONDS and --hold=ACTION@SECONDS. Their times count in the stage's own
	# ticks, from when it starts: the loading screen runs for two and a half seconds before it, and
	# is_action_just_pressed only answers on the tick a press is stamped for, so a wall clock timer presses a
	# button the stage may never see
	var out: Array = []
	for entry in text.split(",", false):
		var parts := entry.split("@")
		if parts.size() != 2 or not InputMap.has_action(parts[0]):
			continue
		var tick := maxi(1, int(round(float(parts[1]) * Engine.physics_ticks_per_second)))
		var release := -1 if hold else tick + maxi(1, int(round(0.1 * Engine.physics_ticks_per_second)))
		out.append({"action": parts[0], "tick": tick, "release": release})
	return out


func _argument(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _place(at: Vector3, yaw: float) -> void:
	_skater.place(at, yaw)
	_start = at
	_started = true
	_reset_camera()


func _ground_below(x: float, y: float, z: float) -> Dictionary:
	# the lowest surface within 40 units under the point: a roof over the place where the skater stands is passed
	var best := {}
	var from := Vector3(x, y + 3.0, z)
	for i in 6:
		var hit := _cast(from, Vector3(x, y - 200.0, z), _ground_mask())
		if hit.is_empty():
			break
		var h: float = (hit["position"] as Vector3).y
		if y - h > 40.0 and not best.is_empty():
			break
		best = hit
		from = (hit["position"] as Vector3) + Vector3.DOWN * 0.6
	return best


func _spawn() -> void:
	if not _demo.is_empty():
		var s: Array = _demo["start"]
		_place(Vector3(s[0], s[1], s[2]), Skater.facing(int(_demo["heading"])))
		_skater.speed = float(_demo["speed"]) * Skater.TICK
		_skater.waiting = false
		return
	var given := _argument("--spawn=")
	if given != "":
		var v := given.split_floats(",")
		if OS.get_cmdline_user_args().has("--exact"):
			# a test: the skater starts where it is told, in the air
			_place(Vector3(v[0], v[1], v[2]), float(v[3]) if v.size() > 3 else 0.0)
			_skater.ledge_fall(_skater.global_position)
			var given_speed := _argument("--speed=")
			if given_speed != "":
				_skater.speed = float(given_speed) * Skater.TICK
			return
		var hit := _cast(Vector3(v[0], v[1] + 60.0, v[2]), Vector3(v[0], v[1] - 200.0, v[2]), _ground_mask())
		var at: Vector3 = (hit["position"] if not hit.is_empty() else Vector3(v[0], v[1], v[2])) + Vector3.UP * 0.5
		_place(at, float(v[3]) if v.size() > 3 else 0.0)
		return
	if _mission:
		var start: Array = _mission.rules["start"]
		_place(Vector3(start[0], start[1], start[2]), Skater.facing(int(_mission.rules["heading"][1])))
		return
	var stages: Dictionary = Assets.json("stages")
	var entry: Dictionary = stages.get(str(data.get("stage_id", "1")), {})
	# where most missions of the stage begin, facing what the mission's camera looks at; then the other places
	var places: Array = []
	if entry.has("start"):
		places.append(entry["start"] + entry.get("look", []))
		places.append_array(entry.get("others", []))
	for place in places:
		# a little above the recorded height: the point is where the skater stands, a roof over it must not catch the ray
		var hit := _ground_below(place[0], place[1], place[2])
		if hit.is_empty():
			continue
		var yaw := 0.0
		if place.size() >= 6:
			yaw = atan2(place[3] - place[0], place[5] - place[2])
		_place(hit["position"] + Vector3.UP * 0.5, yaw)
		return
	# no start has ground under it: the nearest floor to the first one, at about its height
	if entry.has("start"):
		var wanted: Array = entry["start"]
		var near := _nearest_floor(Vector3(wanted[0], wanted[1], wanted[2]), 800.0)
		if not near.is_empty():
			var yaw := 0.0
			if entry.has("look"):
				var look: Array = entry["look"]
				yaw = atan2(look[0] - near["position"].x, look[2] - near["position"].z)
			_place(near["position"] + Vector3.UP * 0.5, yaw)
			return
	# nothing there either: level ground near the middle of the stage
	var centre := _skater.bounds.get_center()
	var best := Vector3(centre.x, _skater.bounds.end.y, centre.z)
	var best_score := INF
	var step := maxf(_skater.bounds.size.x, _skater.bounds.size.z) / 40.0
	for gx in range(-20, 21):
		for gz in range(-20, 21):
			var x := centre.x + gx * step
			var z := centre.z + gz * step
			var hit := _cast(Vector3(x, 80.0, z), Vector3(x, -60.0, z), _ground_mask())
			if hit.is_empty() or hit["normal"].y < 0.9:
				continue
			# prefer points on the lowest wide floor near the middle
			var score: float = Vector2(x - centre.x, z - centre.z).length() + absf(hit["position"].y) * 6.0
			if score < best_score:
				best_score = score
				best = hit["position"]
	_place(best + Vector3.UP * 0.5, 0.0)


func _load_mission() -> void:
	var part := Mission.asked(data if data.has("mission") else data.merged({"mission": FIRST_MISSION.get(str(data.get("stage_id", "1")), -1)}))
	var member := part[0]
	if _background or not _demo.is_empty() or member < 0 or Assets.json("missions").is_empty():
		_start_music()
		return
	data["mission"] = member
	data["block"] = part[1]
	data["places"] = part[2]
	_mission = Mission.new(member, int(data["block"]))
	_demo = Mission.shown(part)
	if not _demo.is_empty():
		_skater.pad = Recording.new(_demo["records"])
	elif int(_mission.rules["type"]) == Mission.LESSON:
		_skater.goals = Goals.new(_placed()["goals"])
	_mission.event.connect(_mission_event)
	_mission.ended.connect(_mission_ended)
	_hud_view.left_out = int(_mission.rules["flags"])
	_start_music()


func _start_music() -> void:
	if _background:
		return
	if _mission:
		var roll := randi() % 30
		_tune_due = int(data.get("turn", 0))
		_tune_due = _tune_due if _tune_due > 0 else roll % 2 + 1
		_tune = MissionMusic.of(int(data["mission"]), int(_mission.rules["scene"]), 1 if _tune_due in [2, 3] else 0, roll)
	else:
		var pair: Array = MUSIC.get(str(data.get("stage_id", "1")), [])
		_tune = pair[randi() % 2] if not pair.is_empty() else -1
	if _tune >= 0:
		Sound.tune(_tune)


func _mission_event(kind: int, values: Array) -> void:
	if kind == Mission.MESSAGE and int(values[2]) == Mission.ENGLISH:
		_hud_view.say(int(values[0]), values[1])
	elif kind == Mission.TRAFFIC:
		_drive(values)
	if Skater.trace:
		print("mission event ", kind, " ", values)


func _mission_ended(won: bool) -> void:
	_skater.ending = 1 if won else -1
	_late = _mission.ticks_left == 0
	print("mission ", "won" if won else "lost", " score ", _score)


func _begin_end() -> void:
	# FUN_004D36A0: a won mission ends in the pose of the skater at a place of the district; FUN_004E3790: a lost one where the
	# skater stands. Each has the camera motion of the character
	_tag = {}
	_tag_hint.visible = false
	if _skater.ending > 0:
		var places: Array = _mission.rules["ends"]
		var place: Array = places[clampi(_props.district(), 0, places.size() - 1)]
		_place(Vector3(place[0], place[1], place[2]), Skater.facing(int(place[3])))
	_skater.mode = Skater.MODE_END
	_skater.launch_camera = 0
	_skater.speed = 0.0
	_skater.flat = Vector3.ZERO
	_skater.motion_goal = Skater.MOTION_WON if _skater.ending > 0 else Skater.MOTION_LOST if _health > 0 else Skater.MOTION_LOST_DOWN
	_follow_path(CAMERA_WON if _skater.ending > 0 else CAMERA_LOST)
	_end_view = MissionEnd.new()
	_end_view.hud = _hud_view
	_hud_view.get_parent().add_child(_end_view)
	_end_view.voice.connect(func(number: int) -> void: _group_sound(VOICE_GROUP, number))
	_end_view.heard.connect(_sfx)
	_end_view.chosen.connect(_leave_mission)
	var tune := MissionMusic.won(_tune, int(_mission.rules["scene"])) if _skater.ending > 0 else MissionMusic.LOST
	if tune >= 0 and tune != _tune:
		Sound.tune(tune)
	var character := int(data.get("character", 0))
	if _skater.ending > 0:
		var skaters: Array = Assets.json("skaters").get("skaters", [])
		var joined := Progress.joins(int(_mission.rules["chapter"]), int(_mission.rules["scene"]))
		_end_view.win(_mission.rules, character, _score, _souls, str(skaters[joined]["label"]) if joined > 0 else "")
	else:
		_end_view.lose(_mission.rules, _late, MissionEnd.SPOKEN_WON if _late and MissionMusic.area_of(int(data["mission"])).y == 8 else MissionEnd.SPOKEN_LOST)


func _leave_mission(what: int) -> void:
	# FUN_004C8E10 and state 0xE of FUN_004C4590; after a lost try the other tune of the mission is due (FUN_00415980)
	if what == MissionEnd.RETRY:
		_go_on(_mission.again_rules, _mission.again_places, {1: 3, 2: 4}.get(_tune_due, 0) if _skater.ending < 0 else _tune_due)
	elif what == MissionEnd.MENU:
		finished.emit("title", {})
	elif _skater.ending < 0:
		finished.emit("garage", {"character": data.get("character", 0)})
	else:
		_won_part()


func _go_on(block: int, places: int, turn: int) -> void:
	finished.emit("loading", {"character": data.get("character", 0), "stage": data.get("stage_id", "1"), "mission": data["mission"],
			"rival": data.get("rival", -1), "block": block, "places": places, "turn": turn})


func _won_part() -> void:
	# the results are written down, then the story moves on (state 0xE of FUN_004C4590, FUN_004F21E0): the next part of the mission, the
	# scene that follows the chapter, or the garage
	var rules := _mission.rules
	var chapter := int(rules["chapter"])
	var member := int(data["mission"])
	var game := Progress.game
	var time := floori(_end_view.total / 30.0 * 100.0 + 0.5)
	game.record(member, rules, time if int(rules["type"]) == RACE_TYPE else _end_view.total, _end_view.rank, int(data.get("character", 0)))
	game.finish(member, rules)
	game.store()
	if _mission.next_rules >= 0 and _mission.next_places >= 0:
		if int(Assets.json("missions")["data"][member]["blocks"][_mission.next_rules]["scene"]) == PAIR_SCENE:
			data["character"] = PAIR_FIRST
		_go_on(_mission.next_rules, _mission.next_places, _tune_due)
		return
	var scene := game.scene_after(chapter) if not int(rules["type"]) in SCENELESS and Progress.joins(chapter, int(rules["scene"])) in [-1, 2, 3] else 0
	if scene > 0:
		finished.emit("cutscene", {"scene": scene, "next": "garage", "next_data": {"character": data.get("character", 0)}})
	else:
		finished.emit("garage", {"character": data.get("character", 0)})


func _follow_path(number: int) -> void:
	var skaters: Array = Assets.json("skaters").get("skaters", [])
	var id := _skater.character
	var paths: Array = skaters[id].get("cameras", []) if id >= 0 and id < skaters.size() else []
	_path = paths[number] if number >= 0 and number < paths.size() else {}
	_path_frame = 0


func _update_mission() -> void:
	if _skater.goals and _skater.goals.result != Goals.DUE:
		_mission.lesson(_skater.goals.result == Goals.PASSED)
		_skater.goals = null
	var tags: Array = []
	tags.resize(Mission.DISTRICTS)
	tags.fill(0)
	for sp in _spots:
		if sp["tagged"] and sp["counts"]:
			tags[int(sp["data"]["district"])] += 1
	_mission.score = _score
	_mission.tick(_skater.global_position, tags, func(district: int, number: int) -> bool:
		return not _tag.is_empty() and int(_spots[_tag["spot"]]["data"]["district"]) == district and int(_spots[_tag["spot"]]["data"]["number"]) == number)
	_clock_left = _mission.ticks_left / 30.0


func _load_demo() -> void:
	var index := int(data.get("demo", -1))
	var demos: Array = Assets.json("demos").get("demos", [])
	if index >= 0 and index < demos.size():
		_demo = demos[index]
		_skater.pad = Recording.new(_demo["records"])


func _demo_step() -> void:
	_skater.pad.step()
	if not (_skater.pad as Recording).over:
		return
	if _background:
		_load_demo()
		_spawn()
	else:
		_leave_demo()


func _leave_demo() -> void:
	_demo = {}
	_skater.pad = Pad.new()
	if _mission:
		_go_on(_mission.next_rules, _mission.next_places, _tune_due)
	else:
		finished.emit("title", {})


func _load_cans() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var template := Assets.model("models/items.glb")
	if template == null:
		return
	# the pickups of the stage: [record, node, animation, radius, comes back]. The second table (`items_b`) is drawn as a
	# flat grey can; what it is for is not known, so it is not placed.
	var groups: Array = []
	var placed := _placed()
	if not placed.is_empty():
		entry = {"cans": _joined(placed["cans"]), "items_c": _joined(placed["pieces"])}
	var soul_places := {}
	for record in entry.get("items_c", []):
		soul_places[Vector3(record[0], record[1], record[2]).snapped(Vector3.ONE * 2.0)] = true
	for record in entry.get("cans", []):
		if soul_places.has(Vector3(record[0], record[1], record[2]).snapped(Vector3.ONE * 2.0)):
			continue
		var small: bool = int(record[3]) == 0
		groups.append([record, "can0" if small else "can1", "spin0" if small else "spin1", 5.0 if small else 7.5, small])
	for record in entry.get("items_c", []):
		groups.append([record, "item_c", "spin4", 5.0, false])
	var scenes := {}
	for g in groups:
		var name: String = g[1]
		if not scenes.has(name):
			var scene: Node3D = template.duplicate()
			for child in scene.get_children():
				if child is MeshInstance3D and child.name != name:
					scene.remove_child(child)
					child.free()
			scenes[name] = scene
		var node: Node3D = scenes[name].duplicate()
		node.position = Vector3(g[0][0], g[0][1], g[0][2])
		add_child(node)
		for child in node.get_children():
			if child is MeshInstance3D:
				child.visibility_range_end = CAN_VIEW
		Assets.play_in(node, g[2])
		_cans.append({"node": node, "pos": node.position, "radius": g[3], "kind": 0 if g[4] else 1, "item": g[1].begins_with("item"), "wait": 0.0, "grow": 1.0})
	for scene in scenes.values():
		scene.free()
	template.free()


func _joined(districts: Array) -> Array:
	return districts.reduce(func(all: Array, list: Array) -> Array: return all + list, [])


func _load_points() -> void:
	# the point lists of the +0x1C table, drawn with F1 (what they are for is not known yet)
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var chains: Array = entry.get("points", [])
	if chains.is_empty():
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for chain in chains:
		for i in chain.size():
			var p := Vector3(chain[i][0], chain[i][1], chain[i][2])
			mesh.surface_add_vertex(p)
			mesh.surface_add_vertex(p + Vector3.UP * 14.0)
			if i > 0:
				mesh.surface_add_vertex(Vector3(chain[i - 1][0], chain[i - 1][1] + 1.0, chain[i - 1][2]))
				mesh.surface_add_vertex(p + Vector3.UP)
	mesh.surface_end()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.1, 1.0, 1.0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	_points_view = MeshInstance3D.new()
	_points_view.mesh = mesh
	_points_view.material_override = material
	_points_view.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	_points_view.visible = Screen.debug
	add_child(_points_view)


## What the mission puts in the stage (tools/missions.py), {} without one.
func _placed() -> Dictionary:
	return Assets.json("missions")["sets"][int(_mission.rules["set"])][int(data["places"])] if _mission else {}


# The parked cars of the mission (FUN_0042A920): a model by kind, some kinds without one, and the hull of the kind. What a hit does to them
# is not ported.
func _load_cars() -> void:
	var hulls: Array = Assets.json("props/stage" + str(data.get("stage_id", "1")))["cars"]
	var solids := {}
	for place in _placed().get("cars", []):
		var kind := int(place[0])
		var car: Node3D = _car_templates[kind].duplicate() if _car_templates.has(kind) else Node3D.new()
		car.visible = true
		add_child(car)
		car.transform = Transform3D(Basis(Quaternion(place[4], place[5], place[6], place[7])), Vector3(place[1], place[2], place[3]))
		if not solids.has(kind):
			solids[kind] = StageProps.solids_of(hulls[mini(kind, hulls.size() - 1)])
		StageProps.stand(car, solids[kind], "car %d" % kind)


# Driving traffic (FUN_0042A2D0, FUN_00429C30): the vehicles the rules of the mission bring in with command 9, [what happens at the end of the
# route, type, route, start in ten thousandths, percent of a frame a tick]. Each has the hull of its type, and behind it a box in which a
# skater can hang on.
const TRAFFIC_LOOPS := 0
const TRAFFIC_STOPS := 1
const TRAFFIC_NEAR := 110.0 * 110.0


func _drive(values: Array) -> void:
	var kind := int(values[1])
	var route: Dictionary = Assets.json("stages")[str(data.get("stage_id", "1"))]["traffic"]["paths"][str(int(values[2]))]
	var made: Dictionary = Assets.json("props/stage" + str(data.get("stage_id", "1")))["vehicles"][kind]
	var node := Node3D.new()
	if _traffic_templates.has(kind):
		node = (_traffic_templates[kind] as MeshInstance3D).duplicate()
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = true
	add_child(node)
	if not _traffic_solids.has(kind):
		_traffic_solids[kind] = StageProps.solids_of(made["hull"])
	StageProps.stand(node, _traffic_solids[kind], "traffic %d" % kind)
	var frame := float(values[3]) * 0.0001 * float(route["frames"])
	var at := _route_at(route, frame)
	var car := {"node": node, "route": route, "frame": frame, "speed": float(values[4]) * 0.01, "end": int(values[0]) % 3, "box": made["box"], "now": at, "was": at, "hull": {"now": at, "was": at}}
	node.global_transform = at
	for body in node.get_children():
		if body is StaticBody3D:
			body.set_meta("mover", car["hull"])
	_traffic.append(car)


func _route_at(route: Dictionary, frame: float) -> Transform3D:
	var pos := _key_vec(route["pos"], frame)
	var ang := _key_vec(route["ang"], frame) * BAMS
	return Transform3D(Basis.from_euler(ang, EULER_ORDER_ZYX), pos)


func _key_vec(keys: Array, frame: float) -> Vector3:
	var last := keys.size() - 1
	if last < 0:
		return Vector3.ZERO
	if frame <= float(keys[0][0]):
		return Vector3(keys[0][1], keys[0][2], keys[0][3])
	if frame >= float(keys[last][0]):
		return Vector3(keys[last][1], keys[last][2], keys[last][3])
	# binary search for the keys around the frame
	var lo := 0
	var hi := last
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if float(keys[mid][0]) <= frame:
			lo = mid
		else:
			hi = mid
	var a: Array = keys[lo]
	var b: Array = keys[hi]
	var t := (frame - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1.0)
	return Vector3(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t))


func _update_traffic() -> void:
	for car in _traffic.duplicate():
		var last := float(car["route"]["frames"]) - 1.0
		car["was"] = car["now"]
		car["now"] = _route_at(car["route"], car["frame"])
		car["frame"] = float(car["frame"]) + float(car["speed"])
		if float(car["frame"]) > last:
			if int(car["end"]) == TRAFFIC_LOOPS:
				car["frame"] = 0.0
			elif int(car["end"]) == TRAFFIC_STOPS:
				car["frame"] = last
			else:
				(car["node"] as Node3D).queue_free()
				_traffic.erase(car)
				continue
		# the car is drawn and its box stands where it was at the start of the tick, its hull already where it goes
		var hull: Dictionary = car["hull"]
		hull["was"] = hull["now"]
		hull["now"] = _route_at(car["route"], car["frame"])
		(car["node"] as Node3D).global_transform = car["now"]
		for body in (car["node"] as Node3D).get_children():
			if body is StaticBody3D:
				(body as StaticBody3D).global_transform = hull["now"]
	_skater.held = _car_ahead(_skater.hold_point()) if _skater.mode == Skater.MODE_GROUND else {}


func _car_ahead(point: Vector3) -> Dictionary:
	# FUN_004A33D0: the box the point is in, as the velocity the car has there, the place behind it and how far that has moved
	for car in _traffic:
		var now: Transform3D = car["now"]
		var was: Transform3D = car["was"]
		var box: Array = car["box"]
		if box.is_empty() or now.origin.distance_squared_to(point) >= TRAFFIC_NEAR:
			continue
		var at := now.affine_inverse() * point
		if range(6).all(func(i: int) -> bool: return (_float3(box, i * 3) - at).dot(_float3(box, 18 + i * 3)) >= 0.0):
			var anchor := now * _float3(box, 36)
			return {"velocity": point - was * at, "anchor": anchor, "moved": anchor - was * _float3(box, 36)}
	return {}


static func _float3(list: Array, at: int) -> Vector3:
	return Vector3(list[at], list[at + 1], list[at + 2])


# Walking people (tools/mission.py, `FUN_8248D928` and the state handlers `FUN_8248C5D0`, `FUN_8248C6E0`,
# `FUN_8248D240`): every record of the crowds the stage's missions spawn is one person of a type and a walk variant,
# placed at its first waypoint with the angles of the record, walking to the next waypoints and around again. One
# update is one game tick, 1/30 s, like the traffic. A record of a single waypoint stands and plays its cycle where it
# is.
# `FUN_8248CA80` turns the person toward its waypoint by at most 0x71c of a turn per update (pitch and yaw; the roll
# goes back to level), veers 0x1000 of a turn aside when the skater is closer than 12 units and ahead of it, and counts
# a waypoint as reached within 10 units of it, flat. The walk covers the variant's speed along the forward vector of
# the angles. The game draws the model of the person at the position and yaw of the start of the update.
const PEOPLE_FRAME := 1.0 / Skater.TICK
const PEOPLE_TURN := 0x71c          # of a turn a person may turn toward its waypoint per update
const PEOPLE_ASIDE := 0x1000        # of a turn a person veers to walk around the skater
const PEOPLE_NEAR := 12.0           # the skater is walked around within this distance
const PEOPLE_REACH := 10.0          # a waypoint counts as reached within this distance

# The birds (types 43 and 44, variant 22, `FUN_8248d928` and the handlers of PTR_FUN_82d96b20). They stand at their
# single waypoint in state 3 and loop the 16 frame cycle; when the skater comes within 12 units (DAT_82000548) the
# reaction `FUN_8248d738` / `FUN_8248d848` puts them in state 5 and from there state 6 climbs for the 16 frames of
# the takeoff: `FUN_8248d690` adds 0.462963 (DAT_82002968) a tick to the vertical speed up to 1.851852
# (DAT_82002ad8), and the forward speed is 1.851852. The exact clip the climb and the later states use is still OPEN.
const BIRD_TYPES := [43, 44]
const BIRD_NEAR := 12.0             # DAT_82000548, the skater is reacted to within this distance
const BIRD_FLOCK := 12.0            # `FUN_8248d848` looks at the other birds within the same distance
const BIRD_DOT := 0.966             # DAT_82002b1c, and ahead of the one that took off in this cone
const BIRD_SPEED := 1.851852        # DAT_82002ad8, forward speed of the takeoff and the climb
const BIRD_CLIMB := 0.462963        # DAT_82002968, added to the vertical speed a tick
const BIRD_FRAMES := 16             # the takeoff cycle, and the frames state 6 climbs


func _load_people() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var file: Dictionary = Assets.json("people")
	_people_motions = file.get("motions", [])
	_people_speeds = file.get("speeds", [])
	for record in entry.get("people", []):
		var template: Node3D = _people_templates.get(int(record["type"]))
		var variant := int(record["variant"])
		if template == null or variant >= _people_motions.size() or variant >= _people_speeds.size():
			continue
		var way: Array = []
		for w in record["way"]:
			way.append(Vector3(w[0], w[1], w[2]))
		if way.is_empty():
			continue
		var node := Node3D.new()
		var model: Node3D = template.duplicate()
		model.visible = true
		node.add_child(model)
		add_child(node)
		# the objects of the model in the order the motion keys them: the root first, then its parts
		var bones: Array = [model]
		var scales: Array = [model.scale]
		for part in model.get_children():
			bones.append(part)
			scales.append((part as Node3D).scale)
		var motion: Dictionary = _people_motions[variant]
		var frames := int(motion.get("frames", 0))
		var ang := Vector3(float(record["pitch"]), float(record["yaw"]), float(record["roll"]))
		var at: Vector3 = way[0]
		node.transform = Transform3D(Basis(Vector3.UP, ang.y * BAMS), at)
		var kind := int(record["type"])
		var bird := kind in BIRD_TYPES
		_people.append({"node": node, "bones": bones, "scales": scales, "motion": motion, "way": way,
				"count": mini(int(record["n"]), way.size()), "wp": 1, "at": at, "ang": ang,
				"speed": float(_people_speeds[variant]), "type": kind,
				# 0 to 1 are the setup states; a single waypoint person settles into 3 (`FUN_8248c6e0`)
				"state": 3, "vy": 0.0, "flight": 0, "bird": bird,
				# `FUN_8248C5D0` starts the cycle at a random frame of it
				"frame": int(randf() * (float(frames) - 0.5)) if frames > 1 else 0})


func _update_people(delta: float) -> void:
	if _people.is_empty():
		return
	_people_clock += delta
	# a long frame does not fast forward the crowds
	var steps := mini(int(_people_clock / PEOPLE_FRAME), 6)
	_people_clock -= steps * PEOPLE_FRAME
	if steps <= 0:
		return
	_people_tick += 1
	var player := _skater.model.global_position
	for person in _people:
		# the drawn model is the person at its position and yaw (`FUN_8248D928` sets them up before the walk)
		(person["node"] as Node3D).transform = Transform3D(Basis(Vector3.UP, float(person["ang"].y) * BAMS),
				person["at"])
		for _step in range(steps):
			_step_person(person, player)
		# the pose of close people is set every update, that of distant ones at a quarter of that: it cannot be seen
		if person["at"].distance_squared_to(player) < 120.0 * 120.0 or _people_tick % 4 == 0:
			_pose_person(person)
	if Skater.trace and _people_tick % 30 == 0:
		var shown_bird := false
		for person in _people:
			if person["bird"] and not shown_bird:
				shown_bird = true
				print("trace bird state ", person["state"], " at ",
						str((person["at"] as Vector3).snapped(Vector3.ONE * 0.1)),
						" vy ", snappedf(float(person["vy"]), 0.01))
			elif not person["bird"] and int(person["count"]) > 1:
				print("trace person type ", person["type"], " wp ", person["wp"], " at ",
						str((person["at"] as Vector3).snapped(Vector3.ONE * 0.1)))
				break


func _step_person(person: Dictionary, player: Vector3) -> void:
	if person["bird"]:
		_step_bird(person, player)
		return
	var frames := int(person["motion"].get("frames", 0))
	if int(person["count"]) <= 1:
		# `FUN_8248C6E0`: a person of a single waypoint stands and keeps cycling in place
		if frames > 1:
			person["frame"] = (int(person["frame"]) + 1) % frames
		return
	var at: Vector3 = person["at"]
	var dir: Vector3 = person["way"][int(person["wp"])] - at
	var ang: Vector3 = person["ang"]
	if absf(dir.x) >= 0.1 or absf(dir.z) >= 0.1:
		# `FUN_8245ECC8`: turn pitch and yaw toward the waypoint, level the roll
		var yaw := atan2(dir.x, dir.z) / TAU * 65536.0
		var pitch := atan2(dir.y, Vector2(dir.x, dir.z).length()) / TAU * 65536.0
		ang.y = _turn(ang.y, yaw, float(PEOPLE_TURN))
		ang.x = _turn(ang.x, pitch, float(PEOPLE_TURN))
		ang.z = 0.0
	# `FUN_8248CA80`: step aside when the skater is close and ahead of the way the person walks
	var flat := Vector3(dir.x, 0.0, dir.z)
	if at.distance_to(player) < PEOPLE_NEAR:
		var away := Vector3(player.x - at.x, 0.0, player.z - at.z)
		if flat.dot(away) > 0.0:
			if flat.z * away.x - flat.x * away.z >= 0.0:
				ang.y -= float(PEOPLE_ASIDE)
			else:
				ang.y += float(PEOPLE_ASIDE)
	if flat.length_squared() <= PEOPLE_REACH * PEOPLE_REACH:
		person["wp"] = (int(person["wp"]) + 1) % int(person["count"])
	person["ang"] = ang
	# the forward vector of the angles (`FUN_8249DE88` turns the yaw 0x8000 on and pitches the base (0, 0, -1))
	at += Basis(Vector3.UP, ang.y * BAMS) * Basis(Vector3.RIGHT, -ang.x * BAMS) \
			* Vector3(0.0, 0.0, 1.0) * float(person["speed"])
	person["at"] = at
	if frames > 1:
		person["frame"] = (int(person["frame"]) + 1) % frames


func _step_bird(person: Dictionary, player: Vector3) -> void:
	# PTR_FUN_82d96b20 states 3, 5, 6 and 8: idle, takeoff, climb, settle. `FUN_8248d928` checks the reaction
	# before it runs the handler of the state, and only in the states past 1 and before 6.
	var frames := int(person["motion"].get("frames", 0))
	var state := int(person["state"])
	if state == 3 and _bird_reaction(person, player):
		person["state"] = 5
		person["frame"] = 0
		person["vy"] = 0.0
		person["flight"] = 0
		return
	if state == 3 or state == 8:
		if frames > 1:
			person["frame"] = (int(person["frame"]) + 1) % frames
		return
	if state == 5:
		# `FUN_8248d308`: the bird joins the flock table and the next tick is the climb
		person["state"] = 6
		person["frame"] = 0
		return
	if state == 6:
		# `FUN_8248d458` / `FUN_8248d690`: forward at the takeoff speed, the rise growing by 0.462963 a tick
		var ang: Vector3 = person["ang"]
		var forward := Basis(Vector3.UP, ang.y * BAMS) * Basis(Vector3.RIGHT, -ang.x * BAMS) \
				* Vector3(0.0, 0.0, 1.0)
		var at: Vector3 = person["at"] + forward * BIRD_SPEED
		person["vy"] = minf(float(person["vy"]) + BIRD_CLIMB, BIRD_SPEED)
		at.y += float(person["vy"])
		person["at"] = at
		person["flight"] = int(person["flight"]) + 1
		if frames > 1:
			person["frame"] = (int(person["frame"]) + 1) % frames
		if int(person["flight"]) >= BIRD_FRAMES:
			# the 16 frames of the takeoff are over: the walk cycle of the bird is its settled state for now
			person["state"] = 8
			person["frame"] = 0


func _bird_reaction(person: Dictionary, player: Vector3) -> bool:
	# `FUN_8248d738`: the skater within 12 units. `FUN_8248d848`: a bird of the flock within 12 units and ahead of
	# one that is already leaving. The exact use of the skater's motion vector in the first check is still OPEN.
	var at: Vector3 = person["at"]
	if at.distance_to(player) < BIRD_NEAR:
		return true
	var ang: Vector3 = person["ang"]
	var forward := Basis(Vector3.UP, ang.y * BAMS) * Vector3(0.0, 0.0, 1.0)
	for other in _people:
		if other == person or not other["bird"] or int(other["state"]) != 6:
			continue
		var to: Vector3 = other["at"] - at
		if to.length() < BIRD_FLOCK and forward.dot(to.normalized()) > BIRD_DOT:
			return true
	return false


static func _turn(angle: float, target: float, step: float) -> float:
	# `FUN_8249DD80`: the shortest way around the 16-bit turn, at most `step` per update
	var diff := wrapf(target - angle, -32768.0, 32768.0)
	if step < diff:
		return angle + step
	if diff < -step:
		return angle - step
	return target


func _pose_person(person: Dictionary) -> void:
	var bones: Array = person["bones"]
	var scales: Array = person["scales"]
	var nodes: Array = person["motion"].get("nodes", [])
	var frame := int(person["frame"])
	for k in range(mini(bones.size(), nodes.size())):
		var entry: Dictionary = nodes[k]
		var bone: Node3D = bones[k]
		# a keyed channel replaces the value of the object; the rest pose stays where the motion has no keys
		var angles = entry.get("ang")
		if angles != null and frame < angles.size():
			var a: Array = angles[frame]
			bone.basis = Basis.from_euler(Vector3(a[0], a[1], a[2]) * BAMS, EULER_ORDER_ZYX) \
					* Basis.from_scale(scales[k])
		var at = entry.get("pos")
		if at != null and frame < at.size():
			var p: Array = at[frame]
			bone.position = Vector3(p[0], p[1], p[2])
		var scale = entry.get("scl")
		if scale != null and frame < scale.size():
			var s: Array = scale[frame]
			bone.scale = Vector3(s[0], s[1], s[2])


# Spraying. Read from the x86 code (`FUN_004E4440`, the tagging state of the player; `FUN_004E4000`, one gesture of the
# tables in assets/gestures.json): the skater is put on the first standing point of the spot, faces the wall, and has to
# perform the gestures of the step with the stick; a step done moves him to the next point; after a missed gesture he tries
# the same point again, with the first gestures of the chain. A small spot is sprayed in passing. The stick angle is the game's: 0 up, 65536 a turn, growing towards the left, kept in
# the top byte; the length is a byte over 255. Not ported: the paint strokes drawn while spraying (the picture appears
# when the last step is done), the camera of the tagging.
const SMALL_TICKS := 32                # +9 a tick until 288
const SMALL_SCORE := 500
const FAST_SCORE := 50                 # the first gesture of a point thrown from a stick at rest (+0x37C)
const MISSED_TICKS := 7
const DONE_TICKS := 21                 # the points of a step are shown for 20 ticks (FUN_004E56D0), the display of the gestures goes a tick later
const STICK_DEAD := 0.1
const STICK_FLICK := 0.8


func _load_spots() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	for sd in entry.get("spots", []):
		var quad: Array = sd.get("quad", [])
		if quad.is_empty() or (_mission and _mission.leaves_out(int(sd["district"]), int(sd["number"]))):
			continue
		var holder := Node3D.new()
		add_child(holder)
		# the quad the picture is drawn on: two triangles with their texture coordinates
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		for q in quad:
			verts.append(Vector3(q[0], q[1], q[2]))
			uvs.append(Vector2(q[3], q[4]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var decal := MeshInstance3D.new()
		decal.mesh = mesh
		decal.visible = false
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(decal)
		var front: Array = sd.get("front", [0.0, 0.0, 1.0])
		var yaw := atan2(float(front[0]), float(front[2]))
		# the volume the skater tags from: a point and the outward normal of each side
		var sides: Array = sd["volume"].map(func(v: Array) -> Plane: return Plane(Vector3(v[3], v[4], v[5]), Vector3(v[0], v[1], v[2])))
		var where: Array = sd["pos"] if sd["points"].is_empty() else sd["points"][0]
		var first := Vector3(where[0], where[1], where[2])
		var icon := Sprite3D.new()
		icon.texture = Assets.texture("images/sprayy.png")
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.pixel_size = 0.12
		icon.shaded = false
		icon.position = first + Vector3.UP * 14.0
		holder.add_child(icon)
		_spots.append({"data": sd, "node": holder, "decal": decal, "icon": icon, "tagged": false, "next": 0,
				"face": yaw + PI, "sides": sides, "size": int(sd["level"]) - 1, "count": 0,
				"counts": _mission != null and _mission.counts(int(sd["district"]), int(sd["number"])),
				"first": first})


func _spot_near() -> int:
	# FUN_004A6B50: behind all six sides of a spot that is not done; where two overlap the later one is taken
	var near := -1
	for i in _spots.size():
		var sp: Dictionary = _spots[i]
		if not sp["tagged"] and int(sp["count"]) == 0 and sp["sides"].all(func(side: Plane) -> bool: return side.distance_to(_skater.global_position) <= 0.0):
			near = i
	return near


func _update_spots(_delta: float) -> void:
	for i in _spots.size():
		var sp: Dictionary = _spots[i]
		var icon: Sprite3D = sp["icon"]
		if int(sp["count"]) > 0:
			sp["count"] = int(sp["count"]) - 1
			if int(sp["count"]) == 0:
				_finish_tag(sp)
				if _skater.goals:
					_skater.goals.sprayed()
		icon.visible = not sp["tagged"]
		if not sp["tagged"]:
			icon.position = (sp["first"] as Vector3) + Vector3.UP * (14.0 + sin(Time.get_ticks_msec() * 0.004 + i) * 1.5)
	var near := _spot_near()
	if _tag_hint:
		_tag_hint.visible = near >= 0 and _tag.is_empty() and not _background and _cans_left > 0


func _angle_diff(a: float, b: float) -> int:
	# FUN_00486870: b - a taken into -32768 .. 32767
	var d := (int(b) & 0xFFFF) - (int(a) & 0xFFFF)
	if d > 0x7FFF:
		d -= 0x10000
	if d < -0x8000:
		d += 0x10000
	return d


func _tag_class() -> int:
	var characters: Array = Assets.json("gestures").get("characters", [])
	var id := _skater.character
	if id >= 0 and id < characters.size():
		return clampi(int(characters[id][2]), 0, 2)
	return 0


func _max_cans() -> int:
	var characters: Array = Assets.json("gestures").get("characters", [])
	var id := _skater.character
	if id >= 0 and id < characters.size():
		return int(characters[id][3])
	return 20


func _spray() -> void:
	# FUN_004CEFE0, asked in every state of the skater: a small spot is sprayed in passing, on a rail or in the air as well, a large one
	# only from the ground
	if _background or not _skater.pad.spray_pressed() or not _skater.mode in [Skater.MODE_GROUND, Skater.MODE_GRIND, Skater.MODE_AIR, Skater.MODE_WALL]:
		return
	var near := _spot_near()
	if near >= 0 and (_skater.mode == Skater.MODE_GROUND or (_spots[near]["data"]["points"] as Array).is_empty()):
		_start_tag(near)


func _start_tag(index: int) -> void:
	var sp: Dictionary = _spots[index]
	if Assets.json("gestures").is_empty():
		return
	# FUN_004CEFE0: with no spray can left the spot cannot be started
	if _cans_left < 1:
		_sfx(Sound.TAG_EMPTY)
		return
	if (sp["data"]["points"] as Array).is_empty():
		# a small spot is sprayed in passing: one can, and it is done SMALL_TICKS later (FUN_004E3920)
		_cans_left -= 1
		_score += SMALL_SCORE
		_sfx(Sound.TAG_SMALL)
		sp["count"] = SMALL_TICKS
		_skater.anim.spray(_skater.spray_motion(sp["first"]))
		var front: Array = sp["data"]["front"]
		_sprayed = {"at": sp["first"], "front": Vector3(front[0], front[1], front[2])}
		if _skater.goals:
			_skater.goals.spray(_skater.global_position)
		return
	var st := _skater.pad.stick()
	_tag = {"spot": index, "step": int(sp["next"]), "k": 0, "state": 0, "prev_angle": st.x, "prev_mag": st.y,
			"pause": 0, "size": _tag_class(), "chain": 0, "fast": 0}
	_skater.flat = Vector3.ZERO
	_skater.speed = 0.0
	_skater.velocity = Vector3.ZERO
	_place_at_point()


func _place_at_point() -> void:
	# FUN_004E4440 case 0: the skater stands on the point of the step, turned to the wall
	var sp: Dictionary = _spots[_tag["spot"]]
	var pts: Array = sp["data"]["points"]
	var step: int = _tag["step"]
	_skater.global_position = Vector3(pts[step][0], pts[step][1], pts[step][2])
	_skater.heading = float(sp["face"])
	_skater.rotation.y = _skater.heading
	_tag["state"] = 0
	_tag["k"] = 0
	_tag["fast"] = 0
	var start: Array = Assets.json("gestures").get("start", [128])
	_skater.motion_goal = int(start[randi() % start.size()])


func _gesture_motion(g: int) -> int:
	# FUN_004E3A30: one of the motions the mask of the gesture allows (the list of the second set is for three
	# entries of the pointer table that are not used here)
	var table: Dictionary = Assets.json("gestures")
	var mask := int((table.get("masks", []) as Array)[g])
	var bits: Array = []
	for b in 32:
		if (mask >> b) & 1:
			bits.append(b)
	if bits.is_empty():
		return Skater.MOTION_IDLE
	var list: Array = table["motions_a"]
	return int(list[mini(int(bits[randi() % bits.size()]), list.size() - 1)])


func _gesture() -> int:
	# FUN_004E4000: 0 nothing yet, 1 going on, 2 the step is done, 3 failed
	var table: Dictionary = Assets.json("gestures")
	var seq: Dictionary = table["sequences"][_tag["size"]][_tag["chain"]]
	var count: int = seq["count"]
	var gid: int = int(seq["list"][mini(int(_tag["k"]), 2)])
	var g: Array = table["gestures"][gid]
	var a: int = g[0]
	var b: int = g[1]
	var c: int = g[2]
	var e: int = g[4]
	var kind: int = g[6]
	var st := _skater.pad.stick()
	var cur: float = st.x
	var mag: float = st.y
	var prev: float = _tag["prev_angle"]
	var prev_mag: float = _tag["prev_mag"]
	var fail := false
	if kind == 1 and _angle_diff(prev, cur) < 0:
		fail = true
	elif kind == 2 and _angle_diff(prev, cur) > 0:
		fail = true
	if mag <= STICK_DEAD:
		fail = true
	if int(_tag["state"]) == 0:
		if int(_tag["k"]) == 0 and prev_mag <= STICK_DEAD and mag > STICK_DEAD and _angle_diff(a, cur) > 0 and _angle_diff(b, cur) < 0:
			_tag["fast"] = FAST_SCORE
		if kind == 0:
			if mag <= STICK_FLICK or prev_mag > STICK_FLICK:
				return 1
			if _angle_diff(a, cur) <= 0 or _angle_diff(b, cur) >= 0:
				return 1
			_skater.motion_goal = _gesture_motion(gid)
			_tag["k"] = int(_tag["k"]) + 1
			if int(_tag["k"]) < count:
				return 1
			return 2
		if _angle_diff(a, prev) <= 0 or _angle_diff(b, prev) >= 0 or mag <= STICK_DEAD:
			return 0
		if kind == 1:
			if _angle_diff(c, prev) > 0 or _angle_diff(c, cur) < 0:
				return 0
		else:
			if _angle_diff(c, prev) < 0 or _angle_diff(c, cur) > 0:
				return 0
		_skater.motion_goal = _gesture_motion(gid)
		_tag["state"] = 1
	elif int(_tag["state"]) != 1:
		return 1
	if fail:
		return 3
	if kind == 1:
		if _angle_diff(e, prev) <= 0 and _angle_diff(e, cur) >= 0:
			_tag["k"] = int(_tag["k"]) + 1
			_tag["state"] = 0
			if count <= int(_tag["k"]):
				return 2
	elif kind == 2:
		if _angle_diff(e, prev) >= 0 and _angle_diff(e, cur) <= 0:
			_tag["k"] = int(_tag["k"]) + 1
			_tag["state"] = 0
			if count <= int(_tag["k"]):
				return 2
	return 1


func _update_tag(delta: float) -> void:
	var sp: Dictionary = _spots[_tag["spot"]]
	_skater.velocity = Vector3.ZERO
	_skater.flat = Vector3.ZERO
	_skater.speed = 0.0
	if _skater.pad.spray_pressed():
		_tag = {}
		return
	if _skater.pad.jump_pressed():
		_tag = {}
		_skater.start_jump()
		return
	if _skater.anim.ended:
		# FUN_004E3B80: a motion that has ended gives way to one of waiting
		var idle: Array = Assets.json("gestures")["idle"]
		_skater.motion_goal = int(idle[randi() % idle.size()])
	if int(_tag["pause"]) > 0:
		# the state after a gesture: the skater stands until the display of the gestures is gone, then goes on at the next point, or at
		# the same one after a miss (FUN_004E3BE0 plays pose 0x85 / 0x84)
		_tag["pause"] = int(_tag["pause"]) - 1
		if int(_tag["pause"]) == 0:
			_next_step(sp)
		return
	var result := _gesture()
	if result == 2 or result == 3:
		_cans_left = maxi(_cans_left - 1, 0)       # FUN_004E3C40 and FUN_004E3BE0 take one can
	if result == 2:
		# FUN_004E3C40: the next point; after the last one the spot is done. FUN_004E5EB0 counts the points of the gestures
		var table: Dictionary = Assets.json("gestures")
		var seq: Dictionary = table["sequences"][_tag["size"]][_tag["chain"]]
		for i in int(seq["count"]):
			_score += int(table["gestures"][int(seq["list"][i])][5])
		_score += int(_tag["fast"])
		sp["next"] = int(_tag["step"]) + 1
		_sfx(Sound.TAG_DONE if int(sp["next"]) >= (sp["data"]["points"] as Array).size() else Sound.TAG_STEPS[mini(int(_tag["chain"]), Sound.TAG_STEPS.size() - 1)])
		_tag["pause"] = DONE_TICKS
		_tag["chain"] = int(_tag["chain"]) + 1
		_tag["step"] = int(sp["next"])
	elif result == 3:
		_sfx(Sound.TAG_MISSED)
		_tag["pause"] = MISSED_TICKS
		_tag["chain"] = 0
		_skater.motion_goal = 133
	if not _tag.is_empty():
		var st := _skater.pad.stick()
		_tag["prev_angle"] = st.x
		_tag["prev_mag"] = st.y


func _next_step(sp: Dictionary) -> void:
	# FUN_004E4440 case 0: the spot is done, there is no can for the next point, or the skater goes to it
	if int(sp["next"]) >= (sp["data"]["points"] as Array).size():
		_finish_tag(sp)
		if _skater.goals:
			_skater.goals.done(Goals.TAG, _skater.global_position)
		_tag = {}
	elif _cans_left < 1:
		_sfx(Sound.TAG_EMPTY)
		_tag = {}
	else:
		_place_at_point()


func _finish_tag(sp: Dictionary) -> void:
	sp["tagged"] = true
	var texture := Graffiti.picture(sp["size"])
	if texture:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.3
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		(sp["decal"] as MeshInstance3D).material_override = material
		(sp["decal"] as MeshInstance3D).visible = true


const BAMS := TAU / 65536.0


func _load_props() -> void:
	_props = StageProps.new()
	add_child(_props)
	_skater.probe.world = _skater.get_world_3d()
	_skater.probe.body = _skater.get_rid()
	_props.setup(str(data.get("stage_id", "1")), _prop_templates,
			int(Assets.json("stages").get(str(data.get("stage_id", "1")), {}).get("block", -1)))
	_props.ground = _skater.probe.touching
	_props.sound = _group_sound
	var skaters: Array = Assets.json("skaters").get("skaters", [])
	var id := _skater.character
	_hull = skaters[id].get("hull", []) if id >= 0 and id < skaters.size() else []


func _update_props() -> void:
	if _skater.model:
		var known := _props.hits
		_props.tick(_skater.anim.balls(_hull), _skater.global_position, _skater.flat.normalized(), _skater.speed / Skater.TICK)
		if Skater.trace and _props.hits != known:
			print("prop hit ", _props.hits, " block ", _props.block, " speed ", snappedf(_skater.speed / Skater.TICK, 0.01))


func _group_sound(group: int, number: int) -> void:
	# the groups of FUN_00416290: 4 the common bank, 0x10 the bank of the stage, 0x11 the second bank of the character
	var listing: Dictionary = Assets.json("audio/sfx")
	var id := clampi(_skater.character, 0, listing["characters"].size() - 1)
	var member: int = {4: listing["common"], 0x10: listing["stages"].get(str(data.get("stage_id", "1")), -1),
			0x11: listing["characters"][id]["effects"], VOICE_GROUP: listing["characters"][id]["voice"]}.get(group, -1)
	_sfx(Sound.of_bank(member, number))


func _update_cans(delta: float) -> void:
	# a can is taken by touching it; a small one grows back in a minute, a large one does not come back
	var at := _skater.global_position + Vector3.UP * BODY_TALL * 0.5
	for can in _cans:
		var node: Node3D = can["node"]
		var wait: float = can["wait"]
		if wait < 0.0:
			continue
		if wait > 0.0:
			wait = maxf(wait - delta, 0.0)
			can["wait"] = wait
			if wait == 0.0:
				node.visible = true
				can["grow"] = 0.1
				node.scale = Vector3.ONE * 0.1
			continue
		var grow: float = can["grow"]
		if grow < 1.0:
			grow = minf(grow + delta * 6.0, 1.0)
			can["grow"] = grow
			node.scale = Vector3.ONE * grow
		if at.distance_to(can["pos"]) < float(can["radius"]) + BODY_RADIUS:
			if can["item"]:
				_item_count += 1
			else:
				_can_count += 1
				# the pickup types 0x14 and 0x15 of the player code add 1 and 5 cans; taken to be the small and
				# the large can in that order
				_cans_left = mini(_cans_left + (1 if can["kind"] == 0 else 5), _max_cans())
			_can_label.text = "CANS %d   ITEMS %d" % [_can_count, _item_count]
			_can_label.visible = Screen.debug
			node.visible = false
			can["wait"] = CAN_RESPAWN if can["kind"] == 0 else -1.0


func _nearest_floor(at: Vector3, radius: float) -> Dictionary:
	# the closest flat surface below `at` (looking down to 450 units under it), searched in rings round it
	var best := {}
	var best_distance := INF
	var ring := 0.0
	while ring <= radius and best.is_empty():
		var count := maxi(1, int(ring / 25.0) * 2)
		for k in count:
			var angle := TAU * float(k) / float(count)
			var x := at.x + cos(angle) * ring
			var z := at.z + sin(angle) * ring
			var hit := _cast(Vector3(x, at.y + 80.0, z), Vector3(x, at.y - 450.0, z), _ground_mask())
			if hit.is_empty() or hit["normal"].y < 0.9:
				continue
			var distance := ring + absf(hit["position"].y - at.y) * 0.1
			if distance < best_distance:
				best_distance = distance
				best = hit
		ring += 25.0
	return best


func _physics_process(delta: float) -> void:
	if not _started:
		return
	_ticks += 1
	for entry in _scripted:
		if entry["tick"] == _ticks:
			Input.action_press(entry["action"])
		elif entry["release"] == _ticks:
			Input.action_release(entry["action"])
	if not _demo.is_empty():
		_demo_step()
	if _mission and _skater.ending == 0:
		_update_mission()
	elif _mission == null:
		_clock_left = maxf(_clock_left - delta, 0.0)
	if _end_view:
		_end_view.tick()
	else:
		_hud_view.ticks_left = roundi(_clock_left * Skater.TICK)
		_hud_view.cans = _cans_left
		_hud_view.score = _score
		_hud_view.health = _health
	_hud_view.tick()
	if _skater.ending != 0 and _skater.mode != Skater.MODE_END and ((_tag.is_empty() and _skater.mode == Skater.MODE_GROUND) or (_skater.ending < 0 and not _tag.is_empty())):
		_begin_end()
	_update_cans(delta)
	_update_props()
	_update_spots(delta)
	_update_people(delta)
	if not _tag.is_empty():
		_update_tag(delta)
		_update_traffic()
		_skater.animate()
		_skater.show_orientation()
		_update_camera(delta)
		return
	_skater.tick(_camera_yaw)
	_update_traffic()
	_spray()
	_skater.waiting = _skater.waiting and not _path.is_empty()
	if _skater.global_position.y < _skater.bounds.position.y - 200.0:
		_skater.global_position = _start
		_skater.reset_motion()
	_skater.animate()
	_skater.show_orientation()
	if _skater.pad.spray_pressed() and _path.is_empty():
		_snap_camera()
	_update_camera(delta)
	if Skater.trace and (_trace_ticks or Engine.get_physics_frames() % 15 == 0):
		print("trace ", _skater.global_position, " mode ", _skater.mode, " speed ", snappedf(_skater.speed / Skater.TICK, 0.001),
				" vy ", snappedf(_skater.vy, 0.001), " slope ", _skater.slope, " heading ", snappedf(rad_to_deg(_skater.heading), 1.0),
				" camera ", snappedf(rad_to_deg(_camera_yaw), 1.0), " stick ", _skater.stick_angle, " target ", _skater.stick_target,
				" motion ", _skater.anim.motion, " clip ", _skater.anim.slot, " frame ", snappedf(_skater.anim.frame, 0.1), " lean ", snappedf(_skater.lean, 0.01), " wall ", _skater.wall_ahead,
				" blocked by ", _skater.blocker)
	if _hud.visible:
		_hud.text = "%s   speed %.2f   motion %d   cans %d   at %s\n blocked by: %s\n sound test (, . /): %s\n arrows/WASD move   Shift boost   Space jump   Q E R F camera   Esc back   [ ] step through motions" % [
				str(data.get("name", "")), _skater.speed / Skater.TICK, _skater.anim.motion, _can_count, str(_skater.global_position.snapped(Vector3.ONE)), _skater.blocker,
				_effect_labels[_effect_index] if _effect_index >= 0 else "-"]


func _reset_camera() -> void:
	_skater.ground_y = _skater.global_position.y
	_snap_camera()
	_update_camera(1.0 / Skater.TICK)


func _snap_camera() -> void:
	# FUN_004D01F0: the camera put 30 behind the skater and 18 up, looking at the point 14 above it. The spray button asks for it
	# at any time (FUN_004CE390, +0x84)
	var p := _skater.global_position
	var ahead := Vector3(sin(_skater.heading), 0.0, cos(_skater.heading))
	_cam_eye = p - ahead * CAM_NEAR + Vector3.UP * CAM_HEIGHT
	_cam_look = p + Vector3.UP * CAM_LOOK
	_cam_eye_shown = _cam_eye
	_cam_look_shown = _cam_look
	_camera_yaw = _skater.heading


func _camera_mode() -> int:
	# +0x80 of the player code picks the camera: 0 the leash, 4 on a rail (3 on a wall, 5 and 6 after the launches)
	match _skater.mode:
		Skater.MODE_GRIND:
			return 4
		Skater.MODE_WALL:
			return 3
	if _skater.launch_camera > 0:
		return _skater.launch_camera
	return 0


func _orbit_camera(mode: int) -> int:
	# FUN_004D02F0, FUN_004D05C0, FUN_004D0850 and FUN_004D0B00: the camera of a skater on a rail or a wall, or in the air after
	# a launch. A point is worked out on the player's frame (30 behind and 20 or 25 up on a wall or the way the skater is
	# going, 10 and 30 about the ground under the skater after a quarter pipe), the eye goes round the point looked at
	# by 60 of 65536 a tick towards the angle it is at, its distance changes by 0.463 and its height by 1.85. Returns what
	# the picture is turned to (a wall turns it a quarter)
	var p := _skater.global_position
	var up := 25.0
	var back := 25.0
	var around := _skater.heading
	var look := p + _skater.tilt * Vector3(0.0, CAM_LOOK, 0.0)
	var wanted: Vector3
	var roll_to := 0
	match mode:
		3:
			up = 20.0
			wanted = p + _skater.tilt * (-Vector3(sin(around), 0.0, cos(around)) * back + Vector3.UP * up)
			roll_to = 0x4000 if _skater.wall_side else -0x4000
		5:
			up = 10.0
			back = 30.0
			look = p + Vector3.UP * CAM_CHEST
			var base := Vector3(p.x, _skater.ground_y, p.z)
			wanted = base + (-Vector3(sin(Skater.bams_rad(_skater.cam_angle)), 0.0, cos(Skater.bams_rad(_skater.cam_angle))) * back + Vector3.UP * up)
		_:
			wanted = p + _skater.tilt * (-Vector3(sin(around), 0.0, cos(around)) * back + Vector3.UP * up)
	var here := Vector2(_cam_eye.x - look.x, _cam_eye.z - look.z)
	var there := Vector2(wanted.x - look.x, wanted.z - look.z)
	var angle := Skater.rotate_bams(Skater.angle_bams(atan2(here.x, here.y)), Skater.angle_bams(atan2(there.x, there.y)), 60)
	var radius := move_toward(here.length(), there.length(), 0.462963)
	_cam_look = look
	_cam_eye.x = look.x + sin(Skater.bams_rad(angle)) * radius
	_cam_eye.z = look.z + cos(Skater.bams_rad(angle)) * radius
	_cam_eye.y = move_toward(_cam_eye.y, wanted.y, 1.85185)
	_camera_yaw = atan2(-(_cam_eye.x - look.x), -(_cam_eye.z - look.z))
	return roll_to


func _turn_view(angle: float) -> void:
	# the port's own: the eye is swung round the skater by the look keys
	var p := _skater.global_position
	var arm := Vector3(_cam_eye.x - p.x, 0.0, _cam_eye.z - p.z).rotated(Vector3.UP, angle)
	_cam_eye.x = p.x + arm.x
	_cam_eye.z = p.z + arm.z


func _update_camera(delta: float) -> void:
	# FUN_004D1680 and FUN_004CFDF0 (the camera of free skating): one tick. The picture is the eye and the point looked
	# at, each a third of the way a tick to where the camera wants them. The camera wants the eye on the line it already
	# has to the skater, not nearer than 30 nor further than 43, 18 above the ground the skater last stood on (it does not
	# follow a jump up), and the point looked at 43 along that line from it, 14 above the ground, or at the skater when
	# that is higher
	if not _path.is_empty():
		_path_camera()
		return
	if _close_up != 0.0:
		# a test view: a fixed distance from the middle of the figure, three quarters in front of a skater that
		# spawned at yaw 180. The distance is the number of --closeup= (the model is BODY_TALL units high)
		var at := _skater.global_position
		var focus := at + Vector3(0.0, BODY_TALL * 0.55, 0.0)
		_camera.position = focus + Vector3(0.55, 0.35, -0.84).normalized() * _close_up
		_camera.look_at(focus)
		for sky in _sky:
			sky.global_position = _camera.global_position
		return
	var p := _skater.global_position
	var look := Input.get_vector("look_left", "look_right", "look_down", "look_up")
	if absf(look.x) > 0.01:
		_turn_view(-look.x * 2.2 * delta)
	_cam_look_shown += (_cam_look - _cam_look_shown) * CAM_SMOOTH
	_cam_eye_shown += (_cam_eye - _cam_eye_shown) * CAM_SMOOTH
	var chest := p + Vector3.UP * CAM_CHEST
	var blocked := _cast(chest, _cam_eye, WorldProbe.RAY_CAMERA if _typed else 0xFFFFFFFF)
	if not blocked.is_empty():
		# FUN_004CF910 and FUN_004D0DF0: something between the skater and the camera, which stands in front of it
		_cam_eye_shown = (blocked["position"] as Vector3) + (blocked["normal"] as Vector3) * CAM_CLEAR
		_cam_look_shown = chest
	var mode := _camera_mode()
	var roll_to := 0
	if mode == 0:
		var base := minf(_skater.ground_y, p.y)
		var flat := Vector2(_cam_eye.x - p.x, _cam_eye.z - p.z)
		var length := flat.length()
		var dir := flat / length if length > 0.001 else Vector2(-sin(_camera_yaw), -cos(_camera_yaw))
		var dist := clampf(length, CAM_NEAR, CAM_FAR)
		var lean := _skater.normal.y if _skater.mode != Skater.MODE_AIR else 1.0
		_cam_eye.x = p.x + dir.x * dist
		_cam_eye.z = p.z + dir.y * dist
		_cam_eye.y = base + CAM_HEIGHT * lean + _cam_lift
		_cam_look.x = p.x + dir.x * (dist - CAM_FAR)
		_cam_look.z = p.z + dir.y * (dist - CAM_FAR)
		_cam_look.y = base + maxf(CAM_LOOK, p.y - _skater.ground_y) * lean
		_camera_yaw = atan2(-dir.x, -dir.y)
	else:
		roll_to = _orbit_camera(mode)
	_cam_roll = Skater.rotate_bams(_cam_roll, roll_to, 0xB6)
	_camera.position = _cam_eye_shown
	var view := _cam_look_shown - _cam_eye_shown
	if view.length() > 0.001:
		_camera.look_at(_cam_look_shown)
		if _cam_roll != 0:
			_camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), Skater.bams_rad(_cam_roll))
	_camera.fov = CAM_FOV
	if not _sprayed.is_empty():
		_spray_camera()
	for sky in _sky:
		sky.global_position = _camera.global_position


func _spray_camera() -> void:
	# the end of FUN_004D1680: while the motion of a small spot plays the picture is taken from 30 out of the wall, at the middle between
	# the spot and the chest. Not in a lesson that is shown (FUN_004CC230)
	if not _skater.anim.spraying():
		_sprayed = {}
	elif not _skater.pad is Recording:
		var chest := _skater.global_position + Vector3.UP * CAM_CHEST
		_camera.position = chest + _sprayed["front"] * SPRAY_OUT
		var look: Vector3 = (chest + _sprayed["at"]) * 0.5
		var upright := absf((look - _camera.position).normalized().y) < 0.999
		_camera.look_at(look, Vector3.UP if upright else Vector3(sin(_skater.heading), 0.0, cos(_skater.heading)))
		_camera.fov = SPRAY_FOV


func _path_camera() -> void:
	# FUN_004D2510: the keys are in the space the figure of the skater is drawn in; the motion of the beginning hands over
	# to the camera of the skating, the others stay in their last frame
	var here := Transform3D(Basis(Vector3.UP, _skater.heading), _skater.global_position)
	var eye := here * _path_vector("position")
	var at := here * _path_vector("target")
	_camera.position = eye
	if eye.distance_to(at) > 0.001:
		_camera.look_at(at)
	_camera.rotate_object_local(Vector3.BACK, -_path_vector("roll").x)
	_camera.fov = Assets.vertical_fov(_path_vector("fov").x)
	for sky in _sky:
		sky.global_position = _camera.global_position
	_cam_eye = eye
	_cam_eye_shown = eye
	_cam_look = _skater.global_position + Vector3.UP * CAM_LOOK
	_cam_look_shown = _cam_look
	_path_frame += 1
	if _path_frame >= int(_path["frames"]):
		_path_frame = int(_path["frames"]) - 1
		if _skater.mode != Skater.MODE_END:
			_path = {}


func _path_vector(channel: String) -> Vector3:
	var keys: Array = _path[channel]
	var n := 0
	while n + 1 < keys.size() and float(keys[n + 1][0]) <= _path_frame:
		n += 1
	var value := func(key: Array) -> Vector3: return Vector3(key[1], key[2], key[3]) if key.size() > 2 else Vector3(key[1], 0.0, 0.0)
	if n + 1 >= keys.size() or float(keys[n][0]) >= _path_frame:
		return value.call(keys[n])
	return value.call(keys[n]).lerp(value.call(keys[n + 1]), (_path_frame - float(keys[n][0])) / (float(keys[n + 1][0]) - float(keys[n][0])))


func debug_changed() -> void:
	if _hud:
		_hud.visible = Screen.debug
	for n in _zone_nodes:
		n.visible = Screen.debug
	for v in _collision_views:
		v.visible = Screen.debug
	if _points_view:
		_points_view.visible = Screen.debug
	if not Screen.debug:
		_skater.debug_motion = -1
		_skater.debug_clip = -1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("jump") and not event.is_echo():
		_skater.pad.latch = true
	if not _demo.is_empty() and (event.is_action_pressed("back") or event.is_action_pressed("confirm")
			or (event is InputEventKey and event.pressed and not event.echo and event.keycode != KEY_F1)):
		_leave_demo()
	elif event.is_action_pressed("back"):
		finished.emit("garage", {"character": data.get("character", 0)})
	elif event is InputEventKey and event.pressed and not event.echo and Screen.debug:
		if event.keycode == KEY_BRACKETRIGHT:
			if _skater.debug_clip >= 0:
				_skater.debug_clip += 1
			else:
				_skater.debug_motion = maxi(_skater.debug_motion, -1) + 1
		elif event.keycode == KEY_BRACKETLEFT:
			if _skater.debug_clip >= 0:
				_skater.debug_clip = maxi(_skater.debug_clip - 1, 0)
			else:
				_skater.debug_motion = maxi(_skater.debug_motion - 1, -1)
		elif (event.keycode == KEY_PERIOD or event.keycode == KEY_COMMA) and not _effects.is_empty():
			var step := 1 if event.keycode == KEY_PERIOD else -1
			_effect_index = (_effect_index + step + _effects.size()) % _effects.size()
			_sfx(_effects[_effect_index])
		elif event.keycode == KEY_SLASH and _effect_index >= 0:
			_sfx(_effects[_effect_index])
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_turn_view(-event.relative.x * 0.005)
