class_name StageModel
extends RefCounted
# Makes the model of a stage and the closed bodies of its shadows out of the archives by assets/recipes/stage<n>.json (tools/recipe.py):
# the objects that stand in it are put together by their pictures, props, cars and people stay trees of their own.

const CLEAR := 20                      # a picture is sheer when a tenth of it is neither solid nor empty
const SHEER := 0.1

var _recipe: Dictionary
var _sources: Array[Ninja] = []
var _writer := GlbWriter.new()
var _groups := {}                      # the triangles by the number of their group, then by picture and way of being drawn
var _bodies := []                      # the places of the closed bodies
var _shapes := {}                      # what a model of an object is made of, read once: its strips are only settled once
var _packs := {}
var _images := {}


func _init(recipe: Dictionary) -> void:
	_recipe = recipe
	for place: Array in recipe["sources"]:
		_sources.append(Ninja.new(Archives.member(Archives.data(place[0]), int(place[1])), int(place[2]), Archives.high_first()))


func made() -> PackedByteArray:
	var top := -1
	for step: Array in _recipe["steps"]:
		match step[0]:
			"place":
				for instance: Array in step[2]:
					_place(_sources[int(step[1])], instance)
			"cards":
				_without_cards(int(step[1]), step[2], step[3])
			"group":
				_write(step)
			"figure":
				_figure(_sources[int(step[1])], int(step[2]), step[3], _recipe["bindings"][int(step[4])])
			"node":
				top = _writer.node(step[1], {})
			"tree":
				_tree(_sources[int(step[1])], int(step[2]), step[3], _recipe["bindings"][int(step[4])], top)
	return _writer.bytes()


## The closed bodies whose inside is dark, after the model; empty for a stage without.
func zones() -> PackedByteArray:
	if _bodies.is_empty():
		return PackedByteArray()
	var writer := GlbWriter.new()
	var sheet := []
	sheet.resize(_bodies.size())
	sheet.fill([0.0, 0.0])
	writer.node("zones", {"mesh": writer.mesh("zones", [{"places": _bodies, "sheet": sheet, "material": writer.material(-1, true, false)}])})
	return writer.bytes()


# A place, three angles and, when it has one, a size: turned about X, then Y, then Z.
static func _matrix(place: Array) -> Array:
	var ax: float = place[3] * Ninja.TURN
	var ay: float = place[4] * Ninja.TURN
	var az: float = place[5] * Ninja.TURN
	var cx := cos(ax)
	var sx := sin(ax)
	var cy := cos(ay)
	var sy := sin(ay)
	var cz := cos(az)
	var sz := sin(az)
	var size: Array = place.slice(6) if place.size() > 6 else [1.0, 1.0, 1.0]
	return [cz * cy * size[0], (cz * sy * sx - sz * cx) * size[1], (cz * sy * cx + sz * sx) * size[2], place[0],
		sz * cy * size[0], (sz * sy * sx + cz * cx) * size[1], (sz * sy * cx - cz * sx) * size[2], place[1],
		-sy * size[0], cy * sx * size[1], cy * cx * size[2], place[2]]


func _place(source: Ninja, instance: Array) -> void:
	var parts := source.tree(int(instance[0]))
	var worlds := Ninja.worlds(parts, _matrix(instance[1]) if instance[1] != null else Ninja.EACH)
	var bound := {}
	for pair: Array in instance[3] if instance[3] is Array else []:
		bound[int(pair[0])] = int(pair[1])
	for i in parts.size():
		if not parts[i].model:
			continue
		var shape := _shape(source, parts[i])
		if instance[1] != null:
			for strip in shape:
				for corner: Array in strip.corners if strip.volume else []:
					_bodies.append(Ninja.point(worlds[i], corner[0]))
		if instance[2] == null or (instance[3] is Array and not bound.has(parts[i].address)):
			continue
		var binding: Dictionary = _recipe["bindings"][bound[parts[i].address] if instance[3] is Array else int(instance[3])]
		var number := int(instance[2])
		if not _groups.has(number):
			_groups[number] = {}
		for strip in shape:
			if not strip.volume:
				var group := _group(_groups[number], strip, binding)
				for corner: Array in strip.corners:
					group["places"].append(Ninja.point(worlds[i], corner[0]))
					group["sheet"].append(corner[2])
					group["colours"].append(Rig._colour(corner[3], strip.diffuse, binding.has(str(strip.texture)), strip.clear))


