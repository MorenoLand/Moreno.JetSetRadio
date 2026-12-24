class_name Skater
extends CharacterBody3D
# A skater: its movement, its motions and its sounds, moved by a pad or by a recording of one.
#
# The ground movement follows the player code of the PC build tick by tick (FUN_004EDFF0 and what it calls). The main
# loop of the PC build runs the update of a frame and then waits 32 ms in the frame limiter: a tick of that code is a
# frame at 30 frames a second (FUN_004bb480, FUN_005b68f0, FUN_0058ba00; the app constructor sets +0x198 = 1 at
# 0x589FD2), and so is a physics frame here. The speeds of the port are units a second, the numbers of the code are per
# frame, times TICK. The animations come from the game's own motion tables (FUN_004EC7A0, assets/motions.json,
# tools/motions.py): a motion number picks a slot of the character file, and the slot is what the clip files hold.
# It has no shape of its own: the movement tests the stage with rays and spheres (WorldProbe), as the game's player code does.
signal hurt(amount: int)
signal felt(what: String)              # what a hit shows on the skater: heavy, blast, shock, star or gas
signal sank(back: Dictionary)          # a pit has taken the skater, who comes back there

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
const HISTORY := 8                     # the stick samples the checks look back on (+0x194, +0x1B8)
const BOUNDS_MARGIN := 60.0

# Motion numbers of the game's motion list, as the player code sets them (FUN_004EDFF0, FUN_004ED700): 0 standing,
# 2 and then 3 after 180 and 360 frames of standing, 4 rolling with the stick released, 6 skating, 7 skating with the
# boost held, 8 on a rail, 11 braking, 15 the hop after a skid, 16 / 13 / 12 / 14 the skid stop and the landing by
# speed, 96 and 97 the take-off and the air. Which slot of the character file a motion plays follows the game's own
# tables (FUN_004EC7A0 picks the record, FUN_004EC7D0 its slot): motion 6 is slot 70, not 6.
const MOTION_IDLE := 0
const MOTION_BORED := [2, 3]
const MOTION_COAST := 4
const MOTION_HOLD := 5                  # behind a car
const MOTION_SKATE := 6
const MOTION_BOOST := 7
const STAIR_TYPES := [5, 31, 61]                      # ground the heading follows and the speed is limited on (DAT_008FFED8)
const RAMP_TYPES := [14, 46, 47, 48, 49, 50, 51, 52, 32, 30, 33, 34, 35, 36, 37, 38, 57, 58, 59, 60]   # ground a jump leaves along the slope going down, not up (DAT_009003E0)
const DROP_TYPES := [0, 16, 23, 25, 14, 47, 49, 51, 13, 40, 42, 44, 32, 33, 35, 37, 53]   # ground whose edge is a drop (DAT_008FFE90)
const NARROW_TYPE := 12                # the tops of walls and fences (DAT_009002DC)
const GROUND_WALLS := [1, 2, 4, 18, 27, 55, 56]       # what the upper spheres meet on the ground (DAT_009002E4), the lowest one (DAT_00900304)
const LOW_WALLS := [1, 4, 18, 55, 56]
const AIR_WALLS := [1, 2, 4, 11, 18, 27, 10, 55, 56]  # and all of them in the air (DAT_00900324)
const RIDE_WALLS := [4]                               # a wall that can be ridden (DAT_0090034C) and the others beside it (DAT_00900354)
const OTHER_WALLS := [1, 2, 11, 18, 27, 55, 56]
const PIPE_TYPES := [10, 9]                           # the curved ramps (DAT_009001D4): a different pull of the slope, motion 8
const RAIL_TYPES := [3, 15, 19, 20, 57, 58, 59, 60]   # the surfaces of mask 4 that are ground to a skater in the air (DAT_009001EC)
const CORNER_RAIL_TYPES := [15, 20, 22, 58, 60]
const GRIND_MOTIONS := [22, 26, 30, 34, 38, 42]       # the six ways of standing on a rail (DAT_00904620)
const MOTION_BRAKE := 11
const WOBBLE := 9.0
const MOTION_SKID_HOP := 15
const MOTION_STOP := 16                       # FUN_004ED700 and a landing with no speed
const MOTION_FALL_SLOW := 13                  # the skid stop and the landing by the speed: under 0.925926 a frame
const MOTION_LOST := 19                       # the poses at the end of a mission
const MOTION_LOST_DOWN := 20
const MOTION_WON := 21
const MOTION_FALL_MEDIUM := 12                # under 1.85185 (+0x28 of the shared block)
const MOTION_FALL_FAST := 14                  # over it
const MODE_GROUND := 0                        # the state of the player code: FUN_004EEA60 and its kin
const MODE_AIR := 1                           # FUN_004E6770, from a take-off or the end of the ground
const MODE_CRASH := 2                         # FUN_004DACC0, thrown back by a wall
const MODE_GRIND := 3                         # FUN_004E6130, riding a rail
const HARD_GROUND := [16, 17, 47, 48, 40, 41, 33, 34, 56]     # kinds of ground a landing sounds different on (0x90043C)
const CAR_ROOF := 17
const SOFT_RAILS := [3, 15]                    # 0x900384
const FENCE := 18                             # 0x900434
const STEPS := [10, -1, -1, -1, -1, 14, 10, -1, -1, 10, 10, -1, -1, -1, 10, -1, 10, 10, -1, -1, -1, -1, -1, 16, 16, 16, 16, -1, -1, -1, 10, 13, 10, 10, 10, 16, 16, 16, 16,
		10, 10, 10, 16, 16, 16, 16, 10, 10, 10, 16, 16, 16, 16, 10, 10, 10, 10]     # the sound of a foot by the kind of ground (0x908190)
const MODE_SHAKE := 6                         # FUN_004DD7E0, brought down by three
const MODE_PIT := 7                           # FUN_004DB990, in a pit
const PIT_TICKS := 30
const MODE_END := 5                          # FUN_004D36A0 and FUN_004E3790, the pose at the end of a mission
const OVER_GAS := 0x9D                         # what is laid over the motions while he coughs, and while he shakes (FUN_004EA150)
const OVER_SHOCK := 0x9E
const MODE_WALL := 4                          # FUN_004F1220, riding a wall
const JUMP_NORMAL := 0                        # the kinds of take-off, DAT_009016E8: 0x4C71
const JUMP_WALL := 1                          # 0x6CB1, off a wall
const JUMP_RAIL := 2                          # 0x5C31, off a rail
const JUMP_PIPE := 3                          # 0x4808, off a curved ramp

var character := 0
var pad := Pad.new()
var silent := false
var heard_by: EnemyVoices = null       # a rival is heard from where he is
var wet := false                       # he stands in water (+0x548)
var _said := 0
var goals: Goals                       # what a lesson asks for
var move := 0                          # +0x894: what the practice looks for (Practice), of this tick
var tricks: TrickView                  # who counts what the skater does; nobody for a rival
var _ground_ticks := 0                 # +0xF8
var seen := false                      # the first tick since it was put down is over
var _put_down := false                 # placed in this tick: the turn of the motion it had is not its own any more (FUN_004CCFF0)
var followed := false                  # the camera that follows has run once: until then its angle reads 0 (FUN_004D1060)
var waiting := true                      # FUN_004CD550: a skater waits for the camera, and a tick to begin
var model: Node3D
var speed := 0.0:
	set(to):
		speed = _single(to / TICK) * TICK
var _limit := -1.0                  # +0xE0: how fast a skater can go who touches a wall, -1 without one
var flat := Vector3.ZERO           # horizontal velocity, follows heading * speed with some slip
var heading := 0.0
var lean := 0.0
var cam_angle := 0                      # +0x254 of the player: the way the camera of a launch looks from
var ground_y := 0.0                     # +0xFC: the height of the ground the skater last stood on
var mode := MODE_GROUND
static var exact := false              # DAT_00976080: whether angles are true ones and not looked for in the table
static var _sines := PackedFloat32Array()
var launch_camera := 0                # the camera the last launch asked for (5 or 6); 0 when it has landed
var wall_side := false                # +0x128: which side of a wall the skater rides on
var probe := WorldProbe.new()       # the tests of the stage the movement asks for
var _physics: Dictionary = {}       # assets/physics.json: the parameter blocks of the player code
var _cfloat: Array = []             # the block of this character, as floats and as integers (*(player + 0x8C))
var _cint: Array = []
var _sfloat: Array = []             # the block every skater shares (*(player + 0x88))
var _sint: Array = []
var tilt := Basis.IDENTITY          # the ground under the feet turns the step (+0x16C, +0x170)
var _tilt_pitch := 0
var _tilt_roll := 0
var _shown_pitch := 0               # the drawn figure follows the tilt a fifth of the way a tick
var _shown_roll := 0
var normal := Vector3.UP
var slope := 0                      # +0x174: the slope along the heading in 1/65536 of a turn, positive uphill
var _surface := -1                  # +0x178: the type of the surface under the feet
var _steep := 0                     # +0x184: how far the ground leans, whatever way the skater looks
var _downhill := 0.0                # +0x188: the way the ground under the feet goes down
var wall_ahead := false             # +0x5B4: a wall met nearly face on
var vy := 0.0:                      # +0xE4: vertical speed, units a tick
	set(to):
		vy = _single(to)
var _rise := 0.0:                   # +0xE8
	set(to):
		_rise = _single(to)
var _fall := 0.0:                   # +0xEC
	set(to):
		_fall = _single(to)
var _phase := 0                     # +0x204: 0 rising, 1 falling off an edge, 2 falling, 3 and 4 falling far
var _phase_ticks := 0               # +0xF0
var _jump_held := false             # +0xF4
var peak := 0.0                     # +0x100: the highest the skater has been since leaving the ground
var _step_way := 0.0                # the step of a tick is made ready at the end of the one before (FUN_004D9230), before the figure turns
var _step_pace := 0.0
var _head := Vector3.ZERO           # +0x40C: where the top of the ray of the air was a tick ago
var _launch := 0                    # +0x208: the slope left, which the first part of the flight follows
var holders := 0                    # how many hang on to the skater
var safe := 0                       # +0x880: ticks no health is lost
var mended := 0                     # +0x890: ticks since a health item
var _clock := 0                     # +0x98
var pulse: Pulse
var low := false                    # little health is left: other motions and another face (FUN_004EC7D0)
var _bumped := 0                    # +0x884: ticks nobody he runs into counts
var _drain := 0                     # +0x888: ticks until the next loss while held
var _shake := 0
var shot := false                   # a bullet has hit the skater, and where
var shot_from: Vector3
var gassed := false                 # a cloud of gas has touched the skater since the last tick
var shocked := false                # current has touched the skater since the last tick
var struck: Dictionary = {}         # what has touched the skater since the last tick: {own, own_was, was, moved, pace, part}
var pit: Dictionary = {}            # +0x514: the pit the skater is in, looked up after every tick
var _pit_ticks := 0                 # +0x53C
var _struggle := 0.0                # +0x88C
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
var _bumped_wall := false           # a glancing hit at a wall has taken the tick
var _tired := 0                     # +0x5D4: ticks the skater is slowed for after a hit
var _crash_motion := 0
var _rail_side := false              # +0x1E0: which side of its heading the rail was when the skater came onto it
var _shove := Vector3.ZERO           # +0x844: a push for one step, to the side and ahead
var _crash_air := false              # thrown out of the air: it falls first
var _under: Variant = null             # the solid the ray of the feet found
var _balls := PackedVector3Array()   # +0x4A8, +0x4B4, +0x4C0: where the spheres of the body were a tick ago
var _met: Array = [[], []]           # +0x4D8, +0x4DC: what the first two and the last of them met
var blocker := ""                  # what the skater last ran into (shown with F1)
var _loops: Array[AudioStreamPlayer] = [AudioStreamPlayer.new(), AudioStreamPlayer.new()]
var _wall_met := -1                 # the kind of the wall that was met last
var ending := 0                         # 1 once the mission is won, -1 once it is lost
var _rail_free := true               # +0x1EC = 0: the ground ray of a skater in the air sees rails as well
var carried := Vector3.ZERO           # +0x82C: how far the floor (a moving car) or the pull of a held car moves the skater in a tick
var held := {}                        # +0x50C: the car behind which the probe of the last tick was: velocity, anchor, moved
var _drift := Vector3.ZERO            # +0x838: the same in the air, kept from the take-off
var _slide := Vector3.ZERO            # +0x118, +0x11C: what is left of a drift across the heading after a landing
var _slide_loss := 0.0                # +0x120
var _behind := false                  # behind a car, but too far off to hang on: the stick asks for twice the speed
var _let_go := false                  # +0x4E8: let go of a car, which holds again once the probe has left it
var _hold_at := Vector3.ZERO          # +0x4F4
var doorways: Doorways
var wobble := 0.0                     # +0x870: after a heavy blow the camera nods
var sprays_at := Vector3.INF          # +0x2A0: where the paint of a small spot goes
var moved_on := Vector3.ZERO          # +0x820: how far a doorway passed in the last tick has moved the skater
var _move_on := Vector3.ZERO          # and one passed in this tick will
var _hold_heading := 0.0              # +0x4F0
var _off_climb := false               # +0x1F8: the jump left a rail going up, which costs speed on the next one that goes up
var _grind_left := 6                 # +0x1E8: ticks of standing still the rail allows
var _grind_distance := 0.0           # +0x3D4: how far the rail has carried the skater
var _grind_variant := 0              # +0x1E4
var _step_rise := 0.0                # +0xD4: how far up the step of this tick goes
var _rail_climbs := 0                # DAT_0098FCF8: 1 up, -1 down, kept while a rail is flat
var stairs_rail := false             # the stage has the rail that turns back on itself (stage 4 of the game)
var _grind_twice := 0                # +0x1FC: the grinds that count twice, five after a hop
var _hopped := false                 # +0x164: the last jump was one with the stick thrown round
var _move_heading := 0               # +0x8B0
var _turn_due := 0                   # +0x3D8: ticks until the hop on the ground is called
var debug_motion := -1
var debug_clip := -1                   # the port's own: play a slot of the character file straight (--clip=)
var motion_goal := 0                   # the motion the physics asks for
var anim := SkaterAnimator.new()
var shown_heading := 0                # +0x67C: the drawn figure turns to the heading ten degrees a tick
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
var stick_angle := 0                   # +0x6E << 8: the stick angle of this tick, the game's units
var _stick_mag := 0.0                  # +0x6F / 255
var stick_target := 0                  # +0x190: camera yaw minus the stick angle
var _angle_hist: Array[int] = []       # +0x194: the last HISTORY aims of the stick (_stick_target)
var _mag_hist: Array[float] = []       # +0x1B8: the last HISTORY stick lengths
var bounds := AABB()
static var trace := OS.get_cmdline_user_args().has("--trace")


