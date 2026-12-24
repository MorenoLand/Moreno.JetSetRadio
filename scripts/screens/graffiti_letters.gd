class_name GraffitiLetters
extends Control
# Makes a graffiti of up to seven letters (task 0x224: FUN_0047B970, FUN_0047CB80, FUN_0047CAE0): they are typed, pulled into shape, moved,
# sized and turned, seen through one of four lenses and covered with a pattern. What comes of it lies between the painted layers.
enum {TYPE, SHAPE, TOOLS, MOVE, SIZE, TURN, LENS, PATTERN, ASK}
enum {DO_LETTER, DO_PAINT, DO_BACK, DO_TOOLS, ALL_SHAPES}                       # the choices while the shape is changed
enum {DO_MOVE, DO_SIZE, DO_TURN, DO_LENS, DO_PATTERN, TO_PAINT, TO_SHAPE, DO_SAVE, WHOLE, EACH, FIRST_LETTER, RESET = 17, FIRST_THING}   # and at the tools
const ROOM := 7
# the keys, fifteen a row: _ none, { a third of a wide one, [ a half, ~ belongs to the one after it
const LATIN := "{{{{{{{{{{{{{{{1234567890_____ABCDEFGHIJ_____KLMNOPQRST~!?[[UVWXYZ____{{{[["
const KANA := "{{{{{{{{{{{{{{{アイウエオナニヌネノラリルレロカキクケコハヒフヘホワヲン__サシスセソマミムメモー!?[[タチツテトヤユヨ゛゜{{{[["
const VOICED := {"カ": "ガ", "キ": "ギ", "ク": "グ", "ケ": "ゲ", "コ": "ゴ", "サ": "ザ", "シ": "ジ", "ス": "ズ", "セ": "ゼ", "ソ": "ゾ", "タ": "ダ", "チ": "ヂ", "ツ": "ヅ", "テ": "デ", "ト": "ド",
		"ハ": "バ", "ヒ": "ビ", "フ": "ブ", "ヘ": "ベ", "ホ": "ボ"}
const HALF_VOICED := {"ハ": "パ", "ヒ": "ピ", "フ": "プ", "ヘ": "ペ", "ホ": "ポ"}
const ROW := 15
const KEYS := 75
const TO_LATIN := 0
const TO_KANA := 3
const ONE_BACK := 6
const ONE_ON := 9
const CUT := 12
const OUT := 58
const FREEHAND := 70
const ON := 73
const KEY_AT := Vector2(65.0, 268.0)
const KEY_STEP := 34.0
const LENSES := [45.0, 75.0, 100.0, 120.0]
const LENS_PARTS := ["084", "08c", "090", "088"]
const CIRCLE_LENS := 60.0
const PATTERNS := 128
const NARROW := 0.75                    # a lens spans this share more than the picture is wide
const FAR := 50.0
const SCREEN := 1280.0                  # the first size is found for a screen as wide as this
const GROW := 30.0                      # so many steps double the size
const PULL := 4.0
const SHIFT_END := Vector3(80.0, 20.0, 50.0)
const SMALLEST := -60.0
const LARGEST := 60.0
const LARGEST_WHOLE := 120.0
const MARKER := 0.25
const DEGREE := 65536.0 / 360.0
const VIEW_AT := {TYPE: Vector2(320.0, 160.0), SHAPE: Vector2(224.0, 176.0)}
const SMALL_VIEW_AT := Vector2(208.0, 176.0)
const CIRCLE := Rect2(436.0, 110.0, 160.0, 160.0)
const CIRCLE_REACH := 80.0
const GREEN := 0x00DC00
const GRAY := 0x969696
const DARK := 0x00003C
const FRAME_COLOR := Color8(0x78, 0x78, 0x78)
const COVER := Rect2(537.0, 410.0, 66.0, 33.0)
const COVER_COLOR := Color8(0xFF, 0xD6, 0)
const TITLE := Vector2(368.0, 34.0)
const HELP := Vector2(320.0, 296.0)
const TYPE_HELP := Vector2(320.0, 232.0)
const STICK_HELP := Vector2(96.0, 74.0)
const NUMBER := Vector2(320.0, 400.0)
const LINE := Vector2(158.0, 388.0)
const LINE_STEP := 48.0
const GLYPH := 24.0
const HELP_COLOR := Color8(0xF0, 0xF0, 0xF0)
const ASK_LINES := {TYPE: [50, 51, 55, 56], SHAPE: [50, 51]}
const PANELS := {TOOLS: ["058", "078", ""], MOVE: ["050", "070", "17c"], SIZE: ["050", "070", "144"], TURN: ["05c", "07c", "100"], LENS: ["054", "074", "0fc"], PATTERN: ["058", "078", ""]}
const TITLES := {TOOLS: [11, 12, 13, 14, 15, 5, 16, 17], MOVE: 11, SIZE: 12, TURN: 13, LENS: 14, PATTERN: 15}
const HELPS := {TOOLS: 22, LENS: 25, PATTERN: 26}
const HELD := 15
const AGAIN := 3
const WAYS := {"left": Vector2i.LEFT, "right": Vector2i.RIGHT, "up": Vector2i.UP, "down": Vector2i.DOWN}
enum {TYPED = 2, TAKEN = 3, KEPT = 4}   # of the garage's effects

