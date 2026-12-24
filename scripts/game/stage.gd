extends Screen
# A stage with the chosen character skating in it.
#
# Ground and walls are the stage's own triangles, seen from both sides (without the cut-out leaves of trees). The
# collision of the fine meshes is not decoded: the volume chunks of the stage data are the shadows of the buildings, not walls
# (F1 shows them). The skater itself is in Skater.

# the two playlists of each stage in free play, one of them at random (FUN_00413EC0)
const MUSIC := {"1": [5, 6], "2": [13, 14], "3": [21, 22], "5": [120, 121], "6": [122, 123]}
const TIME_LIMIT := 60.0             # the countdown of the HUD without a mission
const STICK_REST := 8689.0 / 256.0      # the right stick counts from there on
const SCENELESS := [1, 2, 8]            # the types of mission no scene follows
const RACE_TYPE := 8
const PAIR_SCENE := 0x1C                # Combo and Cube come one after the other, and the second part is skated with Combo (FUN_004F21E0)
const PAIR_FIRST := 3
# the first chapter of each stage: the member of MISSIONDATA (assets/missions.json)
const SWAP_BITS := 7                    # the most blocks of a stage that a mission can have in a second version
const FIRST_MISSION := {"1": 0, "2": 12, "3": 24, Arena.LAST: 36, "5": 40, "6": 46}
const CAN_RADIUS := [5.0, 7.5]            # pickup spheres of the small and the large can
const CAN_RESPAWN := 120.0                # seconds until a can is back (3600 updates)
const CAN_GROWS := 3.0                    # and how fast it grows then (0.1 an update)
const HEALS := [20, 50]                   # what the small and the large health item give, of a hundred
const THROWN := [["can0", "spin0", 5.0], ["can1", "spin1", 7.5], ["item_b0", "spin2", 5.0], ["item_b1", "spin3", 7.5]]     # what can be thrown down (FUN_0043A580)
const CAN_VIEW := 900.0
const TAKEN := 0xB                     # the sounds of an item (FUN_004EFB40) and of a graffiti soul (FUN_004EF210)
const SOUL_TAKEN := 0xF
const MOVED_SOUL := 54                 # it is not where the data has it (FUN_00436E30)
const MOVED_TO := Vector3(-285.21124, 167.96523, 209.5823)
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
var _swaps: Array[Node3D] = []         # what a mission puts into the stage (on_<bit>) or takes away (off_<bit>)
var _at_times: Array[Node3D] = []      # what is not always drawn: far scenery of a district, a hall that shows from inside
var _stage_nodes: Array = []
var _sky: Array = []
var _zone_nodes: Array = []
var _camera: Camera3D
var _chase: ChaseCamera
var _arena: Arena
var _healing := 0                       # the health items of the mission, and those that were taken (0x945C7C, 0x945C80)
var _healed := 0
var _clung := 0                         # ticks somebody has held on to the skater
var _was_held := false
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
var _gestures := GestureView.new()
var _flying := FlyingItems.new()
var _tricks := TrickView.new()
var _trails: SkateEffects
var _joining := false                   # the scene of somebody who joins is the last thing of the stage
var _leaving := false                  # through a way out of the stage
var _replay_due: Array = []
var _replay: Replay                    # the last seconds, while something may ask for them
var _practice: Practice                # what is asked for in the mission that teaches
var _practice_view := PracticeView.new()
var _sign := WaySign.new()
var _closing: Closing                  # the picture of a way out he went through; everything else waits
var _mouse := Vector2.ZERO             # how far it was dragged since the last tick
var _scene: EventScene                 # a scene of the mission, for which everything else waits too, and the one that is due
var _scene_due := -1
const UNPAUSED := 6                    # the type of the missions that do not stop
const HELD_FROM := 15                   # ticks
const CHASE := 3                       # the kind of a mission against rivals, and how fast one is caught for an achievement
const CAUGHT_FAST := 900
const PAUSE_AGAIN := 15
const BRIEFED := [1, 2, 5, 8]          # and of those that begin with the sheet
const CLEARS := 0.04                   # of the black at the start in a tick
var _curtain := ColorRect.new()
var _pause: Pause
var _pause_from := PAUSE_AGAIN        # the tick from which the game can be paused again
var _put_away: Array = []              # and is not drawn (FUN_00493AB0, FUN_004BC5C0)
const CARS := ["car", "wreck", "flat"]
const TREES := ["prop", "car", "wreck", "flat"]
var _car_templates := {}           # "car_<kind>", "wreck_<kind>" and "flat_<kind>" -> the tree of the stage file that is copied per parked car
var _lamp_templates := {}              # vehicle type -> its two lamps, for those that flash them
var _traffic_templates := {}       # vehicle type -> the mesh instance of the stage file that is copied per car
var _traffic: Array = []           # driving vehicles: {node, route, frame, speed, end, box, now, was}
var _traffic_solids := {}          # type -> the solids of its hull
var _people_templates := {}        # people type -> the figure of the stage file that is copied per person
var _crowd := Crowd.new()
var _spots: Spots
var _tagger: Tagger
var _rivals_go := false
var _police := Police.new()
var _parked := ParkedCars.new()
var _pits: Pits
var _sounds: StageSounds
var _black := ColorRect.new()          # over the picture while a pit has the skater
var _rivals := {}                  # slot -> the skater there that is not the player's
var _props: StageProps              # what stands in the streets and answers to the skater
var _prop_templates := {}         # prop type -> the node tree of the stage file
var _hull: Array = []              # the spheres on the bones of the skater (assets/skaters.json)
var _clock_left := TIME_LIMIT
var _mission: Mission
var _health := 110
var _souls: Array[int] = []             # pictures of the graffiti souls taken in this mission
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
var _background := false          # played behind the title screen: no sound, no HUD, no input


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

	Sound.character = int(data.get("character", 0))
	Sound.stage = str(data.get("stage_id", "1"))
	_typed = _load_collision() or str(data.get("stage_id", "1")) == Arena.LAST
	_world = data.get("stage") as Node3D
	if _world:
		add_child(_world)
		_collect_stage(_world)
	# the bodies of the shadows of the buildings (shadows.gd): not solid, only drawn with F1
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
	_trails = SkateEffects.new(_skater, _camera)
	_trails.sign_wanted = func() -> int: return _tagger.sign_size() if _tagger else -1
	add_child(_trails)
	_suns = light_scene(env, _camera)
	_environment = env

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
	layer.add_child(_flying)
	layer.add_child(_gestures)
	layer.add_child(_tricks)
	layer.add_child(_practice_view)
	if not _background:
		_skater.tricks = _tricks
		_tricks.scored.connect(func(points: int) -> void: _tagger.score += points)
	_curtain.color = Color.BLACK
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)
	if _background:
		layer.visible = false
		set_process_unhandled_input(false)
	_load_demo()
	_load_mission()
	_swap_blocks()
	_curtain.visible = _mission != null and _demo.is_empty()
	_load_cars()
	_load_cans()
	_load_points()
	_spots = Spots.new(Assets.json("stages").get(str(data.get("stage_id", "1")), {}).get("spots", []), _mission)
	add_child(_spots)
	_police.spots = _spots
	_police.dropped.connect(_drop_item)
	_tagger = Tagger.new(_skater, _spots)
	_tagger.camera.others = _police.places
	_tagger.heard.connect(_sfx)
	_tagger.heard.connect(func(sound: String) -> void:
		if _practice and sound == Sound.TAG_SMALL:
			_practice.got(Practice.SMALL))
	_tagger.finished.connect(func() -> void:
		if _practice:
			_practice.got(Practice.LARGE))
	_tagger.view = _gestures
	_load_people()
	_load_props()
	if _mission and str(data.get("stage_id", "1")) == Arena.LAST:
		_arena = Arena.new()
		add_child(_arena)
		_arena.setup(_skater, _police, _spots)
		_arena.scene.connect(func(number: int) -> void: _scene_due = number)
		_arena.beaten.connect(_mission.finish.bind(true))
		_skater.bounds = AABB(Vector3(-1500, -500, -1500), Vector3(3000, 2000, 3000))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_spawn()
	if _mission:
		_mission.begin(_skater.global_position)
		if _demo.is_empty() and int(_mission.rules["intro"]) >= 0 and _argument("--spawn=") == "" and _close_up == 0.0:
			_follow_path(CAMERA_BEGINS + int(_mission.rules["intro"]))
		if _demo.is_empty() and data.get("brief", false) and int(_mission.rules["type"]) in BRIEFED:
			_lay_down(true)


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
	var bounds := _solid("")
	if bounds.size == Vector3.ZERO:
		return false
	_skater.bounds = bounds
	return true


