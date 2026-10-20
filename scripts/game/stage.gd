extends Screen
# A stage with the chosen character skating in it.
#
# Ground and walls are the stage's own triangles, seen from both sides (without the cut-out leaves of trees). The
# collision of the fine meshes is not decoded: the volume chunks of the stage data turned out to be zones, not walls
# (F1 shows them).
# The ground movement follows the player code of the PC build tick by tick (FUN_004EDFF0 and what it calls). The main
# loop of the PC build runs the update of a frame and then waits 32 ms in the frame limiter: a tick of that code is a
# frame at 30 frames a second (FUN_004bb480, FUN_005b68f0, FUN_0058ba00; the app constructor sets +0x198 = 1 at
# 0x589FD2), and so is a physics frame here. The speeds of the port are units a second, the numbers of the code are per
# frame, times TICK. The animations come from the game's own motion tables (FUN_004EC7A0, assets/motions.json,
# tools/motions.py): a motion number picks a slot of the character file, and the slot is what the clip files hold.

const TICK := 30.0                     # the PC main loop ticks 30 times a second (32 ms frame limiter)
const MAX_SPEED := 1.85185 * TICK      # top speed of free skating (+0x48 of the movement block)
const BOOST_SPEED := 2.5 * TICK        # with the boost held (+0x4C)
const SPEED_TIRED := 0.925926 * TICK   # a tired skater (+0x50, +0x54 with the boost)
const SPEED_TIRED_BOOST := 1.38889 * TICK
const SPEED_TRICK := 1.66667 * TICK    # inside a trick zone (+0x58, +0x5C with the boost)
const SPEED_TRICK_BOOST := 2.31481 * TICK
const SPEED_CAP := 4.62963 * TICK      # the hard clamp of the speed (+0x68)
const SPEED_STOP := 0.138889 * TICK    # a zero target drops the speed under this (+0x64)
const SPEED_MEDIUM := 0.925926 * TICK  # under this a released stick brakes instead of coasting (+0xC of the state block)
const ACCEL_GAP := 0.03                # the gap to the target closes three percent a frame (+0x64 / +0x68)
const ACCEL_RATE := 2.5 * TICK         # the animation rate rises with (target - speed) / 2.5 (+0x4C)
const BURST_FRAMES := 60               # a boost burst runs 60 frames (+0xE8)
const BURST_ACCEL := 3.0               # and trebles the closing of the gap (+0xEC)
const BRAKE_FRAMES := 6.0              # a brake from a released stick takes the speed in six frames
const SKID_DIVISOR := [6.0, 15.0, 18.0, 30.0, 21.0]   # FUN_004ED700: what the skid stop divides the speed by
const TURN_BASE := 1820.0              # the widest turn step a frame, in 1/65536 of a turn (DAT_0061D130)
const TURN_NORMAL := [0.8, 0.2]         # (part that falls with speed, flat part) of a plain skater (+0xAC, +0xA8)
const TURN_BOOST := [0.4, 0.08]        # of one holding the boost (+0xA4, +0xA0)
const LEAN_STEP := 0.1001001           # the lean moves this much a frame (DAT_0061D0B8)
const LEAN_DEAD := 910.0               # within this angle of the target the lean decays to zero (+0x98)
const LEAN_FULL := 25486.0             # the lean is at its full value at this angle (+0x9C)
const REVERT_MIN := 0.1                # a revert needs this much of the stick (DAT_0061D020)
const FLUNG_MIN := 0.05                # a stick released below this (DAT_0061D0C0) counts as flung (DAT_00618E48)
const STICK_FEEL := 0.05               # of the stick the movement code feels (DAT_00619508)
const STICK_FULL := 0.9                # and this much is a full push (DAT_0061D1C8)
const ANIM_RATE_MAX := 2.0             # the playback rate of the clips is clamped here (DAT_00618D9C)
const ANIM_RATE_BURST := 1.3           # and is this while the boost burst runs (DAT_0061D1C4)
const ANIM_FADE := 0.1                 # a motion change fades over six ticks (step 0.1667, DAT_0061D138)
const SKATE_SLOTS := [95, 60, 62, 64, 68, 69, 70, 71, 28]   # T1 slots of the animations 0 to 8 (FUN_004EA780)
const SKATE_MIRROR_SLOT := 66          # T1 slot of the animation 58, the figure turned round (backward skating)
const HISTORY := 8                     # the stick samples the checks look back on (+0x194, +0x1B8)
const TIME_LIMIT := 60.0             # the countdown of the HUD
const CAN_RADIUS := [5.0, 7.5]            # pickup spheres of the small and the large can
const CAN_RESPAWN := 60.0                 # seconds until a small can is back
const CAN_VIEW := 900.0
const BODY_HEIGHT := 10.0
const BODY_RADIUS := 2.2
const BODY_TALL := 14.0
const STEP := 2.2
const CAM_NEAR := 30.0                 # the camera is kept at least this far from the skater (DAT_00618DF8)
const CAM_FAR := 43.0                  # and at most this far (DAT_0061D0E0), which is also how far ahead of it the point looked at is
const CAM_HEIGHT := 18.0               # the eye is this far above the ground the skater last stood on (DAT_0061A280)
const CAM_LOOK := 14.0                 # and the point looked at this far above it (DAT_0061D0CC)
const CAM_CHEST := 10.0                # the point the camera keeps in view from (DAT_00619524, +0x854 of the player)
const CAM_CLEAR := 4.0                 # the distance the camera stands off a wall that is in the way (DAT_006194F0)
const CAM_SMOOTH := 0.3                # the picture moves this much of the way to the wanted view a tick (DAT_006196D4)
const CAM_FOV := 59.7                  # 0x3555 of 65536 is 75 degrees: taken as the width of a 4:3 picture, a height of 59.7
const BOUNDS_MARGIN := 60.0
const SKY_SCALE := 4.0

# Motion numbers of the game's motion list, as the player code sets them (FUN_004EDFF0, FUN_004ED700): 0 standing,
# 2 and then 3 after 180 and 360 frames of standing, 4 rolling with the stick released, 6 skating, 7 skating with the
# boost held, 8 on a rail, 11 braking, 15 the hop after a skid, 16 / 13 / 12 / 14 the skid stop and the landing by
# speed, 96 and 97 the take-off and the air. Which slot of the character file a motion plays follows the game's own
# tables (FUN_004EC7A0 picks the record, FUN_004EC7D0 its slot): motion 6 is slot 70, not 6.
const MOTION_IDLE := 0
const MOTION_BORED := [2, 3]
const MOTION_COAST := 4
const MOTION_SKATE := 6
const MOTION_BOOST := 7
const STAIR_TYPES := [5, 31, 61]                      # ground the heading follows and the speed is limited on (DAT_008FFED8)
const PIPE_TYPES := [10, 9]                           # the curved ramps (DAT_009001D4): a different pull of the slope, motion 8
const RAIL_TYPES := [3, 15, 19, 20, 57, 58, 59, 60]   # the surfaces of mask 4 that are ground to a skater in the air (DAT_009001EC)
const GRIND_MOTIONS := [22, 26, 30, 34, 38, 42]       # the six ways of standing on a rail (DAT_00904620)
const MOTION_BRAKE := 11
const MOTION_SKID_HOP := 15
const MOTION_STOP := 16                       # FUN_004ED700 and a landing with no speed
const MOTION_FALL_SLOW := 13                  # the skid stop and the landing by the speed: under 0.925926 a frame
const MOTION_FALL_MEDIUM := 12                # under 1.85185 (+0x28 of the shared block)
const MOTION_FALL_FAST := 14                  # over it
const LOOPING_KINDS := [0, 1, 2, 3, 4, 5, 8, 9]     # the handlers that wrap their clip around; 6 and 7 hold its last frame
const MODE_GROUND := 0                        # the state of the player code: FUN_004EEA60 and its kin
const MODE_AIR := 1                           # FUN_004E6770, from a take-off or the end of the ground
const MODE_CRASH := 2                         # FUN_004DACC0, thrown back by a wall
const MODE_GRIND := 3                         # FUN_004E6130, riding a rail
const MODE_WALL := 4                          # FUN_004F1220, riding a wall
const JUMP_NORMAL := 0                        # the kinds of take-off, DAT_009016E8: 0x4C71
const JUMP_WALL := 1                          # 0x6CB1, off a wall
const JUMP_RAIL := 2                          # 0x5C31, off a rail
const JUMP_PIPE := 3                          # 0x4808, off a curved ramp

var _world: Node3D
var _stage_nodes: Array = []
var _sky: Array = []
var _zone_nodes: Array = []
var _body: CharacterBody3D
var _model: Node3D
var _player: AnimationPlayer
var _camera: Camera3D
var _speed := 0.0
var _flat := Vector3.ZERO          # horizontal velocity, follows heading * speed with some slip
var _heading := 0.0
var _lean := 0.0
var _camera_yaw := 0.0
var _cam_eye := Vector3.ZERO            # +0x88: where the camera wants its eye
var _cam_look := Vector3.ZERO           # +0xA0: the point it wants to look at
var _cam_eye_shown := Vector3.ZERO      # +0x7C: where they are on the screen
var _cam_look_shown := Vector3.ZERO     # +0x94
var _cam_lift := 0.0                    # +0xD0
var _cam_roll := 0                      # +0xC8: the camera turned about the way it looks, 1/65536 of a turn
var _cam_angle := 0                     # +0x254 of the player: the way the camera of a launch looks from
var _ground_y := 0.0                    # +0xFC: the height of the ground the skater last stood on
var _mode := MODE_GROUND
var _launch_camera := 0               # the camera the last launch asked for (5 or 6); 0 when it has landed
var _wall_side := false               # +0x128: which side of a wall the skater rides on
var _typed := false                 # the stage is solid by the game's own collision data (assets/collision)
var _collision_views: Array = []    # what F1 draws of it
var _probe := WorldProbe.new()      # the tests of the stage the movement asks for
var _physics: Dictionary = {}       # assets/physics.json: the parameter blocks of the player code
var _cfloat: Array = []             # the block of this character, as floats and as integers (*(player + 0x8C))
var _cint: Array = []
var _sfloat: Array = []             # the block every skater shares (*(player + 0x88))
var _sint: Array = []
var _tilt := Basis.IDENTITY         # the ground under the feet turns the step (+0x16C, +0x170)
var _tilt_pitch := 0
var _tilt_roll := 0
var _shown_pitch := 0               # the drawn figure follows the tilt a fifth of the way a tick
var _shown_roll := 0
var _normal := Vector3.UP
var _slope := 0                     # +0x174: the slope along the heading in 1/65536 of a turn, positive uphill
var _surface := -1                  # +0x178: the type of the surface under the feet
var _downhill := 0.0                # +0x188: the way the ground under the feet goes down
var _wall_ahead := false            # +0x5B4: a wall met nearly face on
var _vy := 0.0                      # +0xE4: vertical speed, units a tick
var _rise := 0.0                    # +0xE8
var _fall := 0.0                    # +0xEC
var _phase := 0                     # +0x204: 0 rising, 1 falling off an edge, 2 falling, 3 and 4 falling far
var _phase_ticks := 0               # +0xF0
var _jump_held := false             # +0xF4
var _peak := 0.0                    # +0x100: the highest the skater has been since leaving the ground
var _launch := 0                    # +0x208: the slope left, which the first part of the flight follows
var _long_jump := false             # +0x160: a jump with a motion of its own that the button does not cut short
var _special_air := false           # +0x234: the flight after a quarter pipe, turned to face along it
var _air_turn_target := 0           # +0x258
var _air_turn_step := 0             # +0x25C
var _air_start_y := 0.0             # +0x104: the height the flight began at
var _anchor_set := false            # +0x12C: the wall the last wall jump left, which cannot be ridden again from the same side
var _anchor_pos := Vector3.ZERO     # +0x148
var _anchor_normal := Vector3.ZERO  # +0x154
var _ride_left := 0                 # +0xF0 on a wall: ticks of riding left
var _ride_normal := Vector3.ZERO    # the wall that is ridden, facing out
var _air_motion := 0                # +0x200
var _tired := 0                     # +0x5D4: ticks the skater is slowed for after a hit
var _crash_motion := 0
var _jump_latch := false            # a press of the button waiting for the tick
var _hold_motion := 0.0            # seconds of a one-shot motion the port holds the figure for (a landing)
var _next_gesture := 6.0
var _since_change := 0.0
var _hud: Label
var _blocker := ""                 # what the skater last ran into (shown with F1)
var _effects: Array = []           # sound test: every effect file, stepped through with , and . (F1)
var _effect_labels: Array = []     # what the sound test shows for each of them
var _effect_index := -1
var _demo: Dictionary = {}          # a recorded demonstration that plays instead of the pad (attract mode)
var _demo_at := 0                  # record being held
var _demo_left := 0                # frames left of it
var _demo_jump := false
var _demo_clock := 0.0
var _se_jump := ""                  # the character's sounds, picked as the player code does (see _bank_sound)
var _se_land := ""
var _se_fall := ""
var _was_boosting := false
var _cans: Array = []              # {node, pos, radius, kind, wait, grow}
var _can_count := 0
var _item_count := 0
var _can_label: Label
var _hud_view: Hud
var _cars: Array = []              # parked vehicles (static)
var _traffic_templates := {}       # vehicle type -> the mesh instance of the stage file that is copied per car
var _traffic: Array = []           # driving vehicles: {node, route, frame, speed}
var _traffic_clock := 0.0
var _people_templates := {}        # people type -> the node tree of the stage file that is copied per person
var _people: Array = []            # walking people: {node, bones, scales, motion, way, count, wp, at, ang, speed, frame}
var _people_clock := 0.0
var _people_tick := 0
var _people_motions: Array = []    # the walk cycles of the variants (assets/people.json)
var _people_speeds: Array = []
var _spots: Array = []             # graffiti spots: {data, node, decal, tagged, centre, yaw}
var _tag: Dictionary = {}          # the spot being sprayed
var _cans_left := 0                # spray cans carried (the game starts a mission with none unless a flag is set)
var _tag_hint: BitmapText
var _props: Array = []             # poles and cones the skater can knock: {node, rest, cone, state, t, dir, amp}
var _clock_left := TIME_LIMIT
var _points_view: MeshInstance3D
var _rail_free := true               # +0x1EC = 0: the ground ray of a skater in the air sees rails as well
var _grind_left := 6                 # +0x1E8: ticks of standing still the rail allows
var _grind_distance := 0.0           # +0x3D4: how far the rail has carried the skater
var _grind_variant := 0              # +0x1E4
var _current_motion := -1
var _debug_motion := -1
var _debug_clip := -1                  # the port's own: play a slot of the character file straight (--clip=)
var _clip_current := -1                 # the slot the debug clip handle has running
var _scripted: Array = []              # the presses of --keys= and the holds of --hold=, on the stage's own ticks
var _ticks := 0                        # the ticks the stage has run: the times of those presses count in them
var _motions: Dictionary = {}          # the game's motion table (assets/motions.json)
var _slots: Array = []                 # frame counts of the animation slots
var _root_node: Node3D                 # the node every clip turns: the root of the skater model
var _mirror := false                   # the second half of the motion table, skating backwards (+0x1DC)
var _motion_goal := 0                  # the motion the physics asks for
var _anim_rate := 1.0                  # the factor the acceleration leaves on the clip rate (+0x17C)
var _braking := false                  # +0x210
var _brake_accel := 0.0                # +0x20C
var _revert_latch := false             # +0x214
var _brake_hold := false               # +0x218
var _no_accel := false                 # +0x21C
var _skid_latch := false               # +0x228, a skid hop owns the motion
var _idle_count := 0                   # +0x5C4, in frames
var _burst := 0                         # +0x10C, frames left of a boost burst
var _burst_cool := 0                    # +0x110, frames until the next one
var _boost_blend := 0.0                # +0x5B0, how far into the boost clip
var _skel: Skeleton3D                  # the bones the clips pose
var _pose_cache: Dictionary = {}       # slot -> the pose of every frame, sampled once
var _anim_slot := -1                   # the slot the current motion shows
var _anim_kind := -1                   # the handler of that motion, -1 for a raw --clip
var _anim_frame := 0.0                 # +0x5AC: the frame the motion is on
var _anim_frames := 0                  # the frames of the clip it wraps or holds at
var _anim_step := 1.0                  # frames the clip advances a tick (+0x17C and the motion rate)
var _anim_loop := true                 # kinds 0 to 5 wrap their clip, 6 and 7 play a clip that is not looped once
var _anim_chain: Dictionary = {}       # the second clip of a kind 6 motion, which takes over from the first (+0x604)
var _fade_from: Dictionary = {}        # the pose a change of motion grows out of
var _fade_weight := 1.0                # how far into the new motion the fade is
var _fade_step := 0.0                  # how much of it a tick adds (the motion's scale)
var _shown_pose: Dictionary = {}       # the pose on the bones, the start of the next fade
var _stick_angle := 0                  # +0x6E << 8: the stick angle of this tick, the game's units
var _stick_mag := 0.0                  # +0x6F / 255
var _stick_target := 0                 # +0x190: camera yaw minus the stick angle
var _angle_hist: Array[int] = []       # +0x194: the last HISTORY stick angles
var _mag_hist: Array[float] = []       # +0x1B8: the last HISTORY stick lengths
var _was_boost_held := false
var _close_up := 0.0
var _bounds := AABB()
var _start := Vector3.ZERO
var _started := false
var _trace := OS.get_cmdline_user_args().has("--trace")
var _trace_ticks := OS.get_cmdline_user_args().has("--trace-ticks")
var _background := false          # played behind the title screen: no sound, no HUD, no input, the demonstration repeats


func _sfx(name: String) -> void:
	if not _background:
		Sound.sfx(name)


