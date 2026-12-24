class_name FlyingItems
extends Control
# A health item that was taken flies to the bar of the display (FUN_004C6ED0, FUN_004C7040, FUN_004C71F0): from where the skater is in the
# picture, turning, drawn to the corner and to the eye by a spring. Places are those of the game's 640 x 480 picture.
const PICTURE := Vector2(640, 480)
const LENS := 415.0
const ABOVE := 10.0                    # the skater's place it starts from
const FAR := -100.0
const NEAR := -0.9
const ARRIVES := -5.0
const PUSH := 100.0
const PUSH_ANGLE := 0x3E94
const PULL := 0.1
const TURNS := 0x2AAA                  # in a tick
const SCALE := 0.5

var _flights: Array[Dictionary] = []   # {view, camera, shown, node, at, speed, push, turn, state}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## A model sets off from a place of the stage.
func send(model: Node3D, from: Vector3, camera: Camera3D) -> void:
	var s := size.y / PICTURE.y
	var seen := (camera.unproject_position(from + Vector3.UP * ABOVE) * size / Vector2(camera.get_viewport().get_visible_rect().size) - size * 0.5) / s + PICTURE * 0.5
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.size = Vector2i(size.max(Vector2(2, 2)))
	var eye := Camera3D.new()
	view.add_child(eye)
	view.add_child(model)
	add_child(view)
	var shown := TextureRect.new()
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.set_anchors_preset(Control.PRESET_FULL_RECT)
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var mix := CanvasItemMaterial.new()
	mix.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	shown.material = mix
	shown.texture = view.get_texture()
	add_child(shown)
	_flights.append({"view": view, "camera": eye, "shown": shown, "node": model, "at": Vector3(seen.x, seen.y, FAR), "speed": Vector3.ZERO, "push": Vector3.ZERO, "turn": 0, "state": 0})
	_show(_flights[-1])


func tick() -> void:
	for one: Dictionary in _flights.duplicate():
		match int(one["state"]):
			0:
				one["state"] = 1
			1:
				var angle := Skater.bams_rad(PUSH_ANGLE)
				one["push"] = Vector3(cos(angle), sin(angle), 0.0) * PUSH
				one["state"] = 2
			2:
				one["speed"] += ((Vector3(_corner(), 0.0, NEAR) - one["at"]) * PULL + one["push"]) / Skater.TICK
				one["push"] = Vector3.ZERO
				one["at"] += one["speed"]
				one["turn"] = (int(one["turn"]) + TURNS) & 0xFFFF
				one["state"] = 3 if one["at"].z >= ARRIVES else 2
			3:
				one["view"].queue_free()
				one["shown"].queue_free()
				_flights.erase(one)
				continue
		_show(one)


func _corner() -> float:
	# the bar stands farther out in a wide picture
	var margin := (size.x - PICTURE.x * size.y / PICTURE.y) * 0.5
	return -minf(Hud.WIDE, margin) * PICTURE.y / size.y if margin > 1.0 else 0.0


func _show(one: Dictionary) -> void:
	var eye: Camera3D = one["camera"]
	var at: Vector3 = one["at"]
	eye.set_frustum(PICTURE.y / LENS, Vector2(PICTURE.x * 0.5 - at.x, at.y - PICTURE.y * 0.5) / LENS, 1.0, 200.0)
	one["node"].transform = Transform3D(Basis(Vector3.UP, Skater.bams_rad(int(one["turn"]))).scaled(Vector3.ONE * SCALE), Vector3(0.0, 0.0, at.z))