signal over                             # back to the choice of a size
signal paints(picture: Image)
signal keeps(picture: Image)

var mode := TYPE
var choice := TO_LATIN
var letters: Array[Dictionary] = []
var chosen := 0                         # a letter; as many as there are: all of them together
var lens := 0
var pattern := 0
var painted: Callable                   # the pictures of the layers under and over the letters
var _whole := {}
var _place := 0                         # where the next letter goes
var _kana := false
var _kept := 0                          # the letter to come back to
var _touched := false                   # moved by hand: a new shape does not set them out again
var _from := TYPE
var _yes := false
var _busy := false
var _before := []
var _covers := {}
var _size := 0
var _wide: Vector2
var _info: Dictionary
var _lines: Array = []
var _held := ""
var _ticks := 0
var _view: Dictionary
var _close: Dictionary
var _print: Dictionary
var _marker := ArrayMesh.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(info: Dictionary, of_size: int) -> void:
	_info = info
	_size = of_size
	_wide = GarageGraffiti.SIZES[of_size]
	_whole = _fresh("")
	LetterModel.build(_marker, _info["marker"], PackedFloat32Array([1.0]))
	_view = _stage(3)
	_close = _stage(1)
	_print = _stage(0)
	_print["port"].size = Vector2i(_wide)
	_begin()
	_write()


static func _fresh(name: String) -> Dictionary:
	return {"name": name, "to": Vector2.ZERO, "shares": LetterModel.shares(Vector2.ZERO), "shift": Vector3.ZERO, "turn": Vector3.ZERO, "grown": Vector3.ZERO, "mesh": ArrayMesh.new()}


# FUN_004766E0
func _begin() -> void:
	mode = TYPE
	choice = TO_KANA if _kana else TO_LATIN
	_place = mini(_place, letters.size())
	chosen = _place
	_kept = 0
	lens = 0
	_touched = false
	_whole["to"] = Vector2.ZERO
	for letter in letters:
		letter["to"] = Vector2.ZERO
		_shape(letter)
	_set_out()
	_turn_back()
	_fit()


# --- where they stand -----------------------------------------------------------------------------------------

func _shape(letter: Dictionary) -> void:
	letter["shares"] = LetterModel.shares(letter["to"])
	LetterModel.build(letter["mesh"], LetterModel.letter(letter["name"])["parts"], letter["shares"])


# FUN_004761B0: side by side, each as wide as it is round
func _set_out() -> void:
	var reach := 0.0
	for letter in letters:
		reach += LetterModel.radius(letter["name"], letter["shares"])
	var at := -reach
	_whole["shift"] = Vector3.ZERO
	for letter in letters:
		var radius := LetterModel.radius(letter["name"], letter["shares"])
		letter["shift"] = Vector3(at + radius, 0.0, 0.0)
		at += radius * 2.0


# FUN_004762D0
func _fit() -> void:
	var reach := 0.0
	var high := 0.0
	for letter in letters:
		var radius := LetterModel.radius(letter["name"], letter["shares"])
		reach += radius
		high = maxf(high, radius)
		letter["grown"] = Vector3.ZERO
	_whole["grown"] = Vector3.ZERO
	if letters.is_empty():
		return
	var seen := NARROW * SCREEN / (2.0 * tan(deg_to_rad(LENSES[lens]) * 0.5)) / FAR
	var share := minf(_wide.x * 0.5 / (seen * reach), _wide.y * 0.5 / (seen * high)) * 1.6
	_whole["grown"] = Vector3.ONE * (log(share) / log(2.0) * GROW)


# FUN_00476620
func _turn_back() -> void:
	for one in letters + [_whole]:
		one["turn"] = Vector3.ZERO


