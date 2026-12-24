class_name ParkedCar
extends Node3D
# A parked car (FUN_00427360): it rocks when the skater touches it, a blast throws it up and leaves a wreck, fire burns it out and a
# tank flattens it. What its kind does not react to does nothing.
const BLAST := 0x3F                    # what a ray that finds it stands for
const FIRE := 0x40
const TANK := 0x41
const PUSH := 50.0                     # how hard a touch pushes, and how far it goes over in a tick
const MOST := 100.0
const SPRING := 0.2
const LESS := 0.95
const RESTS := 0.1
const BAMS := TAU / 65536.0
const WRECKED := 6                     # the frame of the jump that shows the wreck
const BURNS := 90.0
const HIGH := Vector3(0.0, 15.0, 0.0)
const ASIDE: Array[Vector3] = [Vector3(10.0, 0.0, 10.0), Vector3(-10.0, 0.0, 10.0), Vector3(0.0, 0.0, -10.0)]
const BANG := EnemyVoices.SHARED + 0x10
enum {STANDS, BURSTS, JUMPS, LANDS, FLATTENED, CATCHES, BURNING}

var state := STANDS
var _how := {}
var _cars: ParkedCars
var _place: Transform3D
var _shown: Node3D
var _parts: Array = []
var _rest: Array = []
var _solid: Array = []                 # the shapes as it is, and as they are when it is flat
var _flat: Array = []
var _met: Array[int] = []
var _touched := false
var _frame := 0.0
var _angle := Vector2i.ZERO            # how far it is over, about x and z
var _speed := Vector2.ZERO
var _push := Vector2.ZERO


## Tells the car a ray has found, if it is one, what the ray stands for.
static func feels(hit: Dictionary, what: int) -> bool:
	var body := hit.get("collider") as Node
	var found := body != null and body.get_parent() is ParkedCar
	if found:
		body.get_parent()._met.append(what)
	return found


func setup(cars: ParkedCars, kind: int, how: Dictionary, solids: Array, flat: Array, at: Transform3D) -> void:
	_cars = cars
	_how = how.duplicate()
	_place = at
	transform = at
	set_meta("kind", kind)
	_show("car")
	_solid = StageProps.stand(self, solids, "car %d" % kind)
	_flat = StageProps.stand(self, flat, "flat car %d" % kind)
	_block(_flat, false)


func touch() -> void:
	_touched = true


func tick(player: Vector3) -> void:
	match state:
		STANDS:
			for what in _met:
				state = BURSTS if what == BLAST and _how.get("blast", false) else CATCHES if what == FIRE and _how.get("fire", false) else FLATTENED if what == TANK and _how.get("tank", false) else state
			if _how.get("rocks", false):
				_rock(player)
		BURSTS:
			_cars.burst(position)
			_cars.bang(self)
			_how["blast"] = false
			_how["fire"] = false
			_block(_solid, false)
			_frame = 0.0
			state = JUMPS
		JUMPS, LANDS:
			_frame += 1.0
			var last: int = int(_cars.known["jump"]["frames"]) - 1
			if state == JUMPS and _frame > WRECKED and _frame - 1.0 <= WRECKED:
				_show("wreck")
			if state == JUMPS:
				state = LANDS if _frame > last - 1 else JUMPS
			elif _frame > last:
				_frame = last
				_block(_solid, true)
				state = STANDS
			StageProps.pose(_parts, _rest, _cars.known["jump"]["nodes"], _frame)
		FLATTENED:
			_spark()
			_how.merge({"blast": false, "tank": false, "fire": false}, true)
			_show("flat")
			_block(_solid, false)
			_block(_flat, true)
			_solid = _flat
			state = STANDS
		CATCHES:
			_how["blast"] = false
			_how["fire"] = false
			_frame = 0.0
			_cars.burn(self, position + HIGH)
			state = BURNING
			_burn()
		BURNING:
			_burn()
	_met.clear()
	_touched = false


func _burn() -> void:
	_frame += 1.0
	if _frame > BURNS:
		_show("wreck")
		_spark()
		state = STANDS


func _spark() -> void:
	for aside in ASIDE:
		_cars.spark(position + aside)
	_cars.bang(self)


func _rock(player: Vector3) -> void:
	if _touched:
		var to := (player - _place.origin).rotated(Vector3.UP, -atan2(_place.basis.z.x, _place.basis.z.z)).normalized()
		_push = (_push + Vector2(to.z, to.x) * PUSH).clampf(-MOST, MOST)
	if absf(_speed.x) + absf(_speed.y) + absf(_push.x) + absf(_push.y) < RESTS:
		_speed = Vector2.ZERO
		_push = Vector2.ZERO
		return
	_speed = ((_speed + _push) * LESS).clampf(-MOST, MOST)
	_angle = Vector2i(int(float(_angle.x) + _speed.x), int(float(_angle.y) + _speed.y))
	_push = Vector2(-_angle) * SPRING
	basis = Basis(Vector3.BACK, _angle.y * BAMS) * _place.basis * Basis(Vector3.RIGHT, _angle.x * BAMS)


func _show(what: String) -> void:
	var model := _cars.model(what, int(get_meta("kind")))
	if _shown:
		_shown.queue_free()
	_shown = model
	_parts.clear()
	if model:
		add_child(model)
		StageProps.gather(model, _parts)
	_rest = _parts.map(func(part: Node3D) -> Transform3D: return part.transform)


static func _block(shapes: Array, on: bool) -> void:
	for shape: CollisionShape3D in shapes:
		shape.set_deferred("disabled", not on)