func _ready() -> void:
	_background = bool(data.get("background", false))
	_debug_motion = int(data.get("motion", -1))
	_debug_clip = int(data.get("clip", -1))
	_scripted = _script_input(_argument("--keys="), false) + _script_input(_argument("--hold="), true)
	_close_up = float(data.get("closeup", 0.0))
	var audio: Dictionary = Assets.json("audio")
	if not _background:
		Sound.playlist(audio.get("playlist", []))
	_add_bank_sounds()
	_se_jump = _bank_sound(9)
	_se_land = _bank_sound(12)
	_se_fall = _bank_sound(11)
	for entry in audio.get("sounds", []):
		_effects.append(entry["name"])
		_effect_labels.append(entry["name"])
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.74, 0.95)
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	_typed = _load_collision()
	_world = data.get("stage") as Node3D
	if _world:
		add_child(_world)
		_collect_stage(_world)
	# the zone volumes of the stage data: not solid, only drawn with F1
	var zones := data.get("zones") as Node3D
	if zones:
		add_child(zones)
		_collect_zones(zones)

	# the skater has no shape of its own: the movement tests the stage with rays and spheres (WorldProbe), as the
	# game's player code does
	_body = CharacterBody3D.new()
	_body.collision_layer = 0
	_body.collision_mask = 0
	add_child(_body)
	_load_physics()
	_model = data.get("skater") as Node3D
	if _model:
		_body.add_child(_model)
		_player = Assets.player_of(_model)
		_load_motions()
		_root_node = _root_of(_player)
		# the clips are sampled and blended by hand, as the game does: the player never advances on its own
		_skel = _skeleton_of(_model)
		if _player:
			_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	_camera = Camera3D.new()
	_camera.near = 0.5
	_camera.far = 24000.0
	_camera.fov = 70.0
	add_child(_camera)
	_camera.current = true
	light_scene(env, _camera)

	_hud = Label.new()
	_hud.position = Vector2(12, 48)
	_hud.add_theme_color_override("font_color", Color.WHITE)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 4)
	_hud.visible = Screen.debug
	layer.add_child(_hud)

	_can_label = Label.new()
	_can_label.position = Vector2(12, 8)
	_can_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.1))
	_can_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_can_label.add_theme_constant_override("outline_size", 4)
	_can_label.add_theme_font_size_override("font_size", 28)
	_can_label.visible = false
	layer.add_child(_can_label)
	_hud_view = Hud.new()
	layer.add_child(_hud_view)
	_tag_hint = BitmapText.new()
	_tag_hint.font = "mainmenu"
	_tag_hint.text = "SPRAY"
	_tag_hint.text_scale = 0.6
	_tag_hint.tint = Color(1.0, 0.92, 0.1)
	_tag_hint.visible = false
	canvas.add_child(_tag_hint)
	_tag_hint.position = Vector2(290.0, 340.0)
	if _background:
		layer.visible = false
		set_process_unhandled_input(false)
	_load_demo()
	_load_cans()
	_load_points()
	_load_spots()
	_load_traffic()
	_load_people()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_spawn()


func _add_bank_sounds() -> void:
	# the sounds of the common bank and of this character's two banks, for the sound test
	var listing: Dictionary = Assets.json("audio/sfx")
	var members: Array = [listing.get("common", -1)]
	var characters: Array = listing.get("characters", [])
	var id := int(data.get("character", 0))
	if id >= 0 and id < characters.size():
		members.append(characters[id]["voice"])
		members.append(characters[id]["effects"])
	var shown := {}
	for member in members:
		for sound in listing.get("sounds", []):
			if shown.has(sound["file"]):
				continue
			for use in sound["uses"]:
				if int(use[0]) == int(member):
					shown[sound["file"]] = true
					_effects.append("sfx/" + sound["file"])
					_effect_labels.append("bank %d sound %d  %.2f s%s" % [use[0], use[1], sound["seconds"],
							"  loops" if sound["looping"] else ""])
					break


func _bank_sound(index: int) -> String:
	# sound `index` of the character: the player code asks for (character, number); 9 is in the shared part of the
	# character's banks, 11 and 12 are lines of the voice bank
	var listing: Dictionary = Assets.json("audio/sfx")
	var characters: Array = listing.get("characters", [])
	var id := int(data.get("character", 0))
	if id < 0 or id >= characters.size():
		return ""
	for member in [characters[id]["voice"], characters[id]["effects"]]:
		for sound in listing.get("sounds", []):
			for use in sound["uses"]:
				if int(use[0]) == int(member) and int(use[1]) == index:
					return "sfx/" + sound["file"]
	return ""


func _ground_mask() -> int:
	return WorldProbe.RAY_GROUND if _typed else 0xFFFFFFFF


func _load_collision() -> bool:
	# tools/collision.py: the triangles of the game's collision grid in groups of one mask and type. The mask says
	# which tests see them and is kept as the collision layer (the ground ray of the skater carries 0x81, its spheres 2);
	# the layers above 20 split the wall tests the way the type lists of the player code do: ceilings (type 11) on their
	# own, and the surfaces of type 10, 55 and 56, which the body meets as walls in the air only
	var path := Assets.path("collision/stage%s.bin" % str(data.get("stage_id", "1")))
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var holder := Node3D.new()
	holder.name = "collision"
	add_child(holder)
	var groups := file.get_32()
	var low := Vector3(INF, INF, INF)
	var high := Vector3(-INF, -INF, -INF)
	for g in groups:
		var mask := file.get_16()
		var kind := file.get_16()
		var count := file.get_32()
		if count == 0:
			continue
		var floats := file.get_buffer(count * 36).to_float32_array()
		var faces := PackedVector3Array()
		faces.resize(count * 3)
		for i in count * 3:
			# the game winds the front of a triangle the other way round from the engine: the second and third swap
			var j := i - i % 3 + (0 if i % 3 == 0 else (2 if i % 3 == 1 else 1))
			var v := Vector3(floats[j * 3], floats[j * 3 + 1], floats[j * 3 + 2])
			faces[i] = v
			low = low.min(v)
			high = high.max(v)
		var layer := mask
		if mask == 2 and kind == 11:
			layer |= WorldProbe.LAYER_CEILING
		elif mask == 2:
			layer |= WorldProbe.LAYER_SIDE
			if kind == 4:
				layer |= WorldProbe.LAYER_RIDE
		elif mask == 1 and (kind == 10 or kind == 55 or kind == 56):
			layer |= WorldProbe.LAYER_AIR_SIDE
		var body := StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = 0
		body.set_meta("what", "collision mask %d type %d" % [mask, kind])
		body.set_meta("mask", mask)
		body.set_meta("type", kind)
		if mask == 4:
			body.set_meta("faces", faces)
		holder.add_child(body)
		var shape := CollisionShape3D.new()
		var trimesh := ConcavePolygonShape3D.new()
		# floors face up and are seen from above only; everything else is solid from either side
		trimesh.backface_collision = mask != 1
		trimesh.set_faces(faces)
		shape.shape = trimesh
		body.add_child(shape)
		# F1 shows what the skater is tested against: floors green, walls red, ceilings blue, the rest yellow
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var shade := Color(0.2, 0.8, 0.2, 0.5)
		if mask == 2 and kind == 11:
			shade = Color(0.3, 0.4, 1.0, 0.5)
		elif mask == 2:
			shade = Color(0.9, 0.2, 0.2, 0.5)
		elif mask != 1:
			shade = Color(0.95, 0.85, 0.2, 0.6)
		material.albedo_color = shade
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.material_override = material
		view.visible = Screen.debug
		holder.add_child(view)
		_collision_views.append(view)
	_bounds = AABB(low, high - low)
	return true


func _collect_stage(node: Node) -> void:
	var stack: Array = [node]
	var foliage := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.get_parent() != null and (str(n.get_parent().name).begins_with("prop_")
				or str(n.get_parent().name).begins_with("people_")):
			pass
		elif n is Node3D and str(n.name).begins_with("people_"):
			n.visible = false
			_people_templates[int(str(n.name).substr(7))] = n
		elif n is MeshInstance3D and str(n.name).begins_with("traffic_"):
			n.visible = false
			_traffic_templates[int(str(n.name).substr(8))] = n
		elif n is MeshInstance3D and str(n.name).begins_with("car_"):
			_make_car(n as MeshInstance3D)
		elif n is Node3D and str(n.name).begins_with("prop_"):
			_props.append({"node": n, "rest": (n as Node3D).global_transform, "cone": str(n.name).begins_with("prop_cone"),
					"tilt": n.find_child("tilt", false, false), "state": 0, "frame": 0.0, "v": Vector3.ZERO,
					"spin": Vector3.ZERO, "euler": Vector3.ZERO, "clock": 0.0})
		elif n is MeshInstance3D and str(n.name).begins_with("backdrop"):
			_make_sky(n)
		elif n is MeshInstance3D:
			# one solid per surface: the leaves of trees are cut-out cards that nothing should bump into. A stage with
			# the collision data of the game (tools/collision.py) is not made solid from what is drawn
			for surface in (0 if _typed else n.mesh.get_surface_count()):
				var material: Material = n.mesh.surface_get_material(surface)
				if not foliage.has(material):
					foliage[material] = _is_foliage(material)
				if foliage[material]:
					continue
				var arrays: Array = n.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var faces := PackedVector3Array()
				faces.resize(indices.size())
				for i in indices.size():
					faces[i] = vertices[indices[i]]
				var body := StaticBody3D.new()
				body.set_meta("what", "stage surface %d" % surface)
				n.add_child(body)
				var shape := CollisionShape3D.new()
				var trimesh := ConcavePolygonShape3D.new()
				trimesh.backface_collision = true      # many surfaces are single sided and face either way
				trimesh.set_faces(faces)
				shape.shape = trimesh
				body.add_child(shape)
			var box: AABB = n.global_transform * n.get_aabb()
			_bounds = box if _stage_nodes.is_empty() else _bounds.merge(box)
			_stage_nodes.append(n)


func _is_foliage(material: Material) -> bool:
	# a cut-out texture whose opaque pixels are green: the leaves of the trees
	if not material is BaseMaterial3D:
		return false
	var m: BaseMaterial3D = material
	if m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or m.albedo_texture == null:
		return false
	var image: Image = m.albedo_texture.get_image()
	if image == null:
		return false
	var sum := Vector3.ZERO
	var count := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c: Color = image.get_pixel(x, y)
			if c.a > 0.5:
				sum += Vector3(c.r, c.g, c.b)
				count += 1
	if count < 16:
		return false
	sum /= count
	return sum.y >= sum.x and sum.y > sum.z * 1.25


func _collect_zones(node: Node) -> void:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			# F1 shows them, as see-through red
			var ghost := StandardMaterial3D.new()
			ghost.albedo_color = Color(1.0, 0.15, 0.1, 0.22)
			ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ghost.cull_mode = BaseMaterial3D.CULL_DISABLED
			(n as MeshInstance3D).material_override = ghost
			n.visible = Screen.debug
			_zone_nodes.append(n)


func _make_sky(node: MeshInstance3D) -> void:
	# the far scenery (a dome with the sky and a shell behind it) follows the camera and is scaled up so that it
	# lies behind everything the stage has. A flat sheet that is not centred on the dome (stage 2 has one at
	# height -10, 70 times the picture across) is ground: it stays where the stage puts it.
	var sky_mesh := ArrayMesh.new()
	var ground_mesh := ArrayMesh.new()
	var mesh: ArrayMesh = node.mesh
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var low := Vector3(INF, INF, INF)
		var high := Vector3(-INF, -INF, -INF)
		for v in vertices:
			low = low.min(v)
			high = high.max(v)
		var flat := high.y - low.y < 0.01 and absf((low.x + high.x) * 0.5) + absf((low.z + high.z) * 0.5) > 100.0
		var target := ground_mesh if flat else sky_mesh
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := mesh.surface_get_material(i)
		if material is BaseMaterial3D:
			var copy: BaseMaterial3D = material.duplicate()
			copy.cull_mode = BaseMaterial3D.CULL_BACK if flat else BaseMaterial3D.CULL_DISABLED
			copy.disable_fog = not flat
			material = copy
		target.surface_set_material(target.get_surface_count() - 1, material)
	node.mesh = sky_mesh
	node.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3.ONE * SKY_SCALE
	_sky.append(node)
	if ground_mesh.get_surface_count() > 0:
		var ground := MeshInstance3D.new()
		ground.mesh = ground_mesh
		ground.global_transform = node.get_parent().global_transform if node.get_parent() is Node3D else Transform3D.IDENTITY
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.get_parent().add_child(ground)


func _cast(from: Vector3, to: Vector3, mask: int = 0xFFFFFFFF) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return _body.get_world_3d().direct_space_state.intersect_ray(query)


func _script_input(text: String, hold: bool) -> Array:
	# the test presses of --keys=ACTION@SECONDS and --hold=ACTION@SECONDS. Their times count in the stage's own
	# ticks, from when it starts: the loading screen runs for two and a half seconds before it, and
	# is_action_just_pressed only answers on the tick a press is stamped for, so a wall clock timer presses a
	# button the stage may never see
	var out: Array = []
	for entry in text.split(",", false):
		var parts := entry.split("@")
		if parts.size() != 2 or not InputMap.has_action(parts[0]):
			continue
		var tick := maxi(1, int(round(float(parts[1]) * Engine.physics_ticks_per_second)))
		var release := -1 if hold else tick + maxi(1, int(round(0.1 * Engine.physics_ticks_per_second)))
		out.append({"action": parts[0], "tick": tick, "release": release})
	return out


func _argument(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _place(at: Vector3, yaw: float) -> void:
	_body.global_position = at
	_reset_motion()
	_peak = at.y
	_heading = yaw
	_start = at
	_started = true
	_reset_camera()


func _ground_below(x: float, y: float, z: float) -> Dictionary:
	# the lowest surface within 40 units under the point: a roof over the place where the skater stands is passed
	var best := {}
	var from := Vector3(x, y + 3.0, z)
	for i in 6:
		var hit := _cast(from, Vector3(x, y - 200.0, z), _ground_mask())
		if hit.is_empty():
			break
		var h: float = (hit["position"] as Vector3).y
		if y - h > 40.0 and not best.is_empty():
			break
		best = hit
		from = (hit["position"] as Vector3) + Vector3.DOWN * 0.6
	return best


func _spawn() -> void:
	if not _demo.is_empty():
		var s: Array = _demo["start"]
		var hit := _ground_below(s[0], s[1], s[2])
		var at: Vector3 = (hit["position"] if not hit.is_empty() else Vector3(s[0], s[1], s[2])) + Vector3.UP * 0.5
		_place(at, float(_demo["heading"]) / 65536.0 * TAU)
		return
	var given := _argument("--spawn=")
	if given != "":
		var v := given.split_floats(",")
		if OS.get_cmdline_user_args().has("--exact"):
			# a test: the skater starts where it is told, in the air
			_place(Vector3(v[0], v[1], v[2]), float(v[3]) if v.size() > 3 else 0.0)
			_ledge_fall(_body.global_position)
			var given_speed := _argument("--speed=")
			if given_speed != "":
				_speed = float(given_speed) * TICK
			return
		var hit := _cast(Vector3(v[0], v[1] + 60.0, v[2]), Vector3(v[0], v[1] - 200.0, v[2]), _ground_mask())
		var at: Vector3 = (hit["position"] if not hit.is_empty() else Vector3(v[0], v[1], v[2])) + Vector3.UP * 0.5
		_place(at, float(v[3]) if v.size() > 3 else 0.0)
		return
	var stages: Dictionary = Assets.json("stages")
	var entry: Dictionary = stages.get(str(data.get("stage_id", "1")), {})
	# where most missions of the stage begin, facing what the mission's camera looks at; then the other places
	var places: Array = []
	if entry.has("start"):
		places.append(entry["start"] + entry.get("look", []))
		places.append_array(entry.get("others", []))
	for place in places:
		# a little above the recorded height: the point is where the skater stands, a roof over it must not catch the ray
		var hit := _ground_below(place[0], place[1], place[2])
		if hit.is_empty():
			continue
		var yaw := 0.0
		if place.size() >= 6:
			yaw = atan2(place[3] - place[0], place[5] - place[2])
		_place(hit["position"] + Vector3.UP * 0.5, yaw)
		return
	# no start has ground under it: the nearest floor to the first one, at about its height
	if entry.has("start"):
		var wanted: Array = entry["start"]
		var near := _nearest_floor(Vector3(wanted[0], wanted[1], wanted[2]), 800.0)
		if not near.is_empty():
			var yaw := 0.0
			if entry.has("look"):
				var look: Array = entry["look"]
				yaw = atan2(look[0] - near["position"].x, look[2] - near["position"].z)
			_place(near["position"] + Vector3.UP * 0.5, yaw)
			return
	# nothing there either: level ground near the middle of the stage
	var centre := _bounds.get_center()
	var best := Vector3(centre.x, _bounds.end.y, centre.z)
	var best_score := INF
	var step := maxf(_bounds.size.x, _bounds.size.z) / 40.0
	for gx in range(-20, 21):
		for gz in range(-20, 21):
			var x := centre.x + gx * step
			var z := centre.z + gz * step
			var hit := _cast(Vector3(x, 80.0, z), Vector3(x, -60.0, z), _ground_mask())
			if hit.is_empty() or hit["normal"].y < 0.9:
				continue
			# prefer points on the lowest wide floor near the middle
			var score: float = Vector2(x - centre.x, z - centre.z).length() + absf(hit["position"].y) * 6.0
			if score < best_score:
				best_score = score
				best = hit["position"]
	_place(best + Vector3.UP * 0.5, 0.0)


func _load_demo() -> void:
	var index := int(data.get("demo", -1))
	var demos: Array = Assets.json("demos").get("demos", [])
	if index >= 0 and index < demos.size():
		_demo = demos[index]
		_demo_at = 0
		_demo_left = int(_demo["records"][0][0])


func _demo_step(delta: float) -> void:
	# a record counts the ticks of the game (the pad object steps it once in each)
	_demo_clock += 1.0
	_demo_jump = false
	while _demo_clock >= 1.0 and not _demo.is_empty():
		_demo_clock -= 1.0
		if _demo_left > 0:
			_demo_left -= 1
			continue
		_demo_at += 1
		var records: Array = _demo["records"]
		if _demo_at >= records.size():
			if _background:
				_load_demo()
				_spawn()
			else:
				finished.emit("title", {})
				_demo = {}
			return
		var previous: int = int(records[_demo_at - 1][1])
		var record: Array = records[_demo_at]
		_demo_left = int(record[0])
		if (int(record[1]) & 1) != 0 and (previous & 1) == 0:
			_demo_jump = true


func _boost_held() -> bool:
	if _demo.is_empty():
		return Input.is_action_pressed("boost")
	var record: Array = _demo["records"][mini(_demo_at, _demo["records"].size() - 1)]
	return (int(record[1]) & 8) != 0


func _boost_pressed() -> bool:
	if _demo.is_empty():
		return Input.is_action_just_pressed("boost")
	return _boost_held() and not _was_boost_held


func _jump_pressed() -> bool:
	return Input.is_action_just_pressed("jump") if _demo.is_empty() else _demo_jump


func _load_cans() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var template := Assets.model("models/items.glb")
	if template == null:
		return
	# the pickups of the stage: [record, node, animation, radius, comes back]. The second table (`items_b`) is drawn as a
	# flat grey can; what it is for is not known, so it is not placed.
	var groups: Array = []
	var soul_places := {}
	for record in entry.get("items_c", []):
		soul_places[Vector3(record[0], record[1], record[2]).snapped(Vector3.ONE * 2.0)] = true
	for record in entry.get("cans", []):
		if soul_places.has(Vector3(record[0], record[1], record[2]).snapped(Vector3.ONE * 2.0)):
			continue
		var small: bool = int(record[3]) == 0
		groups.append([record, "can0" if small else "can1", "spin0" if small else "spin1", 5.0 if small else 7.5, small])
	for record in entry.get("items_c", []):
		groups.append([record, "item_c", "spin4", 5.0, false])
	var scenes := {}
	for g in groups:
		var name: String = g[1]
		if not scenes.has(name):
			var scene: Node3D = template.duplicate()
			for child in scene.get_children():
				if child is MeshInstance3D and child.name != name:
					scene.remove_child(child)
					child.free()
			scenes[name] = scene
		var node: Node3D = scenes[name].duplicate()
		node.position = Vector3(g[0][0], g[0][1], g[0][2])
		add_child(node)
		for child in node.get_children():
			if child is MeshInstance3D:
				child.visibility_range_end = CAN_VIEW
		Assets.play_in(node, g[2])
		_cans.append({"node": node, "pos": node.position, "radius": g[3], "kind": 0 if g[4] else 1, "item": g[1].begins_with("item"), "wait": 0.0, "grow": 1.0})
	for scene in scenes.values():
		scene.free()
	template.free()


func _load_points() -> void:
	# the point lists of the +0x1C table, drawn with F1 (what they are for is not known yet)
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var chains: Array = entry.get("points", [])
	if chains.is_empty():
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for chain in chains:
		for i in chain.size():
			var p := Vector3(chain[i][0], chain[i][1], chain[i][2])
			mesh.surface_add_vertex(p)
			mesh.surface_add_vertex(p + Vector3.UP * 14.0)
			if i > 0:
				mesh.surface_add_vertex(Vector3(chain[i - 1][0], chain[i - 1][1] + 1.0, chain[i - 1][2]))
				mesh.surface_add_vertex(p + Vector3.UP)
	mesh.surface_end()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.1, 1.0, 1.0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	_points_view = MeshInstance3D.new()
	_points_view.mesh = mesh
	_points_view.material_override = material
	_points_view.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	_points_view.visible = Screen.debug
	add_child(_points_view)


func _make_car(node: MeshInstance3D) -> void:
	# the vehicles spawned from the sector records of a mission set are parked ones: their task has no update function
	# (`FUN_82379310`); they only react when hit (`FUN_82375e58`, not ported). They are solid here, walls to the spheres
	# of the skater and not ground to its ray
	node.create_trimesh_collision()
	for child in node.get_children():
		if child is StaticBody3D:
			child.collision_layer = WorldProbe.LAYER_WALL | WorldProbe.LAYER_SIDE
			for shape in child.get_children():
				if shape is CollisionShape3D and shape.shape is ConcavePolygonShape3D:
					shape.shape.backface_collision = true
	_cars.append(node)


# Driving traffic (tools/traffic.py, `FUN_8238D6C8`, `FUN_82378BB8` and its update `FUN_823786F8`): every record of the
# mission script's command 9 is a vehicle that follows a route, a motion with position and angle keys, from its start
# phase, `speed` frames of the route per update, starting again at the end. The update is one game tick, 1/30 s.
const TRAFFIC_FRAME := 1.0 / TICK


func _load_traffic() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var info: Dictionary = entry.get("traffic", {})
	var routes: Dictionary = info.get("paths", {})
	for car in info.get("cars", []):
		var route: Dictionary = routes.get(str(int(car["route"])), {})
		var template: MeshInstance3D = _traffic_templates.get(int(car["type"]))
		if route.is_empty() or template == null:
			continue
		var node := MeshInstance3D.new()
		node.mesh = template.mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_traffic.append({"node": node, "route": route, "frame": float(route["frames"]) * float(car["phase"]),
				"speed": float(car["speed"])})


func _route_at(route: Dictionary, frame: float) -> Transform3D:
	var pos := _key_vec(route["pos"], frame)
	var ang := _key_vec(route["ang"], frame) * BAMS
	return Transform3D(Basis.from_euler(ang, EULER_ORDER_ZYX), pos)


func _key_vec(keys: Array, frame: float) -> Vector3:
	var last := keys.size() - 1
	if last < 0:
		return Vector3.ZERO
	if frame <= float(keys[0][0]):
		return Vector3(keys[0][1], keys[0][2], keys[0][3])
	if frame >= float(keys[last][0]):
		return Vector3(keys[last][1], keys[last][2], keys[last][3])
	# binary search for the keys around the frame
	var lo := 0
	var hi := last
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if float(keys[mid][0]) <= frame:
			lo = mid
		else:
			hi = mid
	var a: Array = keys[lo]
	var b: Array = keys[hi]
	var t := (frame - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1.0)
	return Vector3(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t))


