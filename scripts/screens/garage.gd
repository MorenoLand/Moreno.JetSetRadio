extends Screen
# The garage. Its first screen is a camera that travels between seven stops of the room, each of them a menu entry; from there the way
# leads over the map of the town or the uptown to the choice of the skater and into the mission. Somebody who wants to join asks as soon
# as the map is opened. The tables come from tools/interface.py; the steps are the tasks 0x21B, 0x21C, 0x219, 0x22A and 0xA01 of the game.

enum {MAIN, MAP, SELECT, ASK, CHAPTER, LISTS, LEAVES, SONGS, PAINTS}
enum {GRAFFITI, NEW_TOWN, TOWN, CHALLENGE, RECORDS, TUNES, SETTINGS}   # the stops

# where on the camera path the stops are, and the frame the path ends with: usually, and while the uptown is new
const STOPS := [[0, 17, 30, 60, 90, 105, 120, 150], [0, 31, 41, 51, 61, 76, 91, 120]]
# per stop: the title, the names to the left and to the right, and the line at the foot
const TITLES := ["3a4", "474", "474", "", "3dc", "4b8", "488"]
const BEFORE := ["4d8", "4c0", "4c0", "4e0", "4e0", "4c8", "4d0"]
const AFTER := ["4e4", "4cc", "4cc", "4cc", "4d4", "4dc", "4c4"]
const LINES := [4, 5, 0, 1, 2, 6, 3]
const ARROWS := "4bc"
# the lists two of the stops open (FUN_005852B0): the title, the entries, their words and the pages behind them
const STEAM := "Steam"
const SYSTEM := 188
enum {LEADERBOARDS, ACHIEVEMENTS, OPTIONS, STAGE_SCORE, BONUS, TO_TITLE = 7}
const LISTED := {RECORDS: [LEADERBOARDS, ACHIEVEMENTS], SETTINGS: [OPTIONS, STAGE_SCORE, BONUS, TO_TITLE]}
const WORDS := {LEADERBOARDS: 4, ACHIEVEMENTS: 3, OPTIONS: 5, STAGE_SCORE: 179, BONUS: 6, TO_TITLE: 9}
const PAGES := {LEADERBOARDS: "leaderboards", ACHIEVEMENTS: "achievements", OPTIONS: "options", BONUS: "bonus"}
const MAP_TITLES := ["49c", "4a4"]
const SELECT_TITLE := "360"
const RIVAL_TITLE := "414"
const SELECT_ARROWS := "374"
const ASK_TITLE := "418"
const ASK_BOX := ["364", "368", "36c", "370"]                       # the ground, YES and NO marked, the words
const ASK_LINES := {3: 35, 4: 41, 5: 36, 7: 38, 8: 40, 9: 37}       # what they say, by who asks
const ASK_LINE := 39
const CHAPTER_LINES := [69, 70, 71]
const CHAPTER_TIME := 90
const CHAPTER_HEIGHT := 228.0
const LINE_HEIGHT := 409.0
const LETTER := 18.0
const BAR := 86.0                       # the black bars slide in within a quarter turn of a sine
const BAR_STEPS := 15
const FADE := 0.04
const TRAVEL := 60.0                    # from one skater to the next: the eye and, quicker, what it looks at
const TRAVEL_STEP := 3.0
const TURN := 15.0
const TURN_STEP := 3.0
# the banks of the garage: 0 its own effects, 1 the greetings, 2 what those say who ask; the greeting comes at a certain tick of the motion
const EFFECTS := 0
const GREETINGS := 1
const DARES := 2
const TRAVELLED := 0
const GREETING_TIMES := {0: 108, 1: 142, 2: 126, 3: 125, 4: 125, 5: 123, 6: 124, 7: 128, 8: 116, 9: 120, 14: 120}
const GREETING_SOUNDS := {0: 0, 1: 1, 2: 3, 3: 8, 4: 2, 5: 5, 6: 7, 7: 4, 8: 9, 9: 6, 14: 10}
const DARE_SOUNDS := {3: 8, 4: 2, 5: 5, 6: 7, 7: 4, 8: 9, 9: 6, 14: 10}
const NEXT_X := 490.0                   # where the name of the next skater stands
const ORDER := [0, 7, 12, 14, 3, 8, 13, 2, 10, 9, 4, 6, 5, 11, 1]   # id -> place in the row
const FOV := 1.2387                     # 12919 in the game's 65536-per-turn units: 71 degrees
const RARE := 0.75                      # the second idle motion comes up one time in four
const PAIR := [3, 6]                    # these two ask together
const PAIR_APART := 5.0
const TEXTS := [31, 32, 33]             # the names of the three abilities, where they stand and the colours
const TEXT_AT := Vector2(376.0, 296.0)
const TEXT_COLORS := [Color8(0xAA, 0, 0), Color8(0xE6, 0xE6, 0), Color8(0, 0x96, 0xFF)]
const TEXT_SCALE := 0.68
const ABILITY := Rect2(524.0, 301.0, 86.0, 18.0)
const ABILITY_ROW := 32.0
const ABILITY_COLOR := Color8(0, 0xDC, 0)

