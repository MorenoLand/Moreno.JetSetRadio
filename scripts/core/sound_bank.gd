class_name SoundBank
extends RefCounted
# The sounds of a bank (SOSB, docs/formats.md) as streams: 16 bit, 8 bit or the 4 bit samples of the sound chip.

const BASE_RATE := 44100
const FLOOR := 0x7F
const CEILING := 0x6000
const SOFTER := -3.0                   # decibels a step of the level

static var _steps := PackedInt32Array()       # what a nibble adds and the step after it, for every step that can come up
static var _after := PackedInt32Array()


## A sound of a bank by its number, null when it is not there.
static func sound(bank: PackedByteArray, number: int) -> AudioStreamWAV:
	if bank.slice(0, 4).get_string_from_ascii() != "SOSB" or number < 0 or number >= bank.decode_u32(12):
		return null
	var record := bank.decode_u32(16 + 4 * number)
	var flags := bank.decode_u16(record + 4)
	var from := (flags & 7) << 16 | bank.decode_u16(record + 6)
	var count := bank.decode_u16(record + 0x34)
	var gain := pow(10.0, SOFTER * (15 - (bank[record + 0x17] & 0xF)) / 20.0)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = maxi(_rate(bank.decode_u16(record + 0x10)), 1000)
	match flags >> 7 & 3:
		0:
			stream.data = _scaled(bank.slice(from, from + 2 * count), gain)
		1:
			stream.data = _wide(bank.slice(from, from + count), gain)
		2:
			stream.data = _unpacked(bank.slice(from, from + (count + 1) / 2), count, gain)
	return stream


static func _rate(pitch: int) -> int:
	var octave := pitch >> 11 & 0xF
	var value := (pitch & 0x3FF | 0x400) * BASE_RATE
	return (value >> 16 - octave if octave & 8 else value << octave) >> 10


static func _scaled(data: PackedByteArray, gain: float) -> PackedByteArray:
	if gain != 1.0:
		for at in range(0, data.size() - 1, 2):
			data.encode_s16(at, int(data.decode_s16(at) * gain))
	return data


static func _wide(data: PackedByteArray, gain: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(2 * data.size())
	for i in data.size():
		out.encode_s16(2 * i, int((data.decode_s8(i) << 8) * gain))
	return out


static func _unpacked(data: PackedByteArray, count: int, gain: float) -> PackedByteArray:
	if _steps.is_empty():
		_tables()
	var out := PackedByteArray()
	out.resize(2 * count)
	var value := 0
	var step := FLOOR
	for i in count:
		var row := step << 4 | (data[i >> 1] >> 4 if i & 1 else data[i >> 1] & 0xF)
		value = clampi(value + _steps[row], -0x8000, 0x7FFF)
		step = _after[row]
		out.encode_s16(2 * i, int(value * gain))
	return out


static func _tables() -> void:
	const GROWS := [230, 230, 230, 230, 307, 409, 512, 614]
	_steps.resize(CEILING + 1 << 4)
	_after.resize(CEILING + 1 << 4)
	for step in range(FLOOR, CEILING + 1):
		for nibble in 16:
			var part := (2 * (nibble & 7) + 1) * step / 8
			_steps[step << 4 | nibble] = -part if nibble & 8 else part
			_after[step << 4 | nibble] = clampi(GROWS[nibble & 7] * step >> 8, FLOOR, CEILING)
