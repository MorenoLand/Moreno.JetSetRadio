class_name Pause
extends Control
# The pause (FUN_004CB0F0): the sheet with the board of the stage unfolds, then the menu comes up, and MISSION MAP lays the map of the
# district over the board (FUN_004CB450), with the skater, the others, the spots of the mission and those who carry one. Everything else waits.
# Some missions begin with the same sheet on black (FUN_004CA740), and the lessons have one of their own without a map (FUN_004CAB80).
signal resumed
signal left

enum {OPENS, MENU, MAP, ASKS, KEYS}

const TICK := 1.0 / 30.0
const OPEN_TICKS := 30
const FOCUS := 500.0                    # of the camera, for a picture 480 high
const HEIGHT := 480.0
const CENTRE := Vector2(350.0, 230.0)   # of the sheet in the picture; the maps have theirs
const THIN := 0.035                     # the scale of a mark, whatever the map has
const UNITS := 0.01024                  # of the map for one of the stage,
const UNITS_MORE := 0.0143125           # and what the scale of the map adds
const BLINK := 30
const ALL_OF := [4, 4, 5]               # the map of the whole stage in the first three
const ALL_IN := [15, 18, 20]
const EVERYWHERE := 10
const MAPS_OF := {1: 2, 6: 2, 2: 3, 3: 1, 7: 1, 9: 1, 5: 0, 10: 0, 11: 4, 15: 4, 18: 4, 20: 5}     # by chapter, else by district (FUN_004CB0F0)
const RIVALS := {10: "rival_0", 15: "rival_0", 11: "rival_1", 12: "rival_2"}
const SIZES := {"me": Vector2(0.25, 0.3), "other": Vector2(0.25, 0.145), "enemy": Vector2(0.25, 0.4)}
const BIG_SPOT := [7, 8]                # the types of missions with bigger marks for the spots
const SPOT := 0.32
const SPOT_BIG := 0.48
const VOLUME := Vector2(0.1, 0.09)      # where the bar of the volume lies on the board; it is 0.3 + 0.55 v long (FUN_004CA020)
const INK := Color("e6e600")
const TEXTS := {0: [[4, 136.0, 205.0], [5, 184.0, 165.0]], 1: [[4, 136.0, 205.0], [5, 184.0, 165.0]], 2: [[9, 90.0, 165.0], [10, 90.0, 205.0]]}
const LAST := 3                         # the stage in which the first line has no number
const LAST_TEXT := 11
const ROOM := Vector2(1280.0, 720.0)    # the menu is laid out in this
const LINES := {"continue": 10, "map": 11, "achievements": 3, "leaderboards": 4, "options": 5, "title": 9, "garage": 189, "exit": 8}
const LINE := Vector2(900.0, 50.0)
const FIRST := 4
const WIDEST := 400.0
const BACK := 12
const BACK_AT := Vector2(350.0, 550.0)
const QUIT := 177
const YES := 124
const NO := 123
const SELECT := 174
const RETURN := 175
const FOOT := 660.0
const BESIDE := 16.0
const YELLOW := Color("ffff00")
const KEYS_AT := [680.0, 795.0, 915.0]

var state := OPENS
var lines: Array = []                   # the names of the entries
var line := 0
var stage := 0                          # the slot of the mission
var type := 0
var spots_left := 0
var briefing := false
var lesson := false
var marks: Array = []                   # [name, place, turn, whether it blinks, the district of a spot]
var map: Array = []
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _pieces: Array = []                 # of the sheet: [node, player, name, frames]
var _marks: Array = []
var _on_map: Array = []
var _writing := Control.new()           # what is written on the sheet
var _menu := Control.new()
var _entries: Array = []
var _keys := Control.new()
var _box: MessageBox
var _ticks := 0
var _time := 0.0
var _left_over := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	_camera.near = 0.05
	_camera.far = 100.0
	_view.add_child(_camera)
	_camera.set_frustum(HEIGHT / FOCUS * _camera.near, Vector2(320.0 - CENTRE.x, CENTRE.y - 240.0) / FOCUS * _camera.near, _camera.near, _camera.far)


## The missions of the story are left for the garage, the others for the title.
func setup(rules: Dictionary, district: int, remaining: int, on_map: Array, first := false) -> void:
	briefing = first
	stage = clampi(int(rules["slot"]), 0, 5)
	type = int(rules["type"])
	spots_left = remaining
	var chapter := int(rules["chapter"])
	lines = ["continue", "map", "achievements", "leaderboards", "options", "garage" if chapter != 0 else "title", "exit"]
	lesson = chapter == 0 and stage == 0
	if lesson:
		lines.erase("map")
		return
	var area := area_of(stage, chapter, type, district)
	map = Assets.screen("hud")["maps"][stage][(ALL_OF[stage] if stage < ALL_OF.size() else 0) if briefing else MAPS_OF.get(chapter, area)]
	# FUN_004CB450: the spots of the whole stage on its map, else those of the district
	var whole: bool = briefing or chapter == EVERYWHERE or stage < ALL_OF.size() and area == ALL_OF[stage]
	marks = on_map.filter(func(mark: Array) -> bool: return not (mark[0] == "spot" and int(mark[4]) != area and not whole) and not (mark[0] == "me" and stage == LAST))