static var _told := [false, false, false]      # the chapters whose name was shown in this run of the game

var _info: Dictionary
var _pictures: Dictionary
var _mode := MAIN
var _next: Callable                     # what follows when the picture is dark
var _cover: ColorRect
var _dark := 1.0
var _fading := -FADE
var _bars := 0
var _opening := 0                       # 1 while the bars slide in, -1 while they slide out
var _clock := 0
var _front: Control
var _line: BitmapText
var _signed: PadText                   # the line with the picture of a button in it
var _signed_text := ""
var _names: Array = []
const SHADOWS := 30.0                  # how long they are (FUN_00462F40)

var _camera: Camera3D
var _light := CameraLight.new()
var _room: Node3D
var _guests := {}
var _bodies := {}                       # id -> [mesh, animation player, name of the motions]
var _stop := TOWN
var _frame := 30.0
var _heading := 0                       # which way the camera travels between the stops
var _enters := false                    # the stop is opened as soon as the camera is there
var _waiting := false
var _map: GarageMap
var _list: ListPage
var _records: GarageRecords
var _songs: GarageTunes
var _paints: GarageGraffiti
var _across := false
var _area := 0
var _mission := 0
var _who := 0
var _rival := -1
var _picking_rival := false
var _player_id := 0
var _from := 0
var _travel := TRAVEL
var _turn := TURN
var _greeting := -1
var _asks: Array = []
var _choice := 0
var _asking := false


func _ready() -> void:
	Sound.tune(0)
	_info = Assets.screen("garage")
	_pictures = _info.get("pictures", {})
	_who = int(data.get("character", 0))
	_build_room()
	_front = Control.new()
	_front.size = PICTURE
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	canvas.add_child(_front)
	_line = _text(1.0, Color8(0xF0, 0xF0, 0xF0))
	for i in TEXTS.size():
		var name := _text(TEXT_SCALE, TEXT_COLORS[i])
		name.text = str(_info["texts"][TEXTS[i]])
		name.position = TEXT_AT + Vector2(0.0, ABILITY_ROW * i)
		_names.append(name)
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(_cover)
	_waiting = not Progress.game.challenge().is_empty()
	var chapter := _untold()
	if chapter >= 0:
		_told[chapter] = true
		_open_chapter(chapter)
	elif data.has("list"):
		_open_list(int(data["list"]), int(data["choice"]))
	else:
		_open_main(NEW_TOWN if _new_town() else TOWN)


func _text(grown: float, color: Color) -> BitmapText:
	var text := BitmapText.new()
	text.font = "font24"
	text.pitch = LETTER
	text.text_scale = grown
	text.tint = color
	canvas.add_child(text)
	return text


func _new_town() -> bool:
	var game := Progress.game
	return game.done[3] and game.characters[3] == Progress.JOINED and not game.done[0x1B] and game.round_number == 0