func _shape(source: Ninja, part: Ninja.Part) -> Array[Ninja.Strip]:
	var key := [source.base, part.model]
	if not _shapes.has(key):
		_shapes[key] = source.strips([part])
	return _shapes[key]


# The group of a strip: by its picture as it has to be laid out, whether both sides are seen and how clear it is.
func _group(groups: Dictionary, strip: Ninja.Strip, binding: Dictionary, more := []) -> Dictionary:
	var bound: Array = binding.get(str(strip.texture), []) if strip.texture >= 0 else []
	if bound:
		var image := _image(bound)
		bound = [bound[0], int(bound[1]), int(bound[2]), StripEdges.settle(strip, image.get_size())]
	var key := [bound, strip.both_sides, 0 if not strip.clear else 1 if strip.diffuse >> 24 == 255 else 2] + more
	if not groups.has(key):
		groups[key] = {"places": [], "sheet": [], "colours": PackedInt32Array()}
	return groups[key]


func _image(bound: Array) -> Image:
	var place := [bound[0], int(bound[1]), int(bound[2])]
	if not _images.has(place):
		var pack := place.slice(0, 2)
		if not _packs.has(pack):
			var data := Archives.member(Archives.data(pack[0]), pack[1])
			_packs[pack] = [data, Pvr.places(data)]
		var at: Array = _packs[pack][1][place[2]]
		_images[place] = Pvr.image(_packs[pack][0], at[0], at[1])
	return _images[place]


static func _before(a: Variant, b: Variant) -> int:
	if a is Array:
		for i in mini(a.size(), b.size()):
			var way := _before(a[i], b[i])
			if way:
				return way
		return a.size() - b.size()
	return int(int(a) > int(b)) - int(int(a) < int(b)) if a is bool else int(a > b) - int(a < b)


# The parts of a mesh with their materials, in the order of their keys.
func _parts(groups: Dictionary) -> Array:
	var keys := groups.keys()
	keys.sort_custom(func(a: Array, b: Array) -> bool: return _before(a, b) < 0)
	var out := []
	for key: Array in keys:
		var group: Dictionary = groups[key]
		var bound: Array = key[0]
		var number := -1
		var mask := false
		var sheer: bool = key[2] == 1 and Array(group["colours"]).any(func(colour: int) -> bool: return colour >> 24 & 255 < 255)
		if bound:
			var image := _image(bound)
			mask = image.detect_alpha() != Image.ALPHA_NONE
			sheer = sheer or key[2] == 1 and mask and _is_sheer(image)
			var laid: bool = bound[3] & (StripEdges.ACROSS | StripEdges.DOWN) and not _writer.pictures.has(bound)
			number = _writer.picture(bound, StripEdges.mirrored(image, bound[3]) if laid else image, bound[3] == StripEdges.HELD)
		var lit: bool = key.size() > 3 and key[3]
		# cut-out cards (bicycles, leaves, grilles) are seen from both sides
		group["material"] = _writer.material(number, key[1] or mask, mask, key[2] == 2, not lit, "sheer" if sheer else "")
		out.append(group)
	return out


static func _is_sheer(image: Image) -> bool:
	var data := image.get_data()
	var count := 0
	for at in range(3, data.size(), 4):
		count += int(data[at] > CLEAR and data[at] < 255 - CLEAR)
	return count > image.get_width() * image.get_height() * SHEER


func _write(step: Array) -> void:
	var groups: Dictionary = _groups.get(int(step[1]), {}) if step[1] != null else {}
	var more := {}
	if step[3] != null:
		var at: Array = step[3]
		more["translation"] = at
		for group: Dictionary in groups.values():
			group["places"] = group["places"].map(func(p: Array) -> Array: return [p[0] - at[0], p[1] - at[1], p[2] - at[2]])
	var parts := _parts(groups)
	# a mesh of the engine has 256 surfaces at most
	for n in ceili(parts.size() / 200.0) if step[4] else 1:
		var name := str(step[2]) if n == 0 else "%s_%d" % [step[2], n]
		_writer.node(name, {"mesh": _writer.mesh(name, parts.slice(200 * n, 200 * n + 200) if step[4] else parts)}.merged(more))


