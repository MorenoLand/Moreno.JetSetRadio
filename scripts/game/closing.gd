class_name Closing
extends Node3D
# The picture of a way out right after the skater went through it (event 0x21, FUN_00508FD0): those who were after him stand there while
# everything else waits.
const MOST := 5
const UNSHADED := [13, 15]            # the helicopters cast no shadow here (FUN_00508CA0)
const BAR_HIGH := 70.0                 # the black bars over a picture 480 high (FUN_00458270)
const BAR_LOW := 90.0
const HEIGHT := 480.0
const SHOUTS_AT := 15                  # the tick in which they are heard, and with what (0x90B388)
const SHOUTS := {0: 0xE, 1: 0x1000F, 2: EnemyVoices.SHARED + 9, 3: 0x3000A, 4: 0x1000F, 5: 0x5000B, 7: 0x7000F, 8: EnemyVoices.SHARED + 18, 9: 0x90004, 10: EnemyVoices.SHARED + 13, 13: EnemyVoices.SHARED + 12, 15: EnemyVoices.SHARED + 12, 17: 0x110003, 21: 0x150008, 23: 0x50005, 24: EnemyVoices.SHARED + 18, 25: 0x90004}

var done := false
var voices := EnemyVoices.new()
var _first := Node3D.new()              # where they are heard from
var bars: Array[ColorRect] = []
var _made: Dictionary
var _shot: Dictionary
var _left := 0
var _kind := 0
var _ticks := 0
var _figures: Array[Figure] = []
var _whens: Array[int] = []
var _flames: Array[Figure] = []
var _fires: Array[Node3D] = []


func setup(kind: int, shot: Dictionary, count: int) -> void:
	var made: Dictionary = Assets.json("enemies")[str(kind)]
	_made = made
	_kind = kind
	add_child(voices)
	add_child(_first)
	_first.position = Vector3(shot["places"][0][0], shot["places"][0][1], shot["places"][0][2])
	_shot = shot
	_left = int(shot["ticks"])
	var stands := int(made.get("stands", -1))
	for n in mini(count, MOST):
		var model := Assets.model(str(made["file"]))
		add_child(model)
		for body in model.find_children("*_shadow", "MeshInstance3D", true, false) if kind in UNSHADED else []:
			body.visible = false
		model.position = Vector3(shot["places"][n][0], shot["places"][n][1], shot["places"][n][2])
		model.rotation.y = Skater.bams_rad(int(shot["turns"][n]))
		if stands >= 0:
			var figure := Figure.new()
			figure.bind(model)
			figure.sample(made["frames"])
			_figures.append(figure)
			_whens.append(randi() % int(made["frames"][stands]))
		if made.has("flame"):
			var flame := Assets.model(str(made["flame"]["file"]))
			model.add_child(flame)
			_fires.append(flame)
			_flames.append(Figure.new())
			_flames[-1].bind(flame)
			_flames[-1].sample(made["flame"]["frames"])
	for low in [false, true]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_FULL_RECT)
		bar.anchor_top = 1.0 - BAR_LOW / HEIGHT if low else 0.0
		bar.anchor_bottom = 1.0 if low else BAR_HIGH / HEIGHT
		bars.append(bar)


func tick(camera: Camera3D) -> void:
	_ticks += 1
	for n in _figures.size():
		_figures[n].show(_figures[n].pose(int(_made["stands"]), float(_whens[n])))
		_whens[n] = (_whens[n] + 1) % int(_made["frames"][int(_made["stands"])])
	for n in _flames.size():
		_flames[n].show(_flames[n].pose(Flyer.FLYING, float(_whens[n] % int(_made["flame"]["frames"][Flyer.FLYING]))))
		Flyer.burn(_fires[n], _figures[n].skeleton())
	var way := Vector3(_shot["way"][0], _shot["way"][1], _shot["way"][2])
	camera.position = Vector3(_shot["eye"][0], _shot["eye"][1], _shot["eye"][2])
	camera.look_at(camera.position + way)
	camera.rotate_object_local(Vector3.BACK, -Skater.bams_rad(int(_shot["roll"])))
	camera.fov = Assets.vertical_fov(Skater.bams_rad(int(_shot["wide"])))
	voices.camera = camera
	if _ticks == SHOUTS_AT:
		voices.say(_first, SHOUTS.get(_kind, -1))
	voices.tick()
	_left -= 1
	done = _left < 0


func finish() -> void:
	for bar in bars:
		bar.queue_free()
	queue_free()
