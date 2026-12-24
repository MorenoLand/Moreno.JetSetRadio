class_name OptionsPage
extends MenuPage
# HELP & OPTIONS and the four pages behind it: how to play, the settings, the controls and the credits (FUN_005BF2B0). The texts of the
# first and the last are files of the PC release (assets/texts.json).

signal closed
enum {MAIN, HOW_TO_PLAY, SETTINGS, CONTROLS, CREDITS}

const TITLES := {MAIN: 5, HOW_TO_PLAY: 137, SETTINGS: 139, CONTROLS: 138}
const ENTRIES := [[137, HOW_TO_PLAY], [138, CONTROLS], [139, SETTINGS], [140, CREDITS]]   # FUN_005C0BE0
const ENTRY_AT := Vector2(640.0, 270.0)
const ENTRY_STEP := 100.0
const ENTRY_COLOR := Color8(0xFF, 0xFF, 0)
# FUN_005C09C0: the bar of the volume and the switches below it
const VOLUME_AT := Vector2(640.0, 250.0)
const VOLUME_TEXT := 167
const WAVE_AT := Vector2(-95.0, -2.0)
const VOLUME_STEP := 120.0              # a second, while the stick is held
const SWITCHES := [[168, Settings.CENTER_CAMERA], [176, Settings.GRAFFITI_CAMERA], [169, Settings.INVERT_X], [170, Settings.INVERT_Y]]
const SWITCH_TOP := 400.0
const SWITCH_STEP := 50.0
const ANSWER_X := 250.0
const ANSWERS := [123, 124]
# an entry: half seen until it is chosen, then larger and swelling (FUN_005BB360)
const FAINT := 0.5
const CHANGE := 0.3
const CHOSEN := 1.2
const SWELL := 0.05
const FADE := 0.5
# the text of how to play (FUN_005C4640, FUN_005C3B20): by the style of a block its font and colour
const TEXT_AT := Vector2(100.0, 150.0)
const TEXT_FONTS := ["regular16", "regular20", "regular24"]
const TEXT_COLORS := [Color.WHITE, Color8(0xFF, 0xFF, 0), Color8(0, 0xFF, 0xFF)]
const TEXT_WIDTH := 80
const TEXT_WIDEST := 0x9F
const PARAGRAPH := 50.0
const ROW := 30.0
const SCROLL := 500.0
const TEXT_FOOT := 520.0
# FUN_005BEFF0, FUN_005BFE10
const CREDIT_FONTS := ["font28", "pausemenu", "regular24_credits"]
const CREDIT_COLORS := [Color8(0, 0xFF, 0xFF), Color8(0xFF, 0xFF, 0), Color.WHITE]
const CREDIT_STEP := 45.0
const CREDIT_FROM := 765.0
const CREDIT_SPEED := 100.0
const CREDIT_HASTE := 1000.0

var page := MAIN
var choice := 0
var _body: Control
var _cover := ColorRect.new()
var _entries: Array = []                # each: a control with what belongs to the entry
var _answers: Array = []
var _wave: TextureRect
var _volume := 0.0
var _since := 0.0
var _left := -1                         # the entry that was chosen before
var _dark := 0.0
var _fading := 0.0
var _next: Callable
var _text: Control
var _pen := Vector2.ZERO
var _credits: PackedStringArray
var _rolled := 0.0
var _begun := 0


func setup(margin: float) -> void:
	fit(margin)
	_show(MAIN)
	_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)
	_cover.position = -_beside
	_cover.size = WHOLE + _beside * 2.0


func busy() -> bool:
	return _fading != 0.0


func _show(which: int, chosen := 0) -> void:
	page = which
	choice = chosen
	_since = 0.0
	_left = -1
	_entries = []
	_answers = []
	if _body:
		_body.hide()
		_body.queue_free()
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	move_child(_body, 0)
	_ground("BACKGROUND1.PNG", _body)
	match page:
		MAIN:
			for i in ENTRIES.size():
				_entry(ENTRIES[i][0], "title", ENTRY_AT + Vector2(0.0, ENTRY_STEP * i))
		SETTINGS: _show_settings()
		CONTROLS: _show_controls()
		HOW_TO_PLAY: _show_text()
		CREDITS: _show_credits()
	if page == HOW_TO_PLAY or page == CREDITS:
		_ground("BACKGROUND1_marcos.png", _body)
	if TITLES.has(page):
		_title(word(TITLES[page]), false, _body)
	_foot(page == MAIN or page == SETTINGS, _body)
	_process(0.0)


func _entry(number: int, font: String, at: Vector2) -> Control:
	var entry := Control.new()
	entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.position = at
	_body.add_child(entry)
	_entries.append(entry)
	_centred(word(number), font, ENTRY_COLOR, Vector2.ZERO, entry)
	return entry


