class_name GarageRecords
extends Control
# The best results: a leaf for each area with a tab for its chapters, its races and its two kinds of tagging against the clock
# (FUN_0047F870, FUN_00480D30, FUN_0047FE60). The parts are models in front of a camera, the letters lie over them.
enum {OPENING, OPEN, SCROLLING}
const PICTURE := Vector2(640.0, 480.0)
const DISTANCE := 450.0
const AWAY := 44.0
const FORWARD := 0.25                   # the chosen tab stands out by this much
const FACES := [Vector2(-2.3, 0.85), Vector2(-2.3, -5.0), Vector2(-2.3, -10.6), Vector2(-2.3, -16.3), Vector2(-2.3, -21.9)]
const FACE_SCALE := 0.91
const TABS := 4                         # of a leaf
const GROUPS := 3                       # leaves on the screen
const LEVELS := 5
const UPTOWN_AT := 3                    # the chapter that opens the last two leaves
const FEW := [0, 4]                     # tabs with four rows and a sheet for them
const LETTER := 18.0
const LETTER_SCALE := 2.0 / 3.0
const NAMES := 8                        # texts of the garage: the chapters, the ranks, the areas
const RANKS := 52
const AREAS := 58
const LATE := {12: 63, 16: 64}          # the leaves with one chapter
const CHAPTERS := {0: 1, 4: 5, 8: 9, 12: 0x16, 16: 0x1B}
const RANK_COLORS := [0x0096D2, 0x3CA028, 0xA0DC1E, 0xFFC800, 0xFF8200, 0xFF5A00]
const BLUE := 0x00A2FF
const YELLOW := 0xF0F000
const SHADOW := Color8(0, 0, 0x64)
const TITLE := Vector2(120.0, 90.0)
const SHARE_END := 310.0
const STORY_ROWS := [Vector2(90.0, 125.0), Vector2(90.0, 180.0), Vector2(90.0, 236.0), Vector2(90.0, 295.0), Vector2(90.0, 354.0)]
const ROWS := [Vector2(86.0, 126.0), Vector2(90.0, 184.0), Vector2(90.0, 238.0), Vector2(90.0, 296.0), Vector2(90.0, 354.0)]
const NUMBER_SCALE := [0.75, 0.7, 0.7, 0.7, 0.7]
const ROW_SCALE := [1.0, 0.8, 0.8, 0.8, 0.8]
const STORY_SCALE := 0.8
const VALUE_END := [168.0, 134.0, 134.0, 134.0, 134.0]
const LAP_END := 36.0

var tab := 0
var _state := OPENING
var _clock := 0
var _scroll := 0.0
var _speed := 1.0
var _info: Dictionary
var _texts: Array
var _all: Node3D
var _moving: Node3D
var _models := {}
var _faces: Array = []
var _letters := Control.new()


func _init() -> void:
	size = PICTURE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(texts: Array, margin: float) -> void:
	_texts = texts
	_info = Assets.screen("records")
	var ground := TextureRect.new()
	ground.texture = Assets.texture("images/BACKGROUND1.PNG")
	ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ground.stretch_mode = TextureRect.STRETCH_SCALE
	ground.position = Vector2(-margin, 0.0)
	ground.size = PICTURE + Vector2(margin * 2.0, 0.0)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)
	var view := ModelView.new()
	add_child(view)
	view.setup(DISTANCE, margin)
	_all = Node3D.new()
	_all.position.z = -AWAY
	view.stage.add_child(_all)
	_moving = Node3D.new()
	_all.add_child(_moving)
	for key in ["ground", "opening", "single", "double", "arrows", "groups", "tabs"]:
		for number in _info[key]:
			_model(int(number), _moving if key in ["groups", "tabs"] else _all)
	_letters.size = PICTURE
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_letters)
	_show_parts()


func _model(number: int, parent: Node3D) -> Node3D:
	if _models.has(number):
		_models[number].reparent(parent, false)
		return _models[number]
	var node := Assets.model("models/records/%03x.glb" % number)
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		mesh.extra_cull_margin = 1000.0
	parent.add_child(node)
	_models[number] = node
	return node


func leaf() -> int:
	return tab / TABS


func whole() -> bool:
	return Progress.game.done[UPTOWN_AT] or Screen.debug


## Goes to another tab; false while the page is still moving.
func move(way: int) -> bool:
	if _state != OPEN:
		return false
	var before := leaf()
	var count := TABS * (LEVELS if whole() else GROUPS)
	_speed = 2.0 if whole() and (tab + way < 0 or tab + way >= count) else 1.0
	tab = wrapi(tab + way, 0, count)
	if whole() and leaf() != before and float(_info["scroll"][leaf()]) != _scroll:
		_state = SCROLLING
	_show_parts()
	return true


func ready_to_leave() -> bool:
	return _state == OPEN


func tick() -> void:
	_clock += 1
	if _state == OPENING and _clock >= int(_info["frames"][_info["clips"]["%03x" % int(_info["opening"][0])][0]]):
		_state = OPEN
		_show_parts()
	elif _state == SCROLLING:
		_scroll = move_toward(_scroll, float(_info["scroll"][leaf()]), _speed)
		if _scroll == float(_info["scroll"][leaf()]):
			_state = OPEN
			_show_parts()
	_moving.position.y = _scroll
	_pose()


