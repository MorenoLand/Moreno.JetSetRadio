class_name CornerLoading
extends Control
# The head with the speech bubble of the PC release, which the game shows while it reads data: the title screen shows
# it in the bottom right corner while it reads the stage of its demonstration, the loading screen shows it on black.
#
# The picture (`images/loading_EN.png`) is 340 x 112 and its place is measured in the 1280 x 720 screen: the constructor
# `FUN_005cbc10` stores (1280 - width, 720 - height), so its bottom right corner is the screen's. `FUN_005cbd50` fills
# its scale every frame with 1 + 0.2 sin and 1 + 0.2 cos of 1.5 turns of a fixed clock, the node build applies the
# scale to the picture around that same corner, so the head breathes in and out of the screen corner.

static var active := false

# a screen that is only the picture (the loading screen) does not wait for the corner rule
var always := false

const PICTURE := Vector2(340.0, 112.0)     # native size of images/loading_EN.png
const REFERENCE := Vector2(1280.0, 720.0)  # the screen its place is measured in
const AMPLITUDE := 0.2                     # of its size the picture grows and shrinks
const TURNS := 1.5                         # of that breath a second


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if active or always:
		queue_redraw()


func _draw() -> void:
	if not (active or always):
		return
	var picture := Assets.texture("images/loading_EN.png")
	if picture == null:
		return
	var phase := Time.get_ticks_msec() * 0.001 * TURNS * TAU
	var unit := size / REFERENCE
	var plain := PICTURE * unit
	var grown := plain * Vector2(1.0 + AMPLITUDE * sin(phase), 1.0 + AMPLITUDE * cos(phase))
	draw_texture_rect(picture, Rect2(size - plain, grown), false)