static func _grown(steps: Vector3) -> Vector3:
	return Vector3(pow(2.0, steps.x / GROW), pow(2.0, steps.y / GROW), pow(2.0, steps.z / GROW))


static func _stands(one: Dictionary, more := 1.0) -> Transform3D:
	var turn: Vector3 = one["turn"] * TAU / 65536.0
	return Transform3D(Basis(Vector3.BACK, turn.z) * Basis(Vector3.UP, turn.y) * Basis(Vector3.RIGHT, turn.x) * Basis.from_scale(_grown(one["grown"]) * more), one["shift"])


# --- what is done ---------------------------------------------------------------------------------------------

func press(event: InputEvent) -> void:
	if _busy:
		return
	if _by_stick() and (event is InputEventJoypadMotion or event is InputEventKey and event.physical_keycode in GraffitiPainter.STICK_KEYS):
		return
	if mode == ASK:
		_answer(event)
	elif event.is_action_pressed("map") and mode in [MOVE, SIZE, TURN]:
		_undo()
	elif event.is_action_pressed("back"):
		_back()
	elif event.is_action_pressed("confirm"):
		_choose()
	else:
		for way: String in WAYS:
			if event.is_action_pressed(way):
				_held = "" if event is InputEventJoypadMotion else way
				_ticks = 0
				_move(WAYS[way], true)
				break
	_write()


func _by_stick() -> bool:
	return mode in [MOVE, SIZE, TURN] or mode == SHAPE and choice >= ALL_SHAPES and choice != ALL_SHAPES + 1 + ROOM


func _move(way: Vector2i, first: bool) -> void:
	match mode:
		TYPE:
			_to_key(way)
			return
		SHAPE:
			_to_shape(way.x, first)
		TOOLS, MOVE, SIZE, TURN:
			_to_thing(way.x, first)
		LENS:
			# FUN_004784E0: the four lenses and behind them the way back to the first
			if way.x < 0 and choice != FIRST_THING:
				choice = FIRST_THING + LENSES.size() - 1 if choice == RESET else choice - 1
				Sound.sfx(Sound.MOVE)
			elif way.x > 0:
				choice = RESET if choice in [RESET, FIRST_THING + LENSES.size() - 1] else choice + 1
				Sound.sfx(Sound.MOVE)
			lens = choice - FIRST_THING if choice >= FIRST_THING else lens
		PATTERN:
			if way.x != 0:
				pattern = posmod(pattern + way.x, PATTERNS)
				choice = FIRST_THING + pattern
				Sound.sfx(Sound.MOVE)


static func _wide_as(key: String) -> int:
	return 2 if key == "[" else 3 if key == "{" else 1


# FUN_00476880
func _to_key(way: Vector2i) -> void:
	var keys := KANA if _kana else LATIN
	if way.x < 0:
		choice = choice + ROW - 1 if choice % ROW == 0 else choice - _wide_as(keys[choice - 1])
		while keys[choice] == "_":
			choice = choice + ROW - 1 if choice % ROW == 0 else choice - _wide_as(keys[choice - 1])
		while keys[choice] == "~":
			choice -= 1
	elif way.x > 0:
		choice = _after(keys, choice)
		while keys[choice] == "_":
			choice = _after(keys, choice)
	if way.y != 0:
		choice = posmod(choice + way.y * ROW, KEYS)
		while keys[choice] == "_":
			choice = posmod(choice + way.y * ROW, KEYS)
	while keys[choice] == "~":
		choice += 1
	match _wide_as(keys[choice]):
		2: choice = OUT if choice < ON else ON
		3: choice = FREEHAND if choice >= FREEHAND else mini(choice / 3 * 3, CUT)
	if way != Vector2i.ZERO:
		Sound.sfx(Sound.MOVE)


static func _after(keys: String, from: int) -> int:
	var first := from / ROW * ROW
	var next := from + _wide_as(keys[from])
	return next if next < first + ROW else first


# FUN_00477370
func _to_shape(way: int, first: bool) -> void:
	var last := ALL_SHAPES + letters.size()
	var before := choice
	var end := ALL_SHAPES + 1 + ROOM
	if way < 0:
		if choice in [DO_PAINT, DO_BACK, DO_TOOLS] or first and choice > ALL_SHAPES and choice < end:
			choice -= 1
		elif first and choice == end:
			choice = last
	elif way > 0:
		if choice < DO_TOOLS:
			choice += 1
		elif first and choice > DO_TOOLS:
			choice = choice + 1 if choice < last else end
	if choice != before:
		Sound.sfx(Sound.MOVE)
	_take_shape()