func _centred(text: String, font: String, color: Color, at: Vector2, over: Control) -> BitmapText:
	var line := _line(text, font, color, over)
	line.centered = true
	line.middle = true
	line.position = at
	return line


func _show_settings() -> void:
	var bar := _entry(VOLUME_TEXT, "pausemenu", VOLUME_AT)
	var ground := Assets.texture("images/volume_bg.png").get_size()
	var line: BitmapText = bar.get_child(0)
	line.position.y = (ground.y + line.line_height() + BitmapText.EDGE) * 0.5
	_picture("volume_bg.png", Rect2(-ground * 0.5, ground), bar)
	var wave := Assets.texture("images/volume_wave.png").get_size()
	_wave = _picture("volume_wave.png", Rect2(WAVE_AT - Vector2(0.0, wave.y * 0.5), wave), bar)
	for i in SWITCHES.size():
		var entry := _entry(SWITCHES[i][0], "pausemenu", Vector2(VOLUME_AT.x, SWITCH_TOP + SWITCH_STEP * i))
		_answers.append(_centred(word(ANSWERS[Settings.value(SWITCHES[i][1])]), "pausemenu", Color.WHITE, Vector2(ANSWER_X, 0.0), entry))


func _show_controls() -> void:
	# the picture shows the pad; without one the keys are listed
	if not Input.get_connected_joypads().is_empty():
		var size_of := Assets.texture("images/controls_EN.png").get_size()
		_picture("controls_EN.png", Rect2(WHOLE * 0.5 - size_of * 0.5, size_of), _body)
		return
	var rows := Controls.rows()
	for i in rows.size():
		for k in 3:
			var line := _line(rows[i][k], "regular20", ENTRY_COLOR if k == 0 else Color.WHITE, _body)
			line.position = Vector2([220.0, 540.0, 840.0][k], 235.0 + 36.0 * i)


# --- how to play ------------------------------------------------------------------------------------------------

func _show_text() -> void:
	_text = Control.new()
	_text.position.x = TEXT_AT.x
	_body.add_child(_text)
	_pen = Vector2(0.0, TEXT_AT.y)
	var source := str(Assets.json("texts").get("instructions", ""))
	var blocks: Array = []
	var block := {}
	var field := 0
	var said := ""
	var i := 0
	while i < source.length():
		var c := source[i]
		match c:
			"[":
				_write(block, said)
				blocks.append(block)
				i += 1
				block = {"font": "regular16", "color": Color.WHITE, "at": Vector2.ZERO, "width": 0} if block.is_empty() else block.duplicate()
				block["kind"] = source[i] if i < source.length() else ""
				if block["kind"] in ["P", "T"]:
					_pen = Vector2(0.0, _pen.y + PARAGRAPH)
				field = 0
				said = ""
			"]":
				_write(block, said)
				if block.get("kind", "") in ["P", "T"]:
					_pen.x = 0.0
				block = blocks.pop_back() if not blocks.is_empty() else {}
				said = ""
			"|":
				if said != "" and not block.is_empty():
					match field:
						0:
							var style := int(said) if int(said) < TEXT_FONTS.size() else 0
							block["font"] = TEXT_FONTS[style]
							block["color"] = TEXT_COLORS[style]
						1: block["color"] = Color.hex((said.hex_to_int() << 8 | said.hex_to_int() >> 24) & 0xFFFFFFFF)
						2: block["at"].x += float(said)
						3: block["at"].y += float(said)
						4: block["width"] = int(said)
				field += 1
				said = ""
			_: said += c
		i += 1


func _write(block: Dictionary, said: String) -> void:
	said = said.strip_edges()
	if block.is_empty() or said == "":
		return
	var at: Vector2 = block["at"]
	if block["kind"] == "I":
		var picture := Assets.texture("images/" + said)
		if picture:
			_picture(said, Rect2(_pen + at, picture.get_size()), _text)
			_pen.x += picture.get_width()
	elif block["kind"] == "T":
		_line(said, block["font"], block["color"], _text).centered = true
		_text.get_child(-1).position = Vector2(WHOLE.x * 0.5 - TEXT_AT.x, _pen.y + at.y)
	else:
		var widest: int = mini(block["width"], TEXT_WIDEST) if block["width"] > 0 else TEXT_WIDTH
		var from := 0
		var wide := 0.0
		while from < said.length() - 1:
			var to := mini(from + widest, said.length())
			if to < said.length():
				var space := said.rfind(" ", to)
				to = space if space > from else to
			var line := _line(said.substr(from, to - from), block["font"], block["color"], _text)
			line.position = _pen + at
			wide = line.width_of(line.text)
			if to < said.length():
				_pen.y += ROW
			from = to
		if block["kind"] == "L":
			_pen.x += wide


