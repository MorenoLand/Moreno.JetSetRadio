class_name WaySign
extends Control
# The arrow at the top of the picture that points to where the skater has to go, with what he has to do written under it (FUN_004C6690,
# FUN_004C6840). When the place is near its end the arrow stands over it instead.
enum {GONE = -1, GO, ESCAPE, ESCAPED, POINTS}
enum {TURNS, STAYS, LEAVES, COMES}
const ARROW := Vector2(320.0, 70.0)
const TEXT := Vector2(320.0, 150.0)
const DISTANCE := 415.0
const ARROW_FAR := 2.0
const ARROW_SIZE := 0.03
const TEXT_FAR := 1.2
const TEXT_SIZE := 0.04
const TURN := 0x400
const LEANS := 0xE38
const DOWN := 0x4000
const FADE := 0.025

var state := GONE
var target: Vector3
var _arrow := TitleModels.new()
var _text := TitleModels.new()
var _leads := TURNS                    # +0xC8
var _near := 0.0                       # how far the arrow is on its way to the place (0xDD7DAC)
var _turn := 0
var _lean := 0
var _spin := 0
var _ticks := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_arrow)
	add_child(_text)
	_arrow.look(ARROW, DISTANCE)
	_text.look(TEXT, DISTANCE)


## Show the sign for a place (FUN_004C69A0).
func point(what: int, at: Vector3) -> void:
	if state == GONE:
		_leads = TURNS
		_turn = 0
		_lean = 0
		_spin = 0
	target = at
	state = what
	_ticks = 0


## Another text for the sign that is there (FUN_004C62B0).
func say(what: int) -> void:
	if state == GONE or state == what:
		return
	state = what
	_ticks = 0


## The arrow goes to the place, or comes back from it (FUN_004C63C0).
func lead(what: int) -> void:
	_leads = what if state != GONE else _leads


func tick(at: Vector3, look: Vector3) -> void:
	_arrow.clear()
	_text.clear()
	if state == GONE:
		return
	var to := Vector3(target.x - at.x, 0.0, target.z - at.z)
	var place := Vector3(0.0, 0.0, -ARROW_FAR)
	if state != ESCAPED:
		# FUN_004C63F0
		var ahead := Vector3(look.x, 0.0, look.z)
		var angle := int(to.angle_to(ahead) / TAU * 65536.0) if to != Vector3.ZERO and ahead != Vector3.ZERO else 0
		angle = -angle if to.cross(ahead).y < 0.0 else angle
		if _leads == TURNS:
			_near = 0.0
			_lean = LEANS
		else:
			var way := Skater.bams_rad(angle)
			place += Vector3(sin(way), 0.0, -cos(way)) * to.length() * _near * TEXT_SIZE
			_lean = 0
			match _leads:
				STAYS:
					_near = 1.0
					_lean = DOWN
				LEAVES:
					_near -= FADE
					_leads = TURNS if _near <= 0.0 else LEAVES
				COMES:
					_near += FADE
					_leads = STAYS if _near >= 1.0 else COMES
		_turn = Skater.rotate_bams(_turn, angle, TURN)
		_arrow.pose("sign_arrow", 0, _spin, place, ARROW_SIZE, 1.0, Basis(Vector3.UP, -Skater.bams_rad(_turn)) * Basis(Vector3.RIGHT, -Skater.bams_rad(_lean)))
	if state != POINTS:
		var name := "sign_%d" % state
		_text.pose(name, 0 if _ticks < _text.frames(name) else -1, _ticks, Vector3(0.0, 0.0, -TEXT_FAR), TEXT_SIZE)
	_ticks += 1
	_spin = (_spin + 1) % _arrow.frames("sign_arrow")
