class_name SkateEffects
extends Node3D
# What a skater leaves in the air and on the ground (FUN_004E31C0): the streaks at the heels here, strips and lines in skate_lines.gd.
const STREAKS := [[4, 5], [6, 7]]      # the points at the heels each streak goes between (FUN_004E1660)
const STREAK_HEAD := [Vector2(0.0, 0.5), Vector2(0.0, 1.0)]
const STREAK_TAIL := [Vector2(1.0, 0.5), Vector2(1.0, 1.0)]
const TURNS := [56, 57, 58, 59]        # motions with streaks at every speed
const RUNS := 8

var _skater: Skater
var _points: Array
var _streaks: Array[Streak] = []
var _lines: SkateLines


## Only the player has streaks and lines, and gives the `camera`.
func _init(skater: Skater, camera: Camera3D = null) -> void:
	_skater = skater
	var character: Dictionary = Assets.json("skaters")["skaters"][skater.character]
	_points = character["points"]
	var picture := Assets.texture(str(character["streak"]))
	_lines = SkateLines.new(skater, picture)
	add_child(_lines)
	for n in STREAKS.size() if camera else 0:
		_streaks.append(Streak.new(camera, picture, STREAK_HEAD, STREAK_TAIL))


## Where a point of the figure is (+0x684).
func point(number: int) -> Vector3:
	var skeleton := _skater.anim.skeleton()
	var p: Array = _points[number]
	return skeleton.global_transform * skeleton.get_bone_global_pose(mini(int(p[0]), skeleton.get_bone_count() - 1)) * Vector3(p[1], p[2], p[3])


func tick() -> void:
	_lines.tick(point, _skater.pad.boost_held(), not _streaks.is_empty())
	var fast := absf(_skater.speed) >= _skater._cf(0x104 if _skater.anim.motion == RUNS else 0x10C) * Skater.TICK
	for n in _streaks.size():
		if fast or _skater.anim.motion in TURNS:
			_streaks[n].put(point(STREAKS[n][0]), point(STREAKS[n][1]))
		_streaks[n].tick()