func _untold() -> int:
	# the name of a chapter of the story is shown once, before its first mission (FUN_0045F5B0, FUN_00460100)
	var done: Array = Progress.game.done
	if not _told[0] and not done[1] or not _told[1] and done[3] and Progress.game.characters[3] != Progress.JOINED \
			or not _told[2] and done[0x1B] and not done[4] and not done[8] and not done[12]:
		return 2 if done[0x1B] else 1 if done[3] else 0
	return -1


func _build_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	_camera = Camera3D.new()
	_camera.near = 0.5
	_camera.far = 3000.0
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(_camera)
	_camera.current = true
	light_scene(world.environment, _camera)
	_room = Assets.model("models/garage.glb")
	if _room == null:
		return
	add_child(_room)
	for body: MeshInstance3D in _room.find_children("*_skin", "MeshInstance3D", true, false):
		if body.name != "room_skin":
			Shadows.spare(body)
	var shadows := Shadows.new()
	add_child(shadows)
	_light.camera = _camera
	shadows.setup(_camera, _light, "", SHADOWS)
	for name in ["uptown", "guest_a", "guest_b", "guest_c"]:
		_guests[name] = _room.find_child(name + "_skin", true, false)
		Assets.play_in(_room, name + "_a")
	for c in _info["characters"]:
		var id := int(c["id"])
		var name := str(c["node"])
		# the body of a character is one skinned mesh next to its joints
		_bodies[id] = [_room.find_child(name + "_skin", true, false), null, name]
		if not c["idle"].is_empty():
			_bodies[id][1] = Assets.play_in(_room, name + "_a", false)
			_bodies[id][1].animation_finished.connect(_idle_over.bind(id))


func _idle_over(_name: StringName, id: int) -> void:
	_play(id, "b" if randf() >= RARE and _entry(id)["idle"].size() > 1 else "a")


func _play(id: int, motion: String, loop := false) -> void:
	var player: AnimationPlayer = _bodies[id][1]
	var name: String = _bodies[id][2] + "_" + motion
	var library := player.get_animation_library("")
	if not library.has_animation(name):
		var clip := Assets.player_of(_room).get_animation(name).duplicate()
		clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
		library.add_animation(name, clip)
	player.play(name)
	player.seek(0.0, true)


func _entry(id: int) -> Dictionary:
	for c in _info["characters"]:
		if int(c["id"]) == id:
			return c
	return {}


func _show_bodies(shown: Callable, uptown: bool, guests: bool) -> void:
	# FUN_00461800, FUN_00461970: who else is around depends on the town the story takes next
	var game := Progress.game
	_guests["uptown"].visible = uptown and game.done[3]
	_guests["guest_a"].visible = guests and not _joined(14) and game.way != 1
	_guests["guest_b"].visible = guests and not _joined(14) and game.way == 1 and game.done[0xB]
	_guests["guest_c"].visible = guests and game.way == 2 and not game.done[6]
	for id in _bodies:
		_bodies[id][0].visible = shown.call(id)
		var shadow := _room.find_child(str(_bodies[id][2]) + "_shadow", true, false)
		if shadow:
			shadow.visible = _bodies[id][0].visible


func _joined(id: int) -> bool:
	return Progress.game.characters[id] == Progress.JOINED


# --- the steps -------------------------------------------------------------------------------------------------

func _begin(mode: int) -> void:
	_mode = mode
	_dark = 1.0
	_fading = -FADE
	_bars = 0
	_opening = 1
	_clock = 0
	if _map and mode != MAP:
		_map.queue_free()
		_map = null
	if _list:
		_list.queue_free()
		_list = null
	if _records:
		_records.queue_free()
		_records = null
	if _songs:
		_songs.queue_free()
		_songs = null
	if _paints:
		_paints.queue_free()
		_paints = null


func _leave(next: Callable) -> void:
	_fading = FADE
	_opening = -1
	_next = next


func _open_chapter(chapter: int) -> void:
	_begin(CHAPTER)
	_line.text = str(_info["texts"][CHAPTER_LINES[chapter]])