func _update_traffic(delta: float) -> void:
	if _traffic.is_empty():
		return
	_traffic_clock += delta
	var steps := int(_traffic_clock / TRAFFIC_FRAME)
	_traffic_clock -= steps * TRAFFIC_FRAME
	for car in _traffic:
		var route: Dictionary = car["route"]
		var frame: float = float(car["frame"]) + float(car["speed"]) * steps
		if frame > float(route["frames"]) - 1.0:
			frame = 0.0
		car["frame"] = frame
		(car["node"] as MeshInstance3D).global_transform = _route_at(route, frame)
	if _trace and Engine.get_physics_frames() % 30 == 0 and not _traffic.is_empty():
		var first_car: Dictionary = _traffic[0]
		print("trace car frame ", snappedf(float(first_car["frame"]), 0.1), " at ",
				str((first_car["node"] as MeshInstance3D).global_position.snapped(Vector3.ONE * 0.1)))


# Walking people (tools/mission.py, `FUN_8248D928` and the state handlers `FUN_8248C5D0`, `FUN_8248C6E0`,
# `FUN_8248D240`): every record of the crowds the stage's missions spawn is one person of a type and a walk variant,
# placed at its first waypoint with the angles of the record, walking to the next waypoints and around again. One
# update is one game tick, 1/30 s, like the traffic. A record of a single waypoint stands and plays its cycle where it
# is.
# `FUN_8248CA80` turns the person toward its waypoint by at most 0x71c of a turn per update (pitch and yaw; the roll
# goes back to level), veers 0x1000 of a turn aside when the skater is closer than 12 units and ahead of it, and counts
# a waypoint as reached within 10 units of it, flat. The walk covers the variant's speed along the forward vector of
# the angles. The game draws the model of the person at the position and yaw of the start of the update.
const PEOPLE_FRAME := 1.0 / TICK
const PEOPLE_TURN := 0x71c          # of a turn a person may turn toward its waypoint per update
const PEOPLE_ASIDE := 0x1000        # of a turn a person veers to walk around the skater
const PEOPLE_NEAR := 12.0           # the skater is walked around within this distance
const PEOPLE_REACH := 10.0          # a waypoint counts as reached within this distance

# The birds (types 43 and 44, variant 22, `FUN_8248d928` and the handlers of PTR_FUN_82d96b20). They stand at their
# single waypoint in state 3 and loop the 16 frame cycle; when the skater comes within 12 units (DAT_82000548) the
# reaction `FUN_8248d738` / `FUN_8248d848` puts them in state 5 and from there state 6 climbs for the 16 frames of
# the takeoff: `FUN_8248d690` adds 0.462963 (DAT_82002968) a tick to the vertical speed up to 1.851852
# (DAT_82002ad8), and the forward speed is 1.851852. The exact clip the climb and the later states use is still OPEN.
const BIRD_TYPES := [43, 44]
const BIRD_NEAR := 12.0             # DAT_82000548, the skater is reacted to within this distance
const BIRD_FLOCK := 12.0            # `FUN_8248d848` looks at the other birds within the same distance
const BIRD_DOT := 0.966             # DAT_82002b1c, and ahead of the one that took off in this cone
const BIRD_SPEED := 1.851852        # DAT_82002ad8, forward speed of the takeoff and the climb
const BIRD_CLIMB := 0.462963        # DAT_82002968, added to the vertical speed a tick
const BIRD_FRAMES := 16             # the takeoff cycle, and the frames state 6 climbs


func _load_people() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var file: Dictionary = Assets.json("people")
	_people_motions = file.get("motions", [])
	_people_speeds = file.get("speeds", [])
	for record in entry.get("people", []):
		var template: Node3D = _people_templates.get(int(record["type"]))
		var variant := int(record["variant"])
		if template == null or variant >= _people_motions.size() or variant >= _people_speeds.size():
			continue
		var way: Array = []
		for w in record["way"]:
			way.append(Vector3(w[0], w[1], w[2]))
		if way.is_empty():
			continue
		var node := Node3D.new()
		var model: Node3D = template.duplicate()
		model.visible = true
		node.add_child(model)
		add_child(node)
		# the objects of the model in the order the motion keys them: the root first, then its parts
		var bones: Array = [model]
		var scales: Array = [model.scale]
		for part in model.get_children():
			bones.append(part)
			scales.append((part as Node3D).scale)
		var motion: Dictionary = _people_motions[variant]
		var frames := int(motion.get("frames", 0))
		var ang := Vector3(float(record["pitch"]), float(record["yaw"]), float(record["roll"]))
		var at: Vector3 = way[0]
		node.transform = Transform3D(Basis(Vector3.UP, ang.y * BAMS), at)
		var kind := int(record["type"])
		var bird := kind in BIRD_TYPES
		_people.append({"node": node, "bones": bones, "scales": scales, "motion": motion, "way": way,
				"count": mini(int(record["n"]), way.size()), "wp": 1, "at": at, "ang": ang,
				"speed": float(_people_speeds[variant]), "type": kind,
				# 0 to 1 are the setup states; a single waypoint person settles into 3 (`FUN_8248c6e0`)
				"state": 3, "vy": 0.0, "flight": 0, "bird": bird,
				# `FUN_8248C5D0` starts the cycle at a random frame of it
				"frame": int(randf() * (float(frames) - 0.5)) if frames > 1 else 0})


func _update_people(delta: float) -> void:
	if _people.is_empty():
		return
	_people_clock += delta
	# a long frame does not fast forward the crowds
	var steps := mini(int(_people_clock / PEOPLE_FRAME), 6)
	_people_clock -= steps * PEOPLE_FRAME
	if steps <= 0:
		return
	_people_tick += 1
	var player := _model.global_position
	for person in _people:
		# the drawn model is the person at its position and yaw (`FUN_8248D928` sets them up before the walk)
		(person["node"] as Node3D).transform = Transform3D(Basis(Vector3.UP, float(person["ang"].y) * BAMS),
				person["at"])
		for _step in range(steps):
			_step_person(person, player)
		# the pose of close people is set every update, that of distant ones at a quarter of that: it cannot be seen
		if person["at"].distance_squared_to(player) < 120.0 * 120.0 or _people_tick % 4 == 0:
			_pose_person(person)
	if _trace and _people_tick % 30 == 0:
		var shown_bird := false
		for person in _people:
			if person["bird"] and not shown_bird:
				shown_bird = true
				print("trace bird state ", person["state"], " at ",
						str((person["at"] as Vector3).snapped(Vector3.ONE * 0.1)),
						" vy ", snappedf(float(person["vy"]), 0.01))
			elif not person["bird"] and int(person["count"]) > 1:
				print("trace person type ", person["type"], " wp ", person["wp"], " at ",
						str((person["at"] as Vector3).snapped(Vector3.ONE * 0.1)))
				break


func _step_person(person: Dictionary, player: Vector3) -> void:
	if person["bird"]:
		_step_bird(person, player)
		return
	var frames := int(person["motion"].get("frames", 0))
	if int(person["count"]) <= 1:
		# `FUN_8248C6E0`: a person of a single waypoint stands and keeps cycling in place
		if frames > 1:
			person["frame"] = (int(person["frame"]) + 1) % frames
		return
	var at: Vector3 = person["at"]
	var dir: Vector3 = person["way"][int(person["wp"])] - at
	var ang: Vector3 = person["ang"]
	if absf(dir.x) >= 0.1 or absf(dir.z) >= 0.1:
		# `FUN_8245ECC8`: turn pitch and yaw toward the waypoint, level the roll
		var yaw := atan2(dir.x, dir.z) / TAU * 65536.0
		var pitch := atan2(dir.y, Vector2(dir.x, dir.z).length()) / TAU * 65536.0
		ang.y = _turn(ang.y, yaw, float(PEOPLE_TURN))
		ang.x = _turn(ang.x, pitch, float(PEOPLE_TURN))
		ang.z = 0.0
	# `FUN_8248CA80`: step aside when the skater is close and ahead of the way the person walks
	var flat := Vector3(dir.x, 0.0, dir.z)
	if at.distance_to(player) < PEOPLE_NEAR:
		var away := Vector3(player.x - at.x, 0.0, player.z - at.z)
		if flat.dot(away) > 0.0:
			if flat.z * away.x - flat.x * away.z >= 0.0:
				ang.y -= float(PEOPLE_ASIDE)
			else:
				ang.y += float(PEOPLE_ASIDE)
	if flat.length_squared() <= PEOPLE_REACH * PEOPLE_REACH:
		person["wp"] = (int(person["wp"]) + 1) % int(person["count"])
	person["ang"] = ang
	# the forward vector of the angles (`FUN_8249DE88` turns the yaw 0x8000 on and pitches the base (0, 0, -1))
	at += Basis(Vector3.UP, ang.y * BAMS) * Basis(Vector3.RIGHT, -ang.x * BAMS) \
			* Vector3(0.0, 0.0, 1.0) * float(person["speed"])
	person["at"] = at
	if frames > 1:
		person["frame"] = (int(person["frame"]) + 1) % frames


func _step_bird(person: Dictionary, player: Vector3) -> void:
	# PTR_FUN_82d96b20 states 3, 5, 6 and 8: idle, takeoff, climb, settle. `FUN_8248d928` checks the reaction
	# before it runs the handler of the state, and only in the states past 1 and before 6.
	var frames := int(person["motion"].get("frames", 0))
	var state := int(person["state"])
	if state == 3 and _bird_reaction(person, player):
		person["state"] = 5
		person["frame"] = 0
		person["vy"] = 0.0
		person["flight"] = 0
		return
	if state == 3 or state == 8:
		if frames > 1:
			person["frame"] = (int(person["frame"]) + 1) % frames
		return
	if state == 5:
		# `FUN_8248d308`: the bird joins the flock table and the next tick is the climb
		person["state"] = 6
		person["frame"] = 0
		return
	if state == 6:
		# `FUN_8248d458` / `FUN_8248d690`: forward at the takeoff speed, the rise growing by 0.462963 a tick
		var ang: Vector3 = person["ang"]
		var forward := Basis(Vector3.UP, ang.y * BAMS) * Basis(Vector3.RIGHT, -ang.x * BAMS) \
				* Vector3(0.0, 0.0, 1.0)
		var at: Vector3 = person["at"] + forward * BIRD_SPEED
		person["vy"] = minf(float(person["vy"]) + BIRD_CLIMB, BIRD_SPEED)
		at.y += float(person["vy"])
		person["at"] = at
		person["flight"] = int(person["flight"]) + 1
		if frames > 1:
			person["frame"] = (int(person["frame"]) + 1) % frames
		if int(person["flight"]) >= BIRD_FRAMES:
			# the 16 frames of the takeoff are over: the walk cycle of the bird is its settled state for now
			person["state"] = 8
			person["frame"] = 0


func _bird_reaction(person: Dictionary, player: Vector3) -> bool:
	# `FUN_8248d738`: the skater within 12 units. `FUN_8248d848`: a bird of the flock within 12 units and ahead of
	# one that is already leaving. The exact use of the skater's motion vector in the first check is still OPEN.
	var at: Vector3 = person["at"]
	if at.distance_to(player) < BIRD_NEAR:
		return true
	var ang: Vector3 = person["ang"]
	var forward := Basis(Vector3.UP, ang.y * BAMS) * Vector3(0.0, 0.0, 1.0)
	for other in _people:
		if other == person or not other["bird"] or int(other["state"]) != 6:
			continue
		var to: Vector3 = other["at"] - at
		if to.length() < BIRD_FLOCK and forward.dot(to.normalized()) > BIRD_DOT:
			return true
	return false


static func _turn(angle: float, target: float, step: float) -> float:
	# `FUN_8249DD80`: the shortest way around the 16-bit turn, at most `step` per update
	var diff := wrapf(target - angle, -32768.0, 32768.0)
	if step < diff:
		return angle + step
	if diff < -step:
		return angle - step
	return target


func _pose_person(person: Dictionary) -> void:
	var bones: Array = person["bones"]
	var scales: Array = person["scales"]
	var nodes: Array = person["motion"].get("nodes", [])
	var frame := int(person["frame"])
	for k in range(mini(bones.size(), nodes.size())):
		var entry: Dictionary = nodes[k]
		var bone: Node3D = bones[k]
		# a keyed channel replaces the value of the object; the rest pose stays where the motion has no keys
		var angles = entry.get("ang")
		if angles != null and frame < angles.size():
			var a: Array = angles[frame]
			bone.basis = Basis.from_euler(Vector3(a[0], a[1], a[2]) * BAMS, EULER_ORDER_ZYX) \
					* Basis.from_scale(scales[k])
		var at = entry.get("pos")
		if at != null and frame < at.size():
			var p: Array = at[frame]
			bone.position = Vector3(p[0], p[1], p[2])
		var scale = entry.get("scl")
		if scale != null and frame < scale.size():
			var s: Array = scale[frame]
			bone.scale = Vector3(s[0], s[1], s[2])


# Spraying. Read from the x86 code (`FUN_004E4440`, the tagging state of the player; `FUN_004E4000`, one gesture of the
# tables in assets/gestures.json): the skater is put on the first standing point of the spot, faces the wall, and has to
# perform the gestures of the step with the stick; a step done moves him to the next point; a failed gesture ends the
# tagging, the spot keeps its state. The stick angle is the game's: 0 up, 65536 a turn, growing towards the left, kept in
# the top byte; the length is a byte over 255. Not ported: the paint strokes drawn while spraying (the picture appears
# when the last step is done), the camera of the tagging, the pictures chosen from the art mask of the spot (random here).
const STICK_DEAD := 0.1
const STICK_FLICK := 0.8