## Put in the tree first: the tests of the stage need its world. `on_types` when the stage is solid by the collision data of the game.
func setup(number: int, figure: Node3D, on_types: bool) -> void:
	character = number
	collision_layer = 0
	collision_mask = 0
	_load_physics()
	probe.world = get_world_3d()
	probe.body = get_rid()
	probe.typed = on_types
	for player in _loops:
		add_child(player)
	model = figure
	if model:
		add_child(model)
		_angle_hist.resize(HISTORY)
		_mag_hist.resize(HISTORY)
		anim.setup(model)
		anim.wear(number)
		pulse = Pulse.new(model)


func place(at: Vector3, yaw: float) -> void:
	global_position = at
	reset_motion()
	peak = at.y
	heading = yaw
	shown_heading = angle_bams(yaw)
	waiting = true
	seen = false
	followed = false
	_put_down = true


func tilt_to(way: Array) -> void:
	# FUN_004CCFF0: a recording begins with the skater tilted (+0x16C, +0x170) as on the ground it was made on
	_tilt_pitch = int(way[0])
	_tilt_roll = int(way[1])
	tilt = Basis(Vector3.RIGHT, bams_rad(_tilt_pitch)) * Basis(Vector3.BACK, bams_rad(_tilt_roll))


## One tick of the player object (FUN_004CE390); `view` is the way the camera looks. The counters run down, a motion that had the movement
## held ends with its clip, the stick samples shift along and the new one is read.
func tick(view: float) -> void:
	if goals:
		goals.enter(global_position)
	var was := global_position
	move = Practice.NOTHING
	moved_on = _move_on
	if mode != MODE_GROUND:
		_ground_ticks = 0
	_held_tick()
	_angle_hist.push_front(stick_target)
	_mag_hist.push_front(_stick_mag)
	_angle_hist.resize(HISTORY)
	_mag_hist.resize(HISTORY)
	var stick := pad.stick()
	stick_angle = int(stick.x)
	_stick_mag = stick.y
	# +0x190: the angle of the stick against the way the camera looks, which the turning aims for
	stick_target = wrap_bams((angle_bams(view) if followed and not waiting else 0) - stick_angle)
	var press := pad.jump_pressed()
	match mode if not waiting else MODE_END:
		MODE_GROUND:
			_ground_tick(press)
		MODE_AIR:
			_air_tick()
		MODE_CRASH:
			_crash_tick()
		MODE_SHAKE:
			_shake_tick(press)
		MODE_PIT:
			_pit_tick()
		MODE_GRIND:
			_grind_tick(press)
		MODE_WALL:
			_wall_ride_tick(press)
	seen = not waiting
	followed = followed or seen
	if moved_on != Vector3.ZERO:
		_shift()
	_move_on = doorways.through(was + moved_on, global_position) if doorways else Vector3.ZERO
	_make_ready()
	flat = Vector3(sin(heading), 0.0, cos(heading)) * speed
	_keep_inside()


func _shift() -> void:
	# FUN_004CCC10: with the skater goes everything that is kept of where it was
	global_position += moved_on
	ground_y += moved_on.y
	peak += moved_on.y
	_air_start_y += moved_on.y
	_head += moved_on
	_anchor_pos += moved_on
	for i in _balls.size():
		_balls[i] += moved_on


func _make_ready() -> void:
	# FUN_004D7D20: off a curved ramp the way is along its edge, whatever the skater faces
	_step_way = bams_rad(cam_angle) if _special_air and mode == MODE_AIR else heading
	_step_pace = speed / TICK


## The skater calls out: a line of the voice (the banks of +0xAC, by the character).
func cry(number: int) -> void:
	var characters: Array = Assets.json("audio/sfx").get("characters", [])
	if heard_by:
		_call(Sound.VOICE + character, number)
	elif not silent and character >= 0 and character < characters.size():
		Sound.sfx(Sound.of_bank(int(characters[character]["voice"]), number))


func _call(bank: int, number: int) -> void:
	# every one of them is heard to its end (FUN_004EEE70)
	heard_by.brought[bank] = true
	_said += 1
	heard_by.say(self, bank << 16 | number, _said)


## The sound of an item he takes.
func take(number: int) -> void:
	_noise(number)


func _noise(number: int) -> void:
	# a sound of the skates and the body (+0xB0): the bank every stage has; FUN_004EF2E0: a rival has the first nine
	if heard_by:
		if number < 9:
			_call(Sound.COMMON, number)
	elif not silent:
		Sound.sfx(Sound.of_bank(int(Assets.json("audio/sfx").get("common", 5)), number))


func _hits(plain: int) -> void:
	# FUN_004EF4F0 with FUN_004EFE30 and FUN_004EFEF0: running into a wall, a fence has a sound of its own
	cry(5 + randi() % 2)
	_noise(5 if _wall_met == FENCE else plain)


func cut_sounds() -> void:
	for player in _loops:
		player.stop()


func _loop(at: int, number: int) -> void:
	# the end of FUN_004EB830: what goes on while the motion grinds or sprays
	var player := _loops[at]
	if heard_by:
		if number < 0:
			heard_by.hush(self, -1 - at)
		else:
			heard_by.brought[Sound.COMMON] = true
			heard_by.say(self, Sound.COMMON << 16 | number, -1 - at)
	elif number < 0 or silent:
		player.stop()
	elif not player.playing:
		player.stream = Sound.foe_stream((Sound.COMMON << 16) + number)
		player.play()


func _move_sounds() -> void:
	# FUN_004F0020, FUN_004F01F0 and FUN_004F02C0
	var step: int = STEPS[_surface] if _surface >= 0 and _surface < STEPS.size() else -1
	step = 17 if _burst > 0 else 15 if wet else step
	if anim.stepped and step >= 0:
		_noise(step)
	_loop(0, -1 if anim.marks & 1 == 0 else 1 if _surface in SOFT_RAILS else 2)
	_loop(1, 0 if anim.marks & 0x80 != 0 or anim.spraying() else -1)


func _load_physics() -> void:
	_physics = Assets.json("physics")
	var characters: Array = _physics.get("characters", [])
	if characters.is_empty():
		push_error("assets/physics.json is missing: run tools/physics.py")
		return
	var id := clampi(character, 0, characters.size() - 1)
	_cfloat = characters[id]["f"]
	_cint = characters[id]["i"]
	_sfloat = _physics["shared"]["f"]
	_sint = _physics["shared"]["i"]


# ---- the parameter blocks: floats and integers of the same dwords (tools/physics.py)

static func _single(value: float) -> float:
	# the original keeps its numbers in 32 bits, and a height that is just reached or not depends on it
	return Vector2(value, 0.0).x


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


static func facing(turn: int) -> float:
	# FUN_004D3CD0: a skater moves and looks half a turn from the heading the data gives; the angles in here are where it looks
	return wrapf(bams_rad(turn) + PI, -PI, PI)


static func bams_rad(a: int) -> float:
	return float(a) / 65536.0 * TAU


func _rail_type(hit: Dictionary) -> int:
	# the type of the rail a ray found, or -1 when it found anything else
	var body := hit.get("collider") as Node
	if body == null or not body.has_meta("mask") or int(body.get_meta("mask")) != 4:
		return -1
	var kind := int(body.get_meta("type"))
	return kind if RAIL_TYPES.has(kind) else -1


func _rail_line(hit: Dictionary, along := Vector3(sin(heading), 0.0, cos(heading)) * (1.0 if speed >= 0.0 else -1.0)) -> Array[Vector3]:
	# FUN_004D5270: a point of the middle line of a rail and the way it runs, from the triangle the ray found: from the middle of its
	# shortest edge to the middle of its longest, which for the thin triangles of a rail is along it, or for the types of DAT_008FFEE8
	# between the middles of the two edges of the right angle. The sign follows the way the skater goes
	var spot: Vector3 = hit["position"]
	var body := hit["collider"] as Node
	var faces: PackedVector3Array = body.get_meta("faces")
	var face := int(hit.get("face_index", -1))
	if face < 0 or face * 3 + 2 >= faces.size():
		return [spot, along]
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
	if CORNER_RAIL_TYPES.has(_hit_type(hit)):
		for i in 3:
			var one := ((v[(i + 1) % 3] as Vector3) - (v[i] as Vector3)).normalized()
			var other := ((v[(i + 2) % 3] as Vector3) - (v[i] as Vector3)).normalized()
			if absf(one.dot(other)) < 0.087155:
				shortest = i
				longest = (i + 2) % 3
				break
	var near_end: Vector3 = ((v[shortest] as Vector3) + (v[(shortest + 1) % 3] as Vector3)) * 0.5
	var far_side: Vector3 = ((v[longest] as Vector3) + (v[(longest + 1) % 3] as Vector3)) * 0.5
	var axis := (far_side - near_end)
	if axis.length() < 0.001:
		return [spot, along]
	axis = axis.normalized()
	return [near_end + axis * axis.dot(spot - near_end), axis if axis.dot(along) >= 0.0 else -axis]


# ---- on a wall

func _can_ride(at: Vector3) -> bool:
	# FUN_004D59F0: a skater above where it took off; a wall that was jumped off cannot be taken from the side the jump left it
	if _anchor_set and Vector3(_anchor_pos.x - at.x, 0.0, _anchor_pos.z - at.z).dot(_anchor_normal) >= 0.0:
		return false
	return at.y > _air_start_y


func _way_along(touch: Dictionary, moved: Vector3) -> float:
	# FUN_004D5920: the heading of the part of the last step that runs along the wall
	# worked out where it is and without the rise of the step, in the steps of the game
	var at: Vector3 = touch["point"]
	var part := WallFaces.on_plane(at + Vector3(moved.x, 0.0, moved.z), touch["corner"], touch["across"]) - at
	return way_of(part.x, part.z) if part.x != 0.0 or part.z != 0.0 else heading


func _air_walls(met: Array, moved: Vector3) -> int:
	# FUN_004D88A0: what the walls do to a skater in the air. 0 nothing met, 1 pushed out, 2 and 3 a glancing hit on either side,
	# 4 and 5 (fast) turned to the wall and away from it, 6 and 7 (fast) going on, 18 on a wall that can be ridden (type 4, met
	# within 80 degrees of running along it)
	var touch := WorldProbe.first_of(met, AIR_WALLS, AIR_WALLS)
	if touch.is_empty():
		return 0
	_wall_met = int(touch["type"])
	if _drift != Vector3.ZERO:
		# FUN_004D5C60: the drift goes into the speed
		var ahead := Vector3(sin(heading), 0.0, cos(heading))
		var both := ahead * (speed / TICK) + _drift
		speed = clampf(both.length() * (1.0 if both.dot(ahead) >= 0.0 else -1.0), -_cf(0x68), _cf(0x68)) * TICK
		_drift = Vector3.ZERO
	var along := _way_along(touch, moved)
	var side := wrap_bams(angle_bams(along) - angle_bams(heading))
	var n: Vector3 = touch["normal"]
	var ride: bool = touch["type"] == 4 and _can_ride(global_position) and absi(side) < _si(0xDC)
	var count := _press_out(met, AIR_WALLS, AIR_WALLS)
	if ride:
		heading = along
		var off := wrap_bams(angle_bams(way_of(n.x, n.z)) - angle_bams(heading) - 0x8000)
		wall_side = off > 0 if speed >= 0.0 else off < 1
		_ride_normal = n
		return 18
	var pace := absf(speed) / TICK
	if absi(side) < _si(0xC0):
		if count == 1:
			heading = along
		return 1
	if pace < _sf(0xBC):
		return 1
	if absi(side) < _si(0xC4):
		heading = along
		return (2 if side < 1 else 3) if speed < 0.0 else (3 if side > 0 else 2)
	var away := way_of(n.x, n.z)
	if absi(wrap_bams(angle_bams(heading) - angle_bams(away))) < 0x4000:
		heading = away
		return 6 if pace < _sf(0xD0) else 7
	heading = wrapf(away + PI, -PI, PI)
	return 5 if pace >= _sf(0xD0) else 4