func _open_main(stop: int, enters := false) -> void:
	_begin(MAIN)
	_stop = stop
	_enters = enters
	_heading = 0
	_frame = _stops()[_stop]
	_show_bodies(_joined, _joined(3), true)


func _open_map(of_town: bool) -> void:
	_begin(MAP)
	if _map:
		_map.queue_free()
	_map = GarageMap.new()
	canvas.add_child(_map)
	canvas.move_child(_map, 0)
	var offered: Array = Progress.game.town() if of_town else Progress.game.uptown()
	offered.append(Progress.game.round_number != 0)
	if Screen.debug:
		offered.fill(true)
	_map.setup(_info, of_town, offered, _waiting)
	if _waiting:
		Sound.sfx("sys_se_e_s014.ogg")


func _open_list(stop: int, choice := 0) -> void:
	# the page is there at once
	_begin(LISTS)
	_stop = stop
	_dark = 0.0
	_fading = 0.0
	_cover.color.a = 0.0
	_list = ListPage.new()
	canvas.add_child(_list)
	var items: Array = LISTED[stop]
	_list.setup(STEAM if stop == RECORDS else ListPage.word(SYSTEM), items, items.map(func(item: int) -> String: return ListPage.word(WORDS[item])),
			canvas.position.x / canvas.scale.x)
	_list.choice = choice


func _open_records() -> void:
	_begin(LEAVES)
	_records = GarageRecords.new()
	canvas.add_child(_records)
	canvas.move_child(_records, 0)
	_records.setup(_info["texts"], canvas.position.x / canvas.scale.x)


func _open_songs() -> void:
	_begin(SONGS)
	_songs = GarageTunes.new()
	canvas.add_child(_songs)
	canvas.move_child(_songs, 0)
	_songs.setup(_info, canvas.position.x / canvas.scale.x)


func _open_graffiti() -> void:
	_begin(PAINTS)
	_paints = GarageGraffiti.new()
	canvas.add_child(_paints)
	canvas.move_child(_paints, 0)
	_paints.closed.connect(func() -> void: _leave(_open_main.bind(GRAFFITI)))
	_paints.setup(canvas.position.x / canvas.scale.x)


func _open_select(rival := false) -> void:
	_begin(SELECT)
	_picking_rival = rival
	_greeting = -1
	var against: int = Progress.AGAINST.get(Vector2i(_area, _mission), -1)
	if rival:
		_who = against
	else:
		_rival = against
		_who = 0 if _can_pick(0) else _step(0, 1)
	_from = _who
	_travel = TRAVEL
	_turn = TURN
	_show_picks()


func _open_ask() -> void:
	_begin(ASK)
	_waiting = false
	_choice = 0
	_asking = false
	_asks = Progress.game.challenge()
	var asking: Array = PAIR if _asks[0] in PAIR else [_asks[0]]
	_show_bodies(func(id: int) -> bool: return id in asking, false, false)
	var spot: Dictionary = _info["challenge"]
	for id in asking:
		_play(id, "dance", true)
		_stand(id, _vector(spot["position"]) + Vector3(PAIR_APART * (asking.find(id) * 2 - 1) if asking.size() > 1 else 0.0, 0.0, 0.0), spot["turn"])


func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _stand(id: int, at: Vector3, turn: Array) -> void:
	# a character is placed by the root of its joints; the mesh follows
	var bones := _bodies[id][0].get_parent() as Skeleton3D
	var root := bones.find_bone(_bodies[id][2])
	bones.set_bone_pose_position(root, at)
	bones.set_bone_pose_rotation(root, Quaternion(turn[0], turn[1], turn[2], turn[3]))


func _say(bank: int, number: int) -> void:
	var listing: Dictionary = Assets.json("audio/sfx")
	Sound.sfx(Sound.of_bank(int(listing["garage"][str(bank)]), number))


func _launch() -> void:
	Sound.silence()
	if Achievements.PLAYED.has(_player_id):
		Achievements.give(Achievements.PLAYED[_player_id])
	finished.emit("loading", {"character": _player_id, "stage": Progress.STAGES[_area], "mission": Progress.member_of(_area, _mission), "rival": _rival})


