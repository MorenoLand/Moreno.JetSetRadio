class_name Pvr
extends RefCounted
# The pictures of the archives (GBIX and PVRT blocks, docs/formats.md) as images, the full size level only.

const TWIDDLED := [0x01, 0x02, 0x12]
const IN_ROWS := [0x09, 0x0B]
const LONG := 0x0D
const BOOKS := [0x03, 0x04, 0x10, 0x11]           # a book of blocks of two by two and a byte for each block
const WITH_LEVELS := [0x02, 0x12, 0x04, 0x11]
const FULL_BOOK := 2048

static var _colours := {}                  # for each pixel format the colour of every word
static var _orders := {}                   # for each size where the pixels of a twiddled square are
static var _lock := Mutex.new()


## Where the pictures of a pack are: [from, end] of every PVRT block, in the order of the pack.
static func places(pack: PackedByteArray) -> Array:
	var starts := PackedInt32Array()
	for at in range(0, pack.size() - 15, 4):
		if pack[at] == 0x47 and pack.decode_u32(at) == 0x58494247:
			var size := pack.decode_u32(at + 4)
			if size < 64 and at + 12 + size <= pack.size() and pack.decode_u32(at + 8 + size) == 0x54525650:
				starts.append(at)
	var out := []
	for i in starts.size():
		var from := starts[i] + 8 + pack.decode_u32(starts[i] + 4)
		out.append([from, mini(from + 8 + pack.decode_u32(from + 4), starts[i + 1] if i + 1 < starts.size() else pack.size())])
	return out


## The picture of a PVRT block, null when its format is not one of the game's.
static func image(pack: PackedByteArray, from: int, end: int) -> Image:
	return _image(pack.slice(from + 16, end), pack[from + 8], pack[from + 9], pack.decode_u16(from + 12), pack.decode_u16(from + 14))


## The picture of a member without a head: four bits for each colour.
static func bare(data: PackedByteArray, kind: int, width: int, height: int) -> Image:
	return _image(data, 2, kind, width, height) if not data.is_empty() else null


static func _image(data: PackedByteArray, pixel: int, kind: int, width: int, height: int) -> Image:
	if pixel > 2 or width * height == 0 or (kind not in BOOKS and data.size() < 2 * width * height):
		return null
	var pixels := PackedInt32Array()
	if kind in TWIDDLED and width == height:
		var levels := (width * width - 1) / 3 if kind in WITH_LEVELS else 0
		pixels = _squares(data, 2 * levels + maxi(data.size() - 2 * (width * width + levels), 0) if levels else 0, width, height, _table(pixel))
	elif kind == LONG:
		pixels = _squares(data, 0, width, height, _table(pixel))
	elif kind in IN_ROWS:
		pixels = _rows(data, width * height, _table(pixel))
	elif kind in BOOKS:
		pixels = _blocks(data, kind, width, height, _table(pixel))
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels.to_byte_array()) if pixels.size() == width * height and width > 0 else null


static func _table(pixel: int) -> PackedInt32Array:
	_lock.lock()
	if not _colours.has(pixel):
		var made := PackedInt32Array()
		made.resize(0x10000)
		for v in 0x10000:
			match pixel:
				0:
					made[v] = _five(v >> 10) | _five(v >> 5) << 8 | _five(v) << 16 | (255 << 24 if v & 0x8000 else 0)
				1:
					made[v] = _five(v >> 11) | ((v >> 5 & 63) << 2 | (v >> 5 & 63) >> 4) << 8 | _five(v) << 16 | 255 << 24
				2:
					made[v] = (v >> 8 & 15) * 17 | (v >> 4 & 15) * 17 << 8 | (v & 15) * 17 << 16 | (v >> 12) * 17 << 24
		_colours[pixel] = made
	var table: PackedInt32Array = _colours[pixel]
	_lock.unlock()
	return table


static func _five(v: int) -> int:
	return (v & 31) << 3 | (v & 31) >> 2


static func _order(size: int) -> PackedInt32Array:
	_lock.lock()
	if not _orders.has(size):
		var spread := PackedInt32Array()
		for i in size:
			var out := 0
			for bit in 11:
				out |= (i >> bit & 1) << 2 * bit
			spread.append(out)
		var made := PackedInt32Array()
		made.resize(size * size)
		for y in size:
			for x in size:
				made[y * size + x] = spread[x] << 1 | spread[y]
		_orders[size] = made
	var order: PackedInt32Array = _orders[size]
	_lock.unlock()
	return order


static func _words(data: PackedByteArray, from: int, count: int) -> PackedInt32Array:
	# two words lie in every number read at once
	var pairs := data.slice(from, from + 2 * count + 3 & ~3)
	pairs.resize(2 * count + 3 & ~3)
	return pairs.to_int32_array()


static func _rows(data: PackedByteArray, count: int, table: PackedInt32Array) -> PackedInt32Array:
	var words := _words(data, 0, count)
	var out := PackedInt32Array()
	out.resize(count)
	for i in count:
		out[i] = table[words[i >> 1] >> ((i & 1) << 4) & 0xFFFF]
	return out


static func _squares(data: PackedByteArray, from: int, width: int, height: int, table: PackedInt32Array) -> PackedInt32Array:
	var words := _words(data, from, width * height)
	var side := mini(width, height)
	var order := _order(side)
	var out := PackedInt32Array()
	out.resize(width * height)
	for square in maxi(width, height) / side:
		var first := square * side * side
		for y in side:
			var row := y * width + square * side if width > height else (square * side + y) * width
			for x in side:
				var at := first + order[y * side + x]
				out[row + x] = table[words[at >> 1] >> ((at & 1) << 4) & 0xFFFF]
	return out


static func _blocks(data: PackedByteArray, kind: int, width: int, height: int, table: PackedInt32Array) -> PackedInt32Array:
	var across := width / 2
	var down := height / 2
	var levels := 0
	var level := 1
	while kind in WITH_LEVELS and level < mini(width, height):
		levels += maxi(1, (level / 2) * (level / 2))
		level *= 2
	var book := FULL_BOOK
	if kind == 0x10 or kind == 0x11:
		book = data.size() - across * down - levels
		if book % 8 or book / 8 not in [16, 32, 64, 128, 256]:
			# the end is filled up: the size of the picture tells the size of the book
			book = 8 * (16 if width <= 16 else 32 << int(levels > 0) if width == 32 else 128 << int(levels > 0) if width == 64 else 256)
	var entries := book / 8
	var colours := _rows(data, entries * 4, table)
	var from := book + levels
	# a few lose the end of their last row of blocks, it shows the first entry
	data.resize(from + across * down)
	var side := mini(across, down)
	var order := _order(side)
	var out := PackedInt32Array()
	out.resize(width * height)
	for square in maxi(across, down) / side:
		var first := from + square * side * side
		for y in side:
			var row := 2 * (y * width + square * side) if across > down else 2 * (square * side + y) * width
			for x in side:
				var entry := data[first + order[y * side + x]] % entries * 4
				out[row] = colours[entry]
				out[row + width] = colours[entry + 1]
				out[row + 1] = colours[entry + 2]
				out[row + width + 1] = colours[entry + 3]
				row += 2
	return out
