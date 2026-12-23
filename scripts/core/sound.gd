class_name Sound
extends Node
# Music and effects. One music voice, a few effect voices; streams are read from assets/audio as they are asked for.
#
# The music is started by the numbers of the game; which one a screen or a stage starts is read from its code.

const MUSIC := "audio/music/"
const EFFECTS := "audio/sounds/"
const VOICES := 6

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

# the effects of the stage. The renders e_se000 to e_se018 turned out to be the events of the common bank (a dog, gunfire ...),
# not the skater's own sounds, so nothing is played for these until the right programs are found (see docs/screens.md).
const JUMP := "sfx/sfx_701bdd2a64.wav"   # provisional: sounds 7, 5, 1 and 6 of the character bank, picked by length
const LAND := "sfx/sfx_5ab2d630cb.wav"
const FALL := "sfx/sfx_8c573c9d2f.wav"
const BOOST := "sfx/sfx_4ed33103cf.wav"

static var main: Sound

var _music: AudioStreamPlayer
var _talk: AudioStreamPlayer
var _voices: Array = []
var _next := 0
var _cache: Dictionary = {}
var _playing := ""
var _playlist: Array = []
var _queue_index := 0
var _again := -1


func _init() -> void:
	main = self
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_music.finished.connect(_on_music_finished)
	_talk = AudioStreamPlayer.new()
	add_child(_talk)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)


func _stream(relative: String) -> AudioStream:
	if _cache.has(relative):
		return _cache[relative]
	var path := Assets.path(relative)
	var stream: AudioStream = null
	if FileAccess.file_exists(path):
		stream = _load_wav(path) if path.ends_with(".wav") else AudioStreamOggVorbis.load_from_file(path)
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
	for item in Assets.json("audio/sfx").get("sounds", []):
		for use in item["uses"]:
			if int(use[0]) == member and int(use[1]) == number:
				return "sfx/" + str(item["file"])
	return ""


func voice(index: int) -> void:
	# the streams the game keeps in its voice slots: 0 is the "Jet Set Radio" call of the title screen
	_play_stream(_stream("audio/voices/voice_%d.ogg" % index))


func say(index: int) -> void:
	# the talk that belongs to a shot of a scene; there is one at a time, and -1 ends it
	_talk.stop()
	_talk.stream = _stream("audio/voices/dj_%03d.ogg" % index) if index >= 0 else null
	if _talk.stream:
		_talk.play()


func _play_stream(stream: AudioStream) -> void:
	if stream == null:
		return
	var player: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % VOICES
	player.stream = stream
	player.play()


static func sfx(name: String) -> void:
	if main:
		main.effect(name)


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


static func tune(number: int) -> void:
	if main:
		main.play_tune(number)


static func silence() -> void:
	if main:
		main.stop_music()