# Flat facades of the far skyline that float in the air.
func _without_cards(number: int, height: float, cards: Array) -> void:
	var groups: Dictionary = _groups[number]
	for key: Array in groups.keys():
		var bound: Array = key[0]
		if bound and cards.any(func(card: Array) -> bool: return card[0] == bound[0] and int(card[1]) == bound[1] and int(card[2]) == bound[2]):
			var kept := PackedInt32Array()
			var places: Array = groups[key]["places"]
			for k in range(0, places.size(), 3):
				if minf(minf(places[k][1], places[k + 1][1]), places[k + 2][1]) <= height:
					kept.append_array([k, k + 1, k + 2])
			groups[key]["numbers"] = kept
			if kept.is_empty():
				groups.erase(key)


static func _stands(part: Ninja.Part) -> Dictionary:
	var out := {"rotation": Rig._rest(part)}
	if not part.flags & 0x01:
		out["translation"] = part.place
	if not part.flags & 0x04:
		out["scale"] = part.size
	return out


# A tree with a node an object. A triangle belongs to the object that wrote its first corner and is brought into its space.
func _tree(source: Ninja, root: int, name: String, binding: Dictionary, top: int) -> void:
	var parts := source.tree(root)
	var worlds := Ninja.worlds(parts)
	var back := worlds.map(Ninja.inverse)
	var own := []
	for part in parts:
		own.append({})
	for strip in source.strips(parts):
		if strip.volume:
			continue
		var textured := binding.has(str(strip.texture))
		if textured:
			StripEdges.settle(strip, _image(binding[str(strip.texture)]).get_size())
		for k in range(0, strip.corners.size(), 3):
			var owner: int = strip.corners[k][4]
			var group := _group(own[owner], strip, binding)
			for corner: Array in strip.corners.slice(k, k + 3):
				group["places"].append(Ninja.point(back[owner], Ninja.point(worlds[corner[4]], corner[0])))
				group["sheet"].append(corner[2])
				group["colours"].append(Rig._colour(corner[3], strip.diffuse, textured, strip.clear))
	var nodes := []
	for i in parts.size():
		var title := "%s_%d" % [name, i]
		var more := _stands(parts[i])
		if own[i]:
			more["mesh"] = _writer.mesh(title, _parts(own[i]))
		nodes.append(_writer.node(title, more, nodes[parts[i].parent] if parts[i].parent >= 0 else top))


# A tree with one skin over its objects, the limbs of the people are joined to their bodies.
func _figure(source: Ninja, root: int, name: String, binding: Dictionary) -> void:
	var parts := source.tree(root)
	var worlds := Ninja.worlds(parts)
	var groups := {}
	for strip in source.strips(parts):
		if strip.volume or strip.corners.is_empty():
			continue
		var lit := not strip.own_light and strip.corners.all(func(corner: Array) -> bool: return corner[1] != null)
		var group := _group(groups, strip, binding, [lit])
		if not group.has("joints"):
			group.merge({"joints": [], "normals": [] if lit else null})
		for corner: Array in strip.corners:
			group["places"].append(Ninja.point(worlds[corner[4]], corner[0]))
			group["sheet"].append(corner[2])
			group["colours"].append(Rig._colour(corner[3], strip.diffuse, binding.has(str(strip.texture)), strip.clear))
			group["joints"].append(corner[4])
			if lit:
				group["normals"].append(Ninja.normal(worlds[corner[4]], corner[1]))
	# a parent of its own, or the engine makes one skeleton of all of them
	var holder := _writer.node("figure_" + name, {})
	var nodes := []
	for i in parts.size():
		nodes.append(_writer.node("%s_%d" % [name, i], _stands(parts[i]), nodes[parts[i].parent] if parts[i].parent >= 0 else holder))
	if groups:
		var skin := _writer.skin(nodes, worlds.map(Ninja.inverse))
		_writer.node(name, {"mesh": _writer.mesh(name, _parts(groups)), "skin": skin}, holder)