func _load_spots() -> void:
	var entry: Dictionary = Assets.json("stages").get(str(data.get("stage_id", "1")), {})
	var arts: Dictionary = Assets.json("graffiti")
	for sd in entry.get("spots", []):
		var quad: Array = sd.get("quad", [])
		if quad.size() < 6 or sd.get("points", []).is_empty():
			continue
		var holder := Node3D.new()
		add_child(holder)
		# the quad the picture is drawn on: two triangles with their texture coordinates
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		for q in quad:
			verts.append(Vector3(q[0], q[1], q[2]))
			uvs.append(Vector2(q[3], q[4]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var decal := MeshInstance3D.new()
		decal.mesh = mesh
		decal.visible = false
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(decal)
		# the volume the skater tags from, in the frame of the wall (its front vector turned to +Z)
		var front: Array = sd.get("front", [0.0, 0.0, 1.0])
		var yaw := atan2(float(front[0]), float(front[2]))
		var frame := Basis(Vector3.UP, -yaw)
		var low := Vector3(INF, INF, INF)
		var high := Vector3(-INF, -INF, -INF)
		for v in sd.get("volume", []):
			var w := frame * Vector3(v[0], v[1], v[2])
			low = low.min(w)
			high = high.max(w)
		var first := Vector3(sd["points"][0][0], sd["points"][0][1], sd["points"][0][2])
		var icon := Sprite3D.new()
		icon.texture = Assets.texture("images/sprayy.png")
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.pixel_size = 0.12
		icon.shaded = false
		icon.position = first + Vector3.UP * 14.0
		holder.add_child(icon)
		var size_key := "256x128" if int(sd["level"]) == 3 else "128x128"
		_spots.append({"data": sd, "node": holder, "decal": decal, "icon": icon, "tagged": false, "next": 0,
				"face": yaw + PI, "frame": frame, "low": low, "high": high, "art": arts.get(size_key, []),
				"first": first})


func _spot_near() -> int:
	var at := _body.global_position
	for i in _spots.size():
		var sp: Dictionary = _spots[i]
		if sp["tagged"]:
			continue
		var local: Vector3 = (sp["frame"] as Basis) * at
		var low: Vector3 = sp["low"]
		var high: Vector3 = sp["high"]
		if local.x >= low.x and local.x <= high.x and local.y >= low.y and local.y <= high.y \
				and local.z >= low.z and local.z <= high.z:
			return i
	return -1


func _update_spots(_delta: float) -> void:
	for i in _spots.size():
		var sp: Dictionary = _spots[i]
		var icon: Sprite3D = sp["icon"]
		icon.visible = not sp["tagged"]
		if not sp["tagged"]:
			icon.position = (sp["first"] as Vector3) + Vector3.UP * (14.0 + sin(Time.get_ticks_msec() * 0.004 + i) * 1.5)
	var near := _spot_near()
	if _tag_hint:
		_tag_hint.visible = near >= 0 and _tag.is_empty() and not _background and _cans_left > 0
	if near >= 0 and _tag.is_empty() and _mode == MODE_GROUND and Input.is_action_just_pressed("spray") and not _background:
		_start_tag(near)


func _stick_game() -> Vector2:
	# the stick as the game's input object holds it: the angle in 16 bit units of a turn (up is zero, right is a
	# quarter turn the positive way: FUN_004E8970 returns the signed byte +0x6E times 256). The pad builds that
	# byte in FUN_004AD010 from the axes, DAT_00DF9DF0 = FUN_00496570(axis1, -axis0), whose cases of a zero
	# component read: forward 0, right +0x4000, back 0x8000, left -0x4000; the digital fallback of FUN_004E91C0
	# gives the same bytes to the buttons of FUN_005966B0 (id 0 up 0x00, 1 down 0x80, 2 left 0xC0, 3 right 0x40).
	# The length is 0..1 in 255 steps (FUN_004E8990 returns +0x6F / 255)
	if not _demo.is_empty():
		var record: Array = _demo["records"][mini(_demo_at, _demo["records"].size() - 1)]
		var raw := int(record[2]) & 0xFF
		if raw > 127:
			raw -= 256
		return Vector2(float(raw * 256), float(int(record[3])) / 255.0)
	var x := Input.get_action_strength("right") - Input.get_action_strength("left")
	var y := Input.get_action_strength("down") - Input.get_action_strength("up")
	var len := sqrt(x * x + y * y)
	if len < 0.01:
		return Vector2(0.0, 0.0)
	var angle := atan2(x, -y)
	var byte := int(roundf(angle / TAU * 256.0)) & 0xFF
	if byte > 127:
		byte -= 256
	return Vector2(float(byte * 256), floorf(clampf(len, 0.0, 1.0) * 255.0) / 255.0)


func _angle_diff(a: float, b: float) -> int:
	# FUN_00486870: b - a taken into -32768 .. 32767
	var d := (int(b) & 0xFFFF) - (int(a) & 0xFFFF)
	if d > 0x7FFF:
		d -= 0x10000
	if d < -0x8000:
		d += 0x10000
	return d


func _tag_class() -> int:
	var characters: Array = Assets.json("gestures").get("characters", [])
	var id := int(data.get("character", 0))
	if id >= 0 and id < characters.size():
		return clampi(int(characters[id][2]), 0, 2)
	return 0


func _max_cans() -> int:
	var characters: Array = Assets.json("gestures").get("characters", [])
	var id := int(data.get("character", 0))
	if id >= 0 and id < characters.size():
		return int(characters[id][3])
	return 20


func _start_tag(index: int) -> void:
	var sp: Dictionary = _spots[index]
	if Assets.json("gestures").is_empty():
		return
	# FUN_004E4440 case 0: with no spray can left the spot cannot be started
	if _cans_left < 1:
		return
	var st := _stick_game()
	_tag = {"spot": index, "step": int(sp["next"]), "k": 0, "state": 0, "prev_angle": st.x, "prev_mag": st.y,
			"pause": 0.0, "size": _tag_class()}
	_flat = Vector3.ZERO
	_speed = 0.0
	_body.velocity = Vector3.ZERO
	_place_at_point()


func _place_at_point() -> void:
	# FUN_004E4440 case 0: the skater stands on the point of the step, turned to the wall
	var sp: Dictionary = _spots[_tag["spot"]]
	var pts: Array = sp["data"]["points"]
	var step: int = _tag["step"]
	_body.global_position = Vector3(pts[step][0], pts[step][1], pts[step][2])
	_heading = float(sp["face"])
	_body.rotation.y = _heading
	_tag["state"] = 0
	_tag["k"] = 0
	var start: Array = Assets.json("gestures").get("start", [128])
	_play_loop(int(start[randi() % start.size()]), 1.0)


func _gesture_motion(g: int) -> int:
	# FUN_004E3A30: one of the motions the mask of the gesture allows (the list of the second set is for three
	# entries of the pointer table that are not used here)
	var table: Dictionary = Assets.json("gestures")
	var mask := int((table.get("masks", []) as Array)[g])
	var bits: Array = []
	for b in 32:
		if (mask >> b) & 1:
			bits.append(b)
	if bits.is_empty():
		return MOTION_IDLE
	var list: Array = table["motions_a"]
	return int(list[mini(int(bits[randi() % bits.size()]), list.size() - 1)])


func _gesture() -> int:
	# FUN_004E4000: 0 nothing yet, 1 going on, 2 the step is done, 3 failed
	var table: Dictionary = Assets.json("gestures")
	var seq: Dictionary = table["sequences"][_tag["size"]][_tag["step"]]
	var count: int = seq["count"]
	var gid: int = int(seq["list"][mini(int(_tag["k"]), 2)])
	var g: Array = table["gestures"][gid]
	var a: int = g[0]
	var b: int = g[1]
	var c: int = g[2]
	var e: int = g[4]
	var kind: int = g[6]
	var st := _stick_game()
	var cur: float = st.x
	var mag: float = st.y
	var prev: float = _tag["prev_angle"]
	var prev_mag: float = _tag["prev_mag"]
	var fail := false
	if kind == 1 and _angle_diff(prev, cur) < 0:
		fail = true
	elif kind == 2 and _angle_diff(prev, cur) > 0:
		fail = true
	if mag <= STICK_DEAD:
		fail = true
	if int(_tag["state"]) == 0:
		if kind == 0:
			if mag <= STICK_FLICK or prev_mag > STICK_FLICK:
				return 1
			if _angle_diff(a, cur) <= 0 or _angle_diff(b, cur) >= 0:
				return 1
			_play_loop(_gesture_motion(gid), 1.0)
			_tag["k"] = int(_tag["k"]) + 1
			if int(_tag["k"]) < count:
				return 1
			return 2
		if _angle_diff(a, prev) <= 0 or _angle_diff(b, prev) >= 0 or mag <= STICK_DEAD:
			return 0
		if kind == 1:
			if _angle_diff(c, prev) > 0 or _angle_diff(c, cur) < 0:
				return 0
		else:
			if _angle_diff(c, prev) < 0 or _angle_diff(c, cur) > 0:
				return 0
		_play_loop(_gesture_motion(gid), 1.0)
		_tag["state"] = 1
	elif int(_tag["state"]) != 1:
		return 1
	if fail:
		return 3
	if kind == 1:
		if _angle_diff(e, prev) <= 0 and _angle_diff(e, cur) >= 0:
			_tag["k"] = int(_tag["k"]) + 1
			_tag["state"] = 0
			if count <= int(_tag["k"]):
				return 2
	elif kind == 2:
		if _angle_diff(e, prev) >= 0 and _angle_diff(e, cur) <= 0:
			_tag["k"] = int(_tag["k"]) + 1
			_tag["state"] = 0
			if count <= int(_tag["k"]):
				return 2
	return 1


func _update_tag(delta: float) -> void:
	var sp: Dictionary = _spots[_tag["spot"]]
	_body.velocity = Vector3.ZERO
	_flat = Vector3.ZERO
	_speed = 0.0
	if float(_tag["pause"]) > 0.0:
		# after a failed gesture the skater stands a moment (FUN_004E3BE0 plays pose 0x85 / 0x84)
		_tag["pause"] = float(_tag["pause"]) - delta
		if float(_tag["pause"]) <= 0.0:
			_tag = {}
		_update_camera(delta)
		return
	if Input.is_action_just_pressed("jump"):
		_tag = {}
		return
	var result := _gesture()
	if result == 2 or result == 3:
		_cans_left = maxi(_cans_left - 1, 0)       # FUN_004E3C40 and FUN_004E3BE0 take one can
	if result == 2:
		# FUN_004E3C40: the next point; after the last one the spot is done
		sp["next"] = int(_tag["step"]) + 1
		if int(sp["next"]) >= (sp["data"]["points"] as Array).size():
			_finish_tag(sp)
			_tag = {}
			_update_camera(delta)
			return
		_tag["step"] = int(sp["next"])
		_place_at_point()
	elif result == 3:
		_tag["pause"] = 0.5
		_play_loop(133, 1.0)
	if not _tag.is_empty():
		var st := _stick_game()
		_tag["prev_angle"] = st.x
		_tag["prev_mag"] = st.y
	_update_camera(delta)


func _finish_tag(sp: Dictionary) -> void:
	sp["tagged"] = true
	var arts: Array = sp["art"]
	if not arts.is_empty():
		var texture := Assets.texture(str(arts[randi() % arts.size()]))
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.3
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		(sp["decal"] as MeshInstance3D).material_override = material
		(sp["decal"] as MeshInstance3D).visible = true


# What the game does with the objects it spawns from the dynamic object table of a stage (read from the code of the
# task classes `FUN_82382b10`, `FUN_8237b270` and the motion of the table):
#  - a pole (type 2): when hit it turns to face `atan2(camera z, -camera x)` and plays a motion of 17 frames, one a
#    frame, that swings its shaft (second object) about its own X axis: keys every 2 frames of 0, -4484, 4004, -2730,
#    2184, -1456, 910, -364, 0 (65536 per turn);
#  - a cone (type 27, class `FUN_8237b270`): the first hit gives it the speed of the hitter (x and z) and half of it
#    upwards, a spin about all three axes of up to 600, 800 and 1000 per frame, gravity 0.098 a frame, and it is gone
#    after 60 frames.
# The frame is a game tick, 1/30 s.
const POLE_KEYS := [0, -4484, 4004, -2730, 2184, -1456, 910, -364, 0]
const POLE_FRAMES := 17
const BAMS := TAU / 65536.0
const PROP_FRAME := 1.0 / TICK
const CONE_GRAVITY := 0.098
const CONE_LIFE := 60


func _update_props(delta: float) -> void:
	var at := _body.global_position
	var cam := _camera.global_position
	for p in _props:
		var node: Node3D = p["node"]
		var rest: Transform3D = p["rest"]
		var state: int = p["state"]
		if state == 0:
			var local := rest.affine_inverse() * at
			var half := 2.5 + BODY_RADIUS
			if absf(local.x) < half and absf(local.z) < half and local.y > -4.0 and local.y < 14.0:
				p["state"] = 1
				p["frame"] = 0.0
				p["clock"] = 0.0
				if _trace:
					print("prop hit ", node.name)
				if p["cone"]:
					var frame_velocity := _flat / TICK
					p["v"] = Vector3(frame_velocity.x, frame_velocity.length() * 0.5, frame_velocity.z)
					p["spin"] = Vector3(randf() * 600.0, randf() * 800.0, randf() * 1000.0) * BAMS
					p["euler"] = rest.basis.get_euler(EULER_ORDER_ZYX)
				else:
					# the swing is turned to the direction of atan2(camera z, -camera x) in the game's own angles
					var yaw := atan2(cam.z, -cam.x)
					p["yaw_basis"] = Basis(Vector3.UP, yaw)
			continue
		p["clock"] = float(p["clock"]) + delta
		var steps := int(float(p["clock"]) / PROP_FRAME)
		if steps <= 0:
			continue
		p["clock"] = float(p["clock"]) - steps * PROP_FRAME
		if p["cone"]:
			var pos := node.global_position
			var v: Vector3 = p["v"]
			var euler: Vector3 = p["euler"]
			var spin: Vector3 = p["spin"]
			for i in steps:
				pos += v
				v.y -= CONE_GRAVITY
				euler += spin
				p["frame"] = float(p["frame"]) + 1.0
			p["v"] = v
			p["euler"] = euler
			node.global_transform = Transform3D(Basis.from_euler(euler, EULER_ORDER_ZYX), pos)
			if float(p["frame"]) > CONE_LIFE:
				node.visible = false
				p["state"] = 2
		else:
			p["frame"] = float(p["frame"]) + steps
			var f: float = p["frame"]
			if f >= POLE_FRAMES - 1:
				p["state"] = 0
				f = 0.0
			var k := int(f / 2.0)
			var a: float = float(POLE_KEYS[mini(k, 8)])
			var b: float = float(POLE_KEYS[mini(k + 1, 8)])
			var angle := lerpf(a, b, (f - k * 2.0) / 2.0) * BAMS
			var tilt: Node3D = p["tilt"]
			if tilt:
				# the shaft turns about the X axis of the pole, which has been turned to the direction above
				node.global_transform = Transform3D((p["yaw_basis"] as Basis), rest.origin)
				tilt.transform = Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO)
			if p["state"] == 0:
				node.global_transform = rest
				if tilt:
					tilt.transform = Transform3D.IDENTITY


func _update_cans(delta: float) -> void:
	# a can is taken by touching it; a small one grows back in a minute, a large one does not come back
	var at := _body.global_position + Vector3.UP * BODY_TALL * 0.5
	for can in _cans:
		var node: Node3D = can["node"]
		var wait: float = can["wait"]
		if wait < 0.0:
			continue
		if wait > 0.0:
			wait = maxf(wait - delta, 0.0)
			can["wait"] = wait
			if wait == 0.0:
				node.visible = true
				can["grow"] = 0.1
				node.scale = Vector3.ONE * 0.1
			continue
		var grow: float = can["grow"]
		if grow < 1.0:
			grow = minf(grow + delta * 6.0, 1.0)
			can["grow"] = grow
			node.scale = Vector3.ONE * grow
		if at.distance_to(can["pos"]) < float(can["radius"]) + BODY_RADIUS:
			if can["item"]:
				_item_count += 1
			else:
				_can_count += 1
				# the pickup types 0x14 and 0x15 of the player code add 1 and 5 cans; taken to be the small and
				# the large can in that order
				_cans_left = mini(_cans_left + (1 if can["kind"] == 0 else 5), _max_cans())
			_can_label.text = "CANS %d   ITEMS %d" % [_can_count, _item_count]
			_can_label.visible = Screen.debug
			node.visible = false
			can["wait"] = CAN_RESPAWN if can["kind"] == 0 else -1.0


func _nearest_floor(at: Vector3, radius: float) -> Dictionary:
	# the closest flat surface below `at` (looking down to 450 units under it), searched in rings round it
	var best := {}
	var best_distance := INF
	var ring := 0.0
	while ring <= radius and best.is_empty():
		var count := maxi(1, int(ring / 25.0) * 2)
		for k in count:
			var angle := TAU * float(k) / float(count)
			var x := at.x + cos(angle) * ring
			var z := at.z + sin(angle) * ring
			var hit := _cast(Vector3(x, at.y + 80.0, z), Vector3(x, at.y - 450.0, z), _ground_mask())
			if hit.is_empty() or hit["normal"].y < 0.9:
				continue
			var distance := ring + absf(hit["position"].y - at.y) * 0.1
			if distance < best_distance:
				best_distance = distance
				best = hit
		ring += 25.0
	return best


func _physics_process(delta: float) -> void:
	if not _started:
		return
	_ticks += 1
	for entry in _scripted:
		if entry["tick"] == _ticks:
			Input.action_press(entry["action"])
		elif entry["release"] == _ticks:
			Input.action_release(entry["action"])
	if not _demo.is_empty():
		_demo_step(delta)
	_clock_left = maxf(_clock_left - delta, 0.0)
	_hud_view.time_left = _clock_left
	_hud_view.cans = _cans_left
	_update_cans(delta)
	_update_props(delta)
	_update_spots(delta)
	_update_traffic(delta)
	_update_people(delta)
	if not _tag.is_empty():
		_update_tag(delta)
		return
	_since_change += delta
	# FUN_004CE390, the tick of the player object: the counters run down, a motion that had the movement held ends
	# with its clip, the stick samples shift along and the new one is read
	if _tired > 0:
		_tired -= 1
	if _skid_latch and _clip_done():
		_skid_latch = false
	_angle_hist.push_front(_stick_angle)
	_mag_hist.push_front(_stick_mag)
	_angle_hist.resize(HISTORY)
	_mag_hist.resize(HISTORY)
	var stick := _stick_game()
	_stick_angle = int(stick.x)
	_stick_mag = stick.y
	# +0x190: the angle of the stick against the way the camera looks, which the turning aims for
	_stick_target = _wrap_bams(_angle_bams(_camera_yaw) - _stick_angle)
	var press := _take_jump()
	match _mode:
		MODE_GROUND:
			_ground_tick(press)
		MODE_AIR:
			_air_tick()
		MODE_CRASH:
			_crash_tick()
		MODE_GRIND:
			_grind_tick(press)
		MODE_WALL:
			_wall_ride_tick(press)
	_flat = Vector3(sin(_heading), 0.0, cos(_heading)) * _speed
	_keep_inside()
	if _body.global_position.y < _bounds.position.y - 200.0:
		_body.global_position = _start
		_reset_motion()
	_show_orientation()
	_animate(delta, _mode == MODE_GROUND)
	_update_camera(delta)
	if _trace and (_trace_ticks or Engine.get_physics_frames() % 15 == 0):
		print("trace ", _body.global_position, " mode ", _mode, " speed ", snappedf(_speed / TICK, 0.001),
				" vy ", snappedf(_vy, 0.001), " slope ", _slope, " heading ", snappedf(rad_to_deg(_heading), 1.0),
				" camera ", snappedf(rad_to_deg(_camera_yaw), 1.0), " stick ", _stick_angle, " target ", _stick_target,
				" motion ", _current_motion, " clip ", ("m%03d" % _anim_slot if _anim_slot >= 0 else "-"),
				" frame ", snappedf(_anim_frame, 0.1), " lean ", snappedf(_lean, 0.01), " wall ", _wall_ahead,
				" blocked by ", _blocker)
	if _hud.visible:
		_hud.text = "%s   speed %.2f   motion %d   cans %d   at %s\n blocked by: %s\n sound test (, . /): %s\n arrows/WASD move   Shift boost   Space jump   Q E R F camera   Esc back   [ ] step through motions" % [
				str(data.get("name", "")), _speed / TICK, _current_motion, _can_count, str(_body.global_position.snapped(Vector3.ONE)), _blocker,
				_effect_labels[_effect_index] if _effect_index >= 0 else "-"]


# ---- the parameter blocks: floats and integers of the same dwords (tools/physics.py)

func _load_physics() -> void:
	_physics = Assets.json("physics")
	var characters: Array = _physics.get("characters", [])
	if characters.is_empty():
		push_error("assets/physics.json is missing: run tools/physics.py")
		return
	var id := clampi(int(data.get("character", 0)), 0, characters.size() - 1)
	_cfloat = characters[id]["f"]
	_cint = characters[id]["i"]
	_sfloat = _physics["shared"]["f"]
	_sint = _physics["shared"]["i"]
	_probe.world = _body.get_world_3d()
	_probe.body = _body.get_rid()
	_probe.typed = _typed


func _cf(offset: int) -> float:
	# a float of the character's block (the block at *(player + 0x8C))
	return float(_cfloat[offset >> 2])


func _ci(offset: int) -> int:
	return int(_cint[offset >> 2])


func _sf(offset: int) -> float:
	# a float of the block all skaters share (*(player + 0x88))
	return float(_sfloat[offset >> 2])


func _si(offset: int) -> int:
	return int(_sint[offset >> 2])


func _bams_rad(a: int) -> float:
	return float(a) / 65536.0 * TAU


func _take_jump() -> bool:
	# the press of the jump button this tick (FUN_004E8910: held now and not held a tick ago)
	var pressed := _jump_latch or _jump_pressed()
	_jump_latch = false
	return pressed


func _jump_down() -> bool:
	# FUN_004E88E0, the jump button held
	if not _demo.is_empty():
		var record: Array = _demo["records"][mini(_demo_at, _demo["records"].size() - 1)]
		return (int(record[1]) & 1) != 0
	return Input.is_action_pressed("jump")


func _rail_type(hit: Dictionary) -> int:
	# the type of the rail a ray found, or -1 when it found anything else
	var body := hit.get("collider") as Node
	if body == null or not body.has_meta("mask") or int(body.get_meta("mask")) != 4:
		return -1
	var kind := int(body.get_meta("type"))
	return kind if RAIL_TYPES.has(kind) else -1


func _rail_direction(hit: Dictionary) -> Vector3:
	# FUN_004D5270: the way a rail runs, from the triangle the ray found: from the middle of its shortest edge to the
	# middle of its longest, which for the thin triangles of a rail is along it. The sign follows the way the skater goes
	var body := hit["collider"] as Node
	var faces: PackedVector3Array = body.get_meta("faces")
	var face := int(hit.get("face_index", -1))
	var along := Vector3(sin(_heading), 0.0, cos(_heading)) * (1.0 if _speed >= 0.0 else -1.0)
	if face < 0 or face * 3 + 2 >= faces.size():
		return along
	var v := [faces[face * 3], faces[face * 3 + 1], faces[face * 3 + 2]]
	var shortest := 0
	var longest := 0
	var low := INF
	var high := -INF
	for i in 3:
		var length: float = (v[i] as Vector3).distance_to(v[(i + 1) % 3])
		if length < low:
			low = length
			shortest = i
		if length > high:
			high = length
			longest = i
	var near_end: Vector3 = ((v[shortest] as Vector3) + (v[(shortest + 1) % 3] as Vector3)) * 0.5
	var far_side: Vector3 = ((v[longest] as Vector3) + (v[(longest + 1) % 3] as Vector3)) * 0.5
	var axis := (far_side - near_end)
	if axis.length() < 0.001:
		return along
	axis = axis.normalized()
	return axis if axis.dot(along) >= 0.0 else -axis


# ---- on a wall

func _try_wall_ride(pressed: Vector3, at: Vector3, from: Vector3) -> void:
	# FUN_004D88A0 (the type 4 of the wall lists) and FUN_004D59F0: a skater above where it took off that meets a wall
	# meant for riding, within 80 degrees of running along it, rides it. A wall that was jumped off cannot be taken from the
	# side the jump left it
	var n := _probe.contact(pressed, _air_heights(), _cf(0x11C), WorldProbe.LAYER_RIDE)
	if n == Vector3.ZERO or at.y <= _air_start_y:
		return
	if _anchor_set:
		var gap := Vector3(_anchor_pos.x - at.x, 0.0, _anchor_pos.z - at.z)
		if gap.dot(_anchor_normal) >= 0.0:
			return
	var dir := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if dir.length() < 0.001:
		dir = Vector3(sin(_heading), 0.0, cos(_heading)) * (1.0 if _speed >= 0.0 else -1.0)
	dir = dir.normalized()
	var across := absf(dir.dot(n))
	if asin(clampf(across, 0.0, 1.0)) >= _bams_rad(_si(0xDC)):
		return
	var tangent := dir - n * dir.dot(n)
	if tangent.length() < 0.001:
		return
	var along := atan2(tangent.x, tangent.z)
	var side := _wrap_bams(_angle_bams(along) - _angle_bams(_heading))
	_wall_side = (side > 0) if _speed >= 0.0 else (side < 1)
	_heading = along if _speed >= 0.0 else along + PI
	_ride_normal = n
	_start_wall_ride()


func _start_wall_ride() -> void:
	# FUN_004F13F0: the ride lasts 15 ticks (the shared block +0x98) with no fall, on the side the skater is on
	_mode = MODE_WALL
	_ride_left = _si(0x98)
	_vy = 0.0
	_launch = 0
	_grind_distance = 0.0
	_motion_goal = 46 if _wall_side else 51
	_skid_latch = true
	_launch_camera = 0
	if _trace:
		print("trace wall ride at ", _body.global_position, " side ", _wall_side, " heading ", snappedf(rad_to_deg(_heading), 1.0))


func _wall_ride_tick(press: bool) -> void:
	# FUN_004F1310 and FUN_004D7930: the skater goes on along the wall at its speed and height, big spheres (radius 6) on
	# the wall; a press of the button jumps off it, the time or the wall running out lets it fall, the ground under it
	# lands it
	if press:
		_start_jump(JUMP_WALL)
		return
	_ride_left -= 1
	if _ride_left < 0:
		_ledge_fall(_body.global_position)
		return
	var from := _body.global_position
	var ahead := Vector3(sin(_heading), 0.0, cos(_heading))
	var to := from + ahead * (_speed / TICK)
	var hit := _probe.ground(to + Vector3.UP * _cf(0x12C), to, 0x81)
	var pushed := _probe.push_out(to, [_cf(0x254), _cf(0x260)], _cf(0x120), Vector3.UP, true)
	var low := _probe.push_out(pushed["pos"], [_cf(0x26C)], _cf(0x11C), Vector3.UP, true)
	var on: Vector3 = low["pos"]
	_body.global_position = on
	if not hit.is_empty():
		_land(hit, [], Vector3(on.x - from.x, 0.0, on.z - from.z))
		return
	var n := _probe.contact(on, [_cf(0x254), _cf(0x260)], _cf(0x120) + 0.5, WorldProbe.LAYER_RIDE)
	if n == Vector3.ZERO:
		_ledge_fall(on)
		return
	_ride_normal = n


# ---- on a rail

func _start_grind(hit: Dictionary) -> void:
	# FUN_004D9F00 (the heading of the rail, no loss of speed) and FUN_004E6640: the skater lands on a rail and rides it.
	# One of six poses is picked; a skater standing still on a rail going down gets 0.0926 a tick to start with
	_mode = MODE_GRIND
	_rail_free = false
	_vy = 0.0
	_launch = 0
	_peak = (hit["position"] as Vector3).y
	_set_ground(hit["normal"])
	_surface = _hit_type(hit)
	_ground_y = (hit["position"] as Vector3).y
	_body.global_position = hit["position"]
	_align_to_rail(hit)
	if _speed == 0.0 and _slope < 0:
		_speed = 0.0925926 * TICK
	_grind_left = 6
	_grind_distance = 0.0
	_grind_variant = randi() % GRIND_MOTIONS.size()
	_motion_goal = GRIND_MOTIONS[_grind_variant]
	_skid_latch = true
	_braking = false
	_burst = 0
	_burst_cool = 0
	if _trace:
		print("trace grind at ", _body.global_position, " type ", _rail_type(hit), " speed ", snappedf(_speed / TICK, 0.001), " heading ", snappedf(rad_to_deg(_heading), 1.0))


func _align_to_rail(hit: Dictionary) -> void:
	var axis := _rail_direction(hit)
	if absf(axis.x) + absf(axis.z) > 0.001:
		_heading = atan2(axis.x, axis.z) if _speed >= 0.0 else atan2(-axis.x, -axis.z)
	_set_ground(hit["normal"])


func _grind_tick(press: bool) -> void:
	# FUN_004E6130 and FUN_004E64C0: no stick. The speed comes from the slope under the rail and a little friction
	# (FUN_004E6220); a press of the jump button hops off, a rail that runs out or stops the skater drops it
	if press:
		_rail_free = true
		_start_jump(JUMP_RAIL)
		return
	_grind_distance += absf(_speed) / TICK
	if _grind_distance > _sf(0x9C):
		_grind_distance = 0.0
		_grind_variant = randi() % GRIND_MOTIONS.size()
		_motion_goal = GRIND_MOTIONS[_grind_variant]
	_rail_speed()
	if _speed == 0.0:
		_grind_left -= 1
		if _grind_left < 0:
			_slope = 0
			_rail_free = false
			_ledge_fall(_body.global_position)
			return
	_grind_move()


func _rail_speed() -> void:
	# FUN_004E6220: going down a rail the skater gains up to 0.0463 a tick (from 3 degrees to 35), going up it loses
	# 0.00648 and up to 0.0185 more, on the flat it loses 0.00648 (0.0185 when slow)
	var before := _speed
	var pace := _speed / TICK
	var gain := 0.0
	var low := _si(0x74)
	var far := _si(0x84)
	if _slope < -low:
		gain = _sf(0x88) if _slope < -far else float(absi(_slope) - low) * _sf(0x88) / float(far - low)
	elif _slope > low:
		var base := -_sf(0x78)
		if _slope > _si(0x8C):
			gain = base - _sf(0x90)
		else:
			gain = base - float(_slope - low) * _sf(0x90) / float(_si(0x8C) - low)
		if pace <= _sf(0x7C) and pace != _sf(0x7C):
			gain = base - _sf(0x80)
	elif pace >= 0.0:
		gain = 0.0 if pace <= 0.0 else -(_sf(0x78) if pace >= _sf(0x7C) else _sf(0x80))
	else:
		gain = _sf(0x78) if pace <= -_sf(0x7C) else _sf(0x80)
	pace += gain
	_speed = pace * TICK
	if (before > 0.0 and _speed <= 0.0) or (before < 0.0 and _speed >= 0.0):
		_speed = 0.0
	else:
		_speed = clampf(_speed, -_sf(0x70) * TICK, _sf(0x70) * TICK)


func _grind_move() -> void:
	# FUN_004D9320 and FUN_004D73F0: along the rail by the speed, and the ray (ground and rails, mask 5) puts the skater
	# back on it. Still on a rail: on; on the ground: it lands; nothing: it falls
	var from := _body.global_position
	var ahead := _tilt * Vector3(sin(_heading), 0.0, cos(_heading))
	var to := from + ahead * (_speed / TICK)
	var up := _tilt * Vector3(0.0, _cf(0x12C), 0.0)
	var hit := _probe.ground(to + up, to - up, 5)
	if hit.is_empty():
		_body.global_position = to
		_rail_free = true
		_ledge_fall(to)
		return
	_body.global_position = hit["position"]
	_ground_y = (hit["position"] as Vector3).y
	if _rail_type(hit) < 0:
		# FUN_004E6480: the rail has ended on the ground
		_set_ground(hit["normal"])
		_mode = MODE_GROUND
		_rail_free = true
		_motion_goal = 70
		_skid_latch = true
		_idle_count = 0
		return
	_align_to_rail(hit)
	var pushed := _probe.push_out(_body.global_position, _ground_heights(), _cf(0x11C), _tilt * Vector3.UP)
	_body.global_position = pushed["pos"]
	if not (pushed["walls"] as Array).is_empty():
		# FUN_004E6600: into a wall it falls with no speed
		_speed = 0.0
		_rail_free = false
		_ledge_fall(_body.global_position)


func _reset_motion() -> void:
	# the state of a skater put down on the ground (FUN_004EDF00): standing, the ground under it unknown
	_mode = MODE_GROUND
	_speed = 0.0
	_flat = Vector3.ZERO
	_vy = 0.0
	_tilt = Basis.IDENTITY
	_normal = Vector3.UP
	_slope = 0
	_surface = -1
	_wall_ahead = false
	_braking = false
	_brake_hold = false
	_revert_latch = false
	_skid_latch = false
	_no_accel = false
	_burst = 0
	_burst_cool = 0
	_idle_count = 0
	_tired = 0
	_body.velocity = Vector3.ZERO


func _show_orientation() -> void:
	# FUN_004EB830 turns the drawn figure to the ground a fifth of the way a tick; the heading it takes as it is
	var target_pitch := 0
	var target_roll := 0
	if _mode != MODE_AIR:
		target_pitch = _tilt_pitch
		target_roll = _tilt_roll
	_shown_pitch = _wrap_bams(_shown_pitch + _wrap_bams(target_pitch - _shown_pitch) / 5)
	_shown_roll = _wrap_bams(_shown_roll + _wrap_bams(target_roll - _shown_roll) / 5)
	_body.basis = Basis(Vector3.RIGHT, _bams_rad(_shown_pitch)) * Basis(Vector3.BACK, _bams_rad(_shown_roll)) \
			* Basis(Vector3.UP, _heading)


# ---- on the ground

func _ground_tick(press: bool) -> void:
	# FUN_004EEA60: a press of the jump button takes off, anything else is the movement of FUN_004EDFF0 and a step
	if press:
		# FUN_004EEA60: on a curved ramp going up at more than 182 of 65536 and over 1.85 a tick the jump is the ramp's own
		if PIPE_TYPES.has(_surface) and _surface == 10 and _slope > _ci(0x108) and _speed > _cf(0x104) * TICK:
			_start_jump(JUMP_PIPE)
		else:
			_start_jump(JUMP_NORMAL)
		return
	_move_tick(true)
	_was_boost_held = _boost_held()
	_ground_move(false)


func _hit_type(hit: Dictionary) -> int:
	# the surface type of the collision data a ray found (-1 when the stage has none)
	var body := hit.get("collider") as Node
	if body != null and body.has_meta("type"):
		return int(body.get_meta("type"))
	return -1


func _set_ground(n: Vector3) -> void:
	# FUN_004D9960: the surface under the feet. The skater is turned to lie on it (+0x16C about the side axis, +0x170
	# about the front one) and the slope along the way it faces (+0x174, positive going uphill) is kept
	_normal = n
	if absf(n.x) + absf(n.z) > 0.0001:
		_downhill = atan2(n.x, n.z)
	var a := atan2(n.z, n.y)
	var b := atan2(-n.x, sqrt(n.y * n.y + n.z * n.z))
	_tilt = Basis(Vector3.RIGHT, a) * Basis(Vector3.BACK, b)
	_tilt_pitch = _angle_bams(a)
	_tilt_roll = _angle_bams(b)
	var ahead := Vector3(sin(_heading), 0.0, cos(_heading))
	var rise := -(n.x * ahead.x + n.z * ahead.z) / maxf(n.y, 0.01)
	_slope = _angle_bams(atan(rise))


func _ground_heights() -> Array:
	# the heights of the spheres up the body on the ground (+0x144, +0x150, +0x15C)
	var list: Array = []
	for off in [0x144, 0x150, 0x15C]:
		var h := _cf(off)
		if not list.has(h):
			list.append(h)
	return list


func _air_heights() -> Array:
	var list: Array = []
	for off in [0x1CC, 0x1D8, 0x1E4]:
		var h := _cf(off)
		if not list.has(h):
			list.append(h)
	return list


func _ground_move(crashing: bool) -> void:
	# FUN_004D68A0 and FUN_004D9960: the skater goes ahead by its speed along the ground it stands on, a ray from
	# five above to five below finds the ground there and the skater is put on it. Nothing under the feet and it falls
	var from := _body.global_position
	var ahead := _tilt * Vector3(sin(_heading), 0.0, cos(_heading))
	var to := from + ahead * (_speed / TICK)
	var up := _tilt * Vector3(0.0, _cf(0x12C), 0.0)
	var hit := _probe.ground(to + up, to - up)
	var on: Vector3 = hit["position"] if not hit.is_empty() else to
	var moved := Vector3(on.x - from.x, 0.0, on.z - from.z)
	var pushed := _probe.push_out(on, _ground_heights(), _cf(0x11C), _tilt * Vector3.UP)
	on = pushed["pos"]
	_body.global_position = on
	var walls: Array = pushed["walls"]
	if hit.is_empty():
		_wall_ahead = false
		if not crashing:
			_ledge_fall(on)
		return
	_set_ground(hit["normal"])
	_surface = _hit_type(hit)
	_ground_y = on.y
	if crashing:
		return
	_wall_reaction(walls, moved)


func _wall_reaction(walls: Array, moved: Vector3) -> void:
	# FUN_004D8390: what a wall does to the skater. Touching one nearly side on turns the skater along it; only a
	# fast skater (over 2.3148 a tick) bounces off or goes down
	_wall_ahead = false
	if walls.is_empty():
		_blocker = ""
		return
	var dir := Vector3(moved.x, 0.0, moved.z)
	if dir.length() < 0.001:
		dir = Vector3(sin(_heading), 0.0, cos(_heading)) * (1.0 if _speed >= 0.0 else -1.0)
	dir = dir.normalized()
	var wall: Vector3 = walls[0]
	var worst := 1.0
	for w in walls:
		var d: float = (w as Vector3).dot(dir)
		if d < worst:
			worst = d
			wall = w
	_blocker = "wall %s" % str(wall.snapped(Vector3.ONE * 0.01))
	_wall_ahead = worst < -cos(_bams_rad(_si(0xA8)))
	var angle := asin(clampf(absf(worst), 0.0, 1.0))
	var tangent := dir - wall * dir.dot(wall)
	var pace := absf(_speed) / TICK
	if angle < _bams_rad(_si(0xA8)) and (walls.size() == 1 or not _wall_ahead):
		_run_along(tangent)
	elif pace <= _sf(0xA4):
		pass
	elif angle < _bams_rad(_si(0xAC)):
		var side := _wrap_bams(_angle_bams(atan2(tangent.x, tangent.z)) - _angle_bams(_heading))
		if _speed < 0.0:
			side = -side
		_run_along(tangent)
		_bump(97 if side > 0 else 96)
	else:
		_crash(wall, pace)


func _run_along(tangent: Vector3) -> void:
	# the heading is put along the wall (the code takes it from the sideways part of the last step)
	if tangent.length() < 0.001:
		return
	var h := atan2(tangent.x, tangent.z)
	_heading = wrapf(h if _speed >= 0.0 else h + PI, -PI, PI)
	_set_ground(_normal)


func _bump(motion: int) -> void:
	# FUN_004EDB20 and FUN_004EDBE0: a glancing hit at speed takes nearly all of it, and tires the skater for as long
	# as the motion plays
	_speed *= _cf(0xB0)
	_motion_goal = motion
	_skid_latch = true
	_braking = false
	_tired = _slot_frames(_motion_slot(motion))
	_sfx(_se_fall)


func _crash(wall: Vector3, pace: float) -> void:
	# FUN_004D8390 into FUN_004DB0E0 and its kin: a fast skater meeting a wall face on turns to face it and is thrown
	# back, the speed reversed and brought to nothing in eighteen ticks (the shared block +0xD8); one already moving
	# away goes on and slows
	var away := atan2(wall.x, wall.z)
	var old := _speed
	var difference := absi(_wrap_bams(_angle_bams(_heading) - _angle_bams(away)))
	_mode = MODE_CRASH
	_braking = false
	_skid_latch = false
	if difference > 0x4000:
		_heading = wrapf(away + PI, -PI, PI)
		_speed = -old
		_brake_accel = old / _sf(0xD8)
		_motion_goal = 83 if pace >= _sf(0xB4) else 79
	else:
		_heading = away
		_brake_accel = -old / _sf(0xD8)
		_motion_goal = 82
	_crash_motion = _motion_goal
	_play_motion(_motion_goal, true)
	_sfx(_se_fall)


func _crash_tick() -> void:
	# FUN_004DACC0: the skater slides on, slowing, and gets up when the motion has played
	if _clip_done():
		_mode = MODE_GROUND
		_motion_goal = MOTION_IDLE
		_skid_latch = false
		_braking = false
		_idle_count = 0
		return
	var before := _speed
	_speed += _brake_accel
	if (_speed <= 0.0 and before > 0.0) or (_speed >= 0.0 and before < 0.0):
		_speed = 0.0
		_brake_accel = 0.0
	_ground_move(true)


# ---- in the air

func _jump_frames(count: int) -> float:
	# FUN_004E6840: the sum of 1 .. count, which the height is divided by to give the step the speed changes by
	return float(count * (count + 1)) / 2.0


func _set_fall(height: float, up_frames: int, down_frames: int) -> void:
	# FUN_004E6840: +0xE8 is the part of the rise lost a tick, +0xE4 the speed it begins at and +0xEC the part of the
	# fall gained a tick
	_rise = height / _jump_frames(up_frames) if up_frames > 0 else 0.0
	_vy = float(up_frames) * _rise
	_fall = height / _jump_frames(down_frames) if down_frames > 0 else 0.0


func _launch_from(slope: int) -> void:
	# +0x208, of FUN_004E7B50: leaving a slope going up carries the way of the slope on into the air for a while
	_tilt = Basis.IDENTITY
	_tilt_pitch = 0
	_tilt_roll = 0
	if slope > 0:
		_launch = slope if _speed >= 0.0 else 0
	else:
		_launch = slope if _speed < 0.0 else 0


func _start_jump(kind: int = JUMP_NORMAL) -> void:
	# FUN_004E8820 and FUN_004E7B50: the take-off. The height and the frames it takes come from the character's block;
	# the speed grows by a third, the heading turns up to thirty degrees towards the stick (not off a rail, and off
	# a wall only away from it). Over 2.778 a tick the jump is a long one with a motion of its own; a skater that has
	# just thrown the stick round jumps backwards
	_mode = MODE_AIR
	var at := _body.global_position
	_peak = at.y
	_air_start_y = at.y
	_jump_held = true
	_phase = 0
	_phase_ticks = 0
	_long_jump = false
	_special_air = false
	_launch_camera = 0
	var total := _ci(0xC4)
	var up_frames := int(float(total) * _cf(0xDC))
	var down_frames := int(float(total) * (1.0 - _cf(0xDC)))
	_set_fall(_cf(0xC0), up_frames, down_frames)
	_launch_from(_slope)
	var pace := absf(_speed) / TICK
	_skid_latch = false
	if kind == JUMP_PIPE:
		_pipe_launch()
	elif pace > _cf(0x10C) and not PIPE_TYPES.has(_surface):
		# the long jump: one of two motions of 48 frames, half of them up and half down
		_air_motion = 62
		_motion_goal = [56, 57][randi() % 2]
		var frames := _slot_frames(_motion_slot(_motion_goal))
		_set_fall(_cf(0xC0), frames >> 1, frames >> 1)
		_long_jump = true
		_launch_camera = 6
		_speed *= float(total) / float(maxi(frames, 1))
	elif kind != JUMP_WALL and _skid_hop():
		_air_motion = 17
		_motion_goal = 17
	elif kind == JUMP_WALL:
		_air_motion = 74
		_motion_goal = 48 if _wall_side else 53
	else:
		if pace > 1.38889:
			_air_motion = 62
		elif pace > 0.925926:
			_air_motion = 65
		elif pace > 0.0:
			_air_motion = 68
		else:
			_air_motion = 71
		_motion_goal = _air_motion
	# FUN_004E6BD0: a third more speed up to the limit of the block, and a push to its smallest when the stick is held
	if kind != JUMP_PIPE:
		_speed = clampf(_cf(0xC8) * _speed, -_cf(0xD0) * TICK, _cf(0xD0) * TICK)
		if _speed < _cf(0xE8) * TICK and _stick_mag > 0.2:
			_speed = minf(_speed + _cf(0xE8) * TICK, _cf(0xE8) * TICK)
	# FUN_004E6CC0: the take-off turn; FUN_004E6DE0 off a wall
	if kind == JUMP_NORMAL and _stick_mag > 0.5:
		var off := int(float(_wrap_bams(_angle_bams(_heading) - _stick_target)) * _sf(0x4C))
		if absi(off) < _si(0x48):
			var limit := _si(0x44)
			var turn := off
			if off > limit:
				turn = limit
			elif off < -limit:
				turn = -limit
			_set_heading_bams(_angle_bams(_heading) - turn)
	elif kind == JUMP_WALL:
		_wall_jump_turn()
	_sfx(_se_jump)
	if _trace:
		print("trace jump at ", _body.global_position, " kind ", kind, " speed ", snappedf(_speed / TICK, 0.001), " heading ", snappedf(rad_to_deg(_heading), 1.0), " launch ", _launch, " motion ", _motion_goal)
	_air_move()


func _wall_jump_turn() -> void:
	# FUN_004E6DE0 and the anchor of FUN_004E7B50 (0x80): the heading turns up to 45 degrees towards the stick, but only away
	# from the wall that was ridden, and the wall is remembered so that it cannot be ridden again from this side
	_anchor_set = true
	_anchor_pos = _body.global_position
	_anchor_normal = _ride_normal
	if _stick_mag <= 0.5:
		return
	var off := int(float(_wrap_bams(_angle_bams(_heading) - _stick_target)) * _sf(0x64))
	if not _wall_side:
		if off >= 1:
			off = 0
	elif off < 0:
		off = 0
	if absi(off) < _si(0x60):
		var limit := _si(0x5C)
		if off > limit:
			_set_heading_bams(_angle_bams(_heading) - limit)
		elif off < -limit:
			_set_heading_bams(_angle_bams(_heading) + limit)
		else:
			_set_heading_bams(_angle_bams(_heading) - off)


func _pipe_launch() -> void:
	# FUN_004E7B50 (0x4808): off a curved ramp the skater leaves along the surface: the vertical speed is that of the
	# surface (at least 2.5 a tick), the horizontal speed what is left, and the flight lasts the 48 frames of its motion;
	# it turns up to face the ramp and the camera looks from the ramp's side
	var along := _tilt * Vector3(sin(_heading), 0.0, cos(_heading)) * (_speed / TICK)
	_vy = maxf(along.y, _cf(0xFC))
	_air_motion = 58 + randi() % 2
	_motion_goal = _air_motion
	var frames := _slot_frames(_motion_slot(_air_motion))
	var half := maxi(frames >> 1, 1)
	_rise = _vy / float(half)
	_fall = _rise
	var level := Vector2(along.x, along.z)
	_speed = level.length() * TICK
	_special_air = true
	_long_jump = true
	_launch_camera = 5
	_launch = 0
	var across := Vector3(_normal.x, 0.0, _normal.z)
	var velocity_heading := atan2(along.x, along.z)
	if across.length() > 0.001:
		var side := atan2(across.x, across.z) + PI * 0.5
		var other := side + PI
		var chosen := side if absf(angle_difference(velocity_heading, side)) < PI * 0.5 else other
		_cam_angle = _angle_bams(chosen)
	var uphill := _angle_bams(_downhill + PI)
	var error := _wrap_bams(_angle_bams(_heading) - uphill)
	_air_turn_target = uphill - error / 2
	_air_turn_step = int(float(absi(error * 2)) / float(maxi(frames, 1)))
	_tilt = Basis.IDENTITY
	_tilt_pitch = 0
	_tilt_roll = 0


func _ledge_fall(at: Vector3) -> void:
	# FUN_004EDA60 and FUN_004E7B50 (0x402): the ground ends under the skater. It falls from rest, the slope it left
	# carrying on as it does from a ramp
	_mode = MODE_AIR
	_peak = at.y
	_air_start_y = at.y
	_long_jump = false
	_special_air = false
	_jump_held = false
	_phase = 1
	_phase_ticks = 18
	var total := _ci(0xC4)
	_set_fall(_cf(0xC0), 0, int(float(total) * (1.0 - _cf(0xDC))))
	_vy = 0.0
	_launch_from(_slope)
	_air_motion = 74
	_motion_goal = 74
	_skid_latch = false
	_braking = false


func _air_tick() -> void:
	# FUN_004E6770
	if _jump_held:
		_jump_held = _jump_down()
	_air_logic()
	_air_move()


func _air_logic() -> void:
	# FUN_004E6E90: the vertical speed by the phase the fall is in, then the control of the skater in the air
	match _phase:
		0:
			_phase_ticks += 1
			if not _jump_held and not _long_jump and _phase_ticks >= _ci(0xE0):
				_vy = 0.0
			else:
				_vy -= _rise
			if _vy <= 0.0:
				_phase = 2
				if not _long_jump:
					_air_motion = _falling_variant(_air_motion)
					_motion_goal = _air_motion
		1, 3:
			_vy -= _fall
			if _phase_ticks > 0:
				_phase_ticks -= 1
				if _phase_ticks == 0:
					_launch = 0
			if _peak - _body.global_position.y > 56.0:
				_phase_ticks = 18
				_phase = 4
				_air_motion = 76
				_motion_goal = 76
		2:
			_launch = 0
			if _jump_held or _long_jump:
				_vy -= _fall
			else:
				_vy -= _cf(0xD8) * _fall
			if (_peak - _body.global_position.y > 17.0 and not _special_air) \
					or (_special_air and _body.global_position.y < _air_start_y):
				_phase = 3
				_phase_ticks = 0
				_air_motion = 74
				_motion_goal = 74
				var total := _ci(0xC4)
				_set_fall(_cf(0xC0), int(float(total) * _cf(0xDC)), int(float(total) * (1.0 - _cf(0xDC))))
				_vy = -_vy
		4:
			_vy -= _fall
			if _phase_ticks > 0:
				_phase_ticks -= 1
	# the stick turns the skater a degree a tick towards where it points and keeps it from stalling; pulled the
	# other way it slows it. After a curved ramp the heading goes to the way the jump set it instead
	if _special_air:
		_set_heading_bams(_rotate_bams(_angle_bams(_heading), _air_turn_target, _air_turn_step))
	elif _stick_mag > 0.5:
		var off := _wrap_bams(_angle_bams(_heading) - _stick_target)
		if absi(off) < _ci(0x118):
			if _speed < _cf(0xE8) * TICK:
				_speed = minf(_speed + _cf(0xE8) * TICK, _cf(0xE8) * TICK)
			if off < -_ci(0x110):
				_set_heading_bams(_angle_bams(_heading) + _ci(0x114))
			if off > _ci(0x110):
				_set_heading_bams(_angle_bams(_heading) - _ci(0x114))
		else:
			_speed = maxf(_speed - _cf(0xEC) * TICK, 0.0)
	_vy = maxf(_vy, -_cf(0xE4))
	_peak = maxf(_peak, _body.global_position.y)


func _falling_variant(motion: int) -> int:
	# the take-off motion gives way to the one with the figure falling: the next number
	match motion:
		17:
			return 18
		62:
			return 63
		65:
			return 66
		68:
			return 69
		71:
			return 72
	return 63


func _air_move() -> void:
	# FUN_004D92C0 and FUN_004D6FD0: the step through the air, along the way the take-off slope pointed, and the ray from
	# the head to the feet that finds the ground it comes down on
	var from := _body.global_position
	var ahead := Vector3(sin(_heading), 0.0, cos(_heading))
	var pace := _speed / TICK
	var a := _bams_rad(_launch)
	var vertical := _vy * cos(a) + pace * sin(a)
	var along := pace * cos(a) - _vy * sin(a)
	var to := from + ahead * along + Vector3.UP * vertical
	# the game's ray runs 7.6 above the feet. A stage without the collision data has thin roofs and canopies that carry
	# no type to be left out, so there the ray does not reach above the five the ground ray covers
	var reach := _cf(0x1B4) if _typed else minf(_cf(0x1B4), _cf(0x12C))
	var up := (Vector3.UP * cos(a) - ahead * sin(a)) * reach
	var hit := _probe.ground(to + up, to, 0x85 if _rail_free else 0x81)
	var on := to
	if not hit.is_empty():
		on = hit["position"]
	var pressed := on
	var pushed := _probe.push_out(on, _air_heights(), _cf(0x11C), Vector3.UP, true)
	on = pushed["pos"]
	_body.global_position = on
	if hit.is_empty():
		_try_wall_ride(pressed, on, from)
		return
	if _rail_type(hit) >= 0:
		_start_grind(hit)
		return
	_land(hit, pushed["walls"], Vector3(on.x - from.x, 0.0, on.z - from.z))


func _land(hit: Dictionary, walls: Array, moved: Vector3) -> void:
	# FUN_004D9F00, FUN_004D5DC0 and FUN_004E6950: back on the ground. The speed loses about a third; how far the skater
	# fell from its highest point says how hard the landing is
	_set_ground(hit["normal"])
	_surface = _hit_type(hit)
	_ground_y = (hit["position"] as Vector3).y
	var low := _cf(0xD4) * TICK
	var keep := _cf(0xCC)
	if _speed > low:
		_speed = maxf(_speed * keep, low)
	if _speed < -low:
		_speed = minf(_speed * keep, -low)
	var fall := _peak - (hit["position"] as Vector3).y
	if _trace:
		print("trace land at ", hit["position"], " fall ", snappedf(fall, 0.1), " speed ", snappedf(_speed / TICK, 0.001))
	_mode = MODE_GROUND
	_rail_free = true
	_anchor_set = false
	var from_pipe := _special_air
	var drop := absf(_vy)
	_special_air = false
	_long_jump = false
	_launch_camera = 0
	_vy = 0.0
	_launch = 0
	_braking = false
	_brake_hold = false
	_revert_latch = false
	_no_accel = false
	_burst = 0
	_burst_cool = 0
	_idle_count = 0
	_wall_reaction(walls, moved)
	if _mode != MODE_GROUND:
		return
	if from_pipe and PIPE_TYPES.has(_surface):
		# FUN_004E6950: coming down on a curved ramp turns the vertical speed into the speed along it
		_speed = drop * TICK
		_motion_goal = 75
		_skid_latch = true
		return
	var motion := 0
	if fall >= 40.0:
		motion = 64
	elif fall >= 20.0:
		motion = 67
	elif fall >= 5.0:
		motion = 70
	if motion != 0:
		_motion_goal = motion
		_skid_latch = true
		_sfx(_se_land)
	else:
		_motion_goal = MOTION_IDLE
		_skid_latch = false


func _angle_bams(a: float) -> int:
	# an angle of the port in the 16 bit units of the game (0x10000 a whole turn, a byte 1/256 of one)
	return int(roundf(a / TAU * 65536.0))


func _wrap_bams(a: int) -> int:
	# FUN_00486870: the difference of two angles the game keeps in 16 bits, -32768..32767
	a &= 0xFFFF
	return a - 65536 if a > 32767 else a


func _rotate_bams(a: int, b: int, step: int) -> int:
	# FUN_00486750: turn `a` towards `b` by `step` at most, in the game's angle units
	var d := _wrap_bams(b - a)
	if d > step:
		d = step
	elif d < -step:
		d = -step
	return _wrap_bams(a + d)


func _set_heading_bams(angle: int) -> void:
	_heading = wrapf(float(angle) / 65536.0 * TAU, -PI, PI)


func _move_tick(grounded: bool) -> void:
	# FUN_004EDFF0, the ground movement of the player code, one tick. `grounded` gates the boost burst only: the
	# air state runs the same movement (FUN_004EED80)
	var mag := _stick_mag
	var boosting := _boost_held() and grounded         # +0x108, sampled by the object tick
	var jumping := _wall_ahead                         # +0x5B4
	_boost_press(mag)
	if mag <= STICK_FEEL:
		# the stick is let go of: coast, or brake when it was flung from a push and the skater is slow
		if not _braking:
			if _no_accel or ((not _stick_flung() or _speed >= SPEED_MEDIUM) and not jumping):
				_lean = move_toward(_lean, 0.0, LEAN_STEP)
				_accelerate(_aim(boosting, mag), mag)
				if _speed == 0.0:
					if not _trick_zone():
						_idle_count += 1
					if not _skid_latch:
						if _idle_count < 180:
							_motion_goal = MOTION_IDLE
						elif _idle_count < 360:
							_motion_goal = MOTION_BORED[0]
						else:
							_motion_goal = MOTION_BORED[1]
				elif not _skid_latch:
					_motion_goal = MOTION_COAST
			else:
				# a brake of six frames, and the clip of motion 11 ends it (+0x5BC)
				_braking = true
				_revert_latch = false
				_brake_accel = -_speed / BRAKE_FRAMES
				_no_accel = jumping
				_motion_goal = MOTION_BRAKE
		else:
			_brake_tick()
	else:
		_no_accel = false
		var factor := _turn_factor(boosting)
		if not _braking:
			if _revert_check() and not _revert_latch:
				# pulling against the way of travel: the skid of FUN_004ED700 turns the skater around
				_skid_stop()
			else:
				_lean_step()
				var head := _angle_bams(_heading)
				_set_heading_bams(_rotate_bams(head, _stick_target, int(factor * TURN_BASE)))
				if not _revert_check():
					_revert_latch = false
				_accelerate(_aim(boosting, mag), mag)
				if not _skid_latch:
					_motion_goal = _skate_motion(boosting, jumping)
			_idle_count = 0
		else:
			if not _revert_check() and (not _brake_hold or _clip_done()):
				_braking = false
				_brake_hold = false
				_revert_latch = true
				_skid_latch = false
				if (_motion_goal == MOTION_FALL_MEDIUM or _motion_goal == MOTION_FALL_FAST) and _skid_hop():
					# the stick was thrown right to the side: the hop of motion 15 takes the motion over
					_motion_goal = MOTION_SKID_HOP
					_skid_latch = true
					_hold_motion = 0.0
				_idle_count = 0
			else:
				_brake_tick()
	if STAIR_TYPES.has(_surface):
		# the end of FUN_004EDFF0: on stairs the speed is held to 0.926 a tick (the shared block +0x68, +0x6C)
		_speed = clampf(_speed, -_sf(0x6C) * TICK, _sf(0x68) * TICK)
	_boost_count(grounded, mag, boosting)


func _skate_motion(boosting: bool, wall: bool) -> int:
	# the end of the stick-held half of FUN_004EDFF0: stairs 9 or 10 by whether the skater goes down them, the curved
	# ramps 8 above 1.85 a tick, then the boost and the plain skate
	if STAIR_TYPES.has(_surface):
		var diff := absi(_wrap_bams(_angle_bams(_heading) - _angle_bams(_downhill)))
		return 10 if diff < 0x4000 else 9
	if PIPE_TYPES.has(_surface) and _speed > _cf(0x104) * TICK:
		return 8
	if boosting and not wall:
		return MOTION_BOOST
	return MOTION_SKATE


func _brake_tick() -> void:
	# the braking of both branches of the movement: the force set when it began takes the speed to zero, and a
	# clip that has arrived on its last frame ends it (the brake 11, the skids 12 to 14, 16 and 27 frames long)
	var before := _speed
	_speed += _brake_accel
	if (_speed <= 0.0 and before > 0.0) or (_speed >= 0.0 and before < 0.0):
		_speed = 0.0
		_brake_accel = 0.0
	if _clip_done():
		_braking = false
		_motion_goal = MOTION_IDLE
		_idle_count = 0


func _skid_stop() -> void:
	# FUN_004ED700: turning against the way of travel. The skid motions carry the turn round (the root of slot 1
	# is half a turn) and slow the skater by the divisor of their speed
	_braking = true
	_revert_latch = false
	_brake_hold = false
	_skid_latch = false
	if _speed <= 0.0:
		_motion_goal = MOTION_STOP
		_brake_accel = -_speed / SKID_DIVISOR[0]
	elif _speed < SPEED_TIRED:
		_motion_goal = MOTION_FALL_SLOW
		_brake_accel = -_speed / SKID_DIVISOR[1]
	elif _speed < MAX_SPEED:
		_motion_goal = MOTION_FALL_MEDIUM
		_brake_accel = -_speed / SKID_DIVISOR[2]
	else:
		_motion_goal = MOTION_FALL_FAST
		_brake_accel = -_speed / (SKID_DIVISOR[3] if _speed >= 2.77778 * TICK else SKID_DIVISOR[4])


func _lean_step() -> void:
	# FUN_004EDFF0 -> FUN_004CC5E0: the lean aims at how far the skater still has to turn to face where the stick
	# points (the world goal +0x190 against the heading), its size |error|/25486, and the deadband of 910 decays it
	var goal := _wrap_bams(_stick_target - _angle_bams(_heading))
	if goal > LEAN_DEAD:
		_lean = minf(_lean + LEAN_STEP, minf(float(goal) / LEAN_FULL, 1.0))
	elif goal < -LEAN_DEAD:
		_lean = maxf(_lean - LEAN_STEP, -minf(float(-goal) / LEAN_FULL, 1.0))
	else:
		_lean = move_toward(_lean, 0.0, LEAN_STEP)


func _revert_check() -> bool:
	# FUN_004CCA60: the stick pulled more than 140 degrees (25486 of a turn) away from the way of travel
	return _stick_mag > REVERT_MIN and absi(_wrap_bams(_angle_bams(_heading) - _stick_target)) > int(LEAN_FULL)


func _stick_flung() -> bool:
	# FUN_004CCB10: the stick was let go of this tick, having been pushed more than half way a tick ago
	return _stick_mag <= FLUNG_MIN and (_mag_hist[0] > 0.5 or _mag_hist[1] > 0.5)


func _skid_hop() -> bool:
	# FUN_004CC7E0: the stick was thrown more than 140 degrees to the side and is within 60 degrees (0x2AAA) of
	# the way of travel again. The eight samples of the history say whether it came back to rest or was thrown
	var head := _angle_bams(_heading)
	if _stick_mag <= 0.5 or absi(_wrap_bams(head - _stick_target)) >= 0x2AAA:
		return false
	var run := 0
	for i in HISTORY:
		if _mag_hist[i] <= 0.5 or absi(_wrap_bams(head - _angle_hist[i])) > 0x2AAA:
			break
		run += 1
	if run >= 2:
		return false
	for i in HISTORY:
		if _mag_hist[i] <= 0.5 or absi(_wrap_bams(head - _angle_hist[i])) <= int(LEAN_FULL):
			continue
		for j in range(i + 1, HISTORY):
			if _mag_hist[j] > 0.5 and absi(_wrap_bams(head - _angle_hist[j])) < 0x2AAA:
				return true
	return false


func _turn_factor(boosting: bool) -> float:
	# FUN_004EDFF0: the part of the widest turn step a tick, which falls to its flat part as the speed rises. The
	# two sets of a skater on a route (0.4 / 0.1 and 0.2 / 0.1) are left out: free skating has none
	var part := 1.0 - clampf(absf(_speed) / SPEED_CAP, 0.0, 1.0)
	if boosting:
		return part * _cf(0xA4) + _cf(0xA0)
	return part * _cf(0xAC) + _cf(0xA8)


func _aim(boosting: bool, mag: float) -> float:
	# FUN_004ED340: the speed the stick asks for, a tick's worth times TICK. A tired skater and the trick zones have
	# their own pairs (+0x50 / +0x54, +0x58 / +0x5C); the slope under the feet takes from it going up and gives to it
	# going down: from 3 degrees (546) to 35 degrees (6371) uphill it falls by 1.38889 and further it turns to
	# backwards, downhill it rises by up to 5.55556
	var push := mag
	if push < STICK_FEEL:
		push = 0.0
	if push > STICK_FULL:
		push = 1.0
	var base := _cf(0x4C) if boosting else _cf(0x48)
	if _tired > 0:
		base = _cf(0x54) if boosting else _cf(0x50)
	var aim := base * TICK * push
	var slope := _slope
	var pipe := PIPE_TYPES.has(_surface)
	if slope > _ci(0x78):
		if pipe:
			# the curved ramps ask less: up to 0.463 at a quarter turn
			aim -= float(slope - _ci(0x78)) * _cf(0x7C) * TICK / float(0x4000 - _ci(0x78))
		elif slope > _ci(0x70):
			return -_cf(0x74) * TICK
		else:
			aim -= float(slope - _ci(0x78)) * _cf(0x74) * TICK / float(_ci(0x70) - _ci(0x78))
	elif slope < -_ci(0x88):
		var down := absi(slope)
		if pipe:
			aim += float(down - _ci(0x88)) * _cf(0x8C) * TICK / float(0x4000 - _ci(0x88))
		elif _ci(0x80) < down:
			aim += _cf(0x84) * TICK
		else:
			aim += float(down - _ci(0x88)) * _cf(0x84) * TICK / float(_ci(0x80) - _ci(0x88))
	return aim


func _accelerate(aim: float, mag: float) -> void:
	# FUN_004ED340: the gap to the aim closes three percent a tick, a burst trebles it, and the rate of the clip
	# follows the gap (+0x17C)
	var push := mag
	if push < STICK_FEEL:
		push = 0.0
	var gap := (aim - _speed) * ACCEL_GAP
	if gap < 0.0:
		_anim_rate = 1.0
		if push == 0.0 and _trick_zone():
			gap *= 0.1
	else:
		_anim_rate = (aim - _speed) / ACCEL_RATE + 1.0
	if _burst > 0 and gap > 0.0:
		gap *= BURST_ACCEL
	if _no_accel:
		gap = 0.0
	_speed += gap
	if aim == 0.0 and absf(_speed) < SPEED_STOP:
		_speed = 0.0
	_speed = clampf(_speed, -SPEED_CAP, SPEED_CAP)


func _boost_press(mag: float) -> void:
	# FUN_004EEA60: a push on the boost button with the stick all the way over starts a burst, unless the last
	# one is still cooling down (the zones where the boost is off are not carried)
	if _boost_pressed() and mag > STICK_FULL and not _mirror and _burst_cool == 0 and not _trick_zone():
		_burst = BURST_FRAMES
		_burst_cool = BURST_FRAMES


func _boost_count(grounded: bool, mag: float, boosting: bool) -> void:
	# FUN_004ED060: the burst runs while the boost is held with the stick over and the skater on the ground,
	# and the cooldown comes down every tick
	if _burst > 0:
		if grounded and boosting and mag > STICK_FULL:
			_burst -= 1
		else:
			_burst = 0
	if _burst_cool > 0:
		_burst_cool -= 1


func _trick_zone() -> bool:
	# FUN_004CD3F0 and the objects of the trick zones and the routes: none is carried, and away from them the
	# code answers zero, so free skating answers zero as well (QUEUE)
	return false


func _load_motions() -> void:
	# the motion tables of the game, built from the exe by tools/motions.py
	_motions = Assets.json("motions")
	_slots = _motions.get("slots", [])
	_angle_hist.resize(HISTORY)
	_mag_hist.resize(HISTORY)


func _root_of(player: AnimationPlayer) -> Node3D:
	# the node the clips turn (FUN_00489DF0 is handed it): the target of the rotation tracks, which every clip
	# of a character file animates
	if player == null:
		return null
	for name in player.get_animation_list():
		var anim := player.get_animation(name)
		for i in anim.get_track_count():
			if anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				continue
			var link := String(anim.track_get_path(i).get_concatenated_names())
			var bases: Array[Node] = [player]
			var base: Node = player.get_node_or_null(player.root_node) if player.root_node else null
			if base != null:
				bases.push_front(base)
			bases.append(player.get_parent())
			for b in bases:
				var node: Node = b.get_node_or_null(link) if b != null else null
				if node is Node3D:
					return node
	return null


func _skeleton_of(node: Node) -> Skeleton3D:
	# the bones the clips pose. A character file holds one skeleton under its root
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _skeleton_of(child)
		if found:
			return found
	return null


func _motion_def(motion: int) -> Dictionary:
	# FUN_004EC7A0: the record of a motion. Skating backwards the second half of the table is read (the motions
	# there have the figure turned and the feet the other way round, +0x1DC)
	var list: Array = _motions.get("motions", [])
	if motion < 0 or motion >= list.size():
		return {}
	return list[motion]["alternate_def"] if _mirror else list[motion]["normal_def"]


func _motion_slot(motion: int) -> int:
	# FUN_004EC7D0 picks the slot of the character file out of the record (the second column of the animation
	# table, used by a skater without energy, is not carried)
	var def := _motion_def(motion)
	return int(def.get("slot", -1))


func _slot_frames(slot: int) -> int:
	# the frames the clip of a slot holds (assets/motions.json, from the game's own table)
	if slot < 0 or slot >= _slots.size():
		return 0
	return int(_slots[slot].get("frames", 0))


func _motion_name(motion: int) -> String:
	if _player == null:
		return ""
	var slot := _motion_slot(motion)
	if slot < 0 or slot >= _slots.size() or not _player.has_animation("m%03d" % slot):
		return ""
	return "m%03d" % slot


func _length_of(motion: int) -> float:
	# how long the motion takes at the rate of this tick, in seconds: the frames of its clip over the frames a
	# tick it advances (the game counts the same frames, TICK to the second)
	var frames := _slot_frames(_motion_slot(motion))
	var rate := _rate_of(motion)
	if frames <= 0 or rate <= 0.0:
		return 0.0
	return float(frames) / (rate * TICK)


func _rate_of(motion: int) -> float:
	# FUN_004EB830: how far a clip advances a tick. Kinds 3 and 4 are the two skating ones: the rate of the
	# record times the factor the acceleration leaves (+0x17C), leaning into a turn on the boost clip, and a
	# boost burst (1.3), a trick zone or the clamp of two over it
	var def := _motion_def(motion)
	if def.is_empty():
		return 1.0
	var kind := int(def.get("kind", 0))
	var rate := float(def.get("rate", 1.0))
	if kind == 8 or kind == 9:
		# FUN_004EB150: the clip of the stairs goes by the speed once it is over 0.463 a tick
		var pace := absf(_speed) / TICK
		return pace * 2.16 if pace >= 0.462963 else 1.0
	if kind != 3 and kind != 4:
		return rate
	if kind == 4 and absf(_lean) >= 0.1:
		rate = (absf(_lean) + 1.0) * rate
	else:
		rate = rate * _anim_rate
	if _burst > 0:
		return ANIM_RATE_BURST
	if _trick_zone():
		return ANIM_RATE_MAX
	return minf(rate, ANIM_RATE_MAX)


func _blend_pair(a: int, b: int) -> bool:
	# the two halves of the skating blend: the boost clip changes over without a fade
	return (a == MOTION_SKATE and b == MOTION_BOOST) or (a == MOTION_BOOST and b == MOTION_SKATE)


func _clip_done() -> bool:
	# +0x5BC: a motion whose handler holds the last frame of its clip has arrived there (FUN_00489DF0 reports it)
	if _anim_slot < 0:
		return true
	if _anim_loop or not _anim_chain.is_empty():
		return false
	return _anim_frame >= float(maxi(_anim_frames - 1, 0))


func _fold_root() -> void:
	# FUN_004EB830: the angle a clip has turned the figure by is folded into the heading, so that a change of
	# motion does not snap it round, and the clip's own root angle starts over from the heading
	if _root_node == null:
		return
	var yaw := _root_node.rotation.y
	if absf(yaw) < 0.0001:
		return
	_heading = wrapf(_heading + yaw + (PI if _mirror else 0.0), -PI, PI)
	_root_node.rotation.y = PI if _mirror else 0.0


func _leave_motion(next: int) -> void:
	# FUN_004EB830: a change of motion folds the clip being left into the heading and keeps the mirror of the
	# motion table (+0x1DC) up to date: the bit 8 of the motion left and the bit 4 of the new one set it, the
	# bit 0x20 of the one left and the bit 0x10 of the new one clear it
	var prev := _motion_def(_current_motion)
	var incoming := _motion_def(next)
	if prev.is_empty() or incoming.is_empty():
		return
	var prev_flags := int(prev.get("flags", 0))
	var next_flags := int(incoming.get("flags", 0))
	if (prev_flags & 2) != 0 and not ((prev_flags & 1) != 0 and next == MOTION_SKID_HOP) \
			and int(incoming.get("kind", 0)) != 7:
		_fold_root()
	if (next_flags & 0x40) != 0:
		# a motion that turns the skater right round on its way in: the fold takes half a turn too and sends
		# the skater the other way
		_fold_root()
		_speed = -_speed
		_brake_accel = -_brake_accel
	if next == 17:
		return
	if (prev_flags & 8) != 0:
		_mirror = true
	elif (prev_flags & 0x20) != 0:
		_mirror = false
	if (next_flags & 4) != 0:
		_mirror = true
	elif (next_flags & 0x10) != 0:
		_mirror = false


func _play_clip(slot: int) -> void:
	# the port's own handle for looking at one clip of the character file by its slot (--clip=, the [ and ]
	# keys step through them with F1): the clips of a slot are the game's numbering of the animation list
	if _skel == null or _player == null or slot == _clip_current:
		return
	var name := "m%03d" % slot
	if not _player.has_animation(name):
		return
	_clip_current = slot
	_anim_kind = -1
	_anim_slot = slot
	_anim_frames = _slot_frames(slot)
	_anim_frame = 0.0
	_anim_loop = true
	_anim_step = 1.0
	_fade_from = {}
	_fade_weight = 1.0


func _play_motion(motion: int, restart: bool = false) -> void:
	# a motion of the game's list: the slot it plays, whether its clip wraps around or holds its last frame (the
	# kinds of FUN_00489DF0), and how fast it advances. The clips themselves are sampled by hand (FUN_0048DEE0)
	if _skel == null or _player == null:
		return
	var def := _motion_def(motion)
	if def.is_empty():
		return
	var slot := _motion_slot(motion)
	if slot < 0 or not _player.has_animation("m%03d" % slot):
		return
	if motion == _current_motion and not restart:
		# the same motion keeps its frame; only the rate of it follows the speed
		_anim_step = _rate_of(motion)
		return
	var previous := _current_motion
	if previous >= 0:
		_leave_motion(motion)
	var kind := int(def.get("kind", 0))
	# a change of motion grows out of the pose that was on the bones over the step the motion carries; the two
	# halves of the skating blend cut over instead
	if _anim_slot >= 0 and not _shown_pose.is_empty() and not _blend_pair(previous, motion):
		_fade_from = _shown_pose
		_fade_weight = 0.0
	else:
		_fade_from = {}
		_fade_weight = 1.0
	_fade_step = float(def.get("scale", 1.0 / 6.0))
	_current_motion = motion
	_anim_kind = kind
	_anim_slot = slot
	_anim_frames = _slot_frames(slot)
	_anim_frame = 0.0
	_anim_loop = kind in LOOPING_KINDS
	_anim_chain = {}
	if kind == 6:
		# FUN_004EB3A0: the first clip plays once or round and round by the flag of its animation (+8 of the animation
		# table is 1 for a clip that plays once); a second clip, when the motion names one, grows out of the end of the
		# first over `blend_step` a tick and then plays the same way
		_anim_loop = int(def.get("once", 1)) == 0
		var slot_b := int(def.get("slot_b", -1))
		if not _anim_loop and slot_b >= 0 and _player.has_animation("m%03d" % slot_b):
			_anim_chain = {"slot": slot_b, "once": int(def.get("once_b", 1)), "step": float(def.get("blend_step", 1.0))}
	_anim_step = _rate_of(motion)
	# FUN_004EB830 sets the weight of the boost overlay on the way into the two skating motions: one on the
	# boost, none on the plain skate
	if kind == 4:
		_boost_blend = 1.0
	elif kind == 3:
		_boost_blend = 0.0
	_since_change = 0.0


func _play_once(motion: int, _speed: float) -> void:
	# for the motions no part of the state machine asks for (a landing, a knock-down): the figure is held until
	# the clip is done. What the code itself waits for is the event +0x5BC
	_play_motion(motion, true)
	_hold_motion = _length_of(motion)


func _play_loop(motion: int, _speed: float) -> void:
	_play_motion(motion)


func _play_hold(motion: int) -> void:
	_play_motion(motion)


func _anim_tick() -> void:
	# one tick of the game's frame clock: the clip advances by the rate, the layers are sampled at the frame it
	# lands on and the pose is written on the bones (FUN_00489DF0, FUN_004EA780, FUN_004EB830)
	if _skel == null or _anim_slot < 0:
		return
	_anim_frame += _anim_step
	if _anim_frames > 0:
		if _anim_loop:
			_anim_frame = fposmod(_anim_frame, float(_anim_frames))
		else:
			_anim_frame = minf(_anim_frame, float(_anim_frames - 1))
			if not _anim_chain.is_empty() and _anim_frame >= float(_anim_frames - 1):
				# the first clip is over: the second one starts, faded in from where the first stopped
				var chain := _anim_chain
				_anim_chain = {}
				if not _shown_pose.is_empty():
					_fade_from = _shown_pose
					_fade_weight = 0.0
					_fade_step = clampf(float(chain["step"]), 0.01, 1.0)
				_anim_slot = int(chain["slot"])
				_anim_frames = _slot_frames(_anim_slot)
				_anim_frame = 0.0
				_anim_loop = int(chain["once"]) == 0
	var pose: Dictionary
	if _anim_kind == 3 or _anim_kind == 4:
		pose = _skate_pose(_anim_frame)
	elif _anim_kind == -1:
		pose = _pose_at(_anim_slot, _anim_frame)
	if pose.is_empty():
		return
	if not _fade_from.is_empty() and _fade_weight < 1.0:
		# FUN_0048DEE0: the old pose held in +0x590 grows into the new one over the motion's scale
		pose = _blend_pose(_fade_from, pose, _fade_weight)
		_fade_weight = minf(1.0, _fade_weight + _fade_step)
	_shown_pose = pose
	_apply_pose(pose)


func _pose_at(slot: int, frame: float) -> Dictionary:
	# the pose of a clip at a fractional frame: the game's blend of two frames (FUN_004898B0, FUN_0048DEE0)
	var frames := _slot_frames(slot)
	if frames <= 0:
		return {}
	var last := frames - 1
	var f := clampf(frame, 0.0, float(last))
	var first := int(floor(f))
	var weight := f - float(first)
	var a := _slot_frame(slot, first)
	if weight < 0.0001 or first >= last:
		return a
	return _blend_pose(a, _slot_frame(slot, mini(first + 1, last)), weight)


func _slot_frame(slot: int, frame: int) -> Dictionary:
	# the sampled poses of a slot, made the first time one of its frames is asked for
	var poses: Array = _pose_cache.get(slot, [])
	if poses.is_empty():
		poses = _sample_slot(slot)
		_pose_cache[slot] = poses
	if poses.is_empty():
		return {}
	return poses[clampi(frame, 0, poses.size() - 1)]


func _sample_slot(slot: int) -> Array:
	# every frame of a clip, read off the skeleton once. The clips are 30 frames a second, the table of the game
	# gives their count
	var name := "m%03d" % slot
	if _player == null or _skel == null or not _player.has_animation(name):
		return []
	var frames := _slot_frames(slot)
	if frames <= 0:
		frames = maxi(1, int(round(_player.get_animation(name).length * 30.0)))
	var poses: Array = []
	_player.stop()
	_player.get_animation(name).loop_mode = Animation.LOOP_NONE
	_player.speed_scale = 1.0
	_skel.reset_bone_poses()
	_player.play(name, 0.0)
	for i in frames:
		_player.seek(float(i) / 30.0, true)
		poses.append(_read_pose())
	_player.stop()
	return poses


func _read_pose() -> Dictionary:
	var count := _skel.get_bone_count()
	var pos := PackedVector3Array()
	var rot: Array[Quaternion] = []
	var scl := PackedVector3Array()
	pos.resize(count)
	rot.resize(count)
	scl.resize(count)
	for i in count:
		pos[i] = _skel.get_bone_pose_position(i)
		rot[i] = _skel.get_bone_pose_rotation(i)
		scl[i] = _skel.get_bone_pose_scale(i)
	return {"pos": pos, "rot": rot, "scl": scl}


func _apply_pose(pose: Dictionary) -> void:
	if _skel == null or pose.is_empty():
		return
	var pos: PackedVector3Array = pose["pos"]
	var rot: Array[Quaternion] = pose["rot"]
	var scl: PackedVector3Array = pose["scl"]
	for i in mini(_skel.get_bone_count(), pos.size()):
		_skel.set_bone_pose_position(i, pos[i])
		_skel.set_bone_pose_rotation(i, rot[i])
		_skel.set_bone_pose_scale(i, scl[i])


func _blend_pose(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	# FUN_0048DEE0: a pose between two others, bone by bone
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	var w := clampf(weight, 0.0, 1.0)
	if w <= 0.0:
		return a
	if w >= 1.0:
		return b
	var pa: PackedVector3Array = a["pos"]
	var ra: Array[Quaternion] = a["rot"]
	var sa: PackedVector3Array = a["scl"]
	var pb: PackedVector3Array = b["pos"]
	var rb: Array[Quaternion] = b["rot"]
	var sb: PackedVector3Array = b["scl"]
	var count := mini(pa.size(), pb.size())
	count = mini(count, mini(ra.size(), rb.size()))
	count = mini(count, mini(sa.size(), sb.size()))
	var pos := PackedVector3Array()
	var rot: Array[Quaternion] = []
	var scl := PackedVector3Array()
	pos.resize(count)
	rot.resize(count)
	scl.resize(count)
	for i in count:
		pos[i] = pa[i].lerp(pb[i], w)
		rot[i] = ra[i].slerp(rb[i], w)
		scl[i] = sa[i].lerp(sb[i], w)
	return {"pos": pos, "rot": rot, "scl": scl}


func _skate_pose(frame: float) -> Dictionary:
	# FUN_004EA780: the skating layers. The base walks 0 to 1 to 2 to 3 by the speed; the strides walk 4 to 5 and
	# 6 to 7 over the same bands; the lean picks the side of the strides and walks the whole layer into it with
	# weight |lean|; the boost overlay 8 covers the result while the boost clip is on
	var speed := _speed / TICK
	var base_a := 0
	var base_b := 0
	var base_w := 0.0
	if speed >= 2.314815:
		base_a = 3
		base_b = 3
	elif speed >= 1.851852:
		base_a = 2
		base_b = 3
		base_w = (speed - 1.851852) * 2.16
	elif speed >= 0.925926:
		base_a = 1
		base_b = 2
		base_w = (speed - 0.925926) * 1.08
	elif speed >= 0.462963:
		base_a = 0
		base_b = 1
		base_w = (speed - 0.462963) * 2.16
	var base := _blend_pose(_pose_at(SKATE_SLOTS[base_a], frame), _pose_at(SKATE_SLOTS[base_b], frame),
			clampf(base_w, 0.0, 1.0))
	var pose: Dictionary
	if _mirror:
		# animation 58 alone: the figure is turned round
		pose = _pose_at(SKATE_MIRROR_SLOT, frame)
	else:
		var stride_a := 4
		var stride_b := 4
		var other_a := 6
		var other_b := 6
		var stride_w := 0.0
		if speed >= 1.851852:
			stride_a = 5
			stride_b = 5
			other_a = 7
			other_b = 7
		elif speed >= 0.925926:
			stride_b = 5
			other_b = 7
			stride_w = clampf((speed - 0.925926) * 1.08, 0.0, 1.0)
		var left := _blend_pose(_pose_at(SKATE_SLOTS[stride_a], frame),
				_pose_at(SKATE_SLOTS[stride_b], frame), stride_w)
		var right := _blend_pose(_pose_at(SKATE_SLOTS[other_a], frame),
				_pose_at(SKATE_SLOTS[other_b], frame), stride_w)
		var stride := left if _lean < 0.0 else right
		pose = _blend_pose(base, stride, clampf(absf(_lean), 0.0, 1.0))
	if _boost_blend > 0.0:
		pose = _blend_pose(pose, _pose_at(SKATE_SLOTS[8], frame), clampf(_boost_blend, 0.0, 1.0))
	return pose


func _animate(delta: float, _grounded: bool) -> void:
	# the clip of the motion the movement asked for, at the rate the game's own handlers give it
	if _skel == null:
		return
	if _debug_clip >= 0:
		_play_clip(_debug_clip)
		_anim_tick()
		return
	if _debug_motion >= 0:
		_play_motion(_debug_motion)
		_anim_tick()
		return
	_hold_motion = maxf(_hold_motion - delta, 0.0)
	if _hold_motion <= 0.0:
		_play_motion(_motion_goal)
	_anim_tick()


func _is_gesture(_motion: int) -> bool:
	return false


func _keep_inside() -> void:
	# a last resort: stay within the extent of the stage's geometry
	var lo := _bounds.position - Vector3(BOUNDS_MARGIN, 0.0, BOUNDS_MARGIN)
	var hi := _bounds.end + Vector3(BOUNDS_MARGIN, 0.0, BOUNDS_MARGIN)
	var p := _body.global_position
	var clamped := Vector3(clampf(p.x, lo.x, hi.x), p.y, clampf(p.z, lo.z, hi.z))
	if clamped != p:
		_body.global_position = clamped
		_speed *= 0.5


func _reset_camera() -> void:
	# FUN_004D01F0: the camera put 30 behind the skater and 18 up, looking at the point 14 above it
	var p := _body.global_position
	var ahead := Vector3(sin(_heading), 0.0, cos(_heading))
	_cam_eye = p - ahead * CAM_NEAR + Vector3.UP * CAM_HEIGHT
	_cam_look = p + Vector3.UP * CAM_LOOK
	_cam_eye_shown = _cam_eye
	_cam_look_shown = _cam_look
	_ground_y = p.y
	_camera_yaw = _heading
	_update_camera(1.0 / TICK)


func _camera_mode() -> int:
	# +0x80 of the player code picks the camera: 0 the leash, 4 on a rail (3 on a wall, 5 and 6 after the launches)
	match _mode:
		MODE_GRIND:
			return 4
		MODE_WALL:
			return 3
	if _launch_camera > 0:
		return _launch_camera
	return 0


func _orbit_camera(mode: int) -> int:
	# FUN_004D02F0, FUN_004D05C0, FUN_004D0850 and FUN_004D0B00: the camera of a skater on a rail or a wall, or in the air after
	# a launch. A point is worked out on the player's frame (30 behind and 20 or 25 up on a wall or the way the skater is
	# going, 10 and 30 about the ground under the skater after a quarter pipe), the eye goes round the point looked at
	# by 60 of 65536 a tick towards the angle it is at, its distance changes by 0.463 and its height by 1.85. Returns what
	# the picture is turned to (a wall turns it a quarter)
	var p := _body.global_position
	var up := 25.0
	var back := 25.0
	var around := _heading
	var look := p + _tilt * Vector3(0.0, CAM_LOOK, 0.0)
	var wanted: Vector3
	var roll_to := 0
	match mode:
		3:
			up = 20.0
			wanted = p + _tilt * (-Vector3(sin(around), 0.0, cos(around)) * back + Vector3.UP * up)
			roll_to = 0x4000 if _wall_side else -0x4000
		5:
			up = 10.0
			back = 30.0
			look = p + Vector3.UP * CAM_CHEST
			var base := Vector3(p.x, _ground_y, p.z)
			wanted = base + (-Vector3(sin(_bams_rad(_cam_angle)), 0.0, cos(_bams_rad(_cam_angle))) * back + Vector3.UP * up)
		_:
			wanted = p + _tilt * (-Vector3(sin(around), 0.0, cos(around)) * back + Vector3.UP * up)
	var here := Vector2(_cam_eye.x - look.x, _cam_eye.z - look.z)
	var there := Vector2(wanted.x - look.x, wanted.z - look.z)
	var angle := _rotate_bams(_angle_bams(atan2(here.x, here.y)), _angle_bams(atan2(there.x, there.y)), 60)
	var radius := move_toward(here.length(), there.length(), 0.462963)
	_cam_look = look
	_cam_eye.x = look.x + sin(_bams_rad(angle)) * radius
	_cam_eye.z = look.z + cos(_bams_rad(angle)) * radius
	_cam_eye.y = move_toward(_cam_eye.y, wanted.y, 1.85185)
	_camera_yaw = atan2(-(_cam_eye.x - look.x), -(_cam_eye.z - look.z))
	return roll_to


func _turn_view(angle: float) -> void:
	# the port's own: the eye is swung round the skater by the look keys
	var p := _body.global_position
	var arm := Vector3(_cam_eye.x - p.x, 0.0, _cam_eye.z - p.z).rotated(Vector3.UP, angle)
	_cam_eye.x = p.x + arm.x
	_cam_eye.z = p.z + arm.z


func _update_camera(delta: float) -> void:
	# FUN_004D1680 and FUN_004CFDF0 (the camera of free skating): one tick. The picture is the eye and the point looked
	# at, each a third of the way a tick to where the camera wants them. The camera wants the eye on the line it already
	# has to the skater, not nearer than 30 nor further than 43, 18 above the ground the skater last stood on (it does not
	# follow a jump up), and the point looked at 43 along that line from it, 14 above the ground, or at the skater when
	# that is higher
	if _close_up != 0.0:
		# a test view: a fixed distance from the middle of the figure, three quarters in front of a skater that
		# spawned at yaw 180. The distance is the number of --closeup= (the model is BODY_TALL units high)
		var at := _body.global_position
		var focus := at + Vector3(0.0, BODY_TALL * 0.55, 0.0)
		_camera.position = focus + Vector3(0.55, 0.35, -0.84).normalized() * _close_up
		_camera.look_at(focus)
		for sky in _sky:
			sky.global_position = _camera.global_position
		return
	var p := _body.global_position
	var look := Input.get_vector("look_left", "look_right", "look_down", "look_up")
	if absf(look.x) > 0.01:
		_turn_view(-look.x * 2.2 * delta)
	_cam_look_shown += (_cam_look - _cam_look_shown) * CAM_SMOOTH
	_cam_eye_shown += (_cam_eye - _cam_eye_shown) * CAM_SMOOTH
	var chest := p + Vector3.UP * CAM_CHEST
	var blocked := _cast(chest, _cam_eye, WorldProbe.RAY_CAMERA if _typed else 0xFFFFFFFF)
	if not blocked.is_empty():
		# FUN_004CF910 and FUN_004D0DF0: something between the skater and the camera, which stands in front of it
		_cam_eye_shown = (blocked["position"] as Vector3) + (blocked["normal"] as Vector3) * CAM_CLEAR
		_cam_look_shown = chest
	var mode := _camera_mode()
	var roll_to := 0
	if mode == 0:
		var base := minf(_ground_y, p.y)
		var flat := Vector2(_cam_eye.x - p.x, _cam_eye.z - p.z)
		var length := flat.length()
		var dir := flat / length if length > 0.001 else Vector2(-sin(_camera_yaw), -cos(_camera_yaw))
		var dist := clampf(length, CAM_NEAR, CAM_FAR)
		var lean := _normal.y if _mode != MODE_AIR else 1.0
		_cam_eye.x = p.x + dir.x * dist
		_cam_eye.z = p.z + dir.y * dist
		_cam_eye.y = base + CAM_HEIGHT * lean + _cam_lift
		_cam_look.x = p.x + dir.x * (dist - CAM_FAR)
		_cam_look.z = p.z + dir.y * (dist - CAM_FAR)
		_cam_look.y = base + maxf(CAM_LOOK, p.y - _ground_y) * lean
		_camera_yaw = atan2(-dir.x, -dir.y)
	else:
		roll_to = _orbit_camera(mode)
	_cam_roll = _rotate_bams(_cam_roll, roll_to, 0xB6)
	_camera.position = _cam_eye_shown
	var view := _cam_look_shown - _cam_eye_shown
	if view.length() > 0.001:
		_camera.look_at(_cam_look_shown)
		if _cam_roll != 0:
			_camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), _bams_rad(_cam_roll))
	_camera.fov = CAM_FOV
	for sky in _sky:
		sky.global_position = _camera.global_position


