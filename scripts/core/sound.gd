class_name Sound
extends Node
# Music and effects. One music voice, a few effect voices; streams are read from the archives of the game (archives.gd) as they are asked for;
# a thread decodes the banks.
#
# The music is started by the numbers of the game; which one a screen or a stage starts is read from its code.

const MUSIC := "audio/music/"
const EFFECTS := "audio/sounds/"
const BANKS := "E_SND_SE.AFS"
const VOICES := 6
const SHARED := "sounds/e_se_seq_e_se%03d.ogg"
const SHARED_GO_ON := [0, 1, 2, 3, 4, 5, 6, 12, 13, 14, 15, 18]     # those of the shared ones that go on until they are ended (0x81C638)
const OWN := 33                        # and the second bank of the skater who plays
const STAGE := 34                      # the bank of the stage, which has the voices of its people,
const STAGE_SEQ := 35                  # and the sounds of its sequences
const VOICE := 64                      # the voices of the skaters, by their characters from here on
const STREAM := 36                     # and the long ones that are streamed (kind 0x12)
# all stages share one list of sequences (FUN_00547FC0): the names by their numbers, those that go on, and the one the second stage does without
const SEQUENCES := ["shibuya_seq_s_shi", "shibuya_seq_s_shi", "shibuya_seq_s_shi", "shibuya_seq_s_shi", "shibuya_seq_s_shi", "shibuya_seq_s_shi", "kogane_seq_s_kog", "shibuya_seq_s_shi",
	"shibuya_seq_s_shi", "shibuya_seq_s_shi", "kogane_seq_s_kog", "kogane_seq_s_kog", "benten_seq_s_ben", "last_seq_s_las", "last_seq_s_las", "last_seq_s_las", "last_seq_s_las"]
const SEQUENCES_GO_ON := [3, 6, 12, 13]
const NOT_IN_SECOND := 1
const COMMON := 32                     # asked for as a kind of enemy: the bank every stage has
# how far a sound is heard, the parts of that at which it is quiet and still loud, and the levels between (0x81A798, FUN_00596C80)
const HEARD := 1000.0
const QUIET_FROM := 0.5
const LOUD_TO := 0.05
const FULL := 127.0
const LOW := -60.0
const STREAM_QUIET := 28.0             # what a streamed one loses at the most, in decibels
const QUIET := 0.125

# the effects of the system bank by the numbers the menus start them with (FUN_00418200, first argument 1)
const MOVE := "sys_se_e_s000.ogg"
const CONFIRM := "sys_se_e_s001.ogg"
const BACK := "sys_se_e_s003.ogg"
# the effects of tagging, from the same bank: a step done (by its place in the chain), a gesture missed, no can left, the last step
# of a spot, a small spot
const TAG_STEPS := ["sys_se_e_s004.ogg", "sys_se_e_s005.ogg", "sys_se_e_s006.ogg", "sys_se_e_s007.ogg", "sys_se_e_s008.ogg", "sys_se_e_s009.ogg"]
const TAG_MISSED := "sys_se_e_s010.ogg"
const TAG_EMPTY := "sys_se_e_s011.ogg"
const TAG_DONE := "sys_se_e_s012.ogg"
const TAG_SMALL := "sys_se_e_s013.ogg"

const MUSIC_BUS := "Music"
const EFFECTS_BUS := "Effects"

static var main: Sound
static var character := 0              # the one who plays
static var stage := ""

var _music: AudioStreamPlayer
var _talk: AudioStreamPlayer
var _voices: Array = []
var _next := 0
var _cache: Dictionary = {}
static var _banked: Dictionary = {}
var _playing := ""
var _playlist: Array = []
var _queue_index := 0
var _again := -1
var _number := -1
var _decoded := {}                     # the sounds of the banks by their files, filled by a thread from the start on
var _lock := Mutex.new()
var _task := -1
var _leaving := false


func _init() -> void:
	main = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for name: String in [MUSIC_BUS, EFFECTS_BUS]:
		if AudioServer.get_bus_index(name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, name)
	Settings.mix()
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	add_child(_music)
	_music.finished.connect(_on_music_finished)
	_talk = AudioStreamPlayer.new()
	add_child(_talk)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = EFFECTS_BUS
		add_child(p)
		_voices.append(p)


func _ready() -> void:
	if not Archives.member(Archives.data(BANKS), 0).is_empty():
		_task = WorkerThreadPool.add_task(_decode_all.bind(Assets.json("audio/sfx").get("sounds", [])))