func _air_hit(code: int) -> void:
	# the reactions of FUN_004E6770 (table 00901738)
	_end_pipe()
	_hits(4 if code in [5, 7] else 3)
	match code:
		2, 3:
			speed *= _sf(0xC8)
			var motion := 93 if code == 2 else 94
			_tired = anim.frames_of(motion)
			anim.overlay(int(anim.definition(motion)["anim"]), _tired)
		4, 6:
			speed *= -_sf(0xCC) if code == 4 else _sf(0xCC)
			motion_goal = 92
			_air_motion = 92
			_skid_latch = true
			vy = 0.0
			_phase = 2
			_phase_ticks = 0
		5, 7:
			# FUN_004DBBD0 and FUN_004DBCE0: thrown out of the air
			speed *= -0.3 if code == 5 or speed < 0.0 else 0.3
			vy = 0.0
			_fall = _cf(0xC0) / _jump_frames(_ci(0xF8) >> 1)
			_launch = 0
			tilt = Basis.IDENTITY
			mode = MODE_CRASH
			_crash_air = true
			_braking = false
			_skid_latch = false
			launch_camera = 0
			motion_goal = 84 if code == 5 else 87
			_lose(0x40)
			_feel("heavy")


func _crash_air_tick() -> void:
	# FUN_004DBA90: falling after a wall in the air, until the ground
	var from := global_position
	var hit := _air_step()
	if not pit.is_empty():
		_sink()
		return
	var moved := Vector3(global_position.x - from.x, 0.0, global_position.z - from.z)
	if not hit.is_empty():
		# FUN_004DAFD0
		_press_out(_met, GROUND_WALLS, LOW_WALLS)
		_crash_air = false
		_floor_moves(hit)
		_set_ground(hit["normal"], _hit_type(hit), hit.get("corner", Vector3.INF))
		_surface = _hit_type(hit)
		ground_y = (hit["position"] as Vector3).y
		vy = 0.0
		_brake_accel = -speed / _sf(0xD4)
		motion_goal = 86 if motion_goal == 87 else 89
		_noise(3)
		return
	var code := _air_walls(_met, moved)
	if code >= 4 and code <= 7:
		speed = -speed
		motion_goal = 87 if motion_goal == 87 else 84
		return
	vy = maxf(vy - _fall, -_cf(0xE4))


func _start_wall_ride() -> void:
	# FUN_004F13F0: the ride lasts 15 ticks (the shared block +0x98) with no fall, on the side the skater is on
	mode = MODE_WALL
	_noise(18)
	_ride_left = _si(0x98)
	vy = 0.0
	_launch = 0
	_grind_distance = 0.0
	motion_goal = 46 if wall_side else 51
	move = Practice.WALL
	if tricks:
		tricks.quiet()
	_skid_latch = true
	launch_camera = 0
	if trace:
		print("trace wall ride at ", global_position, " side ", wall_side, " heading ", snappedf(rad_to_deg(heading), 1.0))


func _wall_ride_tick(press: bool) -> void:
	# FUN_004F1310 and FUN_004D7930: the skater goes on along the wall at its speed and height, big spheres (radius 6) on
	# the wall; a press of the button jumps off it, the time or the wall running out lets it fall, the ground under it
	# lands it
	_wall_ride_move()
	if mode != MODE_WALL:
		return
	if press:
		start_jump(JUMP_WALL)
		return
	_grind_distance += absf(speed) / TICK
	if _grind_distance > _sf(0xA0):
		_grind_distance = 0.0
		_shout(TrickView.WALL, 0)
	if _struck_off():
		_drop_off(false, true)
		return
	_ride_left -= 1
	if _ride_left < 0:
		_drop_off(false, false)
		return
	if goals:
		goals.along(Goals.WALL, global_position, speed / TICK)


func _wall_ride_move() -> void:
	# FUN_004D7930 and FUN_004D8F30
	var from := global_position
	var ahead := Vector3(sin(_step_way), 0.0, cos(_step_way))
	var to := from + ahead * _step_pace
	var hit := probe.ground(to + Vector3.UP * _cf(0x12C), to, 0x81)
	var met := _meet(0x238, to, Basis.IDENTITY, [_cf(0x120), _cf(0x120), _cf(0x11C)], 3)
	_head = _balls[2]
	global_position = to
	var moved := to - from
	if not hit.is_empty():
		global_position = hit["position"]
		_press_out(met, GROUND_WALLS, LOW_WALLS)
		_land(hit, [[], []], moved)
		return
	var touch := WorldProbe.first_of(met, AIR_WALLS, AIR_WALLS)
	if not touch.is_empty() and touch["type"] == 4:
		var along := _way_along(touch, moved)
		var side := wrap_bams(angle_bams(along) - angle_bams(heading))
		if (side > -_si(0xE0) and side <= 0x38E) if wall_side else (side >= -0x38E and side < _si(0xE0)):
			_press_out(met, RIDE_WALLS, RIDE_WALLS, _cf(0x124) - _cf(0x120))
			if _press_out(met, OTHER_WALLS, OTHER_WALLS) == 0:
				heading = along
				_ride_normal = touch["normal"]
				return
			ledge_fall(global_position)
			return
	_press_out(met, AIR_WALLS, AIR_WALLS)
	ledge_fall(global_position)


# ---- on a rail

func _floor_moves(hit: Dictionary) -> void:
	# the hit record of a moving shape: how far its point went in the last tick, and by what angle it turned
	var body := hit["collider"] as Node
	carried = Vector3.ZERO
	if body and body.has_meta("mover") and _hit_type(hit) != 61:
		var mover: Dictionary = body.get_meta("mover")
		var now: Transform3D = mover["now"]
		var was: Transform3D = mover["was"]
		carried = (hit["position"] as Vector3) - was * (now.affine_inverse() * (hit["position"] as Vector3))
		heading = wrapf(heading + wrapf(atan2(now.basis.z.x, now.basis.z.z) - atan2(was.basis.z.x, was.basis.z.z), -PI, PI), -PI, PI)


func _take_drift() -> void:
	# FUN_004D3BD0: off the ground, what moved the skater goes on in the air
	_drift = carried + _slide
	_slide = Vector3.ZERO


func _drop_drift() -> int:
	# FUN_004D3CD0: a drift ends on the ground. Along the heading it becomes speed, the rest slides on for 15 ticks, one across it for 30
	# (motion 78); a floor that moves faster than 0.926 a tick takes its own speed off, or the skater stumbles (motion 75)
	var ahead := Vector3(sin(heading), 0.0, cos(heading))
	var way := ahead * (speed / TICK) + _drift
	var length := way.length()
	var part := way.normalized().dot(ahead)
	var floor_pace := carried.length()
	var motion := 0
	_slide = Vector3.ZERO
	if floor_pace > 0.925926:
		var along := carried.normalized().dot(way.normalized())
		speed = (length - floor_pace) * TICK if length >= 0.462963 and along > 0.5 and floor_pace < length else 0.0
		motion = 75 if length >= 0.462963 and along <= 0.5 and along >= -0.5 else 0
	elif _drift != Vector3.ZERO:
		if absf(part) > 0.5:
			_slide = way.normalized() * (1.0 - absf(part)) * length
			_slide_loss = _slide.length() / 15.0
			speed = part * length * TICK
		else:
			_slide = way
			_slide_loss = length / 30.0
			speed = 0.0
			motion = 78
	_drift = Vector3.ZERO
	return motion


func _start_grind(hit: Dictionary) -> void:
	# FUN_004D9F00 (the heading of the rail, no loss of speed) and FUN_004E6640: the skater lands on a rail and rides it.
	# One of six poses is picked; a skater standing still on a rail going down gets 0.0926 a tick to start with
	mode = MODE_GRIND
	_rail_free = false
	vy = 0.0
	_launch = 0
	_floor_moves(hit)
	_drop_drift()
	_take_slide()
	peak = (hit["position"] as Vector3).y
	_set_ground(hit["normal"], _hit_type(hit), hit.get("corner", Vector3.INF))
	_surface = _hit_type(hit)
	ground_y = (hit["position"] as Vector3).y
	var came := angle_bams(heading)
	_align_to_rail(hit)
	_rail_side = wrap_bams(came - angle_bams(heading)) < 0
	if _off_climb and (slope if speed >= 0.0 else -slope) > _si(0x74):
		_landing_loss()
	if speed == 0.0 and slope < 0:
		speed = 0.0925926 * TICK
	_grind_left = 6
	_grind_distance = 0.0
	_grind_variant = randi() % GRIND_MOTIONS.size()
	_grind_twice = 5 if _hopped else 0
	move = Practice.FAST_GRIND if speed > 1.85185 * TICK else Practice.GRIND
	motion_goal = GRIND_MOTIONS[_grind_variant]
	if tricks:
		tricks.quiet()
	_skid_latch = true
	_braking = false
	_burst = 0
	_burst_cool = 0
	if trace:
		print("trace grind at ", global_position, " type ", _rail_type(hit), " speed ", snappedf(speed / TICK, 0.001), " heading ", snappedf(rad_to_deg(heading), 1.0))


func _align_to_rail(hit: Dictionary) -> void:
	# the slope is the one along the heading the skater came with; then it stands on the middle line of the rail and looks along it
	_set_ground(hit["normal"], _hit_type(hit), hit.get("corner", Vector3.INF))
	var line := _rail_line(hit)
	var axis := line[1]
	global_position = line[0]
	if absf(axis.x) + absf(axis.z) > 0.001:
		heading = way_of(axis.x, axis.z) if speed >= 0.0 else way_of(-axis.x, -axis.z)
	if absf(_step_rise) > 0.2:
		_rail_climbs = 1 if _step_rise > 0.0 else -1
	if stairs_rail and _hit_type(hit) == 15:
		var turn := wrap_bams(angle_bams(heading) - 0x8000)
		var turned := turned_at_stairs(global_position, turn, speed, _rail_climbs)
		heading = facing(turned) if turned != turn else heading


static func turned_at_stairs(at: Vector3, turn: int, pace: float, climbs: int) -> int:
	# FUN_004D40B0: the rail beside the stairs of stage 5 turns back at three landings, where the triangles alone would send the skater the way it came
	if at.x <= 160.0 or at.x >= 180.0 or at.z <= 80.0 or at.z >= 160.0 or climbs == 0 or pace == 0.0:
		return turn
	if at.y > 65.0 and at.y < 75.0:
		return -0x4000 if (pace > 0.0) == (climbs > 0) and (turn > 0 or turn < -0x4000) else turn
	if at.y > 100.0 and at.y < 110.0:
		return (0x4000 if turn < 0 else turn) if climbs > 0 and pace > 0.0 else -0x4000 if climbs < 0 and pace > 0.0 and turn > 0 else turn
	if at.y > 130.0 and at.y < 140.0:
		return (-0x4000 if turn < -0x4000 else turn) if climbs > 0 and pace > 0.0 else -0x4000 if climbs < 0 and pace < 0.0 and turn > 0 else turn
	return turn


func _grind_tick(press: bool) -> void:
	# FUN_004E6130 and FUN_004E64C0: no stick. The speed comes from the slope under the rail and a little friction
	# (FUN_004E6220); a press of the jump button hops off, a rail that runs out or stops the skater drops it
	_grind_move()
	if mode != MODE_GRIND:
		return
	_grind_distance += absf(speed) / TICK
	if _grind_distance > _sf(0x9C):
		# FUN_004F0FF0
		_grind_distance = 0.0
		_shout(TrickView.GRIND_FAR if _rail_side else TrickView.GRIND, _grind_variant, _grind_twice > 0)
		_grind_twice = maxi(_grind_twice - 1, 0)
	if press:
		_rail_free = true
		start_jump(JUMP_RAIL)
		return
	if goals:
		goals.along(Goals.GRIND, global_position, speed / TICK)
	if ending != 0 or _struck_off():
		_combo_over(false)
		_drop_off(true, true)
		return
	_rail_speed()
	if speed == 0.0:
		_combo_over(true)
		_grind_left -= 1
		if _grind_left < 0:
			_drop_off(true, true)