func _take_shape() -> void:
	if choice >= ALL_SHAPES:
		chosen = letters.size() if choice == ALL_SHAPES else choice - ALL_SHAPES - 1 if choice <= ALL_SHAPES + ROOM else -1
	if choice == ALL_SHAPES:
		_give_shape(_whole)
		if not _touched:
			_lay_out()


func _give_shape(one: Dictionary) -> void:
	for letter in letters if is_same(one, _whole) else [one]:
		letter["to"] = one["to"]
		_shape(letter)


# FUN_00477CC0
func _to_thing(way: int, first: bool) -> void:
	var before := choice
	if way < 0:
		if choice in range(DO_SIZE, WHOLE):
			choice -= 1
		elif first and choice == RESET:
			choice = letters.size() + EACH
		elif first and choice > WHOLE:
			choice = WHOLE if choice == FIRST_LETTER and mode != TURN else choice - 1
	elif way > 0:
		if choice < DO_SAVE:
			choice += 1
		elif first and choice >= WHOLE and choice != RESET:
			choice = RESET if choice >= letters.size() + EACH else FIRST_LETTER if choice == WHOLE and mode != TURN else choice + 1
	if choice != before:
		Sound.sfx(Sound.MOVE)
		_take_thing()


func _take_thing() -> void:
	if choice >= WHOLE:
		chosen = letters.size() if choice == WHOLE else letters.size() + 1 if choice == EACH else -1 if choice == RESET else choice - FIRST_LETTER
		_before = _taken().map(func(one: Dictionary) -> Array: return [one["shift"], one["grown"], one["turn"]])


## The letters the stick works on, or all of them as one thing.
func _taken() -> Array:
	if chosen == letters.size() + 1:
		return letters
	return [_whole] if chosen == letters.size() else [letters[chosen]] if chosen >= 0 and chosen < letters.size() else []


func _undo() -> void:
	var taken := _taken()
	for i in mini(taken.size(), _before.size()):
		taken[i][["shift", "grown", "turn"][mode - MOVE]] = _before[i][mode - MOVE]


func _choose() -> void:
	match mode:
		TYPE:
			_press_key()
		SHAPE:
			match choice:
				DO_LETTER:
					choice = ALL_SHAPES + 1 + chosen if chosen >= 0 and chosen < letters.size() else ALL_SHAPES
					_take_shape()
				DO_PAINT:
					_hand_over(paints)
				DO_BACK:
					_ask()
					return
				DO_TOOLS:
					_kept = maxi(chosen, 0)
					_touched = true
					_to_tools(DO_MOVE)
				ALL_SHAPES + 1 + ROOM:
					_whole["to"] = Vector2.ZERO
					for letter in letters:
						letter["to"] = Vector2.ZERO
						_shape(letter)
					_lay_out()
				_:
					choice = DO_LETTER
					return
			Sound.sfx(Sound.CONFIRM)
		LENS:
			if choice == RESET:
				lens = 0
				Sound.sfx(Sound.CONFIRM)
			else:
				_to_tools(DO_LENS)
		PATTERN:
			_to_tools(DO_PATTERN)
		_:
			_use_thing()


func _use_thing() -> void:
	match choice:
		DO_MOVE, DO_SIZE, DO_TURN:
			mode = MOVE + choice
			choice = WHOLE
			_take_thing()
		DO_LENS:
			mode = LENS
			choice = FIRST_THING + lens
		DO_PATTERN:
			mode = PATTERN
			choice = FIRST_THING + pattern
		TO_PAINT:
			_hand_over(paints)
		TO_SHAPE:
			_back()
			return
		DO_SAVE:
			_hand_over(keeps)
			_effect(KEPT)
			return
		RESET:
			match mode:
				MOVE: _set_out()
				SIZE: _fit()
				TURN: _turn_back()
			chosen = letters.size()
		_:
			_to_tools(mode - MOVE)
			return
	Sound.sfx(Sound.CONFIRM)


func _to_tools(at: int) -> void:
	mode = TOOLS
	chosen = -1
	choice = at


