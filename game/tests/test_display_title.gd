extends RefCounted

## NAM-1: the display title is one setting, and everything else uses the
## codename `meltdown` (#1618). The title lives in `application/config/name`
## in project.godot; export presets leave their name fields empty so each
## build takes it from there (Godot's Android export falls back to the project
## name when `package/name` is empty). Whether "Descent" may stay in the title
## is NAM-2's question for M9; these checks only keep it in one place.

const PROJECT_PATH: String = "res://project.godot"
const PRESETS_PATH: String = "res://export_presets.cfg"
const TITLE_SETTING: String = "application/config/name"
const PACKAGE_ID: String = "io.github.nolesszz.meltdown"
const CODENAME: String = "meltdown"

## Export preset options that name the app. Godot uses the project name when
## they are empty; a value here would be a second copy of the title.
const PRESET_NAME_OPTIONS: Array[String] = ["package/name", "application/product_name", "application/file_description"]

## File types that could carry a hard-coded copy of the title or a save path.
const TEXT_EXTENSIONS: Array[String] = ["gd", "json", "tscn", "tres", "cfg"]

## Folders left out of the save-name scan: tests and acceptance checks write
## scratch files of their own, not the player's saves.
const NOT_SAVES: Array[String] = ["res://tests", "res://acceptance"]


static func _title() -> String:
	return str(ProjectSettings.get_setting(TITLE_SETTING, ""))


static func _presets() -> ConfigFile:
	var config: ConfigFile = ConfigFile.new()
	if config.load(PRESETS_PATH) != OK:
		return null
	return config


## Every text file under `folder` whose extension is in TEXT_EXTENSIONS,
## sorted, skipping hidden folders such as `.godot`.
static func _text_files(folder: String) -> Array[String]:
	var found: Array[String] = []
	var dir: DirAccess = DirAccess.open(folder)
	if dir == null:
		return found
	var files: PackedStringArray = dir.get_files()
	files.sort()
	for file: String in files:
		if TEXT_EXTENSIONS.has(file.get_extension()):
			found.append(folder.path_join(file))
	var folders: PackedStringArray = dir.get_directories()
	folders.sort()
	for sub: String in folders:
		if not sub.begins_with("."):
			found.append_array(_text_files(folder.path_join(sub)))
	return found


func test_the_project_holds_the_title() -> String:
	if _title() == "":
		return "project.godot sets no %s" % TITLE_SETTING
	return ""


func test_no_export_preset_names_the_app() -> String:
	var config: ConfigFile = _presets()
	if config == null:
		return "could not read %s" % PRESETS_PATH
	for section: String in config.get_sections():
		if not section.ends_with(".options"):
			continue
		for option: String in PRESET_NAME_OPTIONS:
			var value: String = str(config.get_value(section, option, ""))
			if value != "":
				return "%s sets %s to '%s'; leave it empty so the build takes %s" % [section, option, value, TITLE_SETTING]
	return ""


## The title string itself appears in project.godot and nowhere else, so a
## later rename touches one line. Tests are skipped: this file names nothing,
## but a fixture might. If M9 picks the bare fallback title "Meltdown"
## (record 0001), this check will also meet the meltdown event's own label in
## `xr/status_panel.gd` and needs a narrower match then.
func test_the_title_is_written_in_one_place() -> String:
	var title: String = _title()
	if title == "":
		return "project.godot sets no %s" % TITLE_SETTING
	var quoted: String = "\"%s\"" % title
	for path: String in _text_files("res://"):
		if path == PROJECT_PATH or path.begins_with("res://tests/"):
			continue
		if FileAccess.get_file_as_string(path).contains(quoted):
			return "%s repeats the title %s; read %s instead" % [path, quoted, TITLE_SETTING]
	return ""


func test_the_android_package_is_the_codename() -> String:
	var config: ConfigFile = _presets()
	if config == null:
		return "could not read %s" % PRESETS_PATH
	var android: int = 0
	for section: String in config.get_sections():
		if section.ends_with(".options") or str(config.get_value(section, "platform", "")) != "Android":
			continue
		android += 1
		var package: String = str(config.get_value(section + ".options", "package/unique_name", ""))
		if package != PACKAGE_ID:
			return "%s has package '%s', not %s" % [section, package, PACKAGE_ID]
	if android == 0:
		return "no Android preset"
	return ""


## Every `user://` path written in the game's own code names the codename, so
## the save files stay `meltdown_*` whatever the title becomes.
func test_save_files_use_the_codename() -> String:
	var pattern: RegEx = RegEx.create_from_string("\"(user://[^\"]*)\"")
	var seen: int = 0
	for path: String in _text_files("res://"):
		var skipped: bool = false
		for folder: String in NOT_SAVES:
			if path.begins_with(folder + "/"):
				skipped = true
		if skipped:
			continue
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(path)):
			seen += 1
			var save: String = found.get_string(1)
			if not save.trim_prefix("user://").contains(CODENAME):
				return "%s saves to %s, which does not name %s" % [path, save, CODENAME]
	if seen == 0:
		return "found no user:// paths; the scan is broken"
	return ""