func _rail_speed() -> void:
	# FUN_004E6220: going down a rail the skater gains up to 0.0463 a tick (from 3 degrees to 35), going up it loses
	# 0.00648 and up to 0.0185 more, on the flat it loses 0.00648 (0.0185 when slow)
	var before := speed
	var pace := speed / TICK
	var gain := 0.0
	var low := _si(0x74)
	var far := _si(0x84)
	if slope < -low:
		gain = _sf(0x88) if slope < -far else float(absi(slope) - low) * _sf(0x88) / float(far - low)
	elif slope > low:
		var base := -_sf(0x78)
		if slope > _si(0x8C):
			gain = base - _sf(0x90)
		else:
			gain = base - float(slope - low) * _sf(0x90) / float(_si(0x8C) - low)
		if pace <= _sf(0x7C) and pace != _sf(0x7C):
			gain = base - _sf(0x80)
	elif pace >= 0.0:
		gain = 0.0 if pace <= 0.0 else -(_sf(0x78) if pace >= _sf(0x7C) else _sf(0x80))
	else:
		gain = _sf(0x78) if pace <= -_sf(0x7C) else _sf(0x80)
	pace += gain
	speed = pace * TICK
	if (before > 0.0 and speed <= 0.0) or (before < 0.0 and speed >= 0.0):
		speed = 0.0
	else:
		speed = clampf(speed, -_sf(0x70) * TICK, _sf(0x70) * TICK)


func _grind_move() -> void:
	# FUN_004D9320 and FUN_004D73F0: along the rail by the speed, and the ray (ground and rails, mask 5) puts the skater
	# back on it. Still on a rail: on; on the ground: it lands; nothing: it falls
	var from := global_position
	var ahead := tilt * Vector3(sin(_step_way), 0.0, cos(_step_way))
	var to := from + carried + ahead * _step_pace
	_step_rise = to.y - from.y
	var start := from + carried
	var up := Vector3(0.0, _cf(0x1F8), 0.0)
	var hit := probe.ground(start + up, to + up, 5)
	if hit.is_empty() or not probe.typed:
		hit = probe.ground(to + up, to + Vector3(0.0, _cf(0x204), 0.0), 5)
	if hit.is_empty():
		global_position = to
		_take_drift()
		_rail_free = true
		# off the end of a rail the fall begins level, whatever the rail's slope
		slope = 0
		ledge_fall(to)
		return
	global_position = hit["position"]
	ground_y = global_position.y
	_floor_moves(hit)
	if _rail_type(hit) < 0:
		# FUN_004E6480: the rail has ended on the ground
		_set_ground(hit["normal"], _hit_type(hit), hit.get("corner", Vector3.INF))
		mode = MODE_GROUND
		_rail_free = true
		motion_goal = 70
		_skid_latch = true
		_idle_count = 0
		return
	_align_to_rail(hit)
	var met := _meet(0x1F4, to, tilt * Basis(Vector3.UP, heading), [_cf(0x11C), _cf(0x11C), _cf(0x11C)], 2)
	_head = _balls[2]
	if _press_out(met, GROUND_WALLS, LOW_WALLS) > 0:
		# FUN_004E6600: into a wall it falls with no speed, 5 off to the side it came onto the rail from
		speed = 0.0
		_rail_free = false
		ledge_fall(global_position)
		_shove = Vector3(5.0 if _rail_side else -5.0, 0.0, 0.0)
		_phase = 2
		_phase_ticks = 0
		motion_goal = 92
		_air_motion = 74
		_skid_latch = true


func reset_motion() -> void:
	# the state of a skater put down on the ground (FUN_004EDF00): standing, the ground under it unknown
	mode = MODE_GROUND
	_crash_air = false
	_move_on = Vector3.ZERO
	_balls = PackedVector3Array()
	_head = global_position + Vector3.UP * _cf(0x15C)
	_ground_ticks = 0
	carried = Vector3.ZERO
	held = {}
	_drift = Vector3.ZERO
	_slide = Vector3.ZERO
	_let_go = false
	_hold_at = global_position
	_hold_heading = heading
	speed = 0.0
	flat = Vector3.ZERO
	vy = 0.0
	tilt = Basis.IDENTITY
	normal = Vector3.UP
	slope = 0
	_surface = -1
	wall_ahead = false
	_limit = -1.0
	_braking = false
	_brake_hold = false
	_revert_latch = false
	_skid_latch = false
	_no_accel = false
	_burst = 0
	_burst_cool = 0
	_idle_count = 0
	_tired = 0
	velocity = Vector3.ZERO


func show_orientation() -> void:
	# FUN_004EB830 turns the drawn figure to the ground a fifth of the way a tick and to the heading by ten degrees at most
	var target_pitch := 0
	var target_roll := 0
	if mode != MODE_AIR or _special_air:
		target_pitch = _tilt_pitch
		target_roll = _tilt_roll
	_shown_pitch = wrap_bams(_shown_pitch + wrap_bams(target_pitch - _shown_pitch) / 5)
	_shown_roll = wrap_bams(_shown_roll + wrap_bams(target_roll - _shown_roll) / 5)
	shown_heading = rotate_bams(shown_heading, angle_bams(heading), 0x71c)
	basis = Basis(Vector3.RIGHT, bams_rad(_shown_pitch)) * Basis(Vector3.BACK, bams_rad(_shown_roll)) \
			* Basis(Vector3.UP, bams_rad(shown_heading))


# ---- on the ground

func _ground_tick(press: bool) -> void:
	# FUN_004ED060: every state first takes the step the tick before has prepared, and leaves the rest when that ends the state.
	# FUN_004EEA60: a press of the jump button takes off, anything else is the movement of FUN_004EDFF0
	# On its first tick (+0x90) nothing is ready yet
	_bumped_wall = false
	if seen:
		_ground_move(false)
	if mode != MODE_GROUND or _struck():
		return
	if _bumped_wall:
		_hold_at = global_position
		_hold_heading = heading
		_boost_count(true, _stick_mag, pad.boost_held())
		return
	_ground_ticks += 1
	if holders > 2:
		_pinned()
		return
	if _turn_due > 0:
		_turn_due -= 1
		if _turn_due == 0:
			_shout(TrickView.TURN, 0)
	if goals and _ground_ticks == Goals.STAND_TICKS:
		goals.done(Goals.STAND, global_position)
	if _stick_mag > STICK_FULL:
		move = Practice.STRAIGHT if absi(wrap_bams(angle_bams(heading) - _move_heading)) < 0x222 else Practice.SKATES
	_move_heading = angle_bams(heading)
	if press:
		# FUN_004EEA60: on a curved ramp going up at more than 182 of 65536 and over 1.85 a tick the jump is the ramp's own
		if PIPE_TYPES.has(_surface) and _surface == 10 and slope > _ci(0x108) and speed > _cf(0x104) * TICK:
			start_jump(JUMP_PIPE)
		else:
			start_jump(JUMP_NORMAL)
		return
	if _hold():
		_boost_press(_stick_mag)
		_boost_count(true, _stick_mag, pad.boost_held())
		return
	_move_tick(true)
	_hold_at = global_position
	_hold_heading = heading


func _hold() -> bool:
	# FUN_004D38D0 and FUN_004EEA60: a skater that rolls behind a car, looking its way within 60 degrees, hangs on to it: it is drawn to the
	# place behind the car by a fifth a tick, turned the car's way and given its speed. The stick away from the heading lets go, at half speed
	_behind = false
	if motion_goal < MOTION_COAST or motion_goal > MOTION_BOOST:
		_hold_heading = heading
		return false
	if held.is_empty():
		_let_go = false
	elif not _let_go:
		var way: Vector3 = held["velocity"]
		var to := way_of(way.x, way.z) if way.x != 0.0 or way.z != 0.0 else heading
		var gap: Vector3 = held["anchor"] + held["moved"] - global_position
		if absi(wrap_bams(angle_bams(to) - angle_bams(_hold_heading))) < _si(0xE4):
			if gap.length() >= 20.0:
				_behind = true
				_hold_heading = heading
				return false
			carried += gap * 0.2
			_set_heading_bams(rotate_bams(angle_bams(heading), angle_bams(to), 0x38e))
			speed = way.length() * TICK
			_hold_heading = to
			_hold_at = held["anchor"]
			if _stick_mag > 0.1 and absi(wrap_bams(angle_bams(heading) - stick_target)) > _ci(0x9C):
				speed *= 0.5
				_let_go = true
				_hold_at = global_position
				_hold_heading = heading
			else:
				motion_goal = MOTION_HOLD
			return true
	_hold_heading = heading
	return false


## The point ten units ahead that looks for a car to hang on to (FUN_004D37F0).
func hold_point() -> Vector3:
	return _hold_at + carried + tilt * (Vector3(sin(_hold_heading), 0.0, cos(_hold_heading)) * -_sf(0xF8))


func _hit_type(hit: Dictionary) -> int:
	# the surface type of the collision data a ray found (-1 when the stage has none)
	var body := hit.get("collider") as Node
	if body != null and body.has_meta("type"):
		return int(body.get_meta("type"))
	return -1


func _set_ground(n: Vector3, type: int, corner := Vector3.INF) -> void:
	# FUN_004D9960: the surface under the feet. The skater is turned to lie on it (+0x16C about the side axis, +0x170
	# about the front one) and the slope along the way it faces (+0x174, positive going uphill) is kept
	normal = n
	_downhill = way_of(n.x, n.z) if n.x != 0.0 or n.z != 0.0 else heading
	if STAIR_TYPES.has(type):
		# on stairs the skater stands upright and feels no slope
		tilt = Basis.IDENTITY
		_tilt_pitch = 0
		_tilt_roll = 0
		slope = 0
		_steep = 0
		return
	_steep = aim_bams(sqrt(n.x * n.x + n.z * n.z), n.y)
	_tilt_pitch = -aim_bams(-n.z, n.y)
	_tilt_roll = aim_bams(-n.x, sqrt(n.y * n.y + n.z * n.z))
	tilt = Basis(Vector3.RIGHT, bams_rad(_tilt_pitch)) * Basis(Vector3.BACK, bams_rad(_tilt_roll))
	var ahead := Vector3(sin(heading), 0.0, cos(heading))
	var rise := -(n.x * ahead.x + n.z * ahead.z) / maxf(n.y, 0.01)
	slope = aim_bams(rise, 1.0)
	if corner != Vector3.INF and n.y > 0.0:
		# FUN_004D5700: how high the ground is one ahead, in the 32 bit steps of the game: even a level floor can come out a unit off
		var on: Vector3 = global_position + ahead
		on.y += WallFaces.single(WallFaces.single(on.dot(n) - corner.dot(n)) * WallFaces.single(-1.0 / n.y))
		slope = aim_bams(WallFaces.single(on.y - global_position.y), Vector2(on.x - global_position.x, on.z - global_position.z).length())


func _meet(block: int, at: Vector3, frame: Basis, radii: Array, mask: int) -> Array:
	# the three spheres of the body put at their places of a block of the character (+0x18, +0x24, +0x30 of it) in the frame of the
	# skater, and what they meet on the way from where they were
	var places := PackedVector3Array()
	for i in 3:
		places.append(at + frame * Vector3(_cf(block + 0x18 + i * 12), _cf(block + 0x1C + i * 12), _cf(block + 0x20 + i * 12)))
	if _balls.is_empty():
		_balls = places
	_met = probe.sweep(_balls, places, radii, mask)
	_balls = places
	return _met


## The solids the ray and the spheres of the body met in this tick.
func touched() -> Array[Node]:
	var all := probe.touched.duplicate()
	if is_instance_valid(_under) and not all.has(_under):
		all.append(_under)
	return all


func _press_out(met: Array, high: Array, low: Array, margin := 0.0) -> int:
	# the push of what was met goes to the skater, its spheres and the top of its ray. Returns how many walls pushed
	var way := Vector3(sin(heading), 0.0, cos(heading)) * (1.0 if speed >= 0.0 else -1.0)
	var push := WorldProbe.press(met, high, low, way, cos(bams_rad(_si(0xA8))), margin)
	var move: Vector3 = push["move"]
	global_position += move
	_head += move
	for i in _balls.size():
		_balls[i] += move
	wall_ahead = wall_ahead or push["ahead"]
	return push["count"]


func _ground_move(crashing: bool) -> void:
	# FUN_004D68A0 and FUN_004D9960: the skater goes ahead by its speed along the ground it stands on. A ray from the head where
	# it was to the head where it is, and one from there to five below find the ground, and the skater is put on it. Nothing under
	# the feet and it falls; from some surfaces it already does when the ground drops a tenth
	var from := global_position
	var ahead := tilt * Vector3(sin(_step_way), 0.0, cos(_step_way))
	var way := tilt * Basis(Vector3.UP, _step_way)
	var start := from + _slide + carried + way * _shove
	_shove = Vector3.ZERO
	var to := start + ahead * _step_pace
	_slide = _slide.move_toward(Vector3.ZERO, _slide_loss)
	var block := 0x16C if DROP_TYPES.has(_surface) else 0x128
	var up := tilt * Vector3(0.0, _cf(block + 4), 0.0)
	var hit := probe.ground(start + up, to + up)
	if hit.is_empty() or not probe.typed:
		hit = probe.ground(to + up, to + tilt * Vector3(0.0, _cf(block + 16), 0.0))
	_under = hit.get("collider")
	var narrow := _surface == NARROW_TYPE and probe.typed
	var off := _off_narrow(to, way, up, tilt * Vector3(0.0, _cf(block + 16), 0.0)) if narrow else Vector3.ZERO
	var frame := tilt * Basis(Vector3.UP, heading)
	var met := _meet(block, to, frame, [_cf(0x11C), _cf(0x11C), _cf(0x11C)], 2)
	_head = _balls[2]
	global_position = hit["position"] if not hit.is_empty() else to
	var moved := start - from + ahead * _step_pace
	wall_ahead = false
	if hit.is_empty():
		if crashing:
			_press_out(met, AIR_WALLS, AIR_WALLS)
			return
		_take_drift()
		var code := _air_walls(met, moved)
		if code == 18:
			_start_wall_ride()
			return
		ledge_fall(global_position)
		return
	_floor_moves(hit)
	_set_ground(hit["normal"], _hit_type(hit), hit.get("corner", Vector3.INF))
	_surface = _hit_type(hit)
	ground_y = global_position.y
	_shove = off if _surface == NARROW_TYPE else Vector3.ZERO
	if crashing:
		_press_out(met, GROUND_WALLS, LOW_WALLS)
		return
	_wall_reaction(met, moved)