func debug_changed() -> void:
	if _hud:
		_hud.visible = Screen.debug
	for n in _zone_nodes:
		n.visible = Screen.debug
	for v in _collision_views:
		v.visible = Screen.debug
	if _points_view:
		_points_view.visible = Screen.debug
	if not Screen.debug:
		_debug_motion = -1
		_debug_clip = -1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("jump") and not event.is_echo():
		_jump_latch = true
	if not _demo.is_empty() and (event.is_action_pressed("back") or event.is_action_pressed("confirm")
			or (event is InputEventKey and event.pressed and not event.echo and event.keycode != KEY_F1)):
		_demo = {}
		finished.emit("title", {})
	elif event.is_action_pressed("back"):
		finished.emit("garage", {"character": data.get("character", 0)})
	elif event is InputEventKey and event.pressed and not event.echo and Screen.debug:
		if event.keycode == KEY_BRACKETRIGHT:
			if _debug_clip >= 0:
				_debug_clip += 1
				_clip_current = -1
			else:
				_debug_motion = maxi(_debug_motion, -1) + 1
		elif event.keycode == KEY_BRACKETLEFT:
			if _debug_clip >= 0:
				_debug_clip = maxi(_debug_clip - 1, 0)
				_clip_current = -1
			else:
				_debug_motion = maxi(_debug_motion - 1, -1)
		elif (event.keycode == KEY_PERIOD or event.keycode == KEY_COMMA) and not _effects.is_empty():
			var step := 1 if event.keycode == KEY_PERIOD else -1
			_effect_index = (_effect_index + step + _effects.size()) % _effects.size()
			_sfx(_effects[_effect_index])
		elif event.keycode == KEY_SLASH and _effect_index >= 0:
			_sfx(_effects[_effect_index])
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_turn_view(-event.relative.x * 0.005)
