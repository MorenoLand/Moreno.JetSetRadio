class_name Ninja
extends RefCounted
# Reads the object trees of the archives with their meshes and motions (docs/formats.md) out of a block of data whose addresses count
# from `base`. All places and angles are kept as they are in the file; a matrix is three rows of four numbers.

const TURN := TAU / 65536.0
const VERTEX_SIZES := {34: 12, 35: 16, 41: 24, 42: 28}
const NO_TEXTURE := -1
const EACH := [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0]


class Part:
	var address: int
	var flags: int
	var model: int
	var place: Array
	var turn: Array
	var size: Array
	var child: int
	var sibling: int
	var parent := -1                       # its number in the tree


class Strip:
	# triangles that share a picture and a way of being drawn
	var texture := NO_TEXTURE
	var diffuse := 0xFFFFFFFF
	var both_sides := false
	var clear := false
	var own_light := false                 # drawn in its own colour whatever the light
	var no_ambient := false
	var mirror := NO_TEXTURE               # the texture an environment mapped strip reflects
	var blend: Array = []                  # source and destination factor of a see-through strip
	var wrap := 0                          # past the edge of the picture: 8 mirrored across, 4 down, 2 held across, 1 down (FUN_00598E70)
	var sheet := -1                        # how its picture has to be laid out for that (StripEdges.settle)
	var volume := false                    # a closed body rather than something that is drawn
	var corners: Array = []                # three a triangle: [place, normal or null, [u, v], colour or -1, number of the part that wrote it]


var base := 0
var size := 0
var _data := StreamPeerBuffer.new()


func _init(data: PackedByteArray, from: int, big: bool) -> void:
	_data.data_array = data
	_data.big_endian = big
	base = from
	size = data.size()


func has(at: int, align := 4) -> bool:
	return at >= base and at < base + size and (at - base) % align == 0


func u16(at: int) -> int:
	_data.seek(at - base)
	return _data.get_u16()


func s16(at: int) -> int:
	_data.seek(at - base)
	return _data.get_16()


func u32(at: int) -> int:
	_data.seek(at - base)
	return _data.get_u32()


func reals(at: int, count: int) -> Array:
	_data.seek(at - base)
	var out := []
	for i in count:
		out.append(_data.get_float())
	return out


func _part(at: int, named: bool) -> Part:
	if not has(at) or at - base + 0x34 > size:
		return null
	var part := Part.new()
	part.address = at
	part.flags = u32(at)
	part.model = u32(at + 4)
	part.child = u32(at + 0x2C)
	part.sibling = u32(at + 0x30)
	if part.flags & ~0x1FF or not (part.model or part.child or named):
		return null
	for other: int in [part.model, part.child, part.sibling]:
		if other and not has(other):
			return null
	part.place = reals(at + 8, 3)
	part.size = reals(at + 0x20, 3)
	_data.seek(at - base + 0x14)
	part.turn = [_data.get_32(), _data.get_32(), _data.get_32()]
	var good := part.place.all(func(v: float) -> bool: return absf(v) < 1e5) and part.size.all(func(v: float) -> bool: return absf(v) < 1e3)
	return part if good and part.size != [0.0, 0.0, 0.0] else null


## The parts of a tree, each before its children and those before what follows it.
func tree(root: int) -> Array[Part]:
	var out: Array[Part] = []
	_visit(root, -1, 0, out)
	return out


func _visit(at: int, parent: int, depth: int, out: Array[Part]) -> void:
	var seen := {}
	while at and not seen.has(at) and depth < 64:
		seen[at] = true
		var part := _part(at, parent >= 0 or seen.size() > 1)
		if part == null:
			return
		part.parent = parent
		out.append(part)
		if part.child and not part.flags & 0x10:
			_visit(part.child, out.size() - 1, depth + 1, out)
		at = part.sibling


## The strips of a tree. The numbers of the corners go on from one part to the next: a strip may use those an earlier part wrote,
## which is how the limbs are joined to the body.
func strips(parts: Array[Part]) -> Array[Strip]:
	var written := {}
	var out: Array[Strip] = []
	for i in parts.size():
		var model := parts[i].model
		if not model or model - base + 0x18 > size:
			continue
		var points := u32(model)
		var lists := u32(model + 4)
		if not (points and lists and has(points) and has(lists, 2)):
			continue
		var read := _points(points, i)
		if read.is_empty():
			continue
		written.merge(read, true)
		var found := {}
		if _lists(lists, written, found):
			out.append_array(found.values())
	return out