func _off_narrow(at: Vector3, way: Basis, up: Vector3, down: Vector3) -> Vector3:
	# the second half of FUN_004D68A0: nobody stands on the narrow top of a wall or a fence. The skater slides on ahead, or to the first
	# side that has something else under it when there is more of the top ahead; going backwards the other way round
	var on := 1.0 if speed >= 0.0 else -1.0
	var ways := [Vector3(0.0, 0.0, on), Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0)]
	for one: Vector3 in ways:
		if _hit_type(probe.ground(at + way * one + up, at + way * one + down)) != NARROW_TYPE:
			return one
	return ways[0]


func _take_slide() -> void:
	# FUN_004D5A90: on a rail or at a wall the slide goes into the speed
	if _slide != Vector3.ZERO:
		var way := tilt * Vector3(sin(heading), 0.0, cos(heading))
		var both := way * (speed / TICK) + _slide
		speed = clampf(both.length() * (1.0 if both.dot(way) >= 0.0 else -1.0), -_cf(0x68), _cf(0x68)) * TICK
		_slide = Vector3.ZERO


func _wall_reaction(met: Array, moved: Vector3) -> void:
	# FUN_004D8390: what a wall does to the skater. Touching one nearly side on turns the skater along it; only a
	# fast skater (over 2.3148 a tick) bounces off or goes down
	wall_ahead = false
	_limit = -1.0
	var touch := WorldProbe.first_of(met, GROUND_WALLS, LOW_WALLS)
	if touch.is_empty():
		blocker = ""
		return
	_limit = _sf(0xA4)
	_take_slide()
	_wall_met = int(touch["type"])
	var n: Vector3 = touch["normal"]
	blocker = "wall %s" % str(n.snapped(Vector3.ONE * 0.01))
	var along := _way_along(touch, moved)
	var count := _press_out(met, GROUND_WALLS, LOW_WALLS)
	var side := wrap_bams(angle_bams(along) - angle_bams(heading))
	var pace := absf(speed) / TICK
	if (absi(side) < _si(0xA8) and (count == 1 or not wall_ahead)) or STAIR_TYPES.has(_surface):
		heading = along
	elif pace <= _sf(0xA4):
		_limit = _sf(0xB8)
	elif absi(side) < _si(0xAC):
		heading = along
		_bump((97 if side > 0 else 96) if speed >= 0.0 else (96 if side < 1 else 97))
	else:
		_crash(n, pace)


func _bump(motion: int) -> void:
	# FUN_004EDB20 and FUN_004EDBE0: a glancing hit at speed takes half of it and ends the tick. The motion of it is laid over the others
	speed *= _sf(0xB0)
	_bumped_wall = true
	_combo_over(false)
	anim.overlay(int(anim.definition(motion)["anim"]), anim.frames_of(motion))
	_hits(3)


func _crash(wall: Vector3, pace: float) -> void:
	# FUN_004D8390 into FUN_004DB0E0 and its kin: a fast skater meeting a wall face on turns to face it and is thrown
	# back, the speed reversed and brought to nothing in eighteen ticks (the shared block +0xD8); one already moving
	# away goes on and slows
	var away := way_of(wall.x, wall.z)
	var old := speed
	var difference := absi(wrap_bams(angle_bams(heading) - angle_bams(away)))
	_combo_over(false)
	mode = MODE_CRASH
	_braking = false
	_skid_latch = false
	if difference > 0x4000:
		heading = wrapf(away + PI, -PI, PI)
		speed = -old
		_brake_accel = old / _sf(0xD8)
		motion_goal = 83 if pace >= _sf(0xB4) else 79
	else:
		heading = away
		_brake_accel = -old / _sf(0xD8)
		motion_goal = 82
	_brake()
	_crash_motion = motion_goal
	if motion_goal != 79:
		_lose(0x40)
		_feel("heavy")
	_hits(3 if motion_goal == 79 else 4)


func _crash_tick() -> void:
	# FUN_004DACC0: the skater slides on, slowing, and gets up when the motion has played
	if _crash_air:
		_crash_air_tick()
		return
	_ground_move(true)
	if _struck():
		return
	if _clip_done():
		mode = MODE_GROUND
		motion_goal = MOTION_IDLE
		_skid_latch = false
		_braking = false
		_idle_count = 0
		return
	_brake()


func _brake() -> void:
	# FUN_004ED2D0: the force set when the slowing began takes the speed to zero
	var before := speed
	speed += _brake_accel
	if (speed <= 0.0 and before > 0.0) or (speed >= 0.0 and before < 0.0):
		speed = 0.0
		_brake_accel = 0.0


# ---- in the air

func _jump_frames(count: int) -> float:
	# FUN_004E6840: the sum of 1 .. count, which the height is divided by to give the step the speed changes by
	return float(count * (count + 1)) / 2.0


func _set_fall(height: float, up_frames: int, down_frames: int) -> void:
	# FUN_004E6840: +0xE8 is the part of the rise lost a tick, +0xE4 the speed it begins at and +0xEC the part of the
	# fall gained a tick
	_rise = height / _jump_frames(up_frames) if up_frames > 0 else 0.0
	vy = float(up_frames) * _rise
	_fall = height / _jump_frames(down_frames) if down_frames > 0 else 0.0


func _launch_from(left: int) -> void:
	# +0x208, of FUN_004E7B50: leaving a slope going up carries the way of the slope on into the air for a while; on a ramp it is the
	# way down that is carried
	tilt = Basis.IDENTITY
	_tilt_pitch = 0
	_tilt_roll = 0
	if (left > 0) != RAMP_TYPES.has(_surface):
		_launch = left if speed >= 0.0 else 0
	else:
		_launch = left if speed < 0.0 else 0


func start_jump(kind: int = JUMP_NORMAL) -> void:
	# FUN_004E8820 and FUN_004E7B50: the take-off. The height and the frames it takes come from the character's block;
	# the speed grows by a third, the heading turns up to thirty degrees towards the stick (not off a rail, and off
	# a wall only away from it). Over 2.778 a tick the jump is a long one with a motion of its own; a skater that has
	# just thrown the stick round jumps backwards
	mode = MODE_AIR
	var at := global_position
	peak = at.y
	_air_start_y = at.y
	_jump_held = true
	_phase = 0
	_phase_ticks = 0
	_long_jump = false
	_special_air = false
	launch_camera = 0
	_take_drift()
	_off_climb = kind == JUMP_RAIL and (slope if speed >= 0.0 else -slope) > _si(0x74)
	var total := _ci(0xC4)
	var up_frames := int(float(total) * _cf(0xDC))
	var down_frames := int(float(total) * (1.0 - _cf(0xDC)))
	_set_fall(_cf(0xC0), up_frames, down_frames)
	if kind != JUMP_PIPE:
		_launch_from(slope)
	var pace := absf(speed) / TICK
	_skid_latch = false
	var hop := _skid_hop()
	_hopped = hop and kind != JUMP_PIPE
	if kind == JUMP_PIPE:
		_pipe_launch()
	elif pace > _cf(0x10C) and not PIPE_TYPES.has(_surface):
		# the long jump: one of two motions of 48 frames, half of them up and half down
		_air_motion = 62
		var way := randi() % 2
		motion_goal = (60 if hop else 56) + way
		_shout(TrickView.JUMP_BACK if hop else TrickView.JUMP, way + 2 if hop else way)
		var frames: int = anim.frames_of(motion_goal)
		_set_fall(_cf(0xC0), frames >> 1, frames >> 1)
		_long_jump = true
		launch_camera = 6
		speed *= float(total) / float(maxi(frames, 1))
	elif kind == JUMP_WALL:
		_air_motion = 74
		motion_goal = (49 if hop else 48) if wall_side else (54 if hop else 53)
	elif GRIND_MOTIONS.has(motion_goal):
		_air_motion = motion_goal + (2 if hop else 1)
		motion_goal = _air_motion
	elif hop:
		_air_motion = 17
		motion_goal = 17
	else:
		if pace > 1.38889:
			_air_motion = 62
		elif pace > 0.925926:
			_air_motion = 65
		elif pace > 0.0:
			_air_motion = 68
		else:
			_air_motion = 71
		motion_goal = _air_motion
	move = Practice.RAMP_JUMP if kind == JUMP_PIPE else (Practice.RAIL_TRICK if _long_jump else Practice.RAIL_JUMP) if kind == JUMP_RAIL and not _off_climb \
			else Practice.TWIST if hop else Practice.FAR_JUMP if pace > 1.85185 else Practice.JUMP
	if hop and not _long_jump and kind != JUMP_PIPE:
		_shout(TrickView.HOP, 0)
	# FUN_004E6BD0: a third more speed up to the limit of the block, and a push to its smallest when the stick is held
	if kind != JUMP_PIPE:
		speed = clampf(_cf(0xC8) * speed, -_cf(0xD0) * TICK, _cf(0xD0) * TICK)
		if speed < _cf(0xE8) * TICK and _stick_mag > 0.2:
			speed = minf(speed + _cf(0xE8) * TICK, _cf(0xE8) * TICK)
	# FUN_004E6CC0: the take-off turn, FUN_004E6D50 off a rail, FUN_004E6DE0 off a wall
	if kind == JUMP_NORMAL:
		_take_off_turn(0x44, 0x48, 0x4C)
	elif kind == JUMP_RAIL:
		_take_off_turn(0x50, 0x54, 0x58)
	elif kind == JUMP_WALL:
		_shove = Vector3(-3.0 if wall_side else 3.0, 0.0, 0.0)
		_wall_jump_turn()
	_make_ready()
	if goals:
		goals.jump(global_position, _long_jump)
	_noise(9)
	if trace:
		print("trace jump at ", global_position, " kind ", kind, " speed ", snappedf(speed / TICK, 0.001), " heading ", snappedf(rad_to_deg(heading), 1.0), " launch ", _launch, " motion ", motion_goal)


func _take_off_turn(limit: int, widest: int, part: int) -> void:
	var off := int(float(wrap_bams(angle_bams(heading) - stick_target)) * _sf(part))
	if _stick_mag > 0.5 and absi(off) < _si(widest):
		_set_heading_bams(angle_bams(heading) - clampi(off, -_si(limit), _si(limit)))


func _wall_jump_turn() -> void:
	# FUN_004E6DE0 and the anchor of FUN_004E7B50 (0x80): the heading turns up to 45 degrees towards the stick, but only away
	# from the wall that was ridden, and the wall is remembered so that it cannot be ridden again from this side
	_anchor_set = true
	_anchor_pos = global_position
	_anchor_normal = _ride_normal
	if _stick_mag <= 0.5:
		return
	var off := int(float(wrap_bams(angle_bams(heading) - stick_target)) * _sf(0x64))
	if not wall_side:
		if off >= 1:
			off = 0
	elif off < 0:
		off = 0
	if absi(off) < _si(0x60):
		var limit := _si(0x5C)
		if off > limit:
			_set_heading_bams(angle_bams(heading) - limit)
		elif off < -limit:
			_set_heading_bams(angle_bams(heading) + limit)
		else:
			_set_heading_bams(angle_bams(heading) - off)


func _pipe_launch() -> void:
	# FUN_004E7B50 (0x4808): off a curved ramp the skater leaves along the surface: the vertical speed is that of the
	# surface (at least 2.5 a tick), the horizontal speed what of it runs along the ramp, and the flight lasts the 48 frames of its motion;
	# it turns up to face the ramp and the camera looks from the ramp's side
	var along := tilt * Vector3(sin(heading), 0.0, cos(heading)) * (speed / TICK)
	vy = maxf(along.y, _cf(0xFC))
	cry(randi() % 2)
	var trick := randi() % 2
	_air_motion = 58 + trick
	motion_goal = _air_motion
	_shout(TrickView.JUMP, trick + 2)
	var frames: int = anim.frames_of(_air_motion)
	var half := maxi(frames >> 1, 1)
	_rise = vy / float(half)
	_fall = _rise
	var level := Vector3(along.x, 0.0, along.z)
	level -= normal * level.dot(normal)
	speed = Vector2(level.x, level.z).length() * TICK
	_special_air = true
	_long_jump = true
	launch_camera = 5
	_launch = 0
	var across := Vector3(normal.x, 0.0, normal.z)
	var velocity_heading := way_of(along.x, along.z)
	if across.length() > 0.001:
		var side := way_of(across.x, across.z) + PI * 0.5
		var other := side + PI
		var chosen := side if absf(angle_difference(velocity_heading, side)) < PI * 0.5 else other
		cam_angle = angle_bams(chosen)
	var uphill := angle_bams(_downhill + PI)
	var error := wrap_bams(angle_bams(heading) - uphill)
	_air_turn_target = uphill - error / 2
	_air_turn_step = int(float(absi(error * 2)) / float(maxi(frames, 1)))