## The district the sheet is about, or the number of the whole stage (FUN_004CA500).
static func area_of(slot: int, chapter: int, kind: int, district: int) -> int:
	if slot >= ALL_OF.size():
		return 0
	return ALL_OF[slot] if district > ALL_OF[slot] or chapter in ALL_IN or kind in BIG_SPOT or (slot == 0 and district == 0) else district


func _ready() -> void:
	if briefing:
		var ground := ColorRect.new()
		ground.color = Color.BLACK
		ground.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(ground)
	var picture := TextureRect.new()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = _view.get_texture()
	var mix := CanvasItemMaterial.new()
	mix.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	picture.material = mix
	add_child(picture)
	for part: Array in Assets.screen("hud")["lesson"] if lesson else Assets.screen("hud")["boards"][stage]:
		var piece := _piece(part[0])
		var at := Vector3(part[1], part[2], part[3])
		var grown := Vector3.ONE * float(part[4])
		if part[0] == "volume":
			at += Vector3(VOLUME.x, VOLUME.y, 0.0)
			grown.x *= 0.3 + 0.55 * Settings.value(Settings.VOLUME) * 0.01
		piece[0].transform = Transform3D(Basis.from_scale(grown), at)
		_pieces.append(piece)
	for name: String in map[4] if not map.is_empty() else []:
		_lay(name, Vector2.ZERO, 0, float(map[3]), 0.0)
	for mark: Array in marks:
		var size: Vector2 = Vector2(SPOT_BIG if type in BIG_SPOT else SPOT, 0.0) if mark[0] == "spot" else SIZES.get(mark[0], SIZES["enemy"] if mark[0] in ["captain", "helicopter"] else SIZES["other"])
		var k := UNITS + UNITS_MORE * float(map[3])
		_lay(mark[0], Vector2(mark[1].x, -mark[1].z) * k, int(mark[2]), size.x * THIN, size.y, mark[3])
	add_child(_writing)
	for text: Array in TEXTS.get(type, []) if not lesson else []:
		var says := BitmapText.new()
		says.font = "font24"
		says.tint = INK
		says.text_scale = Hud.FONT_SCALE
		says.position = Vector2(text[1], text[2])
		var written := str(Assets.screen("hud")["texts"][LAST_TEXT if stage == LAST and int(text[0]) == 5 else int(text[0])])
		says.text = written % str(spots_left) if written.contains("%s") else written
		_writing.add_child(says)
	add_child(_menu)
	for i in lines.size():
		_entries.append(_text(LINES[lines[i]], Vector2(LINE.x, (i + FIRST) * LINE.y)))
	_entries.append(_text(BACK, BACK_AT))
	_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keys)
	var rows := Controls.rows(false)
	for i in rows.size():
		for k in 3:
			var says := BitmapText.new()
			says.font = "pausemenu"
			says.tint = YELLOW if k == 0 else Color.WHITE
			says.text = rows[i][k]
			says.text_scale = 0.7
			says.middle = true
			says.position = Vector2(KEYS_AT[k], (i + FIRST) * LINE.y)
			_keys.add_child(says)
	_foot()
	resized.connect(_fit)
	_fit()
	_show()


func _piece(name: String) -> Array:
	var file := "models/sheet/%s.glb" % name
	var node := Assets.model(file)
	_view.add_child(node)
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.extra_cull_margin = 1000.0
		for i in mesh.mesh.get_surface_count():
			var flat: BaseMaterial3D = mesh.get_active_material(i).duplicate()
			flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			# behind the board lies a black pane that lets half of the world through
			flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			flat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
			mesh.set_surface_override_material(i, flat)
	var frames: Array = Assets.screen("hud")["sheet"][name]
	var player := Assets.player_of(node) if not frames.is_empty() else null
	if player:
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return [node, player, name, int(frames[0]) if not frames.is_empty() else 0]


func _lay(name: String, at: Vector2, turn: int, size: float, over: float, blinks := false) -> void:
	# the maps are seen by a camera of their own, with another centre: the same as moving them for this one
	var piece := _piece(name)
	var far := float(map[2])
	var beside := (Vector2(map[0], map[1]) - CENTRE) * -far / FOCUS
	var place := at * float(map[3])
	piece[0].transform = Transform3D(Basis(Vector3.BACK, Skater.bams_rad(turn)) * Basis.from_scale(Vector3(size, size, float(map[3]) if over == 0.0 and not name == "spot" else THIN)),
			Vector3(beside.x + place.x, -beside.y + place.y, far + over * float(map[3])))
	_on_map.append(piece + [blinks])