## The places of the corners of a model by their numbers.
func corners(model: int) -> Dictionary:
	var read := _points(u32(model), 0)
	for number: int in read:
		read[number] = read[number][0]
	return read


## The strips of a model whose corners have their numbers for a place.
func numbered(model: int, numbers: Array) -> Array[Strip]:
	var points := {}
	for number: int in numbers:
		points[number] = [number, null, -1, 0]
	var found := {}
	var out: Array[Strip] = []
	if _lists(u32(model + 4), points, found):
		out.assign(found.values())
	return out


func _points(at: int, owner: int) -> Dictionary:
	var out := {}
	for step in 4096:
		if not has(at):
			return {}
		var head := u32(at)
		var kind := head & 0xFF
		if kind == 0xFF:
			return out
		if not VERTEX_SIZES.has(kind) or not has(at + 4):
			return {}
		var words := head >> 16
		var counts := u32(at + 4)
		if words == 0 or (words - 1) * 4 != (counts >> 16) * int(VERTEX_SIZES[kind]) or at + 4 + words * 4 > base + size:
			return {}
		_data.seek(at + 8 - base)
		for i in counts >> 16:
			var place := [_data.get_float(), _data.get_float(), _data.get_float()]
			var normal: Variant = [_data.get_float(), _data.get_float(), _data.get_float()] if kind >= 41 else null
			out[(counts & 0xFFFF) + i] = [place, normal, _data.get_u32() if kind == 35 or kind == 42 else -1, owner]
		at += 4 + words * 4
	return {}


func _lists(at: int, points: Dictionary, found: Dictionary) -> bool:
	var texture := NO_TEXTURE
	var diffuse := 0xFFFFFFFF
	var blend := [4, 5]
	var wrap := 0
	for step in 100000:
		if not has(at, 2):
			return false
		var head := u16(at)
		var kind := head & 0xFF
		var flags := head >> 8
		if kind == 0xFF:
			return true
		if kind < 8:
			at += 2
		elif kind < 16:
			texture = u16(at + 2) & 0x1FFF
			wrap = flags >> 4
			at += 4
		elif kind < 32 or (kind >= 56 and kind <= 58) or (kind >= 64 and kind <= 75):
			if kind >= 16 and kind < 24:
				if kind & 1:
					# the list is made of words of 16 bits: a colour comes as 0xGGBB and 0xAARR
					diffuse = (u16(at + 6) & 0xFF00) << 16 | (u16(at + 6) & 0xFF) << 16 | u16(at + 4)
				blend = [flags >> 3 & 7, flags & 7]
			if kind >= 64 and kind <= 66:
				_strips(at, kind, flags, texture, diffuse, blend, wrap, points, found)
			elif kind >= 56 and kind <= 58:
				_volumes(at, kind, points, found)
			at += 4 + u16(at + 2) * 2
		else:
			return false
	return false


func _strips(at: int, kind: int, flags: int, texture: int, diffuse: int, blend: Array, wrap: int, points: Dictionary, found: Dictionary) -> void:
	var counts := u16(at + 4)
	var scale := 1.0 / 256.0 if kind == 65 else 1.0 / 1024.0
	var mirror := texture if flags & 0x40 else NO_TEXTURE
	var plain := kind == 64                # without coordinates there is no picture
	var key := [NO_TEXTURE if plain else texture, diffuse, flags & 0x5D, mirror, blend if flags & 0x08 else [], 0 if plain else wrap]
	if not found.has(key):
		var made := Strip.new()
		made.texture = key[0]
		made.diffuse = diffuse
		made.both_sides = flags & 0x10 != 0
		made.clear = flags & 0x08 != 0
		made.own_light = flags & 0x01 != 0
		made.mirror = mirror
		made.no_ambient = flags & 0x04 != 0
		made.blend = key[4]
		made.wrap = key[5]
		found[key] = made
	var strip: Strip = found[key]
	_data.seek(at + 6 - base)
	for i in counts & 0x3FFF:
		var length := _data.get_16()
		var numbers := []
		var sheet := []
		for k in absi(length):
			numbers.append(_data.get_u16())
			sheet.append([0.0, 0.0] if plain else [_data.get_16() * scale, _data.get_16() * scale])
			for word in counts >> 14:
				_data.get_u16()
		_triangles(strip, numbers, sheet, length < 0, points)


