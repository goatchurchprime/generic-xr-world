extends SceneTree

# Keep shared scripts and the nameplate in the base. These two avatar folders
# contain a scene plus imported models/textures, with no per-avatar scripts.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var pack := PCKPacker.new()
	var files := PackedStringArray([args[0]])
	if not _collect_imports(args[0].get_base_dir(), files):
		quit(1)
		return
	files.sort()
	if pack.pck_start(args[1]) != OK:
		quit(1)
		return
	var uids := {}
	for path in files:
		if not path.begins_with("res://.godot/"):
			var source := path.trim_suffix(".import")
			var uid := ResourceLoader.get_resource_uid(source)
			if uid != ResourceUID.INVALID_ID:
				uids[ResourceUID.id_to_text(uid)] = source
		if pack.add_file(path, path) != OK:
			push_error("Cannot pack " + path)
			quit(1)
			return
	var index := FileAccess.open(args[1] + ".json", FileAccess.WRITE)
	index.store_string(JSON.stringify(uids))
	index.close()
	quit(pack.flush())


func _collect_imports(folder: String, files: PackedStringArray) -> bool:
	for subdir in DirAccess.get_directories_at(folder):
		if not _collect_imports(folder.path_join(subdir), files):
			return false
	for filename in DirAccess.get_files_at(folder):
		var path := folder.path_join(filename)
		if filename.ends_with(".tres"):
			files.append(path)
		if filename.ends_with(".import"):
			var config := ConfigFile.new()
			if config.load(path) != OK or not config.has_section_key("deps", "dest_files"):
				push_error("Invalid import: " + path)
				return false
			files.append(path)
			files.append_array(PackedStringArray(config.get_value("deps", "dest_files")))
	return true
