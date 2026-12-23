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
const CAN_RESPAWN := 120.0                # seconds until a can is back (3600 updates)
const CAN_GROWS := 3.0                    # and how fast it grows then (0.1 an update)
const HEALS := [20, 50]                   # what the small and the large health item give, of a hundred
const THROWN := [["can0", "spin0", 5.0], ["can1", "spin1", 7.5], ["item_b0", "spin2", 5.0], ["item_b1", "spin3", 7.5]]     # what can be thrown down (FUN_0043A580)
const CAN_VIEW := 900.0
const BODY_HEIGHT := 10.0
const BODY_RADIUS := 2.2
const BODY_TALL := 14.0
const STEP := 2.2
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
var _chase: ChaseCamera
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
var _spots: Spots
var _tagger: Tagger
var _rivals_go := false
var _police := Police.new()
var _pits: Pits
var _black := ColorRect.new()          # over the picture while a pit has the skater
var _rivals := {}                  # slot -> the skater there that is not the player's
var _props: StageProps              # what stands in the streets and answers to the skater
var _prop_templates := {}         # prop type -> the node tree of the stage file
var _hull: Array = []              # the spheres on the bones of the skater (assets/skaters.json)
var _clock_left := TIME_LIMIT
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
	_chase = ChaseCamera.new(_skater, _cast.bind(WorldProbe.RAY_CAMERA if _typed else 0xFFFFFFFF))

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
	_black.color = Color(0.0, 0.0, 0.0, 0.0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	layer.add_child(_hud_view)
	if _background:
		layer.visible = false
		set_process_unhandled_input(false)
	_load_demo()
	_load_mission()
	_load_cars()
	_load_cans()
	_load_points()
	_spots = Spots.new(Assets.json("stages").get(str(data.get("stage_id", "1")), {}).get("spots", []), _mission)
	add_child(_spots)
	_police.spots = _spots
	_police.dropped.connect(_drop_item)
	_tagger = Tagger.new(_skater, _spots)
	_tagger.heard.connect(_sfx)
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
		if mask in [4, 0x10]:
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
	query.hit_back_faces = not _typed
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
	Graffiti.rivals = int(_mission.rules["load"]) if int(_mission.rules["load"]) > 0 else Graffiti.rivals
	_demo = Mission.shown(part)
	if not _demo.is_empty():
		_skater.pad = Recording.new(_demo["records"])
	elif int(_mission.rules["type"]) == Mission.LESSON:
		_skater.goals = Goals.new(_placed()["goals"])
	add_child(_police)
	_police.stage = str(data.get("stage_id", "1"))
	_police.setup(_placed(), _skater, _camera, Assets.json("skaters")["skaters"][int(data.get("character", 0))])
	_skater.hurt.connect(_hurt)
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


func _mission_event(kind: int, values: Array, number: int) -> void:
	if kind == Mission.MESSAGE and int(values[2]) == Mission.ENGLISH:
		_hud_view.say(int(values[0]), values[1])
	elif kind == Mission.TRAFFIC:
		_drive(values)
	elif kind == Mission.RIVAL:
		_bring_rival(int(values[0]), int(values[1]))
	elif kind == Mission.RIVALS_GO:
		_rivals_go = true
	elif kind in [Mission.GROUP, Mission.GROUP_ITEM]:
		var marks: Array = _placed().get("marks", []) if kind == Mission.GROUP_ITEM else []
		_police.bring(number, _placed()["groups"][int(values[0])], marks[int(values[1])] if int(values[1]) < marks.size() else {})
	elif kind == Mission.FORCE:
		_police.force(int(values[0]))
	elif kind == Mission.DISMISS:
		_police.dismiss(int(values[0]))
	elif kind == Mission.REMOVE:
		_police.remove(int(values[0]))
	elif kind == Mission.DISMISS_ALL:
		_police.dismiss_all()
	elif kind == Mission.LEAPS:
		var leaps: Array = _placed().get("leaps", [])
		_police.leaps = leaps[int(values[0])] if int(values[0]) < leaps.size() else []
	if Skater.trace:
		print("mission event ", kind, " ", values)


func _bring_rival(slot: int, recording: int) -> void:
	# FUN_00439E20
	var parts: Array = _placed()["recordings"][recording]
	if parts.is_empty() or slot in _rivals and _rivals[slot].result != Rival.GONE:
		return
	var rival := Rival.new()
	add_child(rival)
	rival.setup(parts, int(_mission.rules["type"]), _spots, _skater, _cast.bind(WorldProbe.RAY_CAMERA if _typed else 0xFFFFFFFF))
	rival.won.connect(_mission.finish.bind(false))
	_rivals[slot] = rival
	_tagger.rivals = _rivals.values()


func _update_rivals() -> void:
	for slot in _rivals.keys():
		var rival: Rival = _rivals[slot]
		rival.tick(_skater.global_position, _rivals_go)
		if rival.result == Rival.GONE:
			_rivals.erase(slot)
			_tagger.rivals = _rivals.values()
			rival.queue_free()


func _hurt(amount: int) -> void:
	# FUN_004DC5A0: flag 2 of the mission spares the health
	if int(_mission.rules["flags"]) & 2 == 0:
		_health = maxi(_health - amount, 0)
	if _health == 0:
		_mission.finish(false)


func _mission_ended(won: bool) -> void:
	_skater.ending = 1 if won else -1
	_late = _mission.ticks_left == 0
	print("mission ", "won" if won else "lost", " score ", _tagger.score)


func _begin_end() -> void:
	# FUN_004D36A0: a won mission ends in the pose of the skater at a place of the district; FUN_004E3790: a lost one where the
	# skater stands. Each has the camera motion of the character
	_tagger.tag = {}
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
		_end_view.win(_mission.rules, character, _tagger.score, _souls, str(skaters[joined]["label"]) if joined > 0 else "")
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
	for sp in _spots.list:
		if sp["tagged"] and sp["counts"]:
			tags[int(sp["data"]["district"])] += 1
	_mission.score = _tagger.score
	_mission.tick(_skater.global_position, tags, _rivals.values().filter(func(r: Rival) -> bool: return r.result == Rival.TAGGED).size(), func(district: int, number: int) -> bool:
		return not _tagger.tag.is_empty() and int(_spots.list[_tagger.tag["spot"]]["data"]["district"]) == district and int(_spots.list[_tagger.tag["spot"]]["data"]["number"]) == number, _police.came_to)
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
	# the pickups of the stage: [record, node, animation, radius, number of its kind]
	var groups: Array = []
	var placed := _placed()
	if not placed.is_empty():
		entry = {"cans": _joined(placed["cans"]), "items_b": _joined(placed["items"]), "items_c": _joined(placed["pieces"])}
	var soul_places := {}
	for record in entry.get("items_c", []):
		soul_places[Vector3(record[0], record[1], record[2]).snapped(Vector3.ONE * 2.0)] = true
	for record in entry.get("cans", []):
		if soul_places.has(Vector3(record[0], record[1], record[2]).snapped(Vector3.ONE * 2.0)):
			continue
		var small: bool = int(record[3]) == 0
		groups.append([record, "can0" if small else "can1", "spin0" if small else "spin1", 5.0 if small else 7.5, 0 if small else 1])
	for record in entry.get("items_b", []):
		var number := 2 if int(record[3]) == 0 else 3
		groups.append([record] + THROWN[number] + [number])
	for record in entry.get("items_c", []):
		groups.append([record, "item_c", "spin4", 5.0, 4])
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
		_cans.append({"node": node, "pos": node.position, "radius": g[3], "kind": g[4], "wait": 0.0, "grow": 1.0})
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


const BAMS := TAU / 65536.0


func _load_props() -> void:
	_props = StageProps.new()
	add_child(_props)
	_skater.probe.world = _skater.get_world_3d()
	_skater.probe.body = _skater.get_rid()
	_props.setup(str(data.get("stage_id", "1")), _prop_templates,
			int(Assets.json("stages").get(str(data.get("stage_id", "1")), {}).get("block", -1)))
	_props.ground = _skater.probe.touching
	_pits = Pits.new(str(data.get("stage_id", "1")))
	_skater.sank.connect(func(back: Dictionary) -> void: _place(Vector3(back["place"][0], back["place"][1], back["place"][2]), Skater.facing(int(back["turn"]))))
	_skater.doorways = Doorways.new(str(data.get("stage_id", "1")))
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
	# a can is taken by touching it and grows back in two minutes (FUN_00426E40); the rest, and what was thrown down, does not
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
			grow = minf(grow + delta * CAN_GROWS, 1.0)
			can["grow"] = grow
			node.scale = Vector3.ONE * grow
		if at.distance_to(can["pos"]) < float(can["radius"]) + BODY_RADIUS:
			if can["kind"] == 4:
				_item_count += 1
			elif can["kind"] >= 2:
				# FUN_004D6280
				_health = mini(_health + _hud_view.health_full * HEALS[can["kind"] - 2] / 100, _hud_view.health_full)
			else:
				_can_count += 1
				_tagger.cans = mini(_tagger.cans + (1 if can["kind"] == 0 else 5), _tagger.max_cans())
			_can_label.text = "CANS %d   ITEMS %d" % [_can_count, _item_count]
			_can_label.visible = Screen.debug
			node.visible = false
			can["wait"] = CAN_RESPAWN if can["kind"] < 2 and not can.has("thrown") else -1.0


## Something somebody threw down: a can or a health item, which is taken once (FUN_0043A580).
func _drop_item(at: Vector3, number: int) -> void:
	var node := Assets.model("models/items.glb")
	for child in node.get_children():
		if child is MeshInstance3D and child.name != THROWN[number][0]:
			node.remove_child(child)
			child.free()
	node.position = at
	node.scale = Vector3.ONE * (0.1 if number < 2 else 1.0)
	add_child(node)
	Assets.play_in(node, THROWN[number][1])
	_cans.append({"node": node, "pos": at, "radius": THROWN[number][2], "kind": number, "thrown": true, "wait": 0.0, "grow": 0.1 if number < 2 else 1.0})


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
		_hud_view.cans = _tagger.cans
		_hud_view.score = _tagger.score
		_hud_view.health = _health
	_hud_view.tick()
	if _skater.ending != 0 and _skater.mode != Skater.MODE_END and ((_tagger.tag.is_empty() and _skater.mode == Skater.MODE_GROUND) or (_skater.ending < 0 and not _tagger.tag.is_empty())):
		_begin_end()
	_update_cans(delta)
	_update_props()
	_spots.busy = int(_tagger.tag.get("spot", -1))
	_spots.tick()
	_update_rivals()
	if _mission:
		_police.tick(_props.district())
	_update_people(delta)
	if not _tagger.tag.is_empty():
		_tagger.tick()
		_update_traffic()
		_skater.animate()
		_skater.show_orientation()
		_update_camera(delta)
		return
	_skater.tick(_chase.yaw)
	_skater.pit = _pits.at(_skater.global_position, _props.district()) if _skater.mode != Skater.MODE_PIT else _skater.pit
	_black.color.a = move_toward(_black.color.a, 1.0 if _skater.mode == Skater.MODE_PIT and not _skater.pit.is_empty() else 0.0, 1.0 / Skater.PIT_TICKS)
	_update_traffic()
	if not _background:
		_tagger.spray()
	_skater.waiting = _skater.waiting and not _path.is_empty()
	if _skater.global_position.y < _skater.bounds.position.y - 200.0:
		_skater.global_position = _start
		_skater.reset_motion()
	_skater.animate()
	_skater.show_orientation()
	if _skater.pad.spray_pressed() and _path.is_empty():
		_chase.snap()
	_update_camera(delta)
	if Skater.trace and (_trace_ticks or Engine.get_physics_frames() % 15 == 0):
		print("trace ", _skater.global_position, " mode ", _skater.mode, " speed ", snappedf(_skater.speed / Skater.TICK, 0.001),
				" vy ", snappedf(_skater.vy, 0.001), " slope ", _skater.slope, " heading ", snappedf(rad_to_deg(_skater.heading), 1.0),
				" camera ", snappedf(rad_to_deg(_chase.yaw), 1.0), " stick ", _skater.stick_angle, " target ", _skater.stick_target,
				" motion ", _skater.anim.motion, " clip ", _skater.anim.slot, " frame ", snappedf(_skater.anim.frame, 0.1), " lean ", snappedf(_skater.lean, 0.01), " wall ", _skater.wall_ahead,
				" blocked by ", _skater.blocker)
	if _hud.visible:
		_hud.text = "%s   speed %.2f   motion %d   cans %d   at %s\n blocked by: %s\n sound test (, . /): %s\n arrows/WASD move   Shift boost   Space jump   Q E R F camera   Esc back   [ ] step through motions" % [
				str(data.get("name", "")), _skater.speed / Skater.TICK, _skater.anim.motion, _can_count, str(_skater.global_position.snapped(Vector3.ONE)), _skater.blocker,
				_effect_labels[_effect_index] if _effect_index >= 0 else "-"]


func _reset_camera() -> void:
	_skater.ground_y = _skater.global_position.y
	_chase.snap()
	_update_camera(1.0 / Skater.TICK)


func _update_camera(delta: float) -> void:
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
	var swing := Input.get_vector("look_left", "look_right", "look_down", "look_up").x
	_chase.tick(-swing * 2.2 * delta if absf(swing) > 0.01 else 0.0)
	_camera.position = _chase.eye_shown
	if _chase.look_shown.distance_to(_chase.eye_shown) > 0.001:
		_camera.look_at(_chase.look_shown)
		if _chase.roll != 0:
			_camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), Skater.bams_rad(_chase.roll))
	_camera.fov = CAM_FOV
	if not _tagger.sprayed.is_empty():
		_spray_camera()
	for sky in _sky:
		sky.global_position = _camera.global_position


func _spray_camera() -> void:
	# the end of FUN_004D1680: while the motion of a small spot plays the picture is taken from 30 out of the wall, at the middle between
	# the spot and the chest. Not in a lesson that is shown (FUN_004CC230)
	if not _skater.anim.spraying():
		_tagger.sprayed = {}
	elif not _skater.pad is Recording:
		var chest := _skater.global_position + _skater.basis.y * ChaseCamera.CHEST
		_camera.position = chest + _tagger.sprayed["front"] * SPRAY_OUT
		var look: Vector3 = (chest + _tagger.sprayed["at"]) * 0.5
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
	_chase.hand_over(eye)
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
		_chase.turn(-event.relative.x * 0.005)
