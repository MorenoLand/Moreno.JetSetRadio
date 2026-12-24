class_name ParkedCars
extends Node3D
# The parked cars of a mission (FUN_0042A920), and what flies about where one blows up, is flattened or burns.
const SPARKS_FULL := 16.0              # the frames an effect is solid, and how fast it fades after (FUN_004282A0)
const SPARKS_FADE := 1.0 / 12.0
const BLAST_FULL := 50.0               # FUN_00427D00
const BLAST_FADE := 1.0 / 28.0
const BLAST_SIZE := 1.5
const PUFF_FULL := 9.0                 # FUN_00429240
const PUFF_FADE := 0.2
const FLAMES := 64                     # there are no more of them at once
const FLAME_SIZE := Vector2(4.5, 8.2215)
const FLAME_LOW := 2.0
const BURNS := 120                     # the ticks a flame burns, and the fire of a car (FUN_00428820, FUN_00428E70)
const SPREADS := 5
const REACH := 6.0
const FEELS := 2.0
const TURNS := 20.0                    # degrees a tick
const RISES := 40.0
const FROM := 16384.0

var known := {}
var voices: EnemyVoices
var cars: Array[ParkedCar] = []
var flames: Array[Dictionary] = []     # {node, at, ticks, turn, up, met, fire}
var _templates := {}
var _effects: Array[Dictionary] = []   # {node, figure, frame, frames, full, fade}
var _fires: Array[Dictionary] = []     # {car, ticks}
var _looks: Array = []


func setup(templates: Dictionary, stage: String, hulls: Array, places: Array, heard: EnemyVoices) -> void:
	_templates = templates
	voices = heard
	known = Assets.json("cars").get(stage, {})
	_looks = known.get("flames", []).map(_look)
	var solids := {}
	for place: Array in places:
		var kind := int(place[0])
		var how: Dictionary = known["kinds"][kind] if kind < known.get("kinds", []).size() else {}
		if not solids.has(kind):
			solids[kind] = [StageProps.solids_of(hulls[mini(kind, hulls.size() - 1)]), StageProps.solids_of(how.get("flat", []))]
		var car := ParkedCar.new()
		add_child(car)
		car.setup(self, kind, how, solids[kind][0], solids[kind][1], Transform3D(Basis(Quaternion(place[4], place[5], place[6], place[7])), Vector3(place[1], place[2], place[3])))
		cars.append(car)


## A copy of a car of a kind, of its wreck or of the flat one, or null where the stage has none.
func model(what: String, kind: int) -> Node3D:
	var from: Node3D = _templates.get("%s_%d" % [what, kind])
	if from == null:
		return null
	var made := from.duplicate() as Node3D
	made.visible = true
	return made


func tick(player: Vector3, touched: Array[Node]) -> void:
	for body in touched:
		if body.get_parent() is ParkedCar:
			body.get_parent().touch()
	for car in cars:
		car.tick(player)
	for effect in _effects.duplicate():
		_fly(effect)
	for fire in _fires.duplicate():
		fire["ticks"] += 1
		if fire["ticks"] > BURNS:
			_fires.erase(fire)
	for flame in flames.duplicate():
		_flicker(flame)


func bang(car: ParkedCar) -> void:
	voices.say(car, ParkedCar.BANG)


func burst(at: Vector3) -> void:
	_effect("spark", at, BLAST_SIZE, BLAST_FULL, BLAST_FADE)
	_effect("puff", at, 1.0, PUFF_FULL, PUFF_FADE)


func spark(at: Vector3) -> void:
	_effect("spark", at, 1.0, SPARKS_FULL, SPARKS_FADE)


func burn(car: ParkedCar, at: Vector3) -> void:
	var fire := {"car": car, "ticks": 0}
	_fires.append(fire)
	_light(fire, at)


func _effect(name: String, at: Vector3, size: float, full: float, fade: float) -> void:
	var made: Dictionary = known[name]
	var node := Assets.model(str(made["file"]))
	add_child(node)
	node.position = at
	node.scale = Vector3.ONE * size
	_effects.append({"node": node, "figure": Figure.of(node, str(made["file"]), [int(made["frames"])]), "frame": 0, "frames": int(made["frames"]), "full": full, "fade": fade})


func _fly(effect: Dictionary) -> void:
	# FUN_00428080
	effect["frame"] += 1
	if effect["frame"] >= effect["frames"]:
		effect["node"].queue_free()
		_effects.erase(effect)
		return
	effect["figure"].show(effect["figure"].pose(0, effect["frame"]))
	Fade.all(effect["node"], clampf((effect["frame"] - effect["full"]) * effect["fade"], 0.0, 1.0))


func _light(fire: Dictionary, at: Vector3) -> void:
	# FUN_00428BF0
	if flames.size() >= FLAMES:
		return
	var quad := QuadMesh.new()
	quad.size = FLAME_SIZE
	quad.center_offset = Vector3(0.0, FLAME_SIZE.y * 0.5, 0.0)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = _looks[0]
	add_child(node)
	node.position = at + Vector3.DOWN * FLAME_LOW
	flames.append({"node": node, "at": at, "ticks": 0, "turn": 0.0, "up": FROM, "met": Vector3.INF, "fire": fire})


func _flicker(flame: Dictionary) -> void:
	# FUN_00428E70: every fifth tick another one catches where the last look found the car
	flame["ticks"] += 1
	if flame["ticks"] > BURNS or flame["fire"]["ticks"] > BURNS:
		flame["node"].queue_free()
		flames.erase(flame)
		return
	if flame["ticks"] % SPREADS == 0 and flame["met"] != Vector3.INF:
		_light(flame["fire"], flame["met"])
	flame["met"] = Vector3.INF
	flame["up"] = floorf(flame["up"] + randf() * RISES)
	flame["turn"] = floorf(flame["turn"] + randf() * TURNS)
	if (flame["ticks"] + 1) % SPREADS == 0:
		var way := Basis(Vector3.UP, deg_to_rad(flame["turn"])) * Basis(Vector3.BACK, deg_to_rad(flame["up"])) * Vector3(REACH, 0.0, 0.0)
		flame["met"] = _finds(flame["fire"]["car"], flame["at"] + way)
	flame["node"].material_override = _looks[int(flame["ticks"]) % _looks.size()]


static func _finds(car: ParkedCar, at: Vector3) -> Vector3:
	# FUN_00499EB0 with the mask 1: where a ball touches the car the deepest, or INF
	var met: Array = []
	for body in car.get_children():
		if body is StaticBody3D and int(body.get_meta("mask")) & 1:
			var shape := body.get_child(0) as CollisionShape3D
			if not shape.disabled:
				WorldProbe.faces_of(shape).meet(body.global_transform, at, at, FEELS, int(body.get_meta("type")), met)
	met.sort_custom(func(one: Dictionary, two: Dictionary) -> bool: return one["depth"] < two["depth"])
	return met.back()["point"] if not met.is_empty() else Vector3.INF


static func _look(file: String) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = Assets.texture(file)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return paint