# --- the first screen --------------------------------------------------------------------------------------------

func _stops() -> Array:
	return STOPS[int(_new_town())]


func _travel_to(way: int) -> void:
	var hidden := [CHALLENGE, TOWN if _new_town() else NEW_TOWN]
	var before := _stop
	_stop = wrapi(_stop + way, 0, SETTINGS + 1)
	while _stop in hidden:
		_stop = wrapi(_stop + way, 0, SETTINGS + 1)
	_start_travel(way, before)
	_say(EFFECTS, TRAVELLED)


func _start_travel(way: int, before: int) -> void:
	_heading = way
	_opening = -1
	if way < 0 and before == GRAFFITI:
		_frame = _stops()[SETTINGS + 1]


func _tick_main() -> void:
	if _heading != 0:
		var goal: float = _stops()[SETTINGS + 1 if _heading > 0 and _stop == GRAFFITI else _stop]
		_frame = move_toward(_frame, goal, 1.0)
		if _frame == goal:
			_frame = _stops()[_stop]
			_heading = 0
			_opening = 1
	elif _enters and _bars == BAR_STEPS and _fading == 0.0:
		_enters = false
		_enter_stop()
	var path: Dictionary = _info["main"][int(_new_town())]
	_look_along(path, _frame)


func _enter_stop() -> void:
	match _stop:
		TOWN: _leave(_open_map.bind(true))
		NEW_TOWN: _leave(_open_map.bind(false))
		CHALLENGE: _leave(_open_ask)
		RECORDS, SETTINGS: _leave(_open_list.bind(_stop))
		TUNES: _leave(_open_songs)
		GRAFFITI: _leave(_open_graffiti)


func _look_along(path: Dictionary, frame: float) -> void:
	var at := clampi(int(frame), 0, path["position"].size() - 1)
	var eye := _vector(path["position"][at])
	_camera.look_at_from_position(eye, _vector(path["target"][at]), Vector3.UP)
	_camera.rotate_object_local(Vector3.BACK, -_between(path["roll_frames"], path["roll"], frame))
	_camera.fov = Assets.vertical_fov(_between(path["fov_frames"], path["fov"], frame))


func _between(frames: Array, values: Array, frame: float) -> float:
	var k := 0
	while k + 1 < frames.size() and float(frames[k + 1]) <= frame:
		k += 1
	var next := mini(k + 1, frames.size() - 1)
	return lerpf(values[k], values[next], clampf((frame - float(frames[k])) / maxf(float(frames[next]) - float(frames[k]), 1.0), 0.0, 1.0))


# --- the choice of the skater -----------------------------------------------------------------------------------

func _can_pick(id: int) -> bool:
	return _joined(id) and id != (_player_id if _picking_rival else _rival)


func _step(id: int, way: int) -> int:
	var place: int = ORDER[id]
	for i in ORDER.size():
		place = wrapi(place + way, 0, ORDER.size())
		if _can_pick(ORDER.find(place)):
			break
	return ORDER.find(place)


func _show_picks() -> void:
	_show_bodies(func(id: int) -> bool:
		if id == _who or _greeting >= 0:
			return id == _who
		return _can_pick(id) and not (_who == 0 and _joined(7) and id in [8, 9]) and not (_who == 9 and id == 3), true, _greeting < 0)


func _move_pick(way: int) -> void:
	_from = _who
	_who = _step(_who, way)
	_travel = 0.0
	_turn = 0.0
	_opening = -1
	_say(EFFECTS, TRAVELLED)


func _pick() -> void:
	Sound.sfx(Sound.CONFIRM)
	_travel = TRAVEL
	_turn = TURN
	_opening = -1
	if _entry(_who).get("greeting_path") == null:
		_leave(_picked)
		return
	_greeting = 0
	_play(_who, "greeting")
	_stand(_who, _vector(_entry(0)["position"]), _entry(0)["turn"])
	_show_picks()