func _back() -> void:
	match mode:
		TYPE:
			if choice in [ONE_BACK, ONE_ON]:
				if _place > 0:
					_place -= 1
					letters.remove_at(_place)
					_after_typing(TAKEN)
			elif choice == OUT:
				_ask()
			else:
				choice = OUT
		SHAPE:
			if choice == DO_BACK:
				_ask()
			else:
				choice = DO_LETTER if choice > DO_TOOLS else DO_BACK
		TOOLS:
			if choice != TO_SHAPE:
				choice = TO_SHAPE
				return
			mode = SHAPE
			choice = DO_LETTER
			chosen = mini(_kept, letters.size())
			Sound.sfx(Sound.BACK)
		LENS:
			_to_tools(DO_LENS)
		PATTERN:
			_to_tools(DO_PATTERN)
		_:
			_to_tools(mode - MOVE)


func _press_key() -> void:
	var keys := KANA if _kana else LATIN
	match choice:
		TO_LATIN: _kana = false
		TO_KANA: _kana = true
		ONE_BACK, ONE_ON:
			var to := clampi(_place + (-1 if choice == ONE_BACK else 1), 0, mini(letters.size(), ROOM - 1))
			if to == _place:
				return
			_place = to
		CUT:
			if _place < letters.size():
				letters.remove_at(_place)
				_after_typing(TAKEN)
			return
		OUT:
			_ask()
			return
		FREEHAND:
			_hand_over(paints)
		ON:
			if letters.is_empty():
				return
			mode = SHAPE
			choice = DO_LETTER
			chosen = letters.size()
		_:
			_type(keys[choice])
			return
	Sound.sfx(Sound.CONFIRM)


func _type(key: String) -> void:
	if key in "゛゜":
		var at := _place if _place < letters.size() else _place - 1
		var other: String = "" if at < 0 else (VOICED if key == "゛" else HALF_VOICED).get(letters[at]["name"], "")
		if other != "":
			letters[at]["name"] = other
			_shape(letters[at])
			_after_typing(TYPED)
	elif letters.size() < ROOM:
		var letter := _fresh(key)
		_shape(letter)
		letters.insert(_place, letter)
		_place = mini(_place + 1, ROOM - 1)
		_after_typing(TYPED)


func _after_typing(effect: int) -> void:
	chosen = _place
	_lay_out()
	_effect(effect)


func _lay_out() -> void:
	_set_out()
	_fit()


static func _effect(number: int) -> void:
	Sound.sfx(Sound.of_bank(int(Assets.json("audio/sfx")["garage"]["0"]), number))


func _ask() -> void:
	_from = mode
	mode = ASK
	_yes = false
	Sound.sfx(Sound.BACK)


# FUN_00478DE0
func _answer(event: InputEvent) -> void:
	if event.is_action_pressed("left") or event.is_action_pressed("right"):
		_yes = event.is_action_pressed("left")
		Sound.sfx(Sound.MOVE)
	elif event.is_action_pressed("back") and _yes:
		_yes = false
	elif event.is_action_pressed("confirm") and _yes:
		Sound.sfx(Sound.CONFIRM)
		if _from == TYPE:
			over.emit()
		else:
			_begin()
	elif event.is_action_pressed("confirm") or event.is_action_pressed("back"):
		Sound.sfx(Sound.BACK)
		mode = _from
		choice = OUT if mode == TYPE else DO_LETTER


## The letters as a picture, in the four bits a part the painter works with; black is nothing.
func _hand_over(to: Signal) -> void:
	_busy = true
	var picture := Image.create_empty(int(_wide.x), int(_wide.y), false, Image.FORMAT_RGBA8)
	if DisplayServer.get_name() != "headless":
		_show_in(_print, _wide, 1.0, false)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var seen: Image = _print["port"].get_texture().get_image()
		for y in picture.get_height():
			for x in picture.get_width():
				var color := seen.get_pixel(x, y)
				if color.a > 0.5 and color.r8 | color.g8 | color.b8 > 15:
					picture.set_pixel(x, y, Color8((color.r8 >> 4) * 17, (color.g8 >> 4) * 17, (color.b8 >> 4) * 17))
	_busy = false
	to.emit(picture)


# --- the stick ------------------------------------------------------------------------------------------------

func tick() -> void:
	if _busy:
		return
	if _by_stick():
		var stick := GraffitiPainter.tilted()
		var pulled := GraffitiPainter.pulled()
		_bend(Vector3(stick.x, -stick.y, (pulled.x - pulled.y) / 255.0))
	if _held != "" and Input.is_action_pressed(_held):
		_ticks += 1
		if _ticks > HELD:
			_ticks -= AGAIN
		if _ticks == HELD:
			_move(WAYS[_held], false)
			_write()
	else:
		_held = ""
	queue_redraw()