func _end_pipe() -> void:
	# FUN_004E75C0 and its kin: a wall ends the flight along the edge of a ramp, and the skater drops
	if not _special_air:
		return
	_special_air = false
	speed = 0.0
	tilt = Basis.IDENTITY
	_tilt_pitch = 0
	_tilt_roll = 0


func ledge_fall(at: Vector3) -> void:
	# FUN_004EDA60 and FUN_004E7B50 (0x402): the ground ends under the skater. It falls from rest, the slope it left
	# carrying on as it does from a ramp
	mode = MODE_AIR
	peak = at.y
	_air_start_y = at.y
	_off_climb = false
	_long_jump = false
	_special_air = false
	_hopped = false
	_jump_held = false
	launch_camera = 0
	_phase = 1
	_phase_ticks = 18
	var total := _ci(0xC4)
	_set_fall(_cf(0xC0), 0, int(float(total) * (1.0 - _cf(0xDC))))
	vy = 0.0
	_launch_from(slope)
	_make_ready()
	_air_motion = 74
	motion_goal = 74
	_skid_latch = false
	_braking = false


func _drop_off(rail: bool, hit: bool) -> void:
	# FUN_004E7B50: 0x704 off a rail, 0x482 off a wall and 0x484 when something hits the skater there: a push to the side, and a rail keeps the speed
	if rail:
		slope = 0
		_rail_free = false
	ledge_fall(global_position)
	_shove = Vector3((5.0 if _rail_side else -5.0) if rail else (-3.0 if wall_side else 3.0), 0.0, 0.0)
	if rail:
		speed = 0.0
	if hit:
		_phase = 2
		_phase_ticks = 0
		_skid_latch = true
	motion_goal = 92 if hit else 47 if wall_side else 52


func _air_tick() -> void:
	# FUN_004E6770
	if _jump_held:
		_jump_held = pad.jump_down()
	if _air_move() and mode == MODE_AIR:
		if pit.is_empty():
			_struck()
			_air_logic()
		else:
			_sink()


func _sink() -> void:
	# FUN_004DB990
	mode = MODE_PIT
	_crash_air = false
	_pit_ticks = PIT_TICKS
	motion_goal = 90
	_skid_latch = false
	launch_camera = 0
	_lose(0x44, false)


func _pit_tick() -> void:
	# FUN_004DB860 and FUN_004DB840: down until the picture is black, then back where the pit puts the skater, who gets up
	if _pit_ticks < 0:
		if _clip_done() and anim.motion == 91:
			mode = MODE_GROUND
			motion_goal = MOTION_IDLE
			_idle_count = 0
		return
	_pit_ticks -= 1
	global_position += Vector3(pit["drift"][0], pit["drift"][1], pit["drift"][2])
	if _pit_ticks < 0 and ending == 0:
		sank.emit(pit)
		pit = {}
		mode = MODE_PIT
		_pit_ticks = -1
		motion_goal = 91


func _air_logic() -> void:
	# FUN_004E6E90: the vertical speed by the phase the fall is in, then the control of the skater in the air
	match _phase:
		0:
			_phase_ticks += 1
			if not _jump_held and not _long_jump and _phase_ticks >= _ci(0xE0):
				vy = 0.0
			else:
				vy -= _rise
			if vy <= 0.0:
				_phase = 2
				if not _long_jump:
					_air_motion = _falling_variant(_air_motion)
					motion_goal = _air_motion
		1, 3:
			vy -= _fall
			if _phase_ticks > 0:
				_phase_ticks -= 1
				if _phase_ticks == 0:
					_launch = 0
			if peak - global_position.y > 56.0:
				_phase_ticks = 18
				_phase = 4
				_air_motion = 76
				motion_goal = 76
		2:
			_launch = 0
			if _jump_held or _long_jump:
				vy -= _fall
			else:
				vy -= _cf(0xD8) * _fall
			if (peak - global_position.y > 17.0 and not _special_air) \
					or (_special_air and global_position.y < _air_start_y):
				_phase = 3
				_phase_ticks = 0
				_air_motion = 74
				motion_goal = 74
				var total := _ci(0xC4)
				_set_fall(_cf(0xC0), int(float(total) * _cf(0xDC)), int(float(total) * (1.0 - _cf(0xDC))))
				vy = -vy
		4:
			vy -= _fall
			if _phase_ticks > 0:
				_phase_ticks -= 1
	# the stick turns the skater a degree a tick towards where it points and keeps it from stalling; pulled the
	# other way it slows it. After a curved ramp the heading goes to the way the jump set it instead
	if _special_air:
		_set_heading_bams(rotate_bams(angle_bams(heading), _air_turn_target, _air_turn_step))
	elif _stick_mag > 0.5:
		var off := wrap_bams(angle_bams(heading) - stick_target)
		if absi(off) < _ci(0x118):
			if speed < _cf(0xE8) * TICK:
				speed = minf(speed + _cf(0xE8) * TICK, _cf(0xE8) * TICK)
			if off < -_ci(0x110):
				_set_heading_bams(angle_bams(heading) + _ci(0x114))
			if off > _ci(0x110):
				_set_heading_bams(angle_bams(heading) - _ci(0x114))
		else:
			speed = maxf(speed - _cf(0xEC) * TICK, 0.0)
	vy = maxf(vy, -_cf(0xE4))
	peak = maxf(peak, global_position.y)


func _falling_variant(motion: int) -> int:
	# the take-off motion gives way to the one with the figure falling: the next number
	return motion + 1 if motion in [17, 24, 28, 32, 36, 40, 44, 49, 54, 65, 68, 71] else 63


func _air_step() -> Dictionary:
	# FUN_004D92C0 and FUN_004D6FD0: the step through the air, along the way the take-off slope pointed, and the rays from
	# the head to the feet that find the ground it comes down on
	var from := global_position
	var ahead := Vector3(sin(_step_way), 0.0, cos(_step_way))
	var pace := _step_pace
	var a := bams_rad(_launch)
	var vertical := vy * cos(a) + pace * sin(a)
	var along := pace * cos(a) - vy * sin(a)
	var to := from + _drift + ahead * along + Vector3.UP * vertical + Basis(Vector3.UP, _step_way) * _shove
	_step_rise = to.y - from.y
	_shove = Vector3.ZERO
	# the game's ray runs 7.6 above the feet. A stage without the collision data has thin roofs and canopies that carry
	# no type to be left out, so there the ray does not reach above the five the ground ray covers
	var reach := _cf(0x1B4) if probe.typed else minf(_cf(0x1B4), _cf(0x12C))
	var frame := tilt if _special_air else Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, -a)
	var up := frame * Vector3.UP * reach
	var mask := 0x85 if _rail_free else 0x81
	var hit := probe.ground(_head, to + up, mask)
	if hit.is_empty():
		hit = probe.ground(to + up, to, mask)
	_under = hit.get("collider")
	_head = to + up
	_meet(0x1B0, to, frame, [_cf(0x11C), _cf(0x11C), _cf(0x11C)], 3)
	global_position = hit["position"] if not hit.is_empty() else to
	if _special_air and hit.is_empty():
		# over the edge of a curved ramp lies a strip of its own (mask 0x10), whose middle line the skater is kept on
		var strip := probe.ground(Vector3(to.x, 10000.0, to.z), Vector3(to.x, -10000.0, to.z), 0x10) if probe.typed else {}
		if not strip.is_empty():
			var line := _rail_line(strip, Vector3(sin(_step_way), 0.0, cos(_step_way)))
			global_position = Vector3(line[0].x, to.y, line[0].z)
			cam_angle = angle_bams(way_of(line[1].x, line[1].z))
	return hit


func _air_move() -> bool:
	# false when a wall took the tick
	var from := global_position
	wall_ahead = false
	var hit := _air_step()
	var moved := Vector3(global_position.x - from.x, 0.0, global_position.z - from.z)
	if not hit.is_empty():
		if _rail_type(hit) >= 0:
			_start_grind(hit)
			return true
		_land(hit, _met, moved)
		return true
	var code := _air_walls(_met, moved)
	if code == 18:
		_start_wall_ride()
	elif code > 1:
		_air_hit(code)
		return false
	elif code == 1:
		_end_pipe()
	return true


func _landing_loss() -> void:
	var low := _cf(0xD4) * TICK
	var keep := _cf(0xCC)
	if speed > low:
		speed = maxf(speed * keep, low)
	if speed < -low:
		speed = minf(speed * keep, -low)


func _land(hit: Dictionary, met: Array, moved: Vector3) -> void:
	# FUN_004D9F00, FUN_004D5DC0 and FUN_004E6950: back on the ground. The speed loses about a third; how far the skater
	# fell from its highest point says how hard the landing is
	_floor_moves(hit)
	var stumble := _drop_drift()
	_set_ground(hit["normal"], _hit_type(hit), hit.get("corner", Vector3.INF))
	_surface = _hit_type(hit)
	ground_y = (hit["position"] as Vector3).y
	_landing_loss()
	if _surface == CAR_ROOF and global_position.y > _air_start_y + 5.0:
		move = Practice.ON_CAR
	_turn_due = 0
	var far := _phase == 4
	_let_go = false
	_hold_at = global_position
	_hold_heading = heading
	var fall := peak - (hit["position"] as Vector3).y
	if trace:
		print("trace land at ", hit["position"], " fall ", snappedf(fall, 0.1), " speed ", snappedf(speed / TICK, 0.001))
	mode = MODE_GROUND
	_rail_free = true
	_anchor_set = false
	var from_pipe := _special_air
	var drop := absf(vy)
	_special_air = false
	_long_jump = false
	launch_camera = 0
	vy = 0.0
	_launch = 0
	_braking = false
	_brake_hold = false
	_revert_latch = false
	_no_accel = false
	_burst = 0
	_burst_cool = 0
	_idle_count = 0
	if far and _phase_ticks < 1:
		_crash_down()
		return
	_wall_reaction(met, moved)
	if mode != MODE_GROUND:
		return
	# a wall touched on the way down breaks the row of tricks
	_combo_over(blocker == "")
	# FUN_004EFC20
	_noise(8 if _surface in HARD_GROUND else 6)
	if from_pipe and PIPE_TYPES.has(_surface):
		# FUN_004E6950: coming down on a curved ramp turns the vertical speed into the speed along it
		speed = drop * TICK
		motion_goal = 75
		_skid_latch = true
		return
	var motion := 0
	if far:
		motion = 75
	elif fall >= 40.0:
		motion = 64
	elif fall >= 20.0:
		motion = 67
	elif fall >= 5.0:
		motion = 70
	motion = stumble if stumble > 0 else motion
	if motion != 0:
		motion_goal = motion
		_skid_latch = true
	else:
		motion_goal = MOTION_IDLE
		_skid_latch = false


func _crash_down() -> void:
	# FUN_004DB780: from very high the skater goes down hard and slides on
	mode = MODE_CRASH
	_long_jump = false
	_special_air = false
	launch_camera = 0
	vy = 0.0
	_launch = 0
	_braking = false
	_skid_latch = false
	_brake_accel = -speed / _sf(0xD8)
	motion_goal = 77
	_crash_motion = motion_goal
	_lose(0x3C)
	_feel("heavy")
	_noise(7)
	if tricks:
		Achievements.give(Achievements.FALL)


func _shout(kind: int, slot: int, twice := false) -> void:
	# FUN_004F0FF0, FUN_004F10A0, FUN_004F1100 and FUN_004F1160: which trick it is depends on the character
	if tricks == null:
		return
	var own: Array = Assets.json("skaters")["skaters"][character]["tricks"]
	tricks.shout(kind, int(own[0 if kind <= TrickView.GRIND else 1][slot]) if kind <= TrickView.JUMP_BACK else 0, twice)
	_grind_distance = 0.0


func _combo_over(kept: bool) -> void:
	# FUN_004F0C70 with what the row of tricks brings, FUN_004F0C20 without
	if tricks:
		if kept:
			tricks.finish()
		else:
			tricks.drop()


static func _sine(a: int) -> float:
	# FUN_005B0590 for the first quarter: a table of 1024 steps with six places, and a straight line between them
	if _sines.is_empty():
		for i in 1025:
			_sines.append(roundf(sin(i * PI / 2048.0) * 1000000.0) / 1000000.0)
	var part := a & 15
	var at := _sines[a >> 4]
	return at if part == 0 else at + part * (_sines[(a >> 4) + 1] - at) * 0.0625