func _picked() -> void:
	if _picking_rival:
		_rival = _who
		_launch()
		return
	_player_id = _who
	if _rival >= 0:
		_open_select(true)
	else:
		_launch()


func _tick_select() -> void:
	if _greeting >= 0:
		var c := _entry(_who)
		_greeting += 1
		if _greeting == GREETING_TIMES[_who]:
			_say(GREETINGS, GREETING_SOUNDS[_who])
		_look_along(c["greeting_path"], minf(_greeting, float(c["greeting_path"]["frames"]) - 1.0))
		if _greeting >= int(c["greeting"]) and _fading == 0.0:
			_leave(_picked)
		return
	if _travel < TRAVEL:
		_travel = minf(_travel + TRAVEL_STEP, TRAVEL)
		_turn = minf(_turn + TURN_STEP, TURN)
		if _travel == TRAVEL * 0.5:
			_opening = 1
			_show_picks()
	var a: Dictionary = _info["cameras"][ORDER[_from]]
	var b: Dictionary = _info["cameras"][ORDER[_who]]
	_camera.look_at_from_position(_vector(a["position"]).lerp(_vector(b["position"]), _travel / TRAVEL),
			_vector(a["target"]).lerp(_vector(b["target"]), _turn / TURN), Vector3.UP)
	_camera.fov = Assets.vertical_fov(FOV)


# --- somebody asks to join -------------------------------------------------------------------------------------

func _tick_ask() -> void:
	var path: Dictionary = _info["challenge"]["path"]
	_look_along(path, _clock % int(path["frames"]))


func _answer(yes: bool) -> void:
	if not yes:
		_leave(_open_main.bind(TOWN, true))
		return
	_area = _asks[1]
	_mission = _asks[2]
	_rival = -1
	if _asks[0] in PAIR:
		_player_id = PAIR[1]
		_rival = 0
		_leave(_launch)
	else:
		_leave(_open_select)


# --- every tick ------------------------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	_clock += 1
	_dark = clampf(_dark + _fading, 0.0, 1.0)
	_cover.color.a = _dark
	_bars = clampi(_bars + _opening, 0, BAR_STEPS)
	match _mode:
		MAIN: _tick_main()
		SELECT: _tick_select()
		ASK: _tick_ask()
		MAP: _map.tick()
		LEAVES: _records.tick()
		SONGS: _songs.tick()
		PAINTS: _paints.tick()
	if _dark == 0.0 and _fading < 0.0:
		_fading = 0.0
		if _mode == MAP and _map.notice:
			_leave(_go_to_challenge)
		elif _mode == ASK:
			_say(DARES, DARE_SOUNDS[_asks[0]])
		elif _mode == SONGS:
			_songs.begin()
		elif _mode == SELECT and _picking_rival:
			_pick()
	elif _mode == CHAPTER and _fading == 0.0 and _clock > CHAPTER_TIME:
		_leave(_open_main.bind(NEW_TOWN if _new_town() else TOWN))
	elif _dark == 1.0 and _fading > 0.0:
		_fading = 0.0
		_next.call()
	_layout()


func _go_to_challenge() -> void:
	_open_main(TOWN)
	var before := _stop
	_stop = CHALLENGE
	_enters = true
	_start_travel(1, before)


func _busy() -> bool:
	return _fading != 0.0 or _enters


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or _busy():
		return
	var way := int(event.is_action_pressed("right")) - int(event.is_action_pressed("left"))
	var yes := event.is_action_pressed("confirm")
	var no := event.is_action_pressed("back")
	match _mode:
		MAIN:
			if _heading != 0:
				return
			if way != 0:
				_travel_to(way)
			elif yes:
				Sound.sfx(Sound.CONFIRM)
				_enter_stop()
			elif no:
				Sound.sfx(Sound.BACK)
				_leave(func() -> void: finished.emit("title", {}))
		MAP: _input_map(event, yes, no)
		LISTS: _input_list(event, yes, no)
		LEAVES: _input_records(event, no)
		SONGS: _input_songs(way, no)
		PAINTS: _paints.press(event)
		SELECT:
			if _greeting >= 0:
				if yes:
					_leave(_picked)
			elif yes and not _picking_rival:
				_pick()
			elif no and not _picking_rival and _travel == TRAVEL:
				Sound.sfx(Sound.BACK)
				_leave(_open_ask if not _asks.is_empty() else _open_map.bind(_area < 3))
			elif way != 0 and not _picking_rival and _travel == TRAVEL:
				_move_pick(way)
		ASK: _input_ask(way, yes, no)


