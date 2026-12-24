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
## A `kind` is how an object of the story is drawn (_label).
func body(parts: Array[Ninja.Part], picture_of: Callable, name: String, placed := [], kind := "") -> Array:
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
		var label := _label(strip, kind) if kind else "add" if strip.blend == ADDED else ""
		if strip.corners.is_empty() or (label.is_empty() if kind else strip.volume):
			continue
		var plays := kind.is_empty() and label.is_empty()
		# how much of a polygon without colours of its own is seen is up to its diffuse; what is all clear is not drawn
		var plain := strip.corners.all(func(corner: Array) -> bool: return corner[3] < 0)
		var seen := strip.diffuse >> 24 if plays and strip.clear and plain else 255
		if seen == 0:
			continue
		var fades := plays and strip.clear and strip.corners.any(func(corner: Array) -> bool: return corner[3] >= 0 and corner[3] >> 24 < 255)
		var reflects := strip.mirror >= 0 and label.begins_with("glass")
		var picture := strip.mirror if reflects else strip.texture
		var found: Array = picture_of.call(picture) if picture >= 0 else []
		var image: Image = null
		var look: Variant = null
		if found:
			image = found[1]
			var sheet := 0 if reflects else StripEdges.settle(strip, image.get_size())
			look = [found[0], sheet]
			if sheet & (StripEdges.ACROSS | StripEdges.DOWN) and not writer.pictures.has(look):
				image = StripEdges.mirrored(image, sheet)
		var key := [look, strip.both_sides, label, seen < 255 or fades, kind.is_empty() and strip.own_light]
		if not groups.has(key):
			groups[key] = {"places": [], "sheet": [], "normals": [], "colours": PackedInt32Array(), "joints": [], "image": image, "mask": found and found[2]}
		var group: Dictionary = groups[key]
		for corner: Array in strip.corners:
			group["places"].append(Ninja.point(worlds[corner[4]], corner[0]))
			group["normals"].append(Ninja.normal(worlds[corner[4]], corner[1]) if corner[1] != null else null)
			group["sheet"].append([(corner[1][0] + 1.0) * 0.5, (corner[1][1] + 1.0) * 0.5] if reflects and corner[1] != null else corner[2])
			group["colours"].append(_colour(corner[3], strip.diffuse, found and not kind, strip.clear))
			group["joints"].append(corner[4])
	for key: Array in groups:
		var group: Dictionary = groups[key]
		var number := writer.picture(key[0], group["image"], key[0][1] == StripEdges.HELD) if key[0] != null else -1
		var lit: bool = not key[4] and not group["normals"].has(null)
		if not lit:
			group["normals"] = null
		group["material"] = writer.material(number, key[1], group["mask"], key[3] or kind.is_empty() and key[2] == "add", not lit, key[2])
	if groups:
		var mesh := writer.mesh(name + "_body", groups.values())
		writer.node(name + "_skin", {"mesh": mesh, "skin": writer.skin(nodes, worlds.map(Ninja.inverse))})
	return nodes


# How a strip of the story is drawn, the name of its material; empty for one that is left out.
static func _label(strip: Ninja.Strip, kind: String) -> String:
	if strip.volume or kind == "volume":
		return "volume" if strip.volume and kind == "volume" else ""
	var see := "" if strip.blend.is_empty() else " add" if strip.blend[1] == 1 else " mix"
	var own := " own" if strip.own_light and kind != "lit" else " dark" if kind == "glass" and strip.no_ambient else ""
	var painted := strip.corners.any(func(corner: Array) -> bool: return corner[3] >= 0)
	var bare := " painted" if painted else " flat" if strip.corners.any(func(corner: Array) -> bool: return corner[1] == null) else ""
	return ("glass mirror" if kind == "glass" and strip.mirror >= 0 else kind) + own + bare + see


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
	var channels := _moved(parts, nodes, move)
	if channels:
		writer.animation(name, channels, FRAMES)


## The motions of a shot of the story as one animation of so many frames: rows of [parts, nodes, motion, whether it starts again at its
## end], one that does not stays as it ended.
func shot(name: String, length: int, rows: Array) -> void:
	var channels := []
	for row: Array in rows:
		var frames := int(row[2]["frames"])
		for channel: Array in _moved(row[0], row[1], row[2]):
			var values: Array = channel[2]
			channels.append([channel[0], channel[1], range(length).map(func(f: int) -> Array: return values[f % frames if row[3] else mini(f, frames - 1)])])
	if channels:
		writer.animation(name, channels, FRAMES)


static func _moved(parts: Array[Ninja.Part], nodes: Array, move: Dictionary) -> Array:
	var channels := []
	for n in parts.size():
		var entry: Dictionary = move["entries"][n]
		if entry.has("place"):
			channels.append([nodes[n], "translation", entry["place"]])
		if entry.has("turn"):
			channels.append([nodes[n], "rotation", _turns(entry["turn"], parts[n].flags)])
		if entry.has("size"):
			channels.append([nodes[n], "scale", entry["size"]])
	return channels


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
