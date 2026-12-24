class_name CharacterModel
extends RefCounted
# Makes the models of a character out of PLAYER.AFS: a container with trees and motions and after it one with the textures
# (docs/formats.md). The record of the character is at the third word of the first one.

const ARCHIVE := "PLAYER.AFS"
const MOTIONS := 176
const BODY := 1                        # kinds of the first table: a tree, the motions of the first tree
const MOVES := 3

var _source: Ninja
var _looks: Ninja
var _pack: PackedByteArray
var _places := {}                      # for each texture by its address [number, from, end]
var _images := {}
var _record: int


func _init(member: int) -> void:
	var file := Archives.data(ARCHIVE)
	var big := Archives.high_first()
	_source = Ninja.new(Archives.member(file, member), 0, big)
	_pack = Archives.member(file, member + 1)
	_looks = Ninja.new(_pack, 0, big)
	_record = _source.u32(8)
	var places := Pvr.places(_pack)
	for n in places.size():
		# an address is the one of the block before the picture, 16 bytes
		_places[_start(places[n][0])] = [n, places[n][0], places[n][1]]


func _start(at: int) -> int:
	while _pack.decode_u32(at) != 0x58494247:
		at -= 4
	return at


## The bytes of a model file: the figure with its motions, "far" the simpler one of a rival far away, "face" the eyes and the mouth.
func made(name: String, kind := "") -> PackedByteArray:
	var rig := Rig.new(_source)
	match kind:
		"far":
			rig.body(_source.tree(_source.u32(_record + 0x14)), _picture_of.bind(_pictures(0x14)), name)
		"face":
			var root := _source.u32(_record + 0x54)
			var parts: Array[Ninja.Part] = _source.tree(root) if root else ([] as Array[Ninja.Part])
			if parts.is_empty():
				return PackedByteArray()
			var nodes := rig.body(parts, _picture_of.bind(_pictures(0x54)), name)
			var at := _source.u32(_record + 0x68)
			rig.motions(parts, nodes, range(3).map(func(k: int) -> Dictionary: return _source.motion(_source.u32(at + 4 * k), parts.size())))
		_:
			var parts := _source.tree(_first(BODY))
			var nodes := rig.body(parts, _picture_of.bind(_pictures(0x04)), name)
			var shadow := _source.u32(_record + 0x44)
			if shadow:
				rig.shadow(_source.tree(shadow), nodes, name)
			rig.motions(parts, nodes, _motions(parts.size()))
	# the parts that change their look are found by the number of the picture
	var shown := rig.writer.pictures.keys()
	for material: Dictionary in rig.writer.materials:
		var look: Dictionary = material["pbrMetallicRoughness"]
		if look.has("baseColorTexture") and not material.has("name"):
			material["name"] = "picture_%d" % shown[look["baseColorTexture"]["index"]][0]
	return rig.writer.bytes()


func _first(kind: int) -> int:
	var at := _source.u32(4)
	while _source.u32(at) != 0:
		if _source.u32(at) == kind:
			return _source.u32(at + 4)
		at += 8
	return 0


func _motions(parts: int) -> Array:
	var out := []
	var at := _first(MOVES)
	while at and out.size() < MOTIONS:
		var move := _source.motion(_source.u32(at + 4 * out.size()), parts)
		if move.is_empty():
			break
		out.append(move)
	return out


# The textures of a part, by the word of the record that names them.
func _pictures(at: int) -> Array:
	var place := _looks.u32(_looks.u32(8) + at)
	return range(_looks.u32(place + 4)).map(func(k: int) -> int: return _looks.u32(place + 8 + 4 * k)) if place else []


func _picture_of(texture: int, slots: Array) -> Array:
	if texture >= slots.size() or not _places.has(slots[texture]):
		return []
	var place: Array = _places[slots[texture]]
	if not _images.has(place[0]):
		_images[place[0]] = Pvr.image(_pack, place[1], place[2])
	return [place[0], _images[place[0]], _images[place[0]].detect_alpha() != Image.ALPHA_NONE]