func _input_map(event: InputEvent, yes: bool, no: bool) -> void:
	if no:
		Sound.sfx(Sound.BACK)
		_leave(_open_main.bind(NEW_TOWN if _new_town() else TOWN))
		return
	if yes and _map.choice >= 0:
		Sound.sfx(Sound.CONFIRM)
		if _map.leads_across():
			_leave(_open_map.bind(not _map.town))
			return
		var row: Array = (Progress.TOWN if _map.town else Progress.UPTOWN)[_map.choice]
		_area = row[0]
		_mission = row[1]
		_asks = []
		_leave(_open_select)
		return
	for direction in GarageMap.DIRECTIONS:
		if event.is_action_pressed(direction) and _map.move(direction):
			Sound.sfx(Sound.MOVE)
			return


func _input_list(event: InputEvent, yes: bool, no: bool) -> void:
	var way := int(event.is_action_pressed("down")) - int(event.is_action_pressed("up"))
	if no:
		Sound.sfx(Sound.BACK)
		_open_main(_stop)
	elif yes:
		Sound.sfx(Sound.CONFIRM)
		match _list.item():
			STAGE_SCORE: _open_records()
			TO_TITLE: finished.emit("title", {})
			var item: finished.emit("pages", {"page": PAGES[item], "back": "garage", "back_data": {"character": data.get("character", 0), "list": _stop, "choice": _list.choice}})
	elif way != 0 and _list.move(way):
		Sound.sfx(Sound.MOVE)


func _input_records(event: InputEvent, no: bool) -> void:
	var way := int(event.is_action_pressed("down")) - int(event.is_action_pressed("up"))
	if no and _records.ready_to_leave():
		Sound.sfx(Sound.BACK)
		_leave(_open_main.bind(SETTINGS))
	elif way != 0 and _records.move(way):
		Sound.sfx(Sound.MOVE)


func _input_songs(way: int, no: bool) -> void:
	if no and _songs.ready_to_leave():
		Sound.sfx(Sound.BACK)
		Sound.tune(GarageTunes.AFTER)
		_leave(_open_main.bind(TUNES))
	elif way != 0:
		_songs.move(way)


func _input_ask(way: int, yes: bool, no: bool) -> void:
	var pair: bool = _asks[0] in PAIR
	if not _asking:
		if yes:
			Sound.sfx(Sound.CONFIRM)
			if pair:
				_answer(true)
			else:
				_asking = true
		elif no and not pair:
			Sound.sfx(Sound.BACK)
			_answer(false)
	elif yes:
		Sound.sfx(Sound.CONFIRM if _choice == 0 else Sound.BACK)
		_answer(_choice == 0)
	elif no:
		Sound.sfx(Sound.BACK)
		_asking = false
	elif way != 0:
		Sound.sfx(Sound.MOVE)
		_choice = int(way > 0)


# --- what is drawn over it -------------------------------------------------------------------------------------

func _slide() -> float:
	# how far the bars are still out
	return BAR * (1.0 - sin(PI * 0.5 * _bars / BAR_STEPS))