func _exit_tree() -> void:
	_leaving = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _decode_all(sounds: Array) -> void:
	var member := -1
	var bank := PackedByteArray()
	for item: Dictionary in sounds:
		if _leaving:
			return
		if int(item["uses"][0][0]) != member:
			member = int(item["uses"][0][0])
			bank = Archives.member(Archives.data(BANKS), member)
		var made := SoundBank.sound(bank, int(item["uses"][0][1]))
		_lock.lock()
		_decoded[item["file"]] = made
		_lock.unlock()


func _of_file(file: String) -> AudioStream:
	_lock.lock()
	var made: AudioStream = _decoded.get(file)
	_lock.unlock()
	return made


func _stream(relative: String) -> AudioStream:
	if _cache.has(relative):
		return _cache[relative]
	var path := Assets.path(relative)
	var stream: AudioStream = null
	if path.ends_with(".wav"):
		stream = _of_file(path.get_file())
		if stream == null:
			stream = _load_wav(path) if FileAccess.file_exists(path) else null
	else:
		var bytes := Archives.sound(relative)
		stream = AudioStreamOggVorbis.load_from_buffer(bytes) if not bytes.is_empty() else AudioStreamOggVorbis.load_from_file(path) if FileAccess.file_exists(path) else null
	_cache[relative] = stream
	return stream


func _load_wav(path: String) -> AudioStreamWAV:
	# mono 16-bit files with the plain 44 byte header that tools/sosb.py writes
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 44:
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = bytes.decode_u32(24)
	stream.data = bytes.slice(44)
	return stream


func play_music(name: String, loop: bool = true) -> void:
	if _playing == name and _music.playing:
		return
	_playlist = []
	_start_music(name, loop)


func play_tune(number: int) -> void:
	# the lists of the game (tools/playlists.py): an introduction, then a round of tracks with the pieces that join them
	var lists: Variant = Assets.json("playlists")
	var entry: Dictionary = lists[number] if lists is Array and number < lists.size() else {"tracks": [], "again": -1}
	_playlist = entry["tracks"].duplicate()
	_again = int(entry["again"])
	_number = number
	_queue_index = 0
	if _playlist.is_empty():
		return
	_start_music(_playlist[0], false)


func stop_music() -> void:
	_playlist = []
	_playing = ""
	_music.stop()


func _start_music(name: String, loop: bool) -> void:
	var stream := _stream(MUSIC + name)
	if stream == null:
		_playing = ""
		_music.stop()
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = loop
	_playing = name
	_music.stream = stream
	_music.play()


func _on_music_finished() -> void:
	if _playlist.is_empty():
		return
	_queue_index = _queue_index + 1 if _queue_index + 1 < _playlist.size() else _again
	if _queue_index < 0:
		stop_music()
		return
	_start_music(_playlist[_queue_index], false)


func effect(name: String) -> void:
	if name == "":
		return
	if name.begins_with("sfx/"):
		_play_stream(_stream("audio/" + name))
		return
	_play_stream(_stream(EFFECTS + name))


## The file of a sound of a bank (tools/sosb.py), by the member of the archive the bank is and the number in it.
static func of_bank(member: int, number: int) -> String:
	var item := _banked_as(member, number)
	return "" if item.is_empty() else "sfx/" + str(item["file"])


static func _banked_as(member: int, number: int) -> Dictionary:
	if _banked.is_empty():
		for item: Dictionary in Assets.json("audio/sfx").get("sounds", []):
			for use in item["uses"]:
				_banked[Vector2i(int(use[0]), int(use[1]))] = item
	return _banked.get(Vector2i(member, number), {})


func voice(index: int) -> void:
	# the streams the game keeps in its voice slots: 0 is the "Jet Set Radio" call of the title screen
	_play_stream(_stream("audio/voices/voice_%d.ogg" % index))


func say(index: int) -> void:
	# the talk that belongs to a shot of a scene; there is one at a time, and -1 ends it
	_talk.stop()
	_talk.stream = _stream("audio/voices/dj_%03d.ogg" % index) if index >= 0 else null
	if _talk.stream:
		_talk.play()


func _play_stream(stream: AudioStream, gain := 1.0) -> AudioStreamPlayer:
	if stream == null:
		return null
	var player: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % VOICES
	player.stream = stream
	player.volume_db = linear_to_db(maxf(gain, 0.0001))
	player.play()
	return player


static func sfx(name: String) -> void:
	if main:
		main.effect(name)


