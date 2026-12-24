class_name EnemyVoices
extends Node
# What the enemies are heard with. Everybody has voices of his own that go with him until they have ended,
# and what many of them make at once is heard once, where the nearest of them is.

const SHARED := -0x10000               # the sounds all kinds share are this and their number
const MOST := 100                      # the numbers of the tasks of sounds go from 0x233 to 0x296
const HISS := Sound.COMMON << 16         # of the spray cans of those who paint
const CARRIES := {HISS: 400.0, 0x90005: 500.0, 0x160004: 400.0, 0x160005: 500.0, 0x180002: INF,
	Sound.STAGE_SEQ << 16 | 14: INF, Sound.STAGE_SEQ << 16 | 15: INF, Sound.STAGE_SEQ << 16 | 16: INF}     # how far those are heard that are not heard up to 1000 (0x81AF48 ..)
const CLOSE := 200.0                   # the steps of everybody closer than this are counted together
const FAR := 100000.0
const HALF := 0x8000
const QUARTER := 0x4000

# what a kind says it with: seeing him, running at him, about to attack, sending somebody, attacking, a heavy step, going, falling
enum {SEES, RUNS, WARNS, SENDS, ATTACKS, STEPS, GOES, FALLS}
# the sounds many make, in the order of 0x90CC1C
enum {FLIERS, ROTORS, CANS, PATROLS, CHASERS, RIDERS, TRACKS, FUSES, STREAMS, CRUSHES, LASHES, CURRENTS, RAILS}
const LOOPS := [SHARED + 18, SHARED + 12, HISS, SHARED, SHARED + 1, SHARED + 2, SHARED + 13, SHARED + 15, 0x90005, 0xA0004, 0x150009, 0x160004, 0x160005]
const STEP := [SHARED + 3, SHARED + 4, SHARED + 5]
# FUN_0050AAF0: what a kind says; more than one is picked by chance, or by how many there are where BY_COUNT says so
const WORDS := {
	0: {SEES: [0, 1, 2], RUNS: [8, 9, 10], SENDS: [4], ATTACKS: [5], STEPS: STEP, FALLS: [0xD]},
	1: {SEES: [0x10000, 0x10001, 0x10002], RUNS: [8, 9, 10], SENDS: [0x10004], ATTACKS: [0x10005], STEPS: STEP, FALLS: [0x1000E]},
	2: {SEES: [SHARED + 7, SHARED + 8, SHARED + 9], ATTACKS: [SHARED + 11]},
	3: {SEES: [0x30000, 0x30001], RUNS: [0x30005, 0x30006, 0x30007], SENDS: [0x30002], ATTACKS: [0x30003], STEPS: STEP, FALLS: [0x30009]},
	4: {SEES: [0x10000, 0x10001, 0x10002], WARNS: [0x10006], SENDS: [0x10007], STEPS: STEP, FALLS: [0x1000E]},
	5: {SEES: [0x50000], RUNS: [0x50006, 0x50007, 0x50008], SENDS: [0x50001], ATTACKS: [0x50002], STEPS: STEP, FALLS: [0x50009]},
	6: {SEES: [0x60000], SENDS: [0x60001], ATTACKS: [0x60002], STEPS: [0x60007]},
	7: {SEES: [0x70000, 0x70001], WARNS: [0x70003], STEPS: STEP, FALLS: [0x7000E]},
	8: {ATTACKS: [0x80000, 0x80001], STEPS: STEP},
	9: {SEES: [0x90000], ATTACKS: [0x90001], STEPS: STEP},
	16: {SEES: [0x100000], STEPS: [SHARED + 3], GOES: [0x100002]},
	17: {GOES: [0x110007]},
	26: {SEES: [0, 1], WARNS: [6], ATTACKS: [0xB], GOES: [0xC]},
	28: {SEES: [0x70000, 0x70001], WARNS: [0x70003], ATTACKS: [0x7000D], STEPS: STEP, FALLS: [0x7000E]},
	29: {SEES: [0x30000, 0x30001], WARNS: [0x30002], ATTACKS: [0x30008]},
}
const LIKE := {21: 17, 23: 5, 24: 8, 25: 9, 27: 4}
const BY_COUNT := [RUNS, STEPS]
const BANKS := {4: 1, 23: 5, 24: 8, 25: 9, 26: 0, 27: 1, 28: 7, 29: 3}     # whose sounds a kind brings with it

var camera: Camera3D
var brought := {}                      # the kinds whose sounds are there
var _calls := {}                       # number of who -> {which of his voices: {who, id, player}}
var _free: Array[AudioStreamPlayer] = []
var _made := 0
var _fed := {}                         # number of a loop -> [how far, where]
var _loops := {}                       # number of a loop -> {id, player}
var _walking := {}
var _walk := 0
var _near := 0
var _off := 0
var _steps_far := FAR
var _steps_at := Vector3.ZERO


func _exit_tree() -> void:
	for i in _made:
		AudioServer.remove_bus(AudioServer.get_bus_index(_bus(i)))


func _bus(i: int) -> String:
	return "%s%d" % [get_instance_id(), i]


func setup(groups: Array, eye: Camera3D) -> void:
	camera = eye
	for group: Array in groups:
		for data: Dictionary in group:
			if data.has("kind"):
				brought[int(BANKS.get(int(data["kind"]), int(data["kind"])))] = true


## What a kind says when something happens to so many of them, or -1.
static func words(kind: int, what: int, count := 1) -> int:
	var said: Array = WORDS.get(LIKE.get(kind, kind), {}).get(what, [])
	if said.size() < 2:
		return said[0] if said else -1
	return said[0 if count == 1 else 2 if count > 3 else 1] if what in BY_COUNT or kind == 2 else said[randi() % said.size()]