func _layout() -> void:
	var line := _line.text
	match _mode:
		MAIN: line = str(_info["texts"][LINES[_stop]])
		MAP: line = _map.line()
		SELECT, LISTS, LEAVES, SONGS, PAINTS: line = ""
		ASK: line = str(_info["texts"][ASK_LINES.get(int(_asks[0]), ASK_LINE)])
	var signed := line if line.contains("$b") else ""
	if signed + str(Controls.pad()) != _signed_text:
		_signed_text = signed + str(Controls.pad())
		if _signed:
			_signed.queue_free()
		_signed = PadText.of(signed, Vector2.ZERO, 1.5, _line.tint) if signed != "" else null
		if _signed:
			canvas.add_child(_signed)
	_line.visible = _signed == null
	_line.text = line
	var wide := PadText.width_of(line, 1.5) if _signed else line.length() * LETTER
	_line.position = Vector2((PICTURE.x - wide) * 0.5, CHAPTER_HEIGHT if _mode == CHAPTER else LINE_HEIGHT + _slide())
	if _signed:
		_signed.position = _line.position
	for name in _names:
		name.visible = _card()
	_front.queue_redraw()


func _card() -> bool:
	return _mode == SELECT and _greeting < 0 and _travel == TRAVEL and _fading <= 0.0


func _put(slot: String, at := Vector2.ZERO) -> void:
	if slot != "":
		PictureParts.draw(_front, _pictures[slot], at)


func _draw_front() -> void:
	var up := Vector2(0.0, -_slide())
	var margin: float = canvas.position.x / canvas.scale.x
	if _mode == CHAPTER:
		_front.draw_rect(Rect2(-margin, 0.0, PICTURE.x + margin * 2.0, PICTURE.y), Color.BLACK)
		return
	if _mode in [LISTS, LEAVES, SONGS, PAINTS]:
		return
	for top in [up.y, PICTURE.y - BAR - up.y]:
		_front.draw_rect(Rect2(-margin, top, PICTURE.x + margin * 2.0, BAR), Color.BLACK)
	match _mode:
		MAIN:
			for slot in [TITLES[_stop], BEFORE[_stop], AFTER[_stop], ARROWS] if _stop != CHALLENGE else []:
				_put(slot, up)
		MAP: _put(MAP_TITLES[int(not _map.town)], up)
		SELECT: _draw_select(up)
		ASK:
			_put(ASK_TITLE, up)
			if _asking:
				for slot in [ASK_BOX[0], ASK_BOX[1 + _choice], ASK_BOX[3]]:
					_put(slot)


func _draw_select(up: Vector2) -> void:
	_put(RIVAL_TITLE if _picking_rival else SELECT_TITLE, up)
	_put(SELECT_ARROWS, -up)
	var shown := _who if _travel >= TRAVEL * 0.5 else _from
	_name_plate(_info["plates"][shown], -up)
	_name_plate(_info["tags"][_step(shown, -1)], -up)
	var next: Dictionary = _info["tags"][_step(shown, 1)]
	_name_plate(next, -up + Vector2(NEXT_X - float(next["x"]), 0.0))
	if _card():
		var row := 0
		for ability in _abilities(_who):
			_front.draw_rect(Rect2(ABILITY.position + Vector2(0.0, ABILITY_ROW * row), Vector2(ABILITY.size.x * ability, ABILITY.size.y)), ABILITY_COLOR)
			row += 1


func _name_plate(info: Variant, at: Vector2) -> void:
	if info == null:
		return
	var sheet := Assets.texture(str(info["sheet"]))
	var uv: Array = info["uv"]
	var whole := sheet.get_size()
	_front.draw_texture_rect_region(sheet, Rect2(at + Vector2(info["x"], info["y"]), Vector2(info["w"], info["h"])),
			Rect2(uv[0] * whole.x, uv[1] * whole.y, (uv[2] - uv[0]) * whole.x, (uv[3] - uv[1]) * whole.y))


func _abilities(id: int) -> Array:
	# power, technique and graffiti out of the figures of the skater (FUN_00462AD0)
	var words: Array = Assets.json("physics")["characters"][id]["i"]
	var real := PackedInt32Array(words.slice(0, 0x2A)).to_byte_array().to_float32_array()
	return [int(words[0]) / 150.0, ((1.0 - real[0x13] / real[0x1A]) * real[0x29] + real[0x28]) * 2.3, (int(words[3]) - int(words[2]) * 30 + 80) * 0.01]
