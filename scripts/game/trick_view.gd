class_name TrickView
extends Control
# The tricks of the skater: the name of the last one, what it is worth and how many there have been without a break
# (FUN_004F0DC0, FUN_004F0C70, FUN_004F0C20). Places are those of the game's 640 x 480 picture; names and points come from
# assets/physics.json, which a skater does what of from assets/skaters.json.
enum {GRIND_FAR, GRIND, JUMP, JUMP_BACK, HOP, TURN, WALL}        # the kinds of a trick
const TIMES := {JUMP: 3, HOP: 3, JUMP_BACK: 6, TURN: 2}           # of its points; a grind after a hop counts twice
const PICTURE := Vector2(640, 480)
const PLACE := 100.0
const COMES := 300.0
const COMING := 12                     # ticks from the left to the place
const POINTS_Y := 96.0
const NAME_Y := 140.0
const POINTS_STAY := 16
const NAME_STAY := 61
const TURN_STAY := 16
const SUM_STAY := 31
const SUM_TINT := Color8(0xF7, 0x9C, 0x00)
const MANY := 100                      # tricks that bring the achievement

signal scored(points: int)

var count := 0
var _pictures: Dictionary
var _names: Dictionary
var _worth: Array
var _bonus: Array
var _name := {}                        # {kind, trick, text, coming, stays}
var _sums: Array[Dictionary] = []      # {text, coming, stays, label}
var _points: Array[Dictionary] = []    # {points, times, coming, stays}
var _label := BitmapText.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_dress(_label)


func _ready() -> void:
	_pictures = Assets.json("screens").get("hud", {}).get("pictures", {})
	var tricks: Dictionary = Assets.json("physics").get("tricks", {})
	_names = tricks.get("names", {})
	_worth = tricks.get("points", [])
	_bonus = tricks.get("bonus", [])


func _dress(label: BitmapText) -> void:
	label.font = "font24"
	label.pitch = Hud.LETTER
	add_child(label)


## One more trick: its number among those of its kind; `again` when a grind counts twice.
func shout(kind: int, trick: int, again := false) -> void:
	if _worth.is_empty():
		return
	_points.append({"points": int(_worth[mini(count, _worth.size() - 1)]), "times": int(TIMES.get(kind, 2 if again else 1)), "coming": COMING, "stays": POINTS_STAY})
	var stays := TURN_STAY if kind == TURN else NAME_STAY
	if _name.get("kind") == kind and _name.get("trick") == trick:
		_name["stays"] = stays
	else:
		_name = {"kind": kind, "trick": trick, "text": _names[_list(kind)][trick], "coming": COMING, "stays": stays}
		if kind in [HOP, TURN]:
			Achievements.give(Achievements.TURN)
	if kind != TURN:
		count += 1
		if count == MANY:
			Achievements.give(Achievements.COMBO)


static func _list(kind: int) -> String:
	return ["far", "grind", "jump", "jump", "hop", "turn", "wall"][kind]


## The skater is down safely: the tricks are counted and bring something extra.
func finish() -> void:
	var extra := 0 if _bonus.is_empty() else int(_bonus[mini(count, _bonus.size() - 1)])
	if extra != 0:
		_points.append({"points": extra, "times": 1, "coming": COMING, "stays": POINTS_STAY})
		var label := BitmapText.new()
		_dress(label)
		label.tint = SUM_TINT
		label.text = "%d TRICKS!" % count
		_sums.append({"label": label, "coming": COMING, "stays": SUM_STAY})
	drop()


## The tricks end without anything.
func drop() -> void:
	count = 0
	quiet()


func quiet() -> void:
	_name = {}


func tick() -> void:
	if not _name.is_empty() and _over(_name):
		_name = {}
	for i in range(_sums.size() - 1, -1, -1):
		if _over(_sums[i]):
			(_sums[i]["label"] as BitmapText).queue_free()
			_sums.remove_at(i)
	for i in range(_points.size() - 1, -1, -1):
		if _over(_points[i]):
			scored.emit(int(_points[i]["points"]) * int(_points[i]["times"]))
			_points.remove_at(i)
	queue_redraw()


func _over(line: Dictionary) -> bool:
	# FUN_004F04C0 and its kin
	if int(line["coming"]) >= 0:
		line["x"] = PLACE - sin(int(line["coming"]) * PI * 0.5 / COMING) * COMES
		line["coming"] = int(line["coming"]) - 1
		return false
	line["stays"] = int(line["stays"]) - 1
	return int(line["stays"]) <= 0


func _draw() -> void:
	if _pictures.is_empty():
		return
	var s := size.y / PICTURE.y
	var origin := Vector2((size.x - PICTURE.x * s) * 0.5, 0.0)
	_label.text = str(_name.get("text", ""))
	_put(_label, _name, origin, s)
	for line in _sums:
		_put(line["label"], line, origin, s)
	draw_set_transform(origin, 0.0, Vector2(s, s))
	for line in _points:
		var at := _digits(int(line["points"]), Vector2(float(line.get("x", PLACE - COMES)), POINTS_Y))
		if int(line["times"]) > 1:
			PictureParts.draw(self, _pictures["times"][0], at)
			_digits(int(line["times"]), at + Vector2(float(_pictures["times"][0][0]["place"][2]), 0.0))


func _put(label: BitmapText, line: Dictionary, origin: Vector2, s: float) -> void:
	label.position = origin + Vector2(float(line.get("x", PLACE - COMES)), NAME_Y) * s
	label.scale = Vector2.ONE * Hud.FONT_SCALE * s


func _digits(number: int, at: Vector2) -> Vector2:
	for digit in str(number):
		PictureParts.draw(self, _pictures["points"][int(digit)], at)
		at.x += float(_pictures["points"][0][0]["place"][2])
	return at