func _triangles(strip: Strip, numbers: Array, sheet: Array, reverse: bool, points: Dictionary) -> void:
	for i in numbers.size() - 2:
		var order := [i + 1, i, i + 2] if (i & 1 == 1) != reverse else [i, i + 1, i + 2]
		if order.all(func(k: int) -> bool: return points.has(numbers[k])):
			for k: int in order:
				var point: Array = points[numbers[k]]
				strip.corners.append([point[0], null if strip.volume else point[1], sheet[k] if sheet else [0.0, 0.0], -1 if strip.volume else point[2], point[3]])


func _volumes(at: int, kind: int, points: Dictionary, found: Dictionary) -> void:
	var counts := u16(at + 4)
	var end := at + 4 + u16(at + 2) * 2
	if not found.has("volume"):
		var made := Strip.new()
		made.both_sides = true
		made.volume = true
		found["volume"] = made
	at += 6
	for i in counts & 0x3FFF:
		if at >= end:
			return
		var length := 3 if kind == 56 else 4 if kind == 57 else s16(at)
		at += 0 if kind < 58 else 2
		var numbers := range(absi(length)).map(func(k: int) -> int: return u16(at + 2 * k))
		at += 2 * absi(length) + 2 * (counts >> 14) * (1 if kind < 58 else maxi(absi(length) - 2, 0))
		_triangles(found["volume"], numbers, [], length < 0, points)


## A motion of a tree: for each part what of it moves, a value a frame; empty when there is none at the address.
func motion(at: int, parts: int) -> Dictionary:
	if not has(at) or at - base + 8 > size:
		return {}
	var kind := u16(at)
	var frames := u16(at + 2)
	var table := u32(at + 4)
	if kind not in [0x11, 0x15] or frames == 0 or not has(table) or table - base + parts * 16 > size:
		return {}
	var entries := []
	for i in parts:
		var row := table + 16 * i
		var mask := u32(row)
		var entry := {}
		for channel: Array in [["place", 0x01, 4, 12], ["turn", 0x10, 8, 6], ["size", 0x04, 12, 12]]:
			var keys := u32(row + int(channel[2]))
			if mask & int(channel[1]) and has(keys, 2 if channel[3] == 6 else 4) and keys - base + frames * int(channel[3]) <= size:
				var values := []
				_data.seek(keys - base)
				for f in frames:
					values.append([_data.get_16(), _data.get_16(), _data.get_16()] if channel[3] == 6 else [_data.get_float(), _data.get_float(), _data.get_float()])
				entry[channel[0]] = values
		entries.append(entry)
	return {"frames": frames, "entries": entries}


## A motion with keys on single frames, the frames between them filled in; empty when there is none at the address.
func keyed(at: int, parts: int) -> Dictionary:
	if not has(at) or at - base + 12 > size:
		return {}
	var table := u32(at)
	var frames := u32(at + 4)
	var kind := u16(at + 8)
	var channels := u16(at + 10)
	if kind not in [3, 7] or channels not in [2, 3] or frames <= 0 or frames >= 4000 or not has(table):
		return {}
	var entries := []
	for i in parts:
		var row := table + 8 * channels * i
		var entry := {}
		# the table ends where the head begins: parts after the last row are not moved
		for channel in channels if row + 8 * channels <= at else 0:
			var from := u32(row + 4 * channel)
			var count := u32(row + 4 * (channels + channel))
			if from and count:
				entry[["place", "turn", "size"][channel]] = _between(from, count, frames, channel == 1)
		entries.append(entry)
	return {"frames": frames, "entries": entries}


func _between(at: int, count: int, frames: int, whole: bool) -> Array:
	var keys := []
	_data.seek(at - base)
	for k in count:
		var frame := _data.get_u32()
		keys.append([frame, _data.get_32(), _data.get_32(), _data.get_32()] if whole else [frame, _data.get_float(), _data.get_float(), _data.get_float()])
	var out := []
	var after := 0
	for frame in frames:
		while after < count and keys[after][0] <= frame:
			after += 1
		var a: Array = keys[maxi(after - 1, 0)]
		var b: Array = keys[mini(after, count - 1)]
		var part: float = float(frame - a[0]) / (b[0] - a[0]) if b[0] > a[0] and frame > a[0] else 0.0
		var value := []
		for k in [1, 2, 3]:
			var v: float = a[k] + (b[k] - a[k]) * part
			value.append(int(v) if whole else v)
		out.append(value)
	return out


static func place_of(part: Part) -> Array:
	return [0.0, 0.0, 0.0] if part.flags & 0x01 else part.place


static func size_of(part: Part) -> Array:
	return [1.0, 1.0, 1.0] if part.flags & 0x04 else part.size