func _text(number: int, at: Vector2) -> BitmapText:
	var says := BitmapText.new()
	says.font = "pausemenu"
	says.tint = YELLOW
	says.text = str(Assets.json("strings")["strings"][number][0])
	says.centered = true
	says.middle = true
	says.position = at
	_menu.add_child(says)
	return says


func _foot() -> void:
	# the bar with the two buttons (FUN_005CD890)
	var bar := ColorRect.new()
	bar.color = Color(0.0, 0.0, 0.0, 0.5)
	bar.position = Vector2(0.0, FOOT - 15.0)
	bar.size = Vector2(1280.0, 30.0)
	_menu.add_child(bar)
	for part: Array in [[SELECT, 320.0, "images/button_a.png"], [RETURN, 960.0, "images/button_b.png"]]:
		var says := _text(part[0], Vector2(float(part[1]) + BESIDE, FOOT + 3.0))
		says.tint = Color.WHITE
		var button := TextureRect.new()
		button.texture = Assets.texture(part[2])
		if button.texture:
			button.position = Vector2(float(part[1]) - says.width_of(says.text) * 0.5 - BESIDE, FOOT - button.texture.get_size().y * 0.5)
		_menu.add_child(button)


func _fit() -> void:
	_view.size = Vector2i(size.max(Vector2(2, 2)))
	for part: Array in [[_writing, Vector2(640.0, 480.0)], [_menu, ROOM], [_keys, ROOM]]:
		var s := minf(size.x / part[1].x, size.y / part[1].y)
		part[0].scale = Vector2(s, s)
		part[0].position = (size - part[1] * s) * 0.5


func _process(delta: float) -> void:
	_time += delta
	_left_over += delta
	while _left_over >= TICK:
		_left_over -= TICK
		tick()


func tick() -> void:
	_ticks += 1
	if state == OPENS and _ticks >= OPEN_TICKS:
		state = MENU
	_show()


func _show() -> void:
	for piece: Array in _pieces:
		_pose(piece, mini(_ticks, piece[3] - 1))
	_writing.visible = state != OPENS
	_menu.visible = state != OPENS
	_keys.visible = state == KEYS
	for piece: Array in _on_map:
		piece[0].visible = state == MAP and (not piece[4] or _ticks % BLINK < BLINK / 2)
		if piece[3] > 0:
			_pose(piece, _ticks % piece[3])
	for i in _entries.size():
		_entries[i].visible = (state in [MAP, KEYS]) == (i == lines.size())
		_swell(_entries[i], state in [MAP, KEYS] or i == line)


func _pose(piece: Array, frame: int) -> void:
	if piece[1] == null:
		return
	var player: AnimationPlayer = piece[1]
	if player.current_animation == "":
		player.play(piece[2] + "_0")
	player.seek(frame * TICK, true)


func _swell(text: BitmapText, chosen: bool) -> void:
	# FUN_005CA8A0, FUN_005CB020
	var s := 1.2 + 0.2 * sin(_time * 8.0) if chosen else 1.0
	text.scale = Vector2(s * minf(1.0, WIDEST / maxf(text.width_of(text.text), 1.0)), s)


func _unhandled_input(event: InputEvent) -> void:
	if state == OPENS or state == ASKS or event.is_echo():
		return
	var step := int(event.is_action_pressed("down")) - int(event.is_action_pressed("up"))
	if state == MENU and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_go_on()
	elif event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		choose()
	elif event.is_action_pressed("back"):
		get_viewport().set_input_as_handled()
		if state == MENU:
			_go_on()
		else:
			state = MENU
			Sound.sfx(Sound.BACK)
	elif state == MENU and step != 0:
		line = posmod(line + step, lines.size())
		Sound.sfx(Sound.MOVE)


func choose() -> void:
	# FUN_005CB1C0
	if state in [MAP, KEYS]:
		state = MENU
		Sound.sfx(Sound.BACK)
		return
	match lines[line]:
		"continue":
			_go_on()
		"map":
			state = MAP
			Sound.sfx(Sound.CONFIRM)
		"options":
			state = KEYS
			Sound.sfx(Sound.CONFIRM)
		"garage", "title", "exit":
			state = ASKS
			_box = MessageBox.new([QUIT], [YES, NO], 1)
			_box.chosen.connect(_answered)
			add_child(_box)


func _answered(number: int) -> void:
	state = MENU
	if number == 0 and lines[line] == "exit":
		get_tree().quit()
	elif number == 0:
		left.emit()


func _go_on() -> void:
	Sound.sfx(Sound.BACK)
	resumed.emit()
