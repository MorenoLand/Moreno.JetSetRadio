extends SceneTree
# Loads every script of the project (a parse error shows up here), every exported model and the main scene, and checks that the scene builds.
# Run: redot --headless --path . -s res://tests/smoke_boot.gd


func _initialize() -> void:
	var failed := 0
	for path in _files("res://scripts", ".gd"):
		var script: Script = load(path)
		if script == null or not script.can_instantiate():
			push_error("%s did not load" % path)
			failed += 1
	var models := _files(Assets.path("models"), ".glb")
	print("%d models" % models.size())
	for path: String in models:
		var model := Assets.model("models/" + path.trim_prefix(Assets.path("models") + "/"))
		if model == null or model.get_child_count() == 0:
			push_error("%s did not load" % path.get_file())
			failed += 1
		if model:
			model.free()
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		push_error("scenes/main.tscn did not load")
		quit(1)
		return
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	var ok := main.get_child_count() > 0 and not models.is_empty() and failed == 0
	print("smoke_boot: ", "ok" if ok else "FAILED")
	quit(0 if ok else 1)


func _files(folder: String, ending: String) -> Array:
	var found := []
	var dir := DirAccess.open(folder)
	if dir == null:
		return found
	for name in dir.get_files():
		if name.ends_with(ending):
			found.append(folder + "/" + name)
	for sub in dir.get_directories():
		found.append_array(_files(folder + "/" + sub, ending))
	return found