## The turn of three angles in the order the game takes them: Z, Y, X, or Y, X, Z with flag 0x20.
static func turned(angles: Array, flags: int) -> Array:
	var m := EACH.duplicate()
	for axis: int in [1, 0, 2] if flags & 0x20 else [2, 1, 0]:
		if angles[axis]:
			var c := cos(angles[axis] * TURN)
			var s := sin(angles[axis] * TURN)
			# the two columns the turn mixes
			var a := [1, 2, 0][axis] as int
			var b := [2, 0, 1][axis] as int
			for row in [0, 4, 8]:
				var x: float = m[row + a]
				var y: float = m[row + b]
				m[row + a] = x * c + y * s
				m[row + b] = y * c - x * s
	return m


static func local(part: Part) -> Array:
	var m := turned([0, 0, 0] if part.flags & 0x02 else part.turn, part.flags)
	var place := place_of(part)
	var scale := size_of(part)
	for row in 3:
		for column in 3:
			m[4 * row + column] *= scale[column]
		m[4 * row + 3] = place[row]
	return m


static func worlds(parts: Array[Part], place := EACH) -> Array:
	var out := []
	for part in parts:
		out.append(joined(out[part.parent] if part.parent >= 0 else place, local(part)))
	return out


static func joined(a: Array, b: Array) -> Array:
	var out := []
	for row in [0, 4, 8]:
		for column in 4:
			out.append(a[row] * b[column] + a[row + 1] * b[4 + column] + a[row + 2] * b[8 + column] + (a[row + 3] if column == 3 else 0.0))
	return out


static func quaternion(m: Array) -> Array:
	var t: float = m[0] + m[5] + m[10]
	if t > 0.0:
		var s := sqrt(t + 1.0) * 2.0
		return [(m[9] - m[6]) / s, (m[2] - m[8]) / s, (m[4] - m[1]) / s, 0.25 * s]
	if m[0] > m[5] and m[0] > m[10]:
		var s := sqrt(1.0 + m[0] - m[5] - m[10]) * 2.0
		return [0.25 * s, (m[1] + m[4]) / s, (m[2] + m[8]) / s, (m[9] - m[6]) / s]
	if m[5] > m[10]:
		var s := sqrt(1.0 + m[5] - m[0] - m[10]) * 2.0
		return [(m[1] + m[4]) / s, 0.25 * s, (m[6] + m[9]) / s, (m[2] - m[8]) / s]
	var s := sqrt(1.0 + m[10] - m[0] - m[5]) * 2.0
	return [(m[2] + m[8]) / s, (m[6] + m[9]) / s, 0.25 * s, (m[4] - m[1]) / s]


static func point(m: Array, p: Array) -> Array:
	return [m[0] * p[0] + m[1] * p[1] + m[2] * p[2] + m[3], m[4] * p[0] + m[5] * p[1] + m[6] * p[2] + m[7], m[8] * p[0] + m[9] * p[1] + m[10] * p[2] + m[11]]


static func normal(m: Array, n: Array) -> Array:
	var r := [m[0] * n[0] + m[1] * n[1] + m[2] * n[2], m[4] * n[0] + m[5] * n[1] + m[6] * n[2], m[8] * n[0] + m[9] * n[1] + m[10] * n[2]]
	var length := sqrt(r[0] * r[0] + r[1] * r[1] + r[2] * r[2])
	length = length if length else 1.0
	return [r[0] / length, r[1] / length, r[2] / length]


static func inverse(m: Array) -> Array:
	var c0: float = m[5] * m[10] - m[6] * m[9]
	var c1: float = m[4] * m[10] - m[6] * m[8]
	var c2: float = m[4] * m[9] - m[5] * m[8]
	var det: float = m[0] * c0 - m[1] * c1 + m[2] * c2
	det = 1e-12 if absf(det) < 1e-12 else det
	var out := [c0 / det, (m[2] * m[9] - m[1] * m[10]) / det, (m[1] * m[6] - m[2] * m[5]) / det, 0.0,
		(m[6] * m[8] - m[4] * m[10]) / det, (m[0] * m[10] - m[2] * m[8]) / det, (m[2] * m[4] - m[0] * m[6]) / det, 0.0,
		c2 / det, (m[1] * m[8] - m[0] * m[9]) / det, (m[0] * m[5] - m[1] * m[4]) / det, 0.0]
	for row in [0, 4, 8]:
		out[row + 3] = -(out[row] * m[3] + out[row + 1] * m[7] + out[row + 2] * m[11])
	return out