# --- the credits ------------------------------------------------------------------------------------------------

func _show_credits() -> void:
	_text = Control.new()
	_body.add_child(_text)
	_credits = str(Assets.json("texts").get("credits", "")).replace("\r", "").split("\n")
	_rolled = 0.0
	_begun = 0
	_begin_credit()


func _begin_credit() -> void:
	if _begun >= _credits.size():
		return
	var said := _credits[_begun]
	_begun += 1
	var style := 0
	if said.length() > 3 and said[0] == "[":
		style = clampi(int(said[1]), 0, CREDIT_FONTS.size() - 1)
		said = said.substr(3)
	var line := _centred(said, CREDIT_FONTS[style], CREDIT_COLORS[style], Vector2(WHOLE.x * 0.5, CREDIT_FROM), _text)
	line.text_scale = 2.0 if style == 0 else 1.0


func _roll(delta: float) -> void:
	var way := (CREDIT_HASTE if Input.is_action_pressed("confirm") else CREDIT_SPEED) * delta
	for line: Control in _text.get_children():
		line.position.y -= way
		if line.position.y <= -CREDIT_STEP:
			line.queue_free()
	_rolled += way
	if _rolled >= CREDIT_STEP:
		_rolled = 0.0
		_begin_credit()
	if _begun >= _credits.size() and _text.get_child_count() == 0:
		_leave()


# --- every frame ------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_since += delta
	if _fading != 0.0:
		_dark = clampf(_dark + _fading * delta / FADE, 0.0, 1.0)
		_cover.color.a = _dark
		if _dark == 1.0:
			_fading = 0.0
			_dark = 0.0
			_cover.color.a = 0.0
			_next.call()
		elif _dark == 0.0:
			_fading = 0.0
	for i in _entries.size():
		var seen := clampf(_since / CHANGE, 0.0, 1.0)
		var chosen := i == choice
		_entries[i].modulate.a = lerpf(FAINT, 1.0, seen) if chosen else lerpf(1.0, FAINT, seen) if i == _left else FAINT
		_entries[i].scale = Vector2.ONE * (CHOSEN + SWELL * sin(_since * TAU) if chosen else 1.0)
	if busy():
		return
	match page:
		SETTINGS:
			var way := Input.get_axis("left", "right")
			if choice == 0 and absf(way) > 0.0 and delta > 0.0:
				_volume += signf(way) * VOLUME_STEP * delta
				_volume = clampf(_volume, 0.0, Settings.FULL)
				Settings.put(Settings.VOLUME, int(_volume / 2.0) * 2)
			else:
				_volume = Settings.value(Settings.VOLUME)
		HOW_TO_PLAY:
			_text.position.y = clampf(_text.position.y + Input.get_axis("down", "up") * SCROLL * delta, minf(TEXT_FOOT - _pen.y, 0.0), 0.0)
		CREDITS: _roll(delta)
	if page == SETTINGS:
		_wave.scale.x = (Settings.value(Settings.VOLUME) * 0.01 + 1.0) * 0.5



func _fade_to(next: Callable) -> void:
	_fading = 1.0
	_next = next


func _leave() -> void:
	# a page of the dialogs darkens, and the one below it comes out of the dark; how to play has no fade
	if page == MAIN:
		_fade_to(func() -> void: closed.emit())
	elif page == HOW_TO_PLAY:
		_show(MAIN, 0)
	else:
		var before := ENTRIES.map(func(entry: Array) -> int: return entry[1]).find(page)
		_fade_to(func() -> void:
			_show(MAIN, before)
			_dark = 1.0
			_cover.color.a = 1.0
			_fading = -1.0)


func press(event: InputEvent) -> void:
	if event.is_echo() or busy():
		return
	var way := int(event.is_action_pressed("down")) - int(event.is_action_pressed("up"))
	if event.is_action_pressed("back"):
		Sound.sfx(Sound.BACK)
		if page == SETTINGS:
			Settings.store()
		_leave()
	elif _entries.is_empty():
		return
	elif way != 0:
		Sound.sfx(Sound.MOVE)
		_left = choice
		choice = wrapi(choice + way, 0, _entries.size())
		_since = 0.0
	elif event.is_action_pressed("confirm") and page == MAIN:
		Sound.sfx(Sound.CONFIRM)
		var to: int = ENTRIES[choice][1]
		if to == HOW_TO_PLAY:
			_show(to)
		else:
			_fade_to(_show.bind(to))
	elif event.is_action_pressed("confirm") and choice > 0:
		Sound.sfx(Sound.CONFIRM)
		var number: int = SWITCHES[choice - 1][1]
		Settings.put(number, 1 - Settings.value(number))
		_answers[choice - 1].text = word(ANSWERS[Settings.value(number)])
