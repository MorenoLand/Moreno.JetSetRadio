class_name StripEdges
extends RefCounted
# What a strip shows past the edge of its picture (FUN_0058B540): the last row held, the picture mirrored, or the picture again.
# A model file has one rule for both directions: a mirrored one gets a picture twice as long, and strips held one way only are cut.

const ACROSS := 1
const DOWN := 2
const HELD := 4
const EDGE := 1.0 / 512.0


## The picture followed by its mirror image.
static func mirrored(image: Image, sheet: int) -> Image:
	var size := image.get_size()
	var out := Image.create_empty(size.x * (2 if sheet & ACROSS else 1), size.y * (2 if sheet & DOWN else 1), false, image.get_format())
	for across in out.get_width() / size.x:
		for down in out.get_height() / size.y:
			var part := image.duplicate() as Image
			if across:
				part.flip_x()
			if down:
				part.flip_y()
			out.blit_rect(part, Rect2i(Vector2i.ZERO, size), Vector2i(across, down) * size)
	return out


## Brings the coordinates of a strip to its rule and gives the sheet it needs. A strip is only settled once.
static func settle(strip: Ninja.Strip, size: Vector2i) -> int:
	if strip.sheet >= 0:
		return strip.sheet
	strip.sheet = 0
	if strip.corners.is_empty():
		return 0
	var rules := []
	for axis in 2:
		var low := INF
		var high := -INF
		for corner: Array in strip.corners:
			low = minf(low, corner[2][axis])
			high = maxf(high, corner[2][axis])
		var half := 0.5 / size[axis]
		var rule := "held" if strip.wrap & (2 >> axis) else "mirrored" if strip.wrap & (8 >> axis) else "again"
		if rule == "mirrored" and low >= -EDGE and high <= 1.0 + EDGE:
			rule = "held"
		rules.append("any" if low >= half and high <= 1.0 - half else rule)
	if "held" in rules and rules.all(func(rule: String) -> bool: return rule in ["held", "any"]):
		strip.sheet = HELD
		return HELD
	for axis in 2:
		if rules[axis] == "held":
			_hold(strip, axis, 0.5 / size[axis], 1.0 - 0.5 / size[axis])
	strip.sheet = (ACROSS if rules[0] == "mirrored" else 0) | (DOWN if rules[1] == "mirrored" else 0)
	if strip.sheet:
		for corner: Array in strip.corners:
			corner[2] = [corner[2][0] * (0.5 if strip.sheet & ACROSS else 1.0), corner[2][1] * (0.5 if strip.sheet & DOWN else 1.0)]
	return strip.sheet


# Cuts the triangles where one coordinate leaves low..high, and holds it there.
static func _hold(strip: Ninja.Strip, axis: int, low: float, high: float) -> void:
	var out := []
	for k in range(0, strip.corners.size(), 3):
		var whole := strip.corners.slice(k, k + 3)
		var parts := [whole]
		var leaves := whole.any(func(corner: Array) -> bool: return corner[2][axis] < -EDGE or corner[2][axis] > 1.0 + EDGE)
		# corners that follow different parts have no line between them
		if leaves and whole[0][4] == whole[1][4] and whole[1][4] == whole[2][4]:
			for line: float in [low, high]:
				var sides := []
				for part: Array in parts:
					sides.append_array(_cut(part, axis, line))
				parts = sides
		for part: Array in parts:
			for n in range(1, part.size() - 1):
				for corner: Array in [part[0], part[n], part[n + 1]]:
					var held := corner.duplicate()
					held[2] = corner[2].duplicate()
					held[2][axis] = clampf(held[2][axis], low, high)
					out.append(held)
	strip.corners = out


# The two sides of a flat part, each with its corners in the same order.
static func _cut(part: Array, axis: int, line: float) -> Array:
	var below := []
	var above := []
	for n in part.size():
		var a: Array = part[n]
		var b: Array = part[(n + 1) % part.size()]
		var from: float = a[2][axis] - line
		var to: float = b[2][axis] - line
		if from <= 0.0:
			below.append(a)
		if from >= 0.0:
			above.append(a)
		if from * to < 0.0:
			var t := from / (from - to)
			var middle := [_mix(a[0], b[0], t), _mix(a[1], b[1], t) if a[1] != null and b[1] != null else null, _mix(a[2], b[2], t), a[3], a[4]]
			if a[3] >= 0 and b[3] >= 0:
				middle[3] = 0
				for shift in [0, 8, 16, 24]:
					var x: int = a[3] >> shift & 255
					middle[3] |= roundi(x + ((b[3] >> shift & 255) - x) * t) << shift
			below.append(middle)
			above.append(middle)
	return [below, above].filter(func(side: Array) -> bool: return side.size() > 2)


static func _mix(a: Array, b: Array, t: float) -> Array:
	return range(a.size()).map(func(i: int) -> float: return a[i] + (b[i] - a[i]) * t)
