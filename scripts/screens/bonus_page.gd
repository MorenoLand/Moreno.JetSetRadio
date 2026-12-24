class_name BonusPage
extends MenuPage
# The bonus menu (FUN_005BD6C0): a film and seven songs beside each other, which slide to the middle. A song that is not there yet has a lock.
signal closed
const STEP := 440.0
const SLIDES := 5.0                     # how much of the way is left goes by in a second
const NEAR := 0.1
const FRAME := Vector2(400.0, 300.0)
const FRAME_COLOR := Color8(0x20, 0x20, 0x20, 0x80)
const YELLOW := Color8(0xFF, 0xFF, 0)
const FILM := "videos/Awakening.ogv"
const FAINT := 0.5
const CHANGE := 0.3
const CHOSEN := 1.2
const SWELL := 0.05

var choice := 0
var film: VideoStreamPlayer
var _items: Array[Control] = []
var _slid := 0.0
var _since := 0.0
var _left := -1
var _dark: ColorRect


func setup(margin: float) -> void:
	fit(margin)
	_ground("BACKGROUND1.PNG")
	_item("video001.png", word(197))
	for tune: Array in Achievements.TUNES:
		_item("jsrf_us.png" if Achievements.has(tune[0]) else "locked.png", tune[1])
	_title(word(6), false)
	_foot(true)
	Sound.silence()
	_process(0.0)


func _item(picture: String, text: String) -> void:
	# FUN_005BAFA0: the picture fills the frame as far as its shape lets it, the words are below
	var item := Control.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(item)
	var frame := ColorRect.new()
	frame.color = FRAME_COLOR
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(frame)
	frame.position = -FRAME * 0.5
	frame.size = FRAME
	var whole := Assets.texture("images/" + picture).get_size()
	whole *= minf(FRAME.x / whole.x, FRAME.y / whole.y)
	_picture(picture, Rect2(-whole * 0.5, whole), item)
	var line := _line(text, "pausemenu", YELLOW, item)
	line.centered = true
	line.middle = true
	line.position.y = (FRAME.y + line.line_height()) * 0.5
	_items.append(item)


func _process(delta: float) -> void:
	_since += delta
	_slid = 0.0 if absf(_slid) < NEAR else _slid * maxf(1.0 - SLIDES * delta, 0.0)
	for i in _items.size():
		var seen := clampf(_since / CHANGE, 0.0, 1.0)
		_items[i].position = WHOLE * 0.5 + Vector2(STEP * (i - choice) + _slid, 0.0)
		_items[i].modulate.a = lerpf(FAINT, 1.0, seen) if i == choice else lerpf(1.0, FAINT, seen) if i == _left else FAINT
		_items[i].scale = Vector2.ONE * (CHOSEN + SWELL * sin(_since * TAU) if i == choice else 1.0)


func press(event: InputEvent) -> void:
	if event.is_echo():
		return
	var no := event.is_action_pressed("back")
	if film:
		if no or event.is_action_pressed("confirm"):
			Sound.sfx(Sound.BACK)
			_end_film()
		return
	var way := int(event.is_action_pressed("right")) - int(event.is_action_pressed("left"))
	var to := clampi(choice + way, 0, _items.size() - 1)
	if no:
		Sound.sfx(Sound.BACK)
		closed.emit()
	elif to != choice:
		Sound.sfx(Sound.MOVE)
		_slid += STEP * (to - choice)
		_left = choice
		choice = to
		_since = 0.0
	elif event.is_action_pressed("confirm"):
		_open()


func _open() -> void:
	if choice > 0:
		# FUN_005BCE90
		var tune: Array = Achievements.TUNES[choice - 1]
		var there := Achievements.has(tune[0])
		Sound.sfx(Sound.CONFIRM if there else Sound.BACK)
		if there:
			Sound.song("audio/sounds/" + str(tune[2]))
		return
	Sound.sfx(Sound.CONFIRM)
	var file := Assets.path(FILM)
	if not FileAccess.file_exists(file):
		return
	Sound.silence()
	_dark = ColorRect.new()
	_dark.color = Color.BLACK
	_dark.position = -_beside
	_dark.size = WHOLE + _beside * 2.0
	add_child(_dark)
	film = VideoStreamPlayer.new()
	var stream := VideoStreamTheora.new()
	stream.file = file
	film.stream = stream
	film.expand = true
	film.size = WHOLE
	film.finished.connect(_end_film)
	add_child(film)
	film.play()


func _end_film() -> void:
	# FUN_005BD4D0
	film.queue_free()
	_dark.queue_free()
	film = null