func _bend(by: Vector3) -> void:
	match mode:
		SHAPE:
			# FUN_00477370
			if by.x == 0.0 and by.y == 0.0:
				return
			for one in _taken():
				one["to"] = (one["to"] + Vector2(by.x, -by.y) * PULL / CIRCLE_REACH).limit_length()
				_give_shape(one)
			if not _touched:
				_lay_out()
		MOVE:
			# FUN_0047BB10: a letter goes as far on the screen as all of them would
			for one in _taken():
				var by_one := by * 0.5 if is_same(one, _whole) else by * 0.5 / _grown(_whole["grown"])
				one["shift"] = (one["shift"] + by_one).clamp(-SHIFT_END, SHIFT_END)
		SIZE:
			# FUN_0047BF10
			for one in _taken():
				one["grown"] = (one["grown"] + by).clamp(Vector3.ONE * SMALLEST, Vector3.ONE * (LARGEST_WHOLE if is_same(one, _whole) else LARGEST))
		TURN:
			# FUN_0047C210: a degree a tick
			for one in _taken():
				one["turn"] += (Vector3(by.y, by.x, by.z) * DEGREE).round()


# --- what is seen ---------------------------------------------------------------------------------------------

## A view of its own that holds the letters.
func _stage(layer_of: int) -> Dictionary:
	var port := SubViewport.new()
	port.own_world_3d = true
	port.transparent_bg = true
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS if layer_of > 0 else SubViewport.UPDATE_DISABLED
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.5
	camera.far = 1000.0
	port.add_child(camera)
	var all := Node3D.new()
	port.add_child(all)
	add_child(port)
	return {"port": port, "camera": camera, "all": all}


func _material(picture: String, color: Color) -> StandardMaterial3D:
	if _covers.has(picture + str(color)):
		return _covers[picture + str(color)]
	var material := StandardMaterial3D.new()
	_covers[picture + str(color)] = material
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = Assets.texture(picture) if picture != "" else null
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _model(mesh: ArrayMesh, parts: Array, covered: bool) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	for i in mini(parts.size(), mesh.get_surface_count()):
		model.set_surface_override_material(i, _material("ui/patterns/%03d_%d.png" % [pattern, int(parts[i]["picture"])], Color.WHITE) if covered
				else _material("", Color.hex(int(parts[i]["color"]) << 8 | 0xFF)))
	return model


# FUN_00473470, FUN_00473B20, FUN_004741F0
func _show_in(stage: Dictionary, wide: Vector2, sharp: float, marked: bool, only := -1) -> void:
	var port: SubViewport = stage["port"]
	port.size = Vector2i((wide * sharp).round())
	if port.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		port.render_target_update_mode = SubViewport.UPDATE_ONCE
	var half := tan(deg_to_rad(CIRCLE_LENS if only >= 0 else LENSES[lens]) * 0.5) / NARROW
	stage["camera"].fov = rad_to_deg(atan(half) * 2.0)
	var all: Node3D = stage["all"]
	for child in all.get_children():
		child.free()
	if only >= 0:
		all.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -FAR))
		all.add_child(_model(letters[only]["mesh"], LetterModel.letter(letters[only]["name"])["parts"], true))
		return
	# on the small picture more than one letter comes out larger
	all.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -FAR)) * _stands(_whole, 0.6 * letters.size() if _size == Graffiti.SMALL and letters.size() > 1 else 1.0)
	for letter in letters:
		var model := _model(letter["mesh"], LetterModel.letter(letter["name"])["parts"], true)
		model.transform = _stands(letter)
		all.add_child(model)
	if marked and not letters.is_empty():
		var marker := _model(_marker, _info["marker"], false)
		if chosen >= 0 and chosen < letters.size():
			marker.transform = _stands(letters[chosen], MARKER * (0.8 if mode == TYPE else 1.0))
		else:
			marker.transform = Transform3D(Basis.from_scale(Vector3.ONE * MARKER * 0.8), Vector3(letters.back()["shift"].x + 2.4, 0.0, 0.0))
		all.add_child(marker)