func _swap_blocks() -> void:
	# FUN_0043CF10, FUN_00444CC0, FUN_0044E7C0 and FUN_00411EC0: a bit each of the mission's word +0xE0 puts something into a block of the
	# stage and takes something else away
	var bits := int(_mission.rules["swaps"]) if _mission else 0
	for n: Node3D in _swaps:
		var parts := str(n.name).split("_")
		n.visible = (bits >> int(parts[1]) & 1 == 1) == (parts[0] == "on")
	for bit in SWAP_BITS:
		_solid(("_on_%d" if bits >> bit & 1 else "_off_%d") % bit)


func _solid(part: String) -> AABB:
	# the bodies of one file of tools/collision.py, and the room they take up
	var path := Assets.path("collision/stage%s%s.bin" % [str(data.get("stage_id", "1")), part])
	if not FileAccess.file_exists(path):
		return AABB()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return AABB()
	var holder := Node3D.new()
	holder.name = "collision" + part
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
	return AABB(low, high - low)


func _collect_stage(node: Node) -> void:
	var stack: Array = [node]
	var foliage := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.get_parent() != null and TREES.has(str(n.get_parent().name).get_slice("_", 0)):
			pass
		elif n is MeshInstance3D and str(n.name).begins_with("people_"):
			var figure: Skeleton3D = n.get_parent()
			figure.visible = false
			_people_templates[int(str(n.name).substr(7))] = figure
		elif n is MeshInstance3D and str(n.name).begins_with("traffic_"):
			n.visible = false
			_traffic_templates[int(str(n.name).substr(8))] = n
		elif n is MeshInstance3D and str(n.name).begins_with("lamp_"):
			n.visible = false
			_lamp_templates.get_or_add(int(str(n.name).get_slice("_", 1)), []).append(n)
		elif n is MeshInstance3D and n.name == "train":
			n.visible = false
			_traffic_templates[TRAIN] = n
		elif n is Node3D and CARS.has(str(n.name).get_slice("_", 0)):
			n.visible = false
			_car_templates[str(n.name)] = n
		elif n is Node3D and str(n.name).begins_with("prop_"):
			n.visible = false
			_prop_templates[int(str(n.name).substr(5))] = n
		elif n is MeshInstance3D and (n.name == "inside" or str(n.name).begins_with("far_")):
			_at_times.append(n)
		elif n is MeshInstance3D and (str(n.name).begins_with("on_") or str(n.name).begins_with("off_")):
			_swaps.append(n)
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
		_skater.tilt_to(_demo["tilt"])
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
	Skater.exact = false
	if _background or not _demo.is_empty() or member < 0 or Assets.json("missions").is_empty():
		_start_music()
		return
	data["mission"] = member
	data["block"] = part[1]
	data["places"] = part[2]
	_mission = Mission.new(member, int(data["block"]))
	Skater.exact = int(_mission.rules["set"]) in [6, 7, 25]     # FUN_004BA0E0
	Graffiti.rivals = int(_mission.rules["load"]) if int(_mission.rules["load"]) > 0 else Graffiti.rivals
	_demo = Mission.shown(part)
	if not _demo.is_empty():
		_skater.pad = Recording.new(_demo["records"])
	elif int(_mission.rules["type"]) == Mission.LESSON:
		_skater.goals = Goals.new(_placed()["goals"])
	add_child(_police)
	Vehicle.forget()
	if _mission.replays(true):
		_replay = Replay.new(self, [_world, data.get("zones"), _sign] + _sky)
	_police.stage = str(data.get("stage_id", "1"))
	_police.setup(_placed(), _skater, _camera, Assets.json("skaters")["skaters"][int(data.get("character", 0))])
	_skater.hurt.connect(_hurt)
	_mission.event.connect(_mission_event)
	_mission.ended.connect(_mission_ended)
	_mission.escaped = func() -> bool: return _police.escape.over
	_hud_view.add_sibling(_sign)
	_hud_view.left_out = int(_mission.rules["flags"])
	_start_music()


