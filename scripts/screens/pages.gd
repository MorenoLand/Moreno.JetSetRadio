extends Screen
# The pages behind the title menu: help and options (OptionsPage), achievements, leaderboards, bonus. The lists use the texts of the
# PC release (assets/strings.json) in the menu font on the green picture.

var _page := "achievements"
var _options: OptionsPage


func _ready() -> void:
	_page = str(data.get("page", "achievements"))
	if _page == "options":
		_options = OptionsPage.new()
		canvas.add_child(_options)
		_options.setup(canvas.position.x / canvas.scale.x)
		_options.closed.connect(_close)
		return
	var ground := TextureRect.new()
	ground.texture = Assets.texture("images/BACKGROUND1.PNG")
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ground.stretch_mode = TextureRect.STRETCH_SCALE
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(ground)
	root_control.move_child(ground, 0)
	var strings: Array = Assets.json("strings").get("strings", [])
	var title := BitmapText.new()
	title.font = "title"
	title.text_scale = 0.5
	title.tint = Color(1.0, 0.25, 0.25)
	title.position = Vector2(34.0, 16.0)
	title.rotation = deg_to_rad(5.0)
	canvas.add_child(title)
	var lines: Array = []
	match _page:
		"achievements":
			title.text = _text(strings, 3)
			for i in range(31, 60):
				lines.append("%s  -  %s" % [_text(strings, i), _text(strings, i + 30)])
		"leaderboards":
			title.text = _text(strings, 4)
			lines.append(_text(strings, 119))
		"bonus":
			title.text = _text(strings, 6)
			lines.append(_text(strings, 197))
	var y := 120.0
	for line in lines:
		var item := BitmapText.new()
		item.font = "regular16"
		item.text = line
		item.text_scale = 0.5
		item.tint = Color(1.0, 0.95, 0.2)
		item.position = Vector2(40.0, y)
		canvas.add_child(item)
		y += 14.0 if lines.size() > 12 else 26.0


func _text(strings: Array, index: int) -> String:
	if index < strings.size() and strings[index].size() > 0:
		return str(strings[index][0])
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if _options:
		_options.press(event)
	elif event.is_action_pressed("back") or event.is_action_pressed("confirm"):
		_close()


func _close() -> void:
	finished.emit(str(data.get("back", "title")), data.get("back_data", {}))