## Somebody says something, unless he still says something with that voice.
func tell(who: Object, kind: int, what: int, count := 1, voice := 0) -> void:
	say(who, words(kind, what, count), voice)


func say(who: Object, id: int, voice := 0, again := false) -> void:
	# FUN_0050A940
	var his: Dictionary = _calls.get_or_add(who.get_instance_id(), {})
	if again:
		hush(who, voice)
	if id == -1 or his.has(voice) or id >= 0 and not brought.has(id >> 16):
		return
	var call := _begin(id)
	if not call.is_empty():
		call["who"] = weakref(who)
		his[voice] = call
		_place(call, _where(who))


func speaks(who: Object, voice := 0) -> bool:
	return _calls.get(who.get_instance_id(), {}).has(voice)


func hush(who: Object, voice := 0) -> void:
	var his: Dictionary = _calls.get(who.get_instance_id(), {})
	if his.has(voice):
		_end(his[voice])
		his.erase(voice)


## Something that goes on is at a place.
func feed(loop: int, at: Vector3) -> void:
	# FUN_0050A5A0
	var far := camera.global_position.distance_to(at)
	if far < float(_fed.get(loop, [FAR])[0]):
		_fed[loop] = [far, at]


## So many walk at a place.
func walk(at: Vector3, count: int) -> void:
	# FUN_0050A4C0
	var far := camera.global_position.distance_to(at)
	var close := far < CLOSE
	if (close or _near == 0) and far < _steps_far:
		_steps_far = far
		_steps_at = at
		_off = _off if close else count
	_near += count if close else 0


## The camera of a scene takes over: what goes on is silent until it is placed again, anything else is over.
func cut() -> void:
	# FUN_004174C0
	for his: Dictionary in _calls.values():
		for voice: int in his.keys():
			if his[voice]["goes"]:
				_still(his[voice])
			else:
				_end(his[voice])
				his.erase(voice)
	for call: Dictionary in _loops.values() + ([_walking] if not _walking.is_empty() else []):
		_still(call)


static func _still(call: Dictionary) -> void:
	call["player"].stop()
	call["begun"] = false


func tick() -> void:
	for number: int in _calls.keys():
		var his: Dictionary = _calls[number]
		for voice: int in his.keys():
			var who: Object = his[voice]["who"].get_ref()
			if who == null or not _place(his[voice], _where(who)):
				_end(his[voice])
				his.erase(voice)
		if his.is_empty():
			_calls.erase(number)
	# FUN_0050A660 and FUN_0050A7A0
	var count := _near if _near > 0 else _off
	var step := 0 if count < 2 else 2 if count > 3 else 1
	if not _walking.is_empty() and (count < 1 or step != _walk):
		_end(_walking)
		_walking = {}
	if count > 0:
		_walk = step
		_walking = _begin(STEP[step]) if _walking.is_empty() else _walking
		if not _walking.is_empty():
			_place(_walking, _steps_at)
	for loop: int in LOOPS.size():
		if not _fed.has(loop):
			if _loops.has(loop):
				_end(_loops[loop])
				_loops.erase(loop)
			continue
		if not _loops.has(loop):
			var call := _begin(LOOPS[loop])
			if call.is_empty():
				continue
			_loops[loop] = call
		_place(_loops[loop], _fed[loop][1])
	_fed.clear()
	_near = 0
	_off = 0
	_steps_far = FAR


func _where(who: Object) -> Vector3:
	return who.at if "at" in who else who.global_position


func _begin(id: int) -> Dictionary:
	var stream := Sound.foe_stream(id) if id != -1 else null
	if stream == null or _made >= MOST and _free.is_empty():
		return {}
	var player: AudioStreamPlayer = _free.pop_back() if not _free.is_empty() else null
	if player == null:
		player = AudioStreamPlayer.new()
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, _bus(_made))
		AudioServer.set_bus_send(bus, Sound.EFFECTS_BUS)
		AudioServer.add_bus_effect(bus, AudioEffectPanner.new())
		player.bus = _bus(_made)
		player.set_meta("panner", AudioServer.get_bus_effect(bus, 0))
		add_child(player)
		_made += 1
	player.stream = stream
	return {"id": id, "player": player, "goes": Sound.goes_on(id), "begun": false}


func _end(call: Dictionary) -> void:
	call["player"].stop()
	_free.append(call["player"])


## Makes a sound as loud as it is there; false when it has ended.
func _place(call: Dictionary, at: Vector3) -> bool:
	# FUN_004171F0 and FUN_00417620: beyond where it carries what goes on is silent, and anything else is over
	var player: AudioStreamPlayer = call["player"]
	var carries: float = CARRIES.get(call["id"], Sound.HEARD)
	var far := camera.global_position.distance_to(at)
	if far > carries:
		player.stop()
		call["begun"] = false
		return call["goes"]
	if call["begun"] and not player.playing and not call["goes"]:
		return false
	player.volume_db = Sound.stream_level(far, carries) if call["id"] >> 16 == Sound.STREAM else linear_to_db(Sound.loudness(far, carries) if carries < INF else 1.0)
	(player.get_meta("panner") as AudioEffectPanner).pan = side(at, camera) if carries < INF else 0.0
	if not player.playing:
		player.play()
		call["begun"] = true
	return true


## On which side something is heard, -1 left and 1 right: the angles are not wrapped, so past half a turn it is in the middle.
static func side(at: Vector3, eye: Camera3D) -> float:
	var to := at - eye.global_position
	var angle := posmod(Officer.bearing(to), 0x10000) - posmod(Officer.bearing(-eye.global_basis.z), 0x10000)
	var off := absi(angle)
	return 0.0 if off >= HALF else -signf(angle) * float(off if off <= QUARTER else HALF - off) / QUARTER