func _write() -> void:
	for line in _lines:
		line.queue_free()
	_lines.clear()
	var texts: Array = _info["texts"]
	match mode:
		TYPE:
			_center(texts[{OUT: 6, FREEHAND: 5, ON: 7}.get(choice, 4)], TITLE)
			_center(texts[18], TYPE_HELP, 0.75)
		SHAPE:
			_center(texts[{DO_PAINT: 5, DO_BACK: 9, DO_TOOLS: 10}.get(choice, 8)], TITLE)
			if choice == DO_LETTER:
				_center(texts[20], HELP, 0.75)
			elif choice >= ALL_SHAPES and choice != ALL_SHAPES + 1 + ROOM:
				_say(texts[19], STICK_HELP, 0.75, HELP_COLOR)
		ASK:
			_center(texts[49], TITLE)
			var y := GraffitiPainter.ASK_Y
			for number in ASK_LINES[_from]:
				_center(texts[number], Vector2(HELP.x, y), 1.0, HELP_COLOR)
				y += GraffitiPainter.ASK_STEP
		_:
			_center(texts[TITLES[TOOLS][choice] if mode == TOOLS else TITLES[mode]], TITLE)
			if HELPS.has(mode):
				_center(texts[HELPS[mode]], HELP, 0.75)
			elif choice != RESET:
				_say(texts[23], STICK_HELP, 0.75, HELP_COLOR)
			if mode == PATTERN:
				_center("NO.%03d" % (pattern + 1), NUMBER, 1.0, HELP_COLOR)
	queue_redraw()


func _say(text: String, place: Vector2, grown := 1.0, color := Color.WHITE) -> void:
	_lines.append(PadText.of(text, place, grown, color))
	add_child(_lines.back())


func _center(text: String, place: Vector2, grown := 1.0, color := Color.WHITE) -> void:
	_say(text, Vector2(place.x - PadText.width_of(text, grown) * 0.5, place.y).floor(), grown, color)


func _part(slot: String, place := Vector2.ZERO, color := -1) -> void:
	var parts: Array = _info["pictures"][slot]
	PictureParts.draw(self, parts if color < 0 else PictureParts.tinted(parts, color), place)


func _draw() -> void:
	_part("014")
	match mode:
		TYPE: _draw_keys()
		SHAPE: _draw_shapes()
		ASK: _draw_question()
		_: _draw_tools()


func _draw_view(place: Vector2, wide: Vector2, marked: bool) -> void:
	_show_in(_view, wide, get_global_transform().get_scale().x, marked)
	draw_texture_rect(_view["port"].get_texture(), Rect2(place - wide * 0.5, wide), false)


## The letters while their shape is changed: smaller, beside the circle.
func _draw_close(marked: bool) -> void:
	var wide := _wide * NARROW
	var place: Vector2 = SMALL_VIEW_AT if _size == Graffiti.SMALL else VIEW_AT[SHAPE]
	_draw_view(place, wide, marked)
	draw_rect(Rect2(place - wide * 0.5, wide), FRAME_COLOR, false, 1.0)


# FUN_00478F50
func _draw_keys() -> void:
	_part("01c")
	_draw_view(VIEW_AT[TYPE], _wide, true)
	# the PC release leaves out two of the parts; the signs of the keys lie on the mark
	PictureParts.draw(self, _info["pictures"]["048"].slice(0, -1) if _kana else _info["pictures"]["038"])
	var wide := _wide_as((KANA if _kana else LATIN)[choice])
	_part(["03c", "040", "044"][wide - 1], KEY_AT + Vector2(choice % ROW, choice / ROW) * KEY_STEP, -1 if wide == 1 else GREEN)
	if letters.is_empty() and choice != ON:
		_part("040", KEY_AT + Vector2(ON % ROW, ON / ROW) * KEY_STEP, GRAY)
	PictureParts.draw(self, _info["pictures"]["098"].slice(0, 1) + _info["pictures"]["098"].slice(2) if _kana else _info["pictures"]["094"])
	_part("020")


# FUN_00479740
func _draw_shapes() -> void:
	_part("024")
	_part("0ac")
	var pulls := choice >= ALL_SHAPES
	var end := choice == ALL_SHAPES + 1 + ROOM
	if pulls:
		_part("0b0")
		_part("06c", Vector2(-330.0, 0.0), 0xFFFFFF)
		_part("0a0", Vector2.ZERO, GREEN if choice == ALL_SHAPES else DARK)
	if end or choice in [DO_BACK, DO_TOOLS]:
		_part("068", Vector2(67.0, 83.0) if end else Vector2(0.0 if choice == DO_BACK else 67.0, 0.0), GREEN)
	elif not pulls:
		_part("06c", Vector2(-330.0 if choice == DO_LETTER else 0.0, 0.0), GREEN)
	_part("0b4")
	if not pulls:
		draw_rect(COVER, COVER_COLOR)
	_draw_close(pulls)
	if chosen >= 0 and chosen < letters.size():
		_show_in(_close, CIRCLE.size, get_global_transform().get_scale().x, false, chosen)
		draw_texture_rect(_close["port"].get_texture(), CIRCLE, false)
	_part("02c")
	if pulls:
		var one: Dictionary = letters[chosen] if chosen >= 0 and chosen < letters.size() else _whole
		_part("0bc", CIRCLE.get_center() + one["to"] * CIRCLE_REACH)
		_draw_line()


