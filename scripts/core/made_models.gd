class_name MadeModels
extends Node
# Makes the model files of the characters out of the archives of the game, on a thread, and keeps them in user:// for the next start.
# Until one is there the exported file is used, or it is made at once when there is none.

const FOLDER := "user://models"
const CHARACTERS := "models/skaters/"
const KINDS := ["", "far", "face"]
const VERSION := 1                     # another one when what is made changes

static var _folder := ""

var _task := -1
var _leaving := false


func _ready() -> void:
	var characters: Array = Assets.json("skaters").get("skaters", [])
	if there():
		_task = WorkerThreadPool.add_task(_make_all.bind(characters))


func _exit_tree() -> void:
	_leaving = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _make_all(characters: Array) -> void:
	for character: Dictionary in characters:
		if _leaving:
			return
		_make(character)


static func there() -> bool:
	return FileAccess.file_exists(_archive())


static func _archive() -> String:
	return Archives.folder().path_join(Archives.data(CharacterModel.ARCHIVE))


## Where the made file is, another folder for every release.
static func kept(relative: String) -> String:
	if _folder == "":
		var archive := _archive()
		var file := FileAccess.open(archive, FileAccess.READ)
		_folder = FOLDER.path_join("%x" % hash([VERSION, archive, FileAccess.get_modified_time(archive), file.get_length() if file else 0]))
	return _folder.path_join(relative.get_file())


## The file to read a model from.
static func path(relative: String) -> String:
	var exported := Assets.path(relative)
	if not relative.begins_with(CHARACTERS) or not there():
		return exported
	var made := kept(relative)
	if FileAccess.file_exists(made):
		return made
	if FileAccess.file_exists(exported):
		return exported
	for character: Dictionary in Assets.json("skaters").get("skaters", []):
		if relative.get_file().get_basename() in KINDS.map(func(kind: String) -> String: return _name(character, kind)):
			_make(character)
	return made


static func _name(character: Dictionary, kind: String) -> String:
	return str(character["name"]) + ("_" + kind if kind else "")


static func _make(character: Dictionary) -> void:
	var wanted := KINDS.filter(func(kind: String) -> bool: return not FileAccess.file_exists(kept(_name(character, kind) + ".glb")))
	if wanted.is_empty() or not character.has("member"):
		return
	DirAccess.make_dir_recursive_absolute(_folder)
	var model := CharacterModel.new(int(character["member"]))
	for kind: String in wanted:
		var bytes := model.made(str(character["name"]), kind)
		# under its own name only when all of it is written; who wears a mask has no face
		var file := kept(_name(character, kind) + ".glb")
		var half := "%s.%d.%d" % [file, OS.get_process_id(), OS.get_thread_caller_id()]
		if not bytes.is_empty():
			var out := FileAccess.open(half, FileAccess.WRITE)
			var whole := out != null and out.store_buffer(bytes)
			if out:
				out.close()
			if out and (not whole or DirAccess.rename_absolute(half, file) != OK):
				DirAccess.remove_absolute(half)