func _start_music() -> void:
	if _background:
		# FUN_00413EC0: the demonstration behind the title is a stage of its own in the lists, unless the menu is open already
		if not Sound.plays():
			Sound.tune(MissionMusic.RIVALS[0][randi() % 21])
		return
	if _mission:
		var roll := randi() % 30
		_tune_due = int(data.get("turn", 0))
		_tune_due = _tune_due if _tune_due > 0 else roll % 2 + 1
		# FUN_00415310: a lesson goes on with what plays
		_tune = MissionMusic.of(int(data["mission"]), int(_mission.rules["scene"]), 1 if _tune_due in [2, 3] else 0, roll) if int(_mission.rules["type"]) != Mission.LESSON else -1
	else:
		var pair: Array = MUSIC.get(str(data.get("stage_id", "1")), [])
		_tune = pair[randi() % 2] if not pair.is_empty() else -1
	if _tune >= 0:
		Sound.tune(_tune)
	else:
		_tune = Sound.number()


func _mission_event(kind: int, values: Array, number: int) -> void:
	if kind == Mission.MESSAGE and int(values[2]) == Mission.ENGLISH:
		_hud_view.say(int(values[0]), values[1])
	elif kind == Mission.TRAFFIC:
		_drive(values, number)
	elif kind == Mission.LEAVES and _skater.ending == 0:
		# FUN_00439890: neither won nor lost, the picture goes black while the skater goes on
		_leaving = true
		_mission.over = true
	elif kind == Mission.TRAINS:
		# FUN_00439A20
		_drive([TRAFFIC_GONE, TRAIN, "train_%d" % int(values[0]), 0, int(values[2])], -1 - int(values[0]))
	elif kind == Mission.TRAFFIC_GOES:
		for car in _traffic.filter(func(one: Dictionary) -> bool: return int(one["event"]) == int(values[0])):
			_leaves(car)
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
	elif kind == Mission.SIGN or kind == Mission.SIGN_STATE:
		_sign.point(int(values[3]) if kind == Mission.SIGN_STATE else WaySign.GO, Vector3(values[0], values[1], values[2]))
	elif kind in Mission.NO_SIGN:
		_sign.say(WaySign.GONE)
	elif kind in [Mission.ESCAPE, Mission.NO_ESCAPE]:
		var ways: Array = _placed().get("escapes", []) if kind == Mission.ESCAPE else [{}]
		if int(values[0]) < ways.size() or kind == Mission.NO_ESCAPE:
			_police.escape.start(ways[int(values[0])] if kind == Mission.ESCAPE else {}, _sign)
	elif kind == Mission.CROWD:
		_crowd.put(int(values[1]), int(Assets.json("crowds")["sets"][int(_mission.rules["set"])][int(values[0])]))
	elif kind == Mission.NO_CROWD:
		_crowd.drop(int(values[0]))
	elif kind == Mission.CLOSING:
		_close(int(values[0]))
	elif kind == Mission.SCENE:
		_scene_due = int(values[0]) if Assets.json("events").has(str(int(values[0]))) else -1
	elif kind == Mission.REPLAY:
		if _replay and _replay_due.is_empty():
			_replay_due = values[0]
	elif kind == Mission.PRACTICE:
		_start_practice()
	elif kind == Mission.PRACTICE_OVER:
		_practice = null
	elif kind == Mission.NO_TRAFFIC:
		for car in _traffic.filter(func(one: Dictionary) -> bool: return int(one["event"]) >= 0):
			_leaves(car)
	if Skater.trace:
		print("mission event ", kind, " ", values)