func _show_parts() -> void:
	for number in _models:
		_models[number].visible = false
	var first := int(_info["first"][leaf()]) if whole() else 0
	var shown: Array = _info["opening"] if _state == OPENING else _info["ground"] + _info["single" if tab in FEW else "double"]
	if _state == OPEN:
		shown = shown + _info["groups"].slice(first, first + GROUPS) + _info["tabs"].slice(first * TABS, (first + GROUPS) * TABS)
	elif _state == SCROLLING:
		shown = shown + _info["groups"] + _info["tabs"]
	if _state != OPENING and whole():
		shown = shown + (_info["arrows"].slice(0, 1) if first > 0 else []) + (_info["arrows"].slice(1) if first < 2 else [])
	for number in shown:
		_models[int(number)].visible = true
	for list in [_info["groups"], _info["tabs"]]:
		for i in list.size():
			_models[int(list[i])].position.z = FORWARD if _chosen(list, i) else 0.0
	for old in _faces + _letters.get_children():
		old.queue_free()
	_faces.clear()
	if _state != OPENING:
		_write()
	_pose()


func _chosen(list: Array, i: int) -> bool:
	return _state != OPENING and i == (leaf() if list == _info["groups"] else tab)


func _pose() -> void:
	if _state == OPENING:
		for number in _info["opening"]:
			_play(int(number), 0, _clock)
		return
	for list in [_info["groups"], _info["tabs"]]:
		for i in list.size():
			_play(int(list[i]), 1, _clock if _chosen(list, i) else -1)
	for number in _info["arrows"]:
		_play(int(number), 0, _clock)


# a frame of a clip of a part, -1 for the part as it is
func _play(number: int, clip: int, frame: int) -> void:
	var clips: Array = _info["clips"]["%03x" % number]
	var name: String = clips[mini(clip, clips.size() - 1)]
	var player := Assets.player_of(_models[number])
	if player == null or not player.has_animation(name) or not _models[number].visible:
		return
	if frame < 0:
		player.stop()
		for skeleton in _models[number].find_children("*", "Skeleton3D", true, false):
			skeleton.reset_bone_poses()
		return
	player.assigned_animation = name
	player.seek(frame % int(_info["frames"][name]) / 30.0, true)


func _put(text: String, at: Vector2, grown: float, color: int, right := false) -> void:
	var left := at - Vector2(text.length() * LETTER * LETTER_SCALE * grown if right else 0.0, 0.0)
	for shadow in [true, false]:
		var line := BitmapText.new()
		line.font = "font24"
		line.pitch = LETTER
		line.text_scale = LETTER_SCALE * grown
		line.tint = SHADOW if shadow else Color.hex(color << 8 | 0xFF)
		line.text = text
		line.position = left.floor() + (Vector2.ONE if shadow else Vector2.ZERO)
		_letters.add_child(line)


func _write() -> void:
	var kind := tab % TABS
	_put(str(_texts[AREAS + leaf()]), TITLE, STORY_SCALE, BLUE)
	_put(str(int(Progress.game.percent[leaf()])), Vector2(SHARE_END, TITLE.y), STORY_SCALE, BLUE, true)
	for i in TABS if tab in FEW else LEVELS:
		var entry: Array = Progress.game.results[leaf()][kind][i]
		var value := int(entry[0])
		var grown: float = STORY_SCALE if kind == 0 else ROW_SCALE[i]
		var at: Vector2 = STORY_ROWS[i] if kind == 0 else ROWS[i]
		if value != 0:
			var rank := int(entry[1])
			_put(str(_texts[RANKS + rank]), at + (Vector2(185.0, 0.0) if kind == 0 else Vector2(165.0 if i == 0 else 163.0, -2.0)), grown, RANK_COLORS[rank])
			var face := Assets.model("models/records/%03x.glb" % int(_info["faces"][int(entry[2])]))
			face.scale = Vector3.ONE * FACE_SCALE
			face.position = Vector3(FACES[i].x, FACES[i].y, 0.0)
			_all.add_child(face)
			_faces.append(face)
		if kind != 0:
			_put(str(i + 1), at, NUMBER_SCALE[i], BLUE)
		elif Progress.game.done[CHAPTERS[tab] + (0 if tab in LATE else i)] or Screen.debug:
			if tab in LATE and i > 0:
				return
			_put(str(_texts[LATE.get(tab, NAMES + tab + i)]), at, grown, BLUE)
		var says := str(value) if kind != 1 else "-" if value == 0 else "LAP %3d.%02d" % [value / 100, value % 100]
		_put(says, at + (Vector2(200.0, 25.0) if kind == 0 else Vector2((36.0 if i == 0 else 66.0) + VALUE_END[i] + (LAP_END if kind == 1 else 0.0), 22.0 if i == 0 else 20.0)), grown, YELLOW, true)