## A sound of the enemies (FUN_0050AA50): below 0 one of those they share, or else the kind times 0x10000 and the number in its bank.
static func foe(id: int, gain := 1.0) -> AudioStreamPlayer:
	var file := _foe_file(id)
	return main._play_stream(main._stream("audio/" + file), gain) if main and file != "" else null


static func _foe_file(id: int) -> String:
	if id >> 16 == STAGE_SEQ:
		var number := id & 0xFFFF
		return "" if number >= SEQUENCES.size() or stage == "2" and number == NOT_IN_SECOND else "sounds/s_%s%03d.ogg" % [SEQUENCES[number], number]
	if id >> 16 == STREAM:
		return "voices/voice_%d.ogg" % (id & 0xFFFF)
	return SHARED % (id & 0xFFFF) if id < 0 else of_bank(_foe_bank(id >> 16), id & 0xFFFF)


static func _foe_bank(kind: int) -> int:
	var made: Dictionary = Assets.json("audio/sfx")
	return int(made["characters"][kind - VOICE]["voice"] if kind >= VOICE else made.get("common", -1) if kind == COMMON else made["characters"][character]["effects"] if kind == OWN else made["stages"].get(stage, -1) if kind == STAGE else made.get("enemies", {}).get(str(kind), -1))


## Whether a sound of the enemies goes on until it is ended.
static func goes_on(id: int) -> bool:
	if id >> 16 == STAGE_SEQ:
		return (id & 0xFFFF) in SEQUENCES_GO_ON
	return (id & 0xFFFF) in SHARED_GO_ON if id < 0 else _banked_as(_foe_bank(id >> 16), id & 0xFFFF).get("looping", false)


## The stream of a sound of the enemies for a player of its own, turning round where the bank says when it goes on.
static func foe_stream(id: int) -> AudioStream:
	var file := _foe_file(id)
	if main == null or file == "":
		return null
	return _on(file, {} if id < 0 else _banked_as(_foe_bank(id >> 16), id & 0xFFFF)) if goes_on(id) else main._stream("audio/" + file)


## The stream of a sound of a bank that turns round until it is ended.
static func going_on(member: int, number: int) -> AudioStream:
	var file := of_bank(member, number)
	return _on(file, _banked_as(member, number)) if main and file != "" else null


static func _on(file: String, item: Dictionary) -> AudioStream:
	var key := "%s on" % file
	if not main._cache.has(key):
		var made := main._stream("audio/" + file)
		if made:
			made = made.duplicate()
			if made is AudioStreamWAV:
				made.loop_mode = AudioStreamWAV.LOOP_FORWARD
				made.loop_begin = int(item["loop"][0])
				made.loop_end = int(item["loop"][1])
			else:
				made.loop = true
		main._cache[key] = made
	return main._cache[key]


## How loud something is so far away (FUN_00417620).
static func loudness(far: float, carries := HEARD) -> float:
	if far >= carries * (1.0 - QUIET_FROM):
		return QUIET
	var level := FULL if far <= carries * LOUD_TO else (FULL - LOW) * (carries * (1.0 - QUIET_FROM) - far) / (carries * (1.0 - QUIET_FROM - LOUD_TO)) + LOW
	return (level + 127.0) / 255.0


## The same for a streamed one, in decibels.
static func stream_level(far: float, carries := HEARD) -> float:
	return clampf((carries * (1.0 - QUIET_FROM) - far) / (carries * (1.0 - QUIET_FROM - LOUD_TO)) - 1.0, -1.0, 0.0) * STREAM_QUIET


static func call_voice(index: int) -> void:
	if main:
		main.voice(index)


static func radio(number: int) -> void:
	if main:
		main._play_stream(main._stream("audio/voices/radio_%02d.ogg" % number))


static func talk(index: int) -> void:
	if main:
		main.say(index)


static func music(name: String, loop: bool = true) -> void:
	if main:
		main.play_music(name, loop)


## A song that is not one of the soundtrack, by its file.
static func song(file: String) -> void:
	if main:
		main._playlist = []
		main._music.stream = main._stream(file)
		main._playing = file
		main._music.play()


static func tune(number: int) -> void:
	if main:
		main.play_tune(number)


static func plays() -> bool:
	return main != null and main._playing != ""


## The number of the tune that plays, -1 without one.
static func number() -> int:
	return main._number if plays() else -1


static func cut() -> void:
	# FUN_0041A610 and FUN_004174C0: what still sounds when the camera of a scene takes over is over
	for player: AudioStreamPlayer in main._voices if main else []:
		player.stop()


static func silence() -> void:
	if main:
		main.stop_music()