func _start_practice() -> void:
	# FUN_004BBA30
	if _practice or not _mission.rules.has("practice"):
		return
	_practice = Practice.new(_mission.rules["practice"])
	_practice.told.connect(func(text: String, stays: bool) -> void: _hud_view.say(-1, Controls.spelled(text), stays))
	_practice.quiet.connect(_hud_view.hush)
	_practice.pictured.connect(func(number: int) -> void:
		_practice_view.show_task(number)
		if number < 0:
			Sound.sfx(Sound.TAG_SMALL))


func _bring_rival(slot: int, recording: int) -> void:
	# FUN_00439E20
	var parts: Array = _placed()["recordings"][recording]
	if parts.is_empty() or slot in _rivals and _rivals[slot].result != Rival.GONE:
		return
	var rival := Rival.new()
	add_child(rival)
	rival.skater.heard_by = _police.voices
	rival.setup(parts, int(_mission.rules["type"]), slot, _spots, _skater, _cast.bind(WorldProbe.RAY_CAMERA if _typed else 0xFFFFFFFF))
	rival.won.connect(_mission.finish.bind(false))
	_rivals[slot] = rival
	_tagger.rivals = _rivals.values()
	_police.rivals = _tagger.rivals


func _update_rivals() -> void:
	# half a second is enough (FUN_004EB830)
	_clung = _clung + 1 if _skater.holders > 0 else 0
	_was_held = _was_held or _clung > HELD_FROM
	for slot in _rivals.keys():
		var rival: Rival = _rivals[slot]
		rival.tick(_skater.global_position, _rivals_go)
		if rival.result == Rival.TAGGED and int(_mission.rules["type"]) == CHASE and int(_mission.rules["seconds"]) * 30 - _mission.ticks_left < CAUGHT_FAST:
			Achievements.give(Achievements.RIVAL)
		if rival.result == Rival.GONE:
			_rivals.erase(slot)
			_tagger.rivals = _rivals.values()
			_police.rivals = _tagger.rivals
			rival.queue_free()


func _hurt(amount: int) -> void:
	# FUN_004DC5A0: flag 2 of the mission spares the health
	if int(_mission.rules["flags"]) & 2 == 0:
		_health = maxi(_health - amount, 0)
	if _health == 0:
		_mission.finish(false)


func _close(number: int) -> void:
	# FUN_004396B0
	var way := _police.escape
	var shots: Array = _placed().get("closings", [])
	if number >= shots.size() or way.exit < 0 or way.exit >= shots[number].size() or not Assets.json("enemies").has(str(way.kind)):
		return
	_closing = Closing.new()
	add_child(_closing)
	_closing.setup(way.kind, shots[number][way.exit], way.count)
	_closing.voices.brought = _police.voices.brought
	_clear_away(_closing.bars)


func _begin_scene() -> void:
	# FUN_004252A0
	_scene = EventScene.new()
	_scene.character = int(data.get("character", 0))
	_scene.stage = str(data.get("stage_id", "1"))
	_scene.joiner = int(_mission.rules["player"]) - 1 if _joining else -1
	add_child(_scene)
	_scene.appears.connect(func() -> void: if _props: _props.appear())
	_scene.setup(Assets.json("events")[str(_scene_due)], _camera)
	_scene_due = -1
	_clear_away(_scene.bars)
	_hud_view.get_parent().add_child(_scene.captions)
	_hud_view.get_parent().move_child(_scene.captions, _scene.bars.size())


func _clear_away(bars: Array[ColorRect]) -> void:
	Sound.cut()
	_police.voices.cut()
	_skater.cut_sounds()
	_put_away = ([_hud_view, _gestures, _flying, _sign, _skater, _police, _crowd, _spots] + _cans.map(func(can: Dictionary) -> Node: return can["node"]) \
			+ _traffic.map(func(car: Dictionary) -> Node: return car["node"])).filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.visible)
	for n in _put_away:
		n.visible = false
	for bar in bars:
		_hud_view.get_parent().add_child(bar)
		_hud_view.get_parent().move_child(bar, 0)


func plays() -> bool:
	return _started and not _background and _pause == null and _demo.is_empty()


func _halt() -> void:
	# state 3 of FUN_004C18F0
	if _background or _pause or _closing or _scene or (_replay and _replay.plays()) or _leaving or not _started or _ticks < _pause_from or _skater.ending != 0 or int(_mission.rules["type"]) == UNPAUSED or not _path.is_empty():
		return
	Sound.sfx(Sound.CONFIRM)
	_lay_down(false)


func _lay_down(first: bool) -> void:
	# FUN_004CC140
	var marks: Array = [["me", _skater.global_position, Skater.angle_bams(_skater.heading) + 32768, true]]
	for rival: Rival in _rivals.values():
		if rival.result != Rival.TAGGED:
			marks.append([Pause.RIVALS.get(rival.skater.character, "other"), rival.skater.global_position, Skater.angle_bams(rival.skater.heading) + 32768, true])
	marks.append_array(_police.on_map().map(func(who: Array) -> Array: return who + [0, false]))
	var due := _spots.list.filter(func(sp: Dictionary) -> bool: return sp["counts"] and not sp["tagged"])
	marks.append_array(due.map(func(sp: Dictionary) -> Array: return ["spot", Vector3(sp["data"]["pos"][0], sp["data"]["pos"][1], sp["data"]["pos"][2]), 0, false, int(sp["data"]["district"])]))
	_pause = Pause.new()
	_pause.setup(_mission.rules, _props.district(), due.size(), marks, first)
	_pause.resumed.connect(_go_ahead)
	_pause.left.connect(_quit_mission)
	_hud_view.visible = false
	layer.add_child(_pause)
	get_tree().paused = true


