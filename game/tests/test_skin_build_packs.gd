extends RefCounted

## The skin packs in the build (#2759, SKN-1, SKN-3, decision record 0014).
## The loader reads a pack's PNGs as raw bytes, so a PNG under
## `res://data/skins` must be exported as it is: its `.png.import` holds
## `importer="keep"` (tools/ship_skin.py writes it). Without it Godot imports
## the PNG as a texture and the APK holds no raw file, so the pack would load
## on the PC and be refused on the headset. Every built-in pack must also pass
## the game's own loader.

const SCRATCH: String = "user://skin_build_packs_tests"


## Each problem with the PNGs of the packs under `root`, one line each.
static func keep_problems(root: String) -> Array[String]:
	var problems: Array[String] = []
	for id: String in SkinRoots.ids_in(root):
		var dir: String = root.path_join(id)
		for file: String in DirAccess.get_files_at(dir):
			if file.get_extension().to_lower() != "png":
				continue
			var import_path: String = dir.path_join(file + ".import")
			var config: ConfigFile = ConfigFile.new()
			if not FileAccess.file_exists(import_path) or config.load(import_path) != OK:
				problems.append("%s/%s has no %s.import" % [id, file, file])
			elif String(config.get_value("remap", "importer", "")) != "keep":
				problems.append("%s/%s is imported as a texture, not kept as it is" % [id, file])
	return problems


func test_built_in_pack_pictures_are_kept_as_they_are() -> String:
	var problems: Array[String] = keep_problems(Skins.ROOT)
	if not problems.is_empty():
		return "run tools/ship_skin.py on the pack: %s" % ", ".join(problems)
	return ""


func test_every_built_in_pack_loads() -> String:
	for id: String in SkinRoots.ids_in(Skins.ROOT):
		var pack: Dictionary = SkinPack.load_dir(Skins.ROOT.path_join(id), Skins.slot_list())
		if pack.has("error"):
			return "built-in pack %s refused: %s" % [id, pack["error"]]
	return ""


## #2787, SKN-4: the menu shows a shipped pack by its name, so each one reads as a
## name, not its id, and "<Skin label>: <name>" fits the dev menu's row.
func test_every_built_in_pack_has_a_shown_name_that_fits_the_menu_row() -> String:
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	var label: String = ""
	for entry: Dictionary in spec.entries:
		if entry["kind"] == DevMenuSpec.KIND_SKIN:
			label = str(entry["label"])
	if label == "":
		return "the shipped dev menu has no Skin entry"
	var ids: Array[String] = SkinRoots.ids_in(Skins.ROOT)
	if ids.size() < 6:
		return "expected default and the five recipe packs in the build, found %s" % str(ids)
	var problems: Array[String] = []
	for id: String in ids:
		var pack: Dictionary = SkinPack.read_manifest(Skins.ROOT.path_join(id), Skins.slot_list())
		if pack.has("error"):
			problems.append("%s refused: %s" % [id, pack["error"]])
			continue
		var name: String = str(pack["name"])
		if name == id:
			problems.append("%s is shown by its id" % id)
		var row: String = "%s: %s" % [label, name]
		if row.length() > spec.max_row_chars:
			problems.append("\"%s\" is over %d characters" % [row, spec.max_row_chars])
	return "" if problems.is_empty() else ", ".join(problems)


func test_a_png_without_a_keep_import_is_found() -> String:
	_clear(SCRATCH)
	DirAccess.make_dir_recursive_absolute(SCRATCH.path_join("kept"))
	DirAccess.make_dir_recursive_absolute(SCRATCH.path_join("plain"))
	_write(SCRATCH.path_join("kept/a.png"), "png")
	_write(SCRATCH.path_join("kept/a.png.import"), "[remap]\n\nimporter=\"keep\"\n")
	_write(SCRATCH.path_join("plain/b.png"), "png")
	_write(SCRATCH.path_join("plain/c.png"), "png")
	_write(SCRATCH.path_join("plain/c.png.import"), "[remap]\n\nimporter=\"texture\"\n")
	var problems: Array[String] = keep_problems(SCRATCH)
	_clear(SCRATCH)
	if problems.size() != 2:
		return "expected the two plain PNGs to be named, got %s" % str(problems)
	if not problems[0].begins_with("plain/b.png has no") or not problems[1].begins_with("plain/c.png is imported"):
		return "unexpected lines: %s" % str(problems)
	return ""


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
