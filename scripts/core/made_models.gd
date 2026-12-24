class_name MadeModels
extends Node
# Makes the model files of the characters, the stages (stage_model.gd) and those with a recipe (recipe_model.gd) out of the archives of
# the game, on a thread, and keeps them in user:// for the next start.
# Until one is there the exported file is used, or it is made at once when there is none.

const FOLDER := "user://models"
const CHARACTERS := "models/skaters/"
const KINDS := ["", "far", "face"]
const STAGES := ["1", "2", "3", "5", "6"]
const VERSION := 2                     # another one when what is made changes

static var _folder := ""
static var _making := Mutex.new()      # a stage takes long: who asks for one that is being made waits for it

var _task := -1
var _leaving := false


func _ready() -> void:
	if there():
		_task = WorkerThreadPool.add_task(_make_all.bind(Assets.json("skaters").get("skaters", []), Assets.json("models")))


func _exit_tree() -> void:
	_leaving = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _make_all(characters: Array, recipes: Dictionary) -> void:
	for character: Dictionary in characters:
		if _leaving:
			return
		_make(character)
	var maker := RecipeModel.new()
	for file: String in recipes:
		if _leaving:
			return
		if not FileAccess.file_exists(kept(file)):
			_keep(kept(file), maker.made(recipes[file]))
	for stage: String in STAGES:
		if _leaving:
			return
		_make_stage(stage)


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
	return _folder.path_join(relative.trim_prefix("models/"))


## The file to read a model from.
static func path(relative: String) -> String:
	var exported := Assets.path(relative)
	var recipes: Dictionary = Assets.json("models")
	var stage := relative.trim_prefix("models/stage").trim_suffix(".glb").trim_suffix("_zones")
	if not (relative.begins_with(CHARACTERS) or recipes.has(relative) or stage in STAGES) or not there():
		return exported
	var made := kept(relative)
	if FileAccess.file_exists(made):
		return made
	if FileAccess.file_exists(exported):
		return exported
	if stage in STAGES:
		_make_stage(stage)
		return made
	if recipes.has(relative):
		_keep(made, RecipeModel.new().made(recipes[relative]))
		return made
	for character: Dictionary in Assets.json("skaters").get("skaters", []):
		if relative.get_basename() in KINDS.map(func(kind: String) -> String: return _name(character, kind)):
			_make(character)
	return made


static func _name(character: Dictionary, kind: String) -> String:
	return CHARACTERS + str(character["name"]) + ("_" + kind if kind else "")


static func _make(character: Dictionary) -> void:
	var wanted := KINDS.filter(func(kind: String) -> bool: return not FileAccess.file_exists(kept(_name(character, kind) + ".glb")))
	if wanted.is_empty() or not character.has("member"):
		return
	var model := CharacterModel.new(int(character["member"]))
	for kind: String in wanted:
		_keep(kept(_name(character, kind) + ".glb"), model.made(str(character["name"]), kind))


# The model comes last: once it is there a stage without closed bodies is known to have none.
static func _make_stage(stage: String) -> void:
	var file := kept("models/stage%s.glb" % stage)
	var recipe := Assets.path("recipes/stage%s.json" % stage)
	_making.lock()
	if FileAccess.file_exists(recipe) and not FileAccess.file_exists(file):
		var model := StageModel.new(JSON.parse_string(FileAccess.get_file_as_string(recipe)))
		var bytes := model.made()
		_keep(kept("models/stage%s_zones.glb" % stage), model.zones())
		_keep(file, bytes)
	_making.unlock()


# A file has its own name only when all of it is written; who wears a mask has no face.
static func _keep(file: String, bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var half := "%s.%d.%d" % [file, OS.get_process_id(), OS.get_thread_caller_id()]
	var out := FileAccess.open(half, FileAccess.WRITE)
	var whole := out != null and out.store_buffer(bytes)
	if out:
		out.close()
	if out and (not whole or DirAccess.rename_absolute(half, file) != OK):
		DirAccess.remove_absolute(half)