func _go_ahead() -> void:
	get_tree().paused = false
	_pause.queue_free()
	_pause = null
	_pause_from = _ticks + PAUSE_AGAIN
	_hud_view.visible = true


func _quit_mission() -> void:
	get_tree().paused = false
	finished.emit("garage" if int(_mission.rules["chapter"]) != 0 and not _mission.rules.has("practice") else "title", {"character": data.get("character", 0)})


func _mission_ended(won: bool) -> void:
	_sign.say(WaySign.GONE)
	_skater.ending = 1 if won else -1
	_late = _mission.ticks_left == 0
	print("mission ", "won" if won else "lost", " score ", _tagger.score)


func _begin_end() -> void:
	# FUN_004D36A0: a won mission ends in the pose of the skater at a place of the district; FUN_004E3790: a lost one where the
	# skater stands. Each has the camera motion of the character
	_tagger.leave(false)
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
		_end_view.win(_mission.rules, character, _tagger.score, _souls.size(), str(skaters[joined]["label"]) if joined > 0 else "")
	else:
		_end_view.lose(_mission.rules, _late, MissionEnd.SPOKEN_WON if _late and MissionMusic.area_of(int(data["mission"])).y == 8 else MissionEnd.SPOKEN_LOST)


func _leave_mission(what: int) -> void:
	if _was_held:
		Progress.game.counts["held"] = 1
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
	game.finish(member, rules, _souls)
	if _healing > 0 and _healed == 0:
		Achievements.give(Achievements.NO_RECOVERY)
	game.store()
	var number := int(Assets.json("events").get("joins", {}).get(str(Progress.joins(chapter, int(rules["scene"]))), -1))
	if number >= 0:
		# FUN_004C4590: he is there, the one the mission was against, and says so
		_joining = true
		_curtain.color.a = 1.0
		_end_view.visible = false
		_scene_due = number
		_begin_scene()
		return
	_after_part()


func _after_part() -> void:
	var rules := _mission.rules
	var chapter := int(rules["chapter"])
	var member := int(data["mission"])
	var game := Progress.game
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
	_leave_demo()


func _leave_demo() -> void:
	_demo = {}
	_skater.pad = Recording.new([[0, 0, 0, 0]]) if _background else Pad.new()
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
		# FUN_00436C10: the ones the player has are not there
		if _mission and Progress.game.graffiti[Progress.soul(int(record[4]))]:
			continue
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
		node.position = MOVED_TO if g[4] == 4 and _mission and int(g[0][4]) == MOVED_SOUL else Vector3(g[0][0], g[0][1], g[0][2])
		add_child(node)
		for child in node.get_children():
			if child is MeshInstance3D:
				child.visibility_range_end = CAN_VIEW
		Assets.play_in(node, g[2])
		_healing += int(int(g[4]) in [2, 3])
		_cans.append({"node": node, "pos": node.position, "radius": g[3], "kind": g[4], "soul": int(g[0][4]) if g[4] == 4 and _mission else -1, "wait": 0.0, "grow": 1.0})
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


# The parked cars of the mission (FUN_0042A920): a model by kind, some kinds without one, and the hull of the kind.
func _load_cars() -> void:
	var stage := str(data.get("stage_id", "1"))
	add_child(_parked)
	_parked.setup(_car_templates, stage, Assets.json("props/stage" + stage).get("cars", []), _placed().get("cars", []), _police.voices)


# Driving traffic (FUN_0042A2D0, FUN_00429C30): the vehicles the rules of the mission bring in with command 9, [what happens at the end of the
# route, type, route, start in ten thousandths, percent of a frame a tick]. Each has the hull of its type, and behind it a box in which a
# skater can hang on.
const TRAFFIC_LOOPS := 0
const TRAFFIC_GONE := 2
const TRAIN := -1                      # the type of the two trains of FUN_00411170
const TRAIN_SOUND := 0xC
const TRAIN_PASSES := 0x2B
const TRAFFIC_STOPS := 1
const TRAFFIC_NEAR := 110.0 * 110.0


