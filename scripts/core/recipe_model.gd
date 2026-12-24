class_name RecipeModel
extends RefCounted
# Makes a model, or the letters of the graffiti, out of the archives by its recipe in assets/models.json (tools/recipe.py): the trees,
# shadows and motions it has and where they are.

var _sources := {}
var _packs := {}
var _images := {}


## The bytes of the model file. The archives that were read stay for the next one.
func made(steps: Array) -> PackedByteArray:
	var rigs: Rig = null
	var bodies := {}
	for number in steps.size():
		var step: Array = steps[number]
		match step[0]:
			"body":
				var source := _source(step[1])
				rigs = Rig.new(source, rigs.writer if rigs else GlbWriter.new())
				var parts := source.tree(_address(source, step[2], 0))
				if parts.is_empty():
					return PackedByteArray()
				bodies[number] = [parts, rigs.body(parts, _picture_of.bind(step[4]), step[3], step[5] if step.size() > 5 else [], step[6] if step.size() > 6 else "")]
			"shadow":
				var source := _source(step[2])
				Rig.new(source, rigs.writer).shadow(source.tree(int(step[3])), bodies[int(step[1])][1], step[4])
			"names":
				for material: String in step[1]:
					rigs.writer.materials[int(material)]["name"] = step[1][material]
			"moves":
				var source := _source(step[2])
				var body: Array = bodies[int(step[1])]
				rigs.motions(body[0], body[1], step[3].map(_motion.bind(source, body[0].size())))
			"shot":
				var rows := []
				for row: Array in step[3]:
					var body: Array = bodies[int(row[0])]
					var move := _source(row[1]).keyed(_address(_source(row[1]), row[2], 4), body[0].size())
					if move.is_empty():
						return PackedByteArray()
					rows.append([body[0], body[1], move, row[3] != 0.0])
				rigs.shot(step[1], int(step[2]), rows)
			"letters":
				return _letters(step[1])
			"items":
				rigs = Rig.new(_source(step[1]))
				_items(rigs.writer, _source(step[1]), _image(step[2][0], int(step[2][1]), int(step[2][2])), step[3])
			"clip":
				var body: Array = bodies[int(step[1])]
				rigs.clip(body[0], body[1], _motion(step[3], _source(step[2]), body[0].size()), step[4])
	return rigs.writer.bytes() if rigs else PackedByteArray()


# An object of a shot of the story is found by the two numbers (tools/story.py): its tree comes first, then its motion.
static func _address(source: Ninja, at: Variant, field: int) -> int:
	if at is not Array:
		return int(at)
	var shot := source.u32(source.u32(source.base + 4) + 4 * int(at[0]))
	return source.u32(source.u32(source.u32(shot + 8) + 4 * int(at[1])) + field)


static func _motion(at: Variant, source: Ninja, parts: int) -> Dictionary:
	return source.keyed(int(at[0]), parts) if at is Array else source.motion(int(at), parts)


func _source(place: Array) -> Ninja:
	if not _sources.has(place):
		_sources[place] = Ninja.new(Archives.member(Archives.data(place[0]), int(place[1])), int(place[2]), Archives.high_first())
	return _sources[place]


func _picture_of(texture: int, pictures: Dictionary) -> Array:
	var known: Array = pictures.get(str(texture), [])
	if known.is_empty():
		return []
	return [int(known[0]), _image(known[1], int(known[2]), int(known[3])), known[4] != 0.0]


func _image(archive: String, member: int, number: int) -> Image:
	var pack := [archive, member]
	var place := pack + [number]
	if not _images.has(place):
		if not _packs.has(pack):
			var data := Archives.member(Archives.data(pack[0]), pack[1])
			_packs[pack] = [data, Pvr.places(data)]
		var at: Array = _packs[pack][1][place[2]]
		_images[place] = Pvr.image(_packs[pack][0], at[0], at[1])
	return _images[place]


# The shapes of a letter share their strips: for each part the corners in every shape, their places on the picture and the triangles.
func _letters(rows: Array) -> PackedByteArray:
	var out := PackedByteArray()
	for row: Array in rows:
		var source := _source(row[0])
		var trees: Array = row[1].map(func(root: float) -> Array: return source.tree(int(root)))
		for number in trees[0].size():
			if not trees[0][number].model:
				continue
			var shapes := trees.map(func(tree: Array) -> Dictionary: return source.corners(tree[number].model))
			# the shapes have their corners in the same order, whatever numbers they give them
			var numbers: Array = shapes[0].keys()
			numbers.sort()
			var rows_of := shapes.map(func(shape: Dictionary) -> Array:
				var keys := shape.keys()
				keys.sort()
				return keys.map(func(key: int) -> Array: return shape[key]))
			for strip in source.numbered(trees[0][number].model, numbers):
				var places := {}
				var triangles := PackedInt32Array()
				for corner: Array in strip.corners:
					var key := [corner[0], corner[2]]
					if not places.has(key):
						places[key] = places.size()
					triangles.append(places[key])
				var values := PackedFloat32Array()
				for shape: Array in rows_of:
					for key: Array in places:
						values.append_array(shape[numbers.bsearch(key[0])])
				for key: Array in places:
					values.append_array(key[1])
				out.append_array(values.to_byte_array())
				out.append_array(triangles.to_byte_array())
	return out


# The cans and what lies about, each a mesh of its own that turns; a part without a picture has a colour of its own.
static func _items(writer: GlbWriter, source: Ninja, image: Image, rows: Array) -> void:
	var mask := image.detect_alpha() != Image.ALPHA_NONE
	var materials := {0: writer.material(writer.picture(-1, image), true, mask), -1: writer.material(-1, false, false)}
	for n in rows.size():
		var parts := source.tree(int(rows[n][1]))
		var worlds := Ninja.worlds(parts)
		var groups := {}
		for strip in source.strips(parts):
			if strip.volume or strip.corners.is_empty():
				continue
			var sheet := StripEdges.settle(strip, image.get_size()) if strip.texture >= 0 else -1
			if not materials.has(sheet):
				var laid := StripEdges.mirrored(image, sheet) if sheet & (StripEdges.ACROSS | StripEdges.DOWN) else image
				materials[sheet] = writer.material(writer.picture(sheet, laid, sheet == StripEdges.HELD), true, mask)
			if not groups.has(sheet):
				groups[sheet] = {"places": [], "sheet": [], "colours": PackedInt32Array(), "material": materials[sheet]}
			for corner: Array in strip.corners:
				groups[sheet]["places"].append(Ninja.point(worlds[corner[4]], corner[0]))
				groups[sheet]["sheet"].append(corner[2])
				groups[sheet]["colours"].append(Rig._colour(corner[3], strip.diffuse, strip.texture >= 0, strip.clear))
		var node := writer.node(rows[n][0], {"mesh": writer.mesh(rows[n][0], groups.values())})
		if int(rows[n][2]):
			var turns := Rig._turns(source.motion(int(rows[n][2]), 1)["entries"][0]["turn"], parts[0].flags)
			# the game starts again at the first frame after the last, so the loop is as long as the motion
			var first: Array = turns[0]
			var last: Array = turns[-1]
			turns.append(first if first[0] * last[0] + first[1] * last[1] + first[2] * last[2] + first[3] * last[3] >= 0.0 else first.map(func(v: float) -> float: return -v))
			writer.animation("spin%d" % n, [[node, "rotation", turns]], Rig.FRAMES)