# FUN_0047A420
func _draw_tools() -> void:
	_part("024")
	_part(PANELS[mode][0])
	if mode != TOOLS:
		for i in 5:
			if mode != MOVE + i:
				_part("064", Vector2(40.0 * i, 0.0), GRAY)
		_part("06c", Vector2.ZERO, GRAY)
		_part("068", Vector2.ZERO, GRAY)
		_part("068", Vector2(67.0, 0.0), GRAY)
	if choice < TO_PAINT:
		_part("064", Vector2(40.0 * choice, 0.0), GREEN)
	elif choice == TO_PAINT:
		_part("06c", Vector2.ZERO, GREEN)
	elif choice in [TO_SHAPE, DO_SAVE, RESET]:
		_part("068", {TO_SHAPE: Vector2.ZERO, DO_SAVE: Vector2(67.0, 0.0), RESET: Vector2(67.0, 83.0)}[choice], GREEN)
	_part(PANELS[mode][1])
	var place := Rect2(GarageGraffiti.MIDDLE - _wide * 0.5, _wide)
	var under: Array = painted.call() if painted.is_valid() else []
	if under.size() > 0:
		draw_texture_rect(under[0], place, false)
	_draw_view(GarageGraffiti.MIDDLE, _wide, mode in [MOVE, SIZE, TURN] and chosen >= 0 and chosen < letters.size())
	if under.size() > 1:
		draw_texture_rect(under[1], place, false)
	draw_rect(place, FRAME_COLOR, false, 1.0)
	_part("02c")
	if PANELS[mode][2] != "":
		_part(PANELS[mode][2])
	if mode == LENS:
		_part("080")
		if choice >= FIRST_THING:
			_part(LENS_PARTS[lens])
	elif mode == PATTERN:
		_part("0a8")
		_draw_thumb()
	elif mode != TOOLS:
		_part("0a0", Vector2.ZERO, GREEN if choice == WHOLE else DARK)
		if mode == TURN:
			_part("09c", Vector2.ZERO, GREEN if choice == EACH else DARK)
		_draw_line()


func _draw_thumb() -> void:
	# the first one is the last of the second sheet
	var part: Dictionary = _info["pictures"]["0a4"].back()
	var uv: Array = part["uv"]
	var number := 63 if pattern == 0 else (pattern - 1) % 64
	var sheet := Assets.texture(_info["thumbs"][1 if pattern == 0 or pattern > 64 else 0])
	var whole := sheet.get_size() * Vector2(uv[2], uv[3])
	draw_texture_rect_region(sheet, Rect2(part["place"][0], part["place"][1], part["place"][2], part["place"][3]), Rect2(Vector2(number % 8, number / 8) * whole, whole))


## The letters in a row, the one that is worked on larger, all of them if they are.
func _draw_line() -> void:
	for i in letters.size():
		var large := chosen == i or chosen >= letters.size()
		draw_texture_rect_region(Assets.texture("ui/signs.png"), Rect2(LINE + Vector2(i * LINE_STEP, 0.0) + (Vector2(-10.0, 0.0) if large else Vector2(2.0, 12.0)), Vector2.ONE * GLYPH * (1.5 if large else 1.0)),
				PadText.cell(_glyph(letters[i]["name"])), Color.hex((GREEN if chosen == i else DARK) << 8 | 0xFF))


static func _glyph(name: String) -> int:
	# the sheet follows the order of the wide letters
	var code := name.unicode_at(0)
	if name in "?!":
		return 8 if name == "?" else 9
	if name == "ー":
		return 27
	return 207 + code - 0x30 if code < 0x3A else 224 + code - 0x41 if code < 0x5B else 288 + code - 0x30A1 + int(code >= 0x30E0)


# FUN_004749D0
func _draw_question() -> void:
	_part("018")
	if _from == TYPE:
		_draw_view(VIEW_AT[TYPE], _wide, false)
	else:
		_part("0b8")
		_draw_close(false)
	_part("04c")
	_part("134", GraffitiPainter.ASK_AT)
	_part("068", GraffitiPainter.ASK_MARKS[0 if _yes else 1], GREEN)
	_part("13c", GraffitiPainter.ASK_AT)
