class_name Gas
extends Node3D
# A shell of a gas shooter (FUN_00520560): it is lobbed to where the player will be, bursts where it lands and leaves a cloud for a while.
const TICKS := 15.0                    # how long the shell is on its way
const RISE := 7.5
const LONGEST := 60
const ABOVE := 10.0
const LASTS := 60.0                    # the cloud fades after so many frames
const BALLS := {1: 2.18, 5: 4.67}      # the parts of the smoke that are felt, and how thick they are
enum {FLIES, BURSTS, GONE}

static var _poses := {}

var state := FLIES
var player: Skater
var probe: WorldProbe
var voices: EnemyVoices
var _way: Vector3
var _rise: float
var _ticks := 0
var _frame := 0.0
var _parts: Array = []                 # {figure, frames, model}
var _smoke: Figure


## `aim` 0 is where the skater will be, 1 beside that and 2 ahead of it (FUN_00520050, FUN_005201B0, FUN_00520380).
func setup(from: Vector3, aim: int, cloud: Array) -> void:
	position = from + Vector3.UP * ABOVE
	var ahead := Vector3(sin(player.heading), 0.0, cos(player.heading)) * player.speed / Skater.TICK * TICKS
	var side := player.heading + (PI / 4.0 if randf() > 0.5 else -PI / 4.0)
	if aim == 1:
		var out := Vector3(sin(side), 0.0, cos(side))
		ahead = out * (player.speed / Skater.TICK * TICKS + 10.0)
	elif aim == 2:
		ahead += Vector3(sin(player.heading), 0.0, cos(player.heading)) * 30.0
	var to := player.global_position + ahead - position
	_way = Vector3(to.x, 0.0, to.z) / TICKS
	_rise = (player.global_position.y - position.y) / TICKS + RISE
	for part in cloud:
		var model := Assets.model(str(part["file"]))
		add_child(model)
		var figure := Figure.new()
		figure.bind(model)
		if not _poses.has(part["file"]):
			_poses[part["file"]] = figure.sample([int(part["frames"])])
		figure.use(_poses[part["file"]])
		_parts.append({"figure": figure, "frames": int(part["frames"]), "model": model})
	_smoke = _parts[1]["figure"]
	visible = false


func tick() -> void:
	if state == FLIES:
		# FUN_005206F0
		var from := global_position
		global_position += _way + Vector3.UP * _rise
		_rise -= 1.0
		var hit := probe.ground(from, global_position, 3)
		_ticks += 1
		if not hit.is_empty():
			global_position = hit["position"]
			state = BURSTS
			visible = true
			voices.say(self, 0x1000D)
		elif _ticks > LONGEST:
			state = GONE
	elif state == BURSTS:
		# FUN_0051FEC0
		for part in _parts:
			part["model"].visible = _frame < part["frames"]
			if _frame < part["frames"]:
				part["figure"].show(part["figure"].pose(0, _frame))
		if _frame > LASTS:
			for mesh: GeometryInstance3D in _parts[1]["model"].find_children("*", "GeometryInstance3D", true, false):
				mesh.transparency = clampf((_frame - LASTS) / LASTS, 0.0, 1.0)
		_frame += 1.0
		if _frame >= _parts[1]["frames"]:
			state = GONE


## Whether one of the spheres of the skater is in the cloud, which is felt until it is a third gone.
func touches(balls: Array) -> bool:
	if state != BURSTS or _frame <= 0.0 or (_frame - LASTS) / LASTS >= 0.3:
		return false
	var skeleton := _smoke.skeleton()
	for bone: int in BALLS:
		var at := (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
		for ball in balls:
			if at.distance_to(ball["now"]) < float(BALLS[bone]) + float(ball["radius"]):
				return true
	return false
