class_name Rig
extends RefCounted
# An object tree as a skinned mesh, a joint for each part. The strips that join the parts of a body use the corners of the part next
# to them and stretch the same way when the joints move.

const FRAMES := 30.0
const ADDED := [4, 1]                  # the factors of a strip that only makes things brighter

var writer: GlbWriter
var _source: Ninja


func _init(source: Ninja, into := GlbWriter.new()) -> void:
	_source = source
	writer = into


## Adds a tree and gives the nodes of its parts. `picture_of` gives [key, image, whether it has holes] for the number of a texture, or an empty list.
func body(parts: Array[Ninja.Part], picture_of: Callable, name: String, placed := []) -> Array:
	var worlds := Ninja.worlds(parts)
	var nodes := []
	for n in parts.size():
		var part := parts[n]
		var more := {"translation": Ninja.place_of(part), "rotation": _rest(part), "scale": Ninja.size_of(part)}
		if placed and part.parent < 0:
			more["translation"] = placed[0]
			more["rotation"] = placed[1]
		nodes.append(writer.node(name if part.parent < 0 else "%s_part%02d" % [name, n], more, nodes[part.parent] if part.parent >= 0 else -1))
	var groups := {}
	for strip in _source.strips(parts):
		if strip.volume or strip.corners.is_empty():
			continue
		var added := strip.blend == ADDED
		# how much of a polygon without colours of its own is seen is up to its diffuse; what is all clear is not drawn
		var plain := strip.corners.all(func(corner: Array) -> bool: return corner[3] < 0)
		var seen := strip.diffuse >> 24 if not added and strip.clear and plain else 255
		if seen == 0:
			continue
		var fades := not added and strip.clear and strip.corners.any(func(corner: Array) -> bool: return corner[3] >= 0 and corner[3] >> 24 < 255)
		var found: Array = picture_of.call(strip.texture) if strip.texture >= 0 else []
		var image: Image = null
		var look: Variant = null
		if found:
			image = found[1]
			var sheet := StripEdges.settle(strip, image.get_size())
			look = [found[0], sheet]
			if sheet & (StripEdges.ACROSS | StripEdges.DOWN) and not writer.pictures.has(look):
				image = StripEdges.mirrored(image, sheet)
		var key := [look, strip.both_sides, added, seen < 255 or fades, strip.own_light]
		if not groups.has(key):
			groups[key] = {"places": [], "sheet": [], "normals": [], "colours": PackedInt32Array(), "joints": [], "image": image, "mask": found and found[2]}
		var group: Dictionary = groups[key]
		for corner: Array in strip.corners:
			group["places"].append(Ninja.point(worlds[corner[4]], corner[0]))
			group["normals"].append(Ninja.normal(worlds[corner[4]], corner[1]) if corner[1] != null else null)
			group["sheet"].append(corner[2])
			group["colours"].append(_colour(corner[3], strip.diffuse, not found.is_empty(), strip.clear))
			group["joints"].append(corner[4])
	for key: Array in groups:
		var group: Dictionary = groups[key]
		var number := writer.picture(key[0], group["image"], key[0][1] == StripEdges.HELD) if key[0] != null else -1
		var lit: bool = not key[4] and not group["normals"].has(null)
		if not lit:
			group["normals"] = null
		group["material"] = writer.material(number, key[1], group["mask"], key[3] or key[2], not lit, "add" if key[2] else "")
	if groups:
		var mesh := writer.mesh(name + "_body", groups.values())
		writer.node(name + "_skin", {"mesh": mesh, "skin": writer.skin(nodes, worlds.map(Ninja.inverse))})
	return nodes


static func _rest(part: Ninja.Part) -> Array:
	return Ninja.quaternion(Ninja.turned([0, 0, 0] if part.flags & 0x02 else part.turn, part.flags))


# Red, green, blue and alpha from the lowest byte up. A picture without colours at its corners stays as it is, its diffuse is for the light.
static func _colour(own: int, diffuse: int, textured: bool, clear: bool) -> int:
	var c := own if own >= 0 else (0xFFFFFF | (diffuse & 0xFF000000 if clear else 0) if textured else diffuse)
	return (c >> 16 & 255) | (c & 0xFF00) | (c & 255) << 16 | (c & 0xFF000000 if clear else 0xFF000000)


## The closed body that casts the shadow, a tree with the bones of the drawn one or the first of them.
func shadow(parts: Array[Ninja.Part], nodes: Array, name: String) -> void:
	var worlds := Ninja.worlds(parts)
	var made := {"places": [], "sheet": [], "normals": null, "colours": PackedInt32Array(), "joints": []}
	for strip in _source.strips(parts):
		for corner: Array in strip.corners if strip.volume else []:
			made["places"].append(Ninja.point(worlds[corner[4]], corner[0]))
			made["sheet"].append([0.0, 0.0])
			made["colours"].append(0xFFFFFFFF)
			made["joints"].append(corner[4])
	if made["places"]:
		made["material"] = writer.material(-1, true, false, false, true, "shadow")
		var mesh := writer.mesh(name + "_shade", [made])
		writer.node(name + "_shadow", {"mesh": mesh, "skin": writer.skin(nodes.slice(0, parts.size()), worlds.map(Ninja.inverse))})


## The motions of a tree as animations m000, m001 ... A channel a motion leaves out keeps the value of the part, and says so: the player
## keeps whatever the one before set.
func motions(parts: Array[Ninja.Part], nodes: Array, list: Array) -> void:
	for k in list.size():
		var channels := []
		for n in parts.size():
			var part := parts[n]
			var entry: Dictionary = list[k]["entries"][n]
			for rest: Array in [["place", "translation", Ninja.place_of(part)], ["turn", "rotation", _rest(part)], ["size", "scale", Ninja.size_of(part)]]:
				if not entry.has(rest[0]):
					channels.append([nodes[n], rest[1], [rest[2]]])
			if entry.has("place"):
				channels.append([nodes[n], "translation", entry["place"]])
			if entry.has("turn"):
				channels.append([nodes[n], "rotation", _turns(entry["turn"], part.flags)])
			if entry.has("size"):
				channels.append([nodes[n], "scale", entry["size"]])
		if channels:
			writer.animation("m%03d" % k, channels, FRAMES)


## One motion as an animation with a name of its own, only of what it moves.
func clip(parts: Array[Ninja.Part], nodes: Array, move: Dictionary, name: String) -> void:
	var channels := []
	for n in parts.size():
		var entry: Dictionary = move["entries"][n]
		if entry.has("place"):
			channels.append([nodes[n], "translation", entry["place"]])
		if entry.has("turn"):
			channels.append([nodes[n], "rotation", _turns(entry["turn"], parts[n].flags)])
		if entry.has("size"):
			channels.append([nodes[n], "scale", entry["size"]])
	if channels:
		writer.animation(name, channels, FRAMES)


static func _turns(angles: Array, flags: int) -> Array:
	var out := []
	var last := []
	for each: Array in angles:
		var q := Ninja.quaternion(Ninja.turned(each, flags))
		if last and q[0] * last[0] + q[1] * last[1] + q[2] * last[2] + q[3] * last[3] < 0.0:
			q = [-q[0], -q[1], -q[2], -q[3]]
		out.append(q)
		last = q
	return out