func _drive(values: Array, number: int) -> void:
	if _traffic.any(func(car: Dictionary) -> bool: return int(car["event"]) == number):
		return
	var kind := int(values[1])
	var route: Dictionary = Assets.json("stages")[str(data.get("stage_id", "1"))]["traffic"]["paths"][str(values[2]) if kind == TRAIN else str(int(values[2]))]
	var known: Dictionary = Assets.json("props/stage" + str(data.get("stage_id", "1")))
	var made: Dictionary = known["train"] if kind == TRAIN else known["vehicles"][kind]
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
	var car := {"node": node, "route": route, "frame": frame, "speed": float(values[4]) * 0.01, "end": int(values[0]) % 3, "box": made.get("box", []), "kind": kind, "event": number, "horn": int(made.get("horn", -1)), "touch": Vehicle.new(kind, made["touch"]), "now": at, "was": at, "hull": {"now": at, "was": at}}
	node.global_transform = at
	for body in node.get_children():
		if body is StaticBody3D:
			body.set_meta("mover", car["hull"])
	for lamp: MeshInstance3D in _lamp_templates.get(kind, []):
		var copy: MeshInstance3D = lamp.duplicate()
		copy.visible = true
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.position = lamp.position
		node.add_child(copy)
		car["touch"].lamps.append(copy)
	car["touch"].moves(at, at)
	car["touch"].flare()
	_traffic.append(car)
	_police.driving.append(car["touch"])
	_police.voices.brought[Sound.STAGE_SEQ] = true
	if kind == TRAIN:
		_police.voices.say(car["touch"], Sound.STAGE_SEQ << 16 | TRAIN_SOUND)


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
				_leaves(car)
				continue
		car["touch"].moves(car["now"], car["was"])
		_sounds_of(car, last)
		# the car is drawn and its box stands where it was at the start of the tick, its hull already where it goes
		var hull: Dictionary = car["hull"]
		hull["was"] = hull["now"]
		hull["now"] = _route_at(car["route"], car["frame"])
		(car["node"] as Node3D).global_transform = car["now"]
		for body in (car["node"] as Node3D).get_children():
			if body is StaticBody3D:
				(body as StaticBody3D).global_transform = hull["now"]
	_skater.held = _car_ahead(_skater.hold_point()) if _skater.mode == Skater.MODE_GROUND else {}


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	for car in _traffic if eye else []:
		if car["kind"] != TRAIN:
			Vehicle.shows(car["node"], eye.global_position)


func _leaves(car: Dictionary) -> void:
	(car["node"] as Node3D).queue_free()
	_traffic.erase(car)
	_police.driving.erase(car["touch"])


func _sounds_of(car: Dictionary, last: float) -> void:
	var voices := _police.voices
	var touch: Vehicle = car["touch"]
	var here := _skater.global_position
	if int(car["kind"]) == TRAIN:
		# FUN_00410D50: it is heard once more where it will be a second later, near its end
		var later := _route_at(car["route"], float(car["frame"]) + Vehicle.PASSES).origin
		if float(car["frame"]) + Vehicle.PASSES >= last or later.distance_squared_to(here) >= Vehicle.PASSES_NEAR:
			car["passes"] = false
		elif not car.get("passes", false):
			car["passes"] = true
			_group_sound(0x10, TRAIN_PASSES)
	elif int(car["horn"]) >= 0 and touch.honks(here, voices.speaks(touch)):
		voices.say(touch, Sound.STAGE_SEQ << 16 | int(car["horn"]))
	touch.flare()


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


# The people: with a mission the crowds its events bring (tools/crowds.py), without one everybody any mission of the stage has.
func _load_people() -> void:
	_crowd.probe = _skater.probe
	add_child(_crowd)
	if _mission:
		_crowd.setup(_people_templates, Assets.json("crowds").get("lists", []))
		_crowd.counts = not _background
		_crowd.voices = _police.voices if not _background else null
		# 0x98FAE4 is 0x20: the second mission of the second stage
		_crowd.pair = [26, 27] if not _background and int(data.get("mission", -1)) == Progress.member_of(1, 1) else []
		return
	var all: Array = Assets.json("stages").get(str(data.get("stage_id", "1")), {}).get("people", []).map(func(r: Dictionary) -> Array:
		return [r["type"], r["variant"], r["b2"], r["pitch"], r["yaw"], r["roll"], r["way"].slice(0, int(r["n"]))])
	_crowd.setup(_people_templates, [all])
	_crowd.counts = not _background
	_crowd.put(0, 0)


const BAMS := TAU / 65536.0


var _light: StageLight
var _suns: Array[DirectionalLight3D]
var _environment: Environment


func _load_props() -> void:
	_props = StageProps.new()
	add_child(_props)
	_skater.probe.world = _skater.get_world_3d()
	_skater.probe.body = _skater.get_rid()
	_skater.stairs_rail = str(data.get("stage_id", "1")) == "5"
	var first := int(_mission.rules["begins"] if _mission else Assets.json("stages").get(str(data.get("stage_id", "1")), {}).get("block", -1))
	_props.setup(str(data.get("stage_id", "1")), _prop_templates, first, int(_mission.rules["swaps"]) if _mission else 0)
	_light = StageLight.new(str(data.get("stage_id", "1")), first)
	_crowd.light = _light
	var shadows := Shadows.new()
	add_child(shadows)
	shadows.setup(_camera, _light, str(data.get("stage_id", "1")))
	shadows.over(self)
	for sun in _suns:
		sun.top_level = true
	_shine()
	_props.ground = _skater.probe.touching
	_pits = Pits.new(str(data.get("stage_id", "1")), _police.voices)
	add_child(_pits)
	_sounds = StageSounds.new(str(data.get("stage_id", "1")), _police.voices)
	_skater.sank.connect(func(back: Dictionary) -> void: _place(Vector3(back["place"][0], back["place"][1], back["place"][2]), Skater.facing(int(back["turn"]))))
	_skater.doorways = Doorways.new(str(data.get("stage_id", "1")))
	_props.sound = _group_sound
	var skaters: Array = Assets.json("skaters").get("skaters", [])
	var id := _skater.character
	_hull = skaters[id].get("hull", []) if id >= 0 and id < skaters.size() else []


func _shine() -> void:
	color_lights(_environment, _suns, _light.color, _light.shade)
	for sun in _suns:
		sun.global_basis = Basis.looking_at(_light.way, Vector3.UP)