static func aim_bams(x: float, z: float) -> int:
	# FUN_00496420: the angle whose sine and cosine go as x and z, looked for in the table by halves, which is up to a few units off the
	# true one. FUN_00496570 takes the true one in the missions that ask for it
	if exact:
		return 0x4000 if x == 0.0 and z == 0.0 else int(atan2(x, z) / TAU * 65536.0)
	if z == 0.0:
		return 0x4000 if x >= 0.0 else -0x4000
	if x == 0.0:
		return 0 if z >= 0.0 else 0x8000
	var wanted := _single(absf(x) / _single(sqrt(_single(_single(x * x) + _single(z * z)))))
	var low := 0
	var high := 0x4000
	var middle := 0
	while high - low != 1:
		middle = ((high - low) >> 1) + low
		var found := _sine(middle)
		if wanted == found:
			break
		if _single(found) <= wanted:
			low = middle
		else:
			high = middle
	if z < 0.0:
		middle = 0x7FFF - middle
	return -middle if x < 0.0 else middle


static func way_of(x: float, z: float) -> float:
	# the heading of a way. The game counts headings from the other side, and its angles are not the same all round
	return bams_rad(wrap_bams(aim_bams(-x, -z) + 0x8000))


static func angle_bams(a: float) -> int:
	# an angle of the port in the 16 bit units of the game (0x10000 a whole turn, a byte 1/256 of one)
	return int(roundf(a / TAU * 65536.0))


static func wrap_bams(a: int) -> int:
	# FUN_00486870: the difference of two angles the game keeps in 16 bits, -32768..32767
	a &= 0xFFFF
	return a - 65536 if a > 32767 else a


static func rotate_bams(a: int, b: int, step: int) -> int:
	# FUN_00486750: turn `a` towards `b` by `step` at most, in the game's angle units
	var d := wrap_bams(b - a)
	if d > step:
		d = step
	elif d < -step:
		d = -step
	return wrap_bams(a + d)


func _set_heading_bams(angle: int) -> void:
	heading = wrapf(float(angle) / 65536.0 * TAU, -PI, PI)


func _move_tick(grounded: bool) -> void:
	# FUN_004EDFF0, the ground movement of the player code, one tick. `grounded` gates the boost burst only: the
	# air state runs the same movement (FUN_004EED80)
	var mag := _stick_mag
	var boosting := pad.boost_held() and grounded         # +0x108, sampled by the object tick
	var jumping := wall_ahead                         # +0x5B4
	_boost_press(mag)
	if mag <= STICK_FEEL:
		# the stick is let go of: coast, or brake when it was flung from a push and the skater is slow
		if not _braking:
			if _no_accel or ((not _stick_flung() or speed >= SPEED_MEDIUM) and not jumping):
				lean = move_toward(lean, 0.0, LEAN_STEP)
				_accelerate(_aim(boosting, mag), mag)
				if speed == 0.0:
					if not _trick_zone():
						_idle_count += 1
					if not _skid_latch:
						if _idle_count < 180:
							motion_goal = MOTION_IDLE
						elif _idle_count < 360:
							motion_goal = MOTION_BORED[0]
						else:
							motion_goal = MOTION_BORED[1]
				elif not _skid_latch:
					motion_goal = MOTION_COAST
			else:
				# a brake of six frames, and the clip of motion 11 ends it (+0x5BC)
				_braking = true
				_revert_latch = false
				_brake_accel = -speed / BRAKE_FRAMES
				_no_accel = jumping
				motion_goal = MOTION_BRAKE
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
				var head := angle_bams(heading)
				_set_heading_bams(rotate_bams(head, stick_target, int(factor * TURN_BASE)))
				if not _revert_check():
					_revert_latch = false
				_accelerate(_aim(boosting, mag), mag)
				if not _skid_latch:
					motion_goal = _skate_motion(boosting, jumping)
			_idle_count = 0
		else:
			if not _revert_check() and (not _brake_hold or _clip_done()):
				_braking = false
				_brake_hold = false
				_revert_latch = true
				_skid_latch = false
				if (motion_goal == MOTION_FALL_MEDIUM or motion_goal == MOTION_FALL_FAST) and _skid_hop():
					# the stick was thrown right to the side: the hop of motion 15 takes the motion over
					motion_goal = MOTION_SKID_HOP
					_turn_due = 3
					move = Practice.TURN
					if goals:
						goals.done(Goals.HOP, global_position)
					_skid_latch = true
				_idle_count = 0
			else:
				_brake_tick()
	if _limit > 0.0:
		speed = clampf(speed, -_limit * TICK, _limit * TICK)
	if STAIR_TYPES.has(_surface):
		# the end of FUN_004EDFF0: on stairs the speed is held to 0.926 a tick (the shared block +0x68, +0x6C)
		speed = clampf(speed, -_sf(0x6C) * TICK, _sf(0x68) * TICK)
	_turn_down(mag, boosting)
	_boost_count(grounded, mag, boosting)


func _turn_down(mag: float, boosting: bool) -> void:
	# the last part of FUN_004EDFF0: with less than half of the stick a slope turns the skater to look down it, or up it when that is nearer
	# than 45 degrees, by a fifth of its angle a tick (a ninth with the boost held); a half pipe always turns down
	if _no_accel:
		return
	var to := angle_bams(_downhill)
	var step := _ci(0x98) if speed >= _cf(0x90) * TICK else _ci(0x94)
	if _surface != 10:
		if mag >= 0.5 or _steep <= _ci(0x78):
			return
		if _steep < 0x18E3:
			step = _steep / (9 if boosting else 5)
		else:
			step = 0x5B if boosting else 0x38E
		if absi(wrap_bams(angle_bams(heading) - to)) > 0x6000:
			to += 0x8000
	_set_heading_bams(rotate_bams(angle_bams(heading), to, step))


func _skate_motion(boosting: bool, wall: bool) -> int:
	# the end of the stick-held half of FUN_004EDFF0: stairs 9 or 10 by whether the skater goes down them, the curved
	# ramps 8 above 1.85 a tick, then the boost and the plain skate
	if STAIR_TYPES.has(_surface):
		var diff := absi(wrap_bams(angle_bams(heading) - angle_bams(_downhill)))
		return 10 if diff < 0x4000 else 9
	if PIPE_TYPES.has(_surface) and speed > _cf(0x104) * TICK:
		return 8
	if boosting and not wall:
		return MOTION_BOOST
	return MOTION_SKATE


func _brake_tick() -> void:
	# the braking of both branches of the movement: the force set when it began takes the speed to zero, and a
	# clip that has arrived on its last frame ends it (the brake 11, the skids 12 to 14, 16 and 27 frames long)
	_brake()
	if _clip_done():
		_braking = false
		motion_goal = MOTION_IDLE
		_idle_count = 0


func _skid_stop() -> void:
	# FUN_004ED700: turning against the way of travel. The skid motions carry the turn round (the root of slot 1
	# is half a turn) and slow the skater by the divisor of their speed
	_braking = true
	_revert_latch = false
	_brake_hold = false
	_skid_latch = false
	if speed <= 0.0:
		motion_goal = MOTION_STOP
		_brake_accel = -speed / SKID_DIVISOR[0]
	elif speed < SPEED_TIRED:
		motion_goal = MOTION_FALL_SLOW
		_brake_accel = -speed / SKID_DIVISOR[1]
	elif speed < MAX_SPEED:
		motion_goal = MOTION_FALL_MEDIUM
		move = Practice.BRAKE
		_brake_accel = -speed / SKID_DIVISOR[2]
	else:
		motion_goal = MOTION_FALL_FAST
		move = Practice.BRAKE
		_brake_accel = -speed / (SKID_DIVISOR[3] if speed >= 2.77778 * TICK else SKID_DIVISOR[4])
		_noise(12)


func _lean_step() -> void:
	# FUN_004EDFF0 -> FUN_004CC5E0: the lean aims at how far the skater still has to turn to face where the stick
	# points (the world goal +0x190 against the heading), its size |error|/25486, and the deadband of 910 decays it
	var goal := wrap_bams(stick_target - angle_bams(heading))
	if goal > LEAN_DEAD:
		lean = minf(lean + LEAN_STEP, minf(float(goal) / LEAN_FULL, 1.0))
	elif goal < -LEAN_DEAD:
		lean = maxf(lean - LEAN_STEP, -minf(float(-goal) / LEAN_FULL, 1.0))
	else:
		lean = move_toward(lean, 0.0, LEAN_STEP)


## The motion of the arms for a small spot, by where it is from the skater (FUN_004CD5B0).
func spray_motion(at: Vector3) -> int:
	sprays_at = at
	var to := (tilt * Basis(Vector3.UP, heading)).inverse() * (at - global_position)
	var side := angle_bams(atan2(-to.x, to.z))
	var beside := absi(side) > 0x4000 and Vector2(to.x, to.z).length() > 5.0
	if to.y < 5.0 or to.y > 20.0:
		return (0xA4 if side > 0 else 0xA3) if beside else (0xA1 if to.y < 5.0 else 0xA2)
	if absi(side) <= 0x2AAA:
		return 0xA0
	return (0xA6 if side < 0x5556 else 0xA4) if side > 0 else (0xA5 if side > -0x5556 else 0xA3)


func _revert_check() -> bool:
	# FUN_004CCA60: the stick pulled more than 140 degrees (25486 of a turn) away from the way of travel
	return _stick_mag > REVERT_MIN and absi(wrap_bams(angle_bams(heading) - stick_target)) > int(LEAN_FULL)


func _stick_flung() -> bool:
	# FUN_004CCB10: the stick was let go of this tick, having been pushed more than half way a tick ago
	return _stick_mag <= FLUNG_MIN and (_mag_hist[0] > 0.5 or _mag_hist[1] > 0.5)


func _skid_hop() -> bool:
	# FUN_004CC7E0: the stick was thrown more than 140 degrees to the side and is within 60 degrees (0x2AAA) of
	# the way of travel again. The eight samples of the history say whether it came back to rest or was thrown
	var head := angle_bams(heading)
	if _stick_mag <= 0.5 or absi(wrap_bams(head - stick_target)) >= 0x2AAA:
		return false
	var run := 0
	for i in HISTORY:
		if _mag_hist[i] <= 0.5 or absi(wrap_bams(head - _angle_hist[i])) >= 0x2AAA:
			break
		run += 1
	if run >= 2:
		return false
	for i in HISTORY:
		if _mag_hist[i] <= 0.5 or absi(wrap_bams(head - _angle_hist[i])) <= int(LEAN_FULL):
			continue
		for j in range(i + 1, HISTORY):
			if _mag_hist[j] > 0.5 and absi(wrap_bams(head - _angle_hist[j])) < 0x2AAA:
				return true
	return false


func _turn_factor(boosting: bool) -> float:
	# FUN_004EDFF0: the part of the widest turn step a tick, which falls to its flat part as the speed rises. A half pipe (type 10)
	# has a pair of its own
	var part := 1.0 - clampf(absf(speed) / SPEED_CAP, 0.0, 1.0)
	var pair := (0xB0 if boosting else 0xB8) if _surface == 10 else (0xA0 if boosting else 0xA8)
	return part * _cf(pair + 4) + _cf(pair)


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
	var base := (_cf(0x4C) if boosting else _cf(0x48)) * (2.0 if _behind and mode == MODE_GROUND else 1.0)
	if holders > 0:
		base = _cf(0x5C) if boosting else _cf(0x58)
	elif _tired > 0:
		base = _cf(0x54) if boosting else _cf(0x50)
	var aim := base * TICK * push
	var climb := slope
	var pipe := PIPE_TYPES.has(_surface)
	if climb > _ci(0x78):
		if pipe:
			# the curved ramps ask less: up to 0.463 at a quarter turn
			aim -= float(climb - _ci(0x78)) * _cf(0x7C) * TICK / float(0x4000 - _ci(0x78))
		elif climb > _ci(0x70):
			return -_cf(0x74) * TICK
		else:
			aim -= float(climb - _ci(0x78)) * _cf(0x74) * TICK / float(_ci(0x70) - _ci(0x78))
	elif climb < -_ci(0x88):
		var down := absi(climb)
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
	var gap := (aim - speed) * ACCEL_GAP
	if gap < 0.0:
		_anim_rate = 1.0
		if push == 0.0 and pad.boost_held():
			gap *= _cf(0x6C)
	else:
		_anim_rate = (aim - speed) / ACCEL_RATE + 1.0
	if _burst > 0 and gap > 0.0:
		gap *= BURST_ACCEL
	if _no_accel:
		gap = 0.0
	speed += gap
	if aim == 0.0 and absf(speed) < SPEED_STOP:
		speed = 0.0
	speed = clampf(speed, -SPEED_CAP, SPEED_CAP)


func _boost_press(mag: float) -> void:
	# FUN_004EEA60: a push on the boost button with the stick all the way over starts a burst, unless the last
	# one is still cooling down. On stairs there is none
	if pad.boost_pressed() and mag > STICK_FULL and not anim.mirror and _burst_cool == 0 and not STAIR_TYPES.has(_surface):
		_burst = BURST_FRAMES
		_burst_cool = BURST_FRAMES
		move = Practice.DASH


func _boost_count(grounded: bool, mag: float, boosting: bool) -> void:
	# FUN_004ED060: the burst runs while the boost is held with the stick over and the skater on the ground,
	# touching no wall and not on stairs, and the cooldown comes down every tick
	if _burst > 0:
		if grounded and boosting and mag > STICK_FULL and _limit <= 0.0 and not STAIR_TYPES.has(_surface):
			_burst -= 1
		else:
			_burst = 0
	if _burst_cool > 0:
		_burst_cool -= 1


