class_name RecipeModel
extends RefCounted
# Makes a model out of the archives by its recipe in assets/models.json (tools/recipe.py): the trees, shadows and motions it has and
# where they are.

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
				var parts := source.tree(int(step[2]))
				bodies[number] = [parts, rigs.body(parts, _picture_of.bind(step[4]), step[3], step[5] if step.size() > 5 else [])]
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
			"clip":
				var body: Array = bodies[int(step[1])]
				rigs.clip(body[0], body[1], _motion(step[3], _source(step[2]), body[0].size()), step[4])
	return rigs.writer.bytes() if rigs else PackedByteArray()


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
	var pack := [known[1], int(known[2])]
	var place := pack + [int(known[3])]
	if not _images.has(place):
		if not _packs.has(pack):
			var data := Archives.member(Archives.data(pack[0]), pack[1])
			_packs[pack] = [data, Pvr.places(data)]
		var at: Array = _packs[pack][1][place[2]]
		_images[place] = Pvr.image(_packs[pack][0], at[0], at[1])
	return [int(known[0]), _images[place], known[4] != 0.0]