func _update_props() -> void:
	if _skater.model:
		var known := _props.hits
		var block := _props.block
		_props.tick(_skater.anim.balls(_hull), _skater.global_position, _skater.flat.normalized(), _skater.speed / Skater.TICK)
		if _props.block != block:
			_light.enter(_props.block)
		_light.tick()
		_shine()
		# FUN_0043F890
		for n in _at_times:
			n.visible = _props._in_cell(Assets.json("stages")[str(data.get("stage_id", "1"))]["inside"], _skater.global_position) if n.name == "inside" else n.name == "far_%d" % _props.district()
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
				if can["soul"] >= 0:
					# FUN_00436B40
					_souls.append(Progress.soul(can["soul"]))
					_hud_view.got(_souls[-1] + 1)
			elif can["kind"] >= 2:
				# FUN_004D6280
				_healed += int(not can.has("thrown"))
				_health = mini(_health + _hud_view.health_full * HEALS[can["kind"] - 2] / 100, _hud_view.health_full)
				_skater.mended = int(Pulse.MENDED_TICKS)
				if not _background:
					_flying.send(_item_model(can["kind"]), _skater.global_position, _camera)
			else:
				_can_count += 1
				if _practice:
					_practice.got(Practice.CANS)
				_tagger.cans = mini(_tagger.cans + (1 if can["kind"] == 0 else 5), _tagger.max_cans())
			_skater.take(SOUL_TAKEN if can["kind"] == 4 else TAKEN)
			_can_label.text = "CANS %d   ITEMS %d" % [_can_count, _item_count]
			_can_label.visible = Screen.debug
			node.visible = false
			can["wait"] = CAN_RESPAWN if can["kind"] < 2 and not can.has("thrown") else -1.0


func _item_model(number: int) -> Node3D:
	var node := Assets.model("models/items.glb")
	for child in node.get_children():
		if child is MeshInstance3D and child.name != THROWN[number][0]:
			node.remove_child(child)
			child.free()
	return node


## Something somebody threw down: a can or a health item, which is taken once (FUN_0043A580).
func _drop_item(at: Vector3, number: int) -> void:
	var node := _item_model(number)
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
	_curtain.color.a = clampf(_curtain.color.a + (CLEARS if _leaving or (_scene and _scene.dark) else -CLEARS), 0.0, 1.0)
	if _leaving and _curtain.color.a >= 1.0:
		set_physics_process(false)
		_quit_mission()
		return
	for entry in _scripted:
		if entry["tick"] == _ticks:
			Input.action_press(entry["action"])
		elif entry["release"] == _ticks:
			Input.action_release(entry["action"])
	if _closing:
		_closing.tick(_camera)
		for sky in _sky:
			sky.global_position = _camera.global_position
		if _closing.done:
			_closing.finish()
			_bring_back()
			_closing = null
		return
	if _scene_due >= 0 and _curtain.color.a <= 0.0 and _black.color.a <= 0.0:
		_begin_scene()
	if _scene:
		_scene.tick()
		if _arena:
			_arena.tick(true)
		for sky in _sky:
			sky.global_position = _camera.global_position
		if _scene.done:
			if _joining:
				_scene.finish()
				_scene = null
				set_physics_process(false)
				_after_part()
				return
			_scene.finish()
			_bring_back()
			_scene = null
			if _arena:
				_arena.resume()
				_chase.snap()
		return
	if _replay and _replays():
		return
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
		_hud_view.score = _tagger.score - _gestures.pending()
		_hud_view.health = _health
	_hud_view.hint = "%s: SPRAY" % Controls.name_of("spray") if _demo.is_empty() and _tagger.offers() else ""
	_hud_view.tick()
	_gestures.tick(int(_tagger.tag.get("k", 0)))
	_flying.tick()
	if _skater.ending != 0 and _skater.mode != Skater.MODE_END and ((_tagger.tag.is_empty() and _skater.mode == Skater.MODE_GROUND) or (_skater.ending < 0 and not _tagger.tag.is_empty())):
		_begin_end()
	_update_cans(delta)
	_update_props()
	_spots.busy = int(_tagger.tag.get("spot", -1))
	_spots.tick()
	_update_rivals()
	if _mission:
		_police.tick(_props.district())
		if _skater.ending == 0:
			_police.escape.tick(_skater.global_position, _sign, _camera)
		_sign.tick(_skater.global_position, -_camera.global_basis.z)
		_parked.tick(_skater.global_position, _skater.touched())
	_crowd.tick(_props.on if _mission else [0], _skater, _camera)
	_sounds.tick(_camera.global_position)
	if _arena and _end_view == null:
		_arena.tick(false)
	if not _tagger.tag.is_empty():
		_tagger.tick()
		if _tagger.tag.is_empty():
			_chase.snap()
		_tricks.tick()
		_update_traffic()
		_skater.animate()
		_skater.show_orientation()
		_update_camera(delta)
		_trails.tick()
		_police.shine()
		return
	_skater.low = _health < _hud_view.health_low
	_skater.tick(_chase.yaw)
	_tricks.tick()
	if _practice:
		_practice.tick(_skater.move, _skater.speed / Skater.TICK, _skater.pad.spray_pressed(), _tricks.count)
	_practice_view.tick()
	var pit := _pits.at(_skater.global_position, _props.district(), _props.block)
	_pits.tick()
	if not pit.is_empty():
		_pits.splash(_skater.global_position, _props.district())
	_skater.pit = pit if _skater.mode != Skater.MODE_PIT else _skater.pit
	_black.color.a = _arena.fade if _arena else move_toward(_black.color.a, 1.0 if _skater.mode == Skater.MODE_PIT and not _skater.pit.is_empty() else 0.0, 1.0 / Skater.PIT_TICKS)
	_update_traffic()
	# the spray button puts the camera behind the skater; with that setting off only at a spot (FUN_004CE390)
	var centres := _skater.pad.spray_pressed() and _path.is_empty() and (Settings.on(Settings.CENTER_CAMERA) or _tagger.at_spot() or (_practice != null and _practice.asked() == Practice.LOOK))
	if not _background:
		_tagger.spray()
	_skater.waiting = _skater.waiting and not _path.is_empty()
	if _skater.global_position.y < _skater.bounds.position.y - 200.0:
		_skater.global_position = _start
		_skater.reset_motion()
	_skater.animate()
	_skater.show_orientation()
	if centres:
		_chase.snap()
	_update_camera(delta)
	_trails.tick()
	_police.shine()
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


