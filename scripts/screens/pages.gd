extends Screen
# The pages behind the title menu and the lists of the garage: help and options, the achievements, the leaderboards and the bonus.
const BOARDS := "leaderboards"
const BOARDS_TITLE := 4
const NO_BOARDS := 120                  # loading them failed, and whether to try again
const AGAIN := [124, 123]

var _page: MenuPage


func _ready() -> void:
	var which := str(data.get("page", "achievements"))
	_page = {"options": OptionsPage, "achievements": AchievementsPage, "bonus": BonusPage}.get(which, MenuPage).new()
	canvas.add_child(_page)
	var margin := canvas.position.x / canvas.scale.x
	if which == BOARDS:
		_page.fit(margin)
		_page._ground("BACKGROUND1.PNG")
		_page._title(MenuPage.word(BOARDS_TITLE), false)
		_page._foot(false)
		_ask()
		return
	_page.setup(margin)
	_page.closed.connect(_close)


func _ask() -> void:
	# FUN_005C7BA0: there is no service that keeps the results of others
	var box := MessageBox.new([NO_BOARDS], AGAIN, 1)
	root_control.add_child(box)
	box.chosen.connect(func(number: int) -> void: _ask() if number == 0 else _close())


func _unhandled_input(event: InputEvent) -> void:
	if _page.has_method("press"):
		_page.press(event)


func _close() -> void:
	finished.emit(str(data.get("back", "title")), data.get("back_data", {}))