func _trick_zone() -> bool:
	# FUN_004CD3F0: somebody hangs on to the skater
	return holders > 0


func long_jump() -> bool:
	return _long_jump


func _pinned() -> void:
	# FUN_004DD7E0: three of them bring the skater down
	speed *= 0.5
	mode = MODE_SHAKE
	_shake = 0
	_struggle = _cf(0x10)
	_brake_accel = -speed / _sf(0xD4)
	_braking = false
	motion_goal = 98
	_skid_latch = true
	safe = _si(0x0)


func _shake_tick(press: bool) -> void:
	# FUN_004DD730, FUN_004DD4F0 and FUN_004DC620: down, then struggling free, sooner with the jump button, and up again
	_ground_move(true)
	if mode != MODE_SHAKE:
		return
	if _shake == 0:
		speed = maxf(speed + _brake_accel, 0.0)
		if _clip_done():
			_shake = 1
			safe = _si(0x0)
	elif _shake == 1:
		if _stick_mag <= 0.5:
			speed = 0.0
			motion_goal = 99
		else:
			speed = 0.462963 * TICK
			_lean_step()
			_set_heading_bams(rotate_bams(angle_bams(heading), stick_target, int(_turn_factor(false) * TURN_BASE)))
			motion_goal = 100
		_struggle -= _cf(0x18) if press else _cf(0x14)
		if _struggle <= 0.0:
			_shake = 2
			motion_goal = 101
	elif _struck():
		return
	elif _clip_done() and anim.motion == 101:
		mode = MODE_GROUND
		motion_goal = MOTION_IDLE
		_skid_latch = false
		_idle_count = 0


## Whether something that has touched the skater since the last tick counts (FUN_004D6280).
func feels() -> bool:
	return safe <= 0 and ending == 0 and (shot or gassed or shocked or not struck.is_empty() and (int(struck.get("code", 0)) != 10 or _bumped <= 0))


## Another skater has run into one that plays a recording (FUN_004DC240, FUN_004DC2F0): a motion is laid over the others, by the part.
func pushed(part: int) -> void:
	if safe > 0 or ending != 0 or waiting or not mode in [MODE_GROUND, MODE_AIR]:
		return
	safe = _si(0x0)
	var motion := (92 if _flies() else 95) + part - 1
	anim.overlay(int(anim.definition(motion)["anim"]), anim.frames_of(motion))


func _struck() -> bool:
	# FUN_004D6280 and the table of the state it finds the skater in: whether that is the end of the tick
	var got := struck
	var gas := gassed
	var hit := shot
	var shock := shocked
	struck = {}
	gassed = false
	shot = false
	shocked = false
	if hit and got.is_empty() and safe <= 0 and ending == 0 and mode in [MODE_GROUND, MODE_AIR, MODE_CRASH]:
		felt.emit("star")
		heading = way_of(shot_from.x - global_position.x, shot_from.z - global_position.z)
		return _thrown(0, 1)
	if got.is_empty() and shock and safe <= 0 and ending == 0 and mode in [MODE_GROUND, MODE_AIR, MODE_CRASH]:
		# FUN_004DD390: so does the current, with a shaking of its own
		_lose(0x30, false)
		cry(12)
		felt.emit("shock")
		_tired = 90
		anim.overlay(OVER_SHOCK, 90)
		return false
	if got.is_empty() and gas and safe <= 0 and ending == 0 and mode in [MODE_GROUND, MODE_AIR, MODE_CRASH]:
		# FUN_004DD230: the gas costs health and tires the skater
		_lose(0x2C, false)
		felt.emit("gas")
		_tired = 90
		anim.overlay(OVER_GAS, 90)
		return false
	if got.is_empty() or safe > 0 or ending != 0 or not mode in [MODE_GROUND, MODE_AIR, MODE_CRASH] and not (mode == MODE_SHAKE and _shake == 2):
		return false
	# FUN_004D4FD0: from which side it came, 0 the front, 6 the back, 3 and 9 running into something that goes the same way or the other
	var moved: Vector3 = got["moved"]
	var against := (Vector3(got["own"]) - Vector3(got["was"])).dot(moved) < 0.0
	var along := Vector3(sin(heading), 0.0, cos(heading)).dot(moved)
	var way := (3 if along >= 0.0 else 9) if against else (6 if along > 0.0 else 0)
	var towards := Vector3(got["was"]) - Vector3(got["own_was"])
	var facing := way_of(towards.x, towards.z) if way in [0, 3] else way_of(-towards.x, -towards.z)
	if int(got.get("code", 0)) != 10 or _bumped <= 0:
		_feel({5: "heavy", 7: "blast", 9: "heavy"}.get(int(got.get("code", 0)), "star"))
	if int(got.get("code", 0)) == 5:
		heading = facing
		return _thrown(way, int(got["part"]))
	if int(got.get("code", 0)) in [7, 9]:
		# FUN_004DCDC0 and FUN_004DCC00 with the tables 0x900944 and 0x9008E4: a blast or a heavy blow throws him back or on, never aside
		heading = facing
		return _thrown(0 if way in [0, 3] else 6, int(got["part"]), 0x38 if int(got["code"]) == 7 else 0x34)
	if int(got.get("code", 0)) == 10:
		# FUN_004DC3A0 and FUN_004DC4A0: running into somebody costs nothing, and does not count again for a while
		if _bumped > 0:
			return false
		_bumped = _si(0x0)
	else:
		_lose(0x24 if holders > 0 and _flies() else 0x20)
	_noise(4)
	heading = facing
	_hit_motion(int(got["part"]) - 1, way, absf(speed) > 1.38889 * TICK, float(got["pace"]) > 0.462963, int(got.get("code", 0)) == 10)
	return mode == MODE_CRASH and not _crash_air


## A wave on the rail stops the skater and puts them on its other side (FUN_0050B370).
func swept() -> void:
	speed = 0.0
	_rail_side = not _rail_side


func can_be_shot() -> bool:
	# FUN_0050A000 and FUN_004F9640: nobody hits a skater on a rail or a wall, in a long jump, off a ramp or in a burst
	return ending == 0 and (mode == MODE_GROUND and _burst <= 0 or mode == MODE_AIR and not (_long_jump or _special_air) or mode == MODE_CRASH)


func _thrown(way: int, part: int, cost := 0x28) -> bool:
	# FUN_004DCA60 and FUN_004DCB30 with the tables 0x900884 and 0x9008B4: a bullet or a car throws the skater up, back or on, and from
	# the side it brings him down
	_end_pipe()
	_lose(cost)
	_noise(3 if cost == 0x28 else 4)
	if way in [3, 9] and not _flies():
		_brake_accel = (speed if way == 3 else -speed) / _sf(0xD4)
		speed = -speed if way == 3 else speed
		mode = MODE_CRASH
		_braking = false
		_skid_latch = false
		motion_goal = (83 if part == 1 else 79) if way == 3 else (82 if part == 1 else 80)
		_crash_motion = motion_goal
		return true
	if way in [3, 9]:
		speed *= 0.3
		vy = 0.0
		_fall = _cf(0xC0) / _jump_frames(_ci(0xF8) >> 1)
	else:
		speed = (-1.85185 if way == 0 else 1.85185) * TICK
		_set_fall(_cf(0xF4), _ci(0xF8) >> 1, _ci(0xF8) >> 1)
	_phase = 0
	_phase_ticks = 0
	_launch = 0
	tilt = Basis.IDENTITY
	mode = MODE_CRASH
	_crash_air = true
	_braking = false
	_skid_latch = false
	launch_camera = 0
	motion_goal = {0: 84, 3: 83, 6: 87, 9: 87}[way]
	return true


func _struck_off() -> bool:
	# the tables 0x901688 of a rail and 0x908690 of a wall: any hit takes the skater off, and costs nothing
	var got := struck
	var felt := shot or gassed or shocked or not got.is_empty()
	struck = {}
	shot = false
	shocked = false
	gassed = false
	return felt and safe <= 0 and ending == 0


func _flies() -> bool:
	return mode == MODE_AIR or _crash_air


func _hit_motion(part: int, way: int, fast: bool, hard: bool, light := false) -> void:
	# the tables 0x9009A4 to 0x900A34 on the ground, 0x900B24 to 0x900BB4 in the air
	if (fast and not hard and way > 0) or (not fast and not hard and way > 3):
		return
	if _flies():
		if way == 9 or way == 6 and part == 0:
			return
		motion_goal = 92 + part
		_skid_latch = true
		if part == 0:
			speed = 0.0
			vy = 0.0
			_phase = 2
			_phase_ticks = 0
	elif part == 0 and way <= 3:
		# FUN_004DB1A0 and FUN_004DB0E0
		_brake_accel = speed / _sf(0xD8)
		speed = -speed
		mode = MODE_CRASH
		_braking = false
		_skid_latch = false
		motion_goal = 83 if hard and way == 0 and not light else 79
		_crash_motion = motion_goal
		if motion_goal == 83:
			_lose(0x40)
			_feel("heavy")
	elif part == 0 or way < 9:
		speed *= 0.5
		motion_goal = 95 if part == 0 else 96
		_skid_latch = true


func _held_tick() -> void:
	# FUN_004CE390: whoever is held loses health every so often, and is safe for a time after every loss
	_tired = maxi(_tired - 1, 0)
	_bumped = maxi(_bumped - 1, 0)
	if safe > 0:
		safe -= 1
		if safe == 0 and holders > 0:
			_drain = _si(0x4)
	elif holders > 0 and _drain > 0:
		_drain -= 1
		if _drain == 0:
			_lose(0x24)
	mended = maxi(mended - 1, 0)
	wobble = maxf(wobble - 1.0, 0.0)
	_clock += 1
	if pulse:
		pulse.show(safe, mended, _clock)


func _feel(what: String) -> void:
	# FUN_004E23A0: a heavy blow also makes the camera nod
	wobble = WOBBLE if what in ["heavy", "blast"] else wobble
	felt.emit(what)


## The name of the trick on the rail (+0x3DC, +0x3E0).
func grind_name() -> int:
	return int(Assets.json("skaters")["skaters"][character]["tricks"][0][_grind_variant])


func bursts() -> bool:
	return _burst > 0


## The way the skater goes on the ground under the feet (+0x168 to +0x170).
func ground_basis() -> Basis:
	return Basis(Vector3.RIGHT, bams_rad(_tilt_pitch)) * Basis(Vector3.BACK, bams_rad(_tilt_roll)) * Basis(Vector3.UP, heading)


## How the drawn figure is turned in the mirror of a floor (+0x678 to +0x680).
func shown_turn() -> Basis:
	return Basis(Vector3.UP, bams_rad(shown_heading)) * Basis(Vector3.RIGHT, bams_rad(_shown_pitch)) * Basis(Vector3.BACK, bams_rad(_shown_roll))


func _lose(offset: int, cries := true) -> void:
	# FUN_004DC5A0: a number of the character's block is what it costs, and the next loss of a held one waits
	safe = _si(0x0)
	_combo_over(false)
	hurt.emit(_ci(offset))
	if cries:
		# FUN_004EF6D0
		cry(3 + randi() % 2)


func _clip_done() -> bool:
	return anim.ended


func animate() -> void:
	# the figure of the motion the movement asked for (SkaterAnimator); the turn of a motion that is left goes into the
	# heading, and one that comes in turned round sends the skater the other way
	if model == null:
		return
	anim.pace = speed / TICK
	anim.lean = lean
	anim.slope = slope
	anim.off_downhill = absi(wrap_bams(angle_bams(heading) - angle_bams(_downhill)))
	anim.burst = _burst > 0
	anim.rate_factor = _anim_rate
	anim.trick = _trick_zone()
	anim.weak = low
	if debug_clip >= 0:
		anim.play_slot(debug_clip)
	else:
		anim.play(debug_motion if debug_motion >= 0 else motion_goal, mode != MODE_END or ending < 0)
		if anim.turned != 0.0 and not _put_down:
			heading = wrapf(heading + anim.turned, -PI, PI)
			shown_heading = angle_bams(heading)
		if anim.reversed:
			speed = -speed
			_brake_accel = -_brake_accel
	_put_down = false
	anim.tick()
	if anim.face:
		anim.face.tick(Face.SPEAKS if ending > 0 else Face.EVERYDAY if ending == 0 and safe < 1 and not low else Face.HURT)
	_move_sounds()
	if _skid_latch and anim.ended:
		_skid_latch = false


func _keep_inside() -> void:
	# a last resort: stay within the extent of the stage's geometry
	var lo := bounds.position - Vector3(BOUNDS_MARGIN, 0.0, BOUNDS_MARGIN)
	var hi := bounds.end + Vector3(BOUNDS_MARGIN, 0.0, BOUNDS_MARGIN)
	var p := global_position
	var clamped := Vector3(clampf(p.x, lo.x, hi.x), p.y, clampf(p.z, lo.z, hi.z))
	if clamped != p:
		global_position = clamped
		speed *= 0.5