## Keeps what was drawn last, or shows it once more; whether the game stands still for that.
func _replays() -> bool:
	if not _replay.plays():
		_replay.leave()
		if _mission.replays() or not _replay_due.is_empty():
			_replay.keep(_skater.global_position + _skater.basis.y * ChaseCamera.CHEST)
		if _replay_due.is_empty():
			return false
		_replay.begin(_replay_due, _camera, _hud_view.get_parent())
		_replay_due = []
		_put_away = [_hud_view, _gestures, _flying, _tricks, _practice_view, _sign].filter(func(n: Node) -> bool: return n.visible)
		for n in _put_away:
			n.visible = false
	_replay.tick(_camera)
	if not _replay.plays():
		_bring_back()
		for sky in _sky:
			sky.global_position = _camera.global_position
		return false
	for sky in _sky:
		sky.global_position = _camera.global_position
	return true


func _bring_back() -> void:
	for n in _put_away:
		if is_instance_valid(n):
			n.visible = true


func _reset_camera() -> void:
	_skater.ground_y = _skater.global_position.y
	_chase.snap()
	_update_camera(1.0 / Skater.TICK)


func _update_camera(_delta: float) -> void:
	var stick := _right_stick()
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
	if not _tagger.tag.is_empty():
		var view := _tagger.camera
		var sprayed: Dictionary = _spots.list[_tagger.tag["spot"]]
		view.tick(sprayed, _skater)
		view.watch(sprayed, _skater.global_position)
		_camera.position = view.eye
		if view.eye.distance_to(view.look) > 0.001:
			_camera.look_at(view.look)
		_camera.rotate_object_local(Vector3.BACK, -view.roll)
		_camera.fov = Assets.vertical_fov(view.fov)
		for sky in _sky:
			sky.global_position = _camera.global_position
		return
	_chase.tick(stick)
	_camera.position = _chase.eye_shown
	var look := _chase.look_shown + Vector3.UP * 5.0 * sin(TAU * _skater.wobble / Skater.WOBBLE)
	if look.distance_to(_chase.eye_shown) > 0.001:
		_camera.look_at(look)
		if _chase.roll != 0:
			_camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), Skater.bams_rad(_chase.roll))
	_camera.fov = CAM_FOV
	if not _tagger.sprayed.is_empty():
		_spray_camera()
	for sky in _sky:
		sky.global_position = _camera.global_position


func _right_stick() -> Vector2:
	# FUN_00590DD0 the pad, FUN_00591050 the keys, FUN_005911E0 the mouse, FUN_005966B0 what the settings turn round
	var at := Vector2(Input.get_action_raw_strength("look_right") - Input.get_action_raw_strength("look_left"),
			Input.get_action_raw_strength("look_down") - Input.get_action_raw_strength("look_up")) * 128.0
	var stick := Vector2(clampf(int(at.x), -128.0, 127.0) if absf(at.x) > STICK_REST else 0.0, clampf(int(at.y), -128.0, 127.0) if absf(at.y) > STICK_REST else 0.0)
	stick = Vector2(_mouse.x * 2.0 if _mouse.x else stick.x, _mouse.y * 2.0 if _mouse.y else stick.y)
	_mouse = Vector2.ZERO
	return stick * Vector2(-1.0 if Settings.on(Settings.INVERT_X) else 1.0, -1.0 if Settings.on(Settings.INVERT_Y) else 1.0)


func _spray_camera() -> void:
	# the end of FUN_004D1680: while the motion of a small spot plays the picture is taken from 30 out of the wall, at the middle between
	# the spot and the chest. In a lesson that is shown (FUN_004CC230) only with the setting for it
	if not _skater.anim.spraying():
		_tagger.sprayed = {}
	elif not _skater.pad is Recording or Settings.on(Settings.GRAFFITI_CAMERA):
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
	return SprayCamera.at_frame(_path[channel], _path_frame)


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
	if not _demo.is_empty():
		# FUN_004C18F0: only the button that confirms; the space bar is left out, it is the jump of whoever thinks he plays already
		if event.is_action_pressed("confirm") and not (event is InputEventKey and event.keycode == KEY_SPACE):
			_leave_demo()
	elif _scene:
		if event.is_action_pressed("confirm") and int(_mission.rules["chapter"]) == 0:
			_scene.skip()
	elif _mission and event.is_action_pressed("pause"):
		_halt()
	elif _mission == null and event.is_action_pressed("back"):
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
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += event.screen_relative
