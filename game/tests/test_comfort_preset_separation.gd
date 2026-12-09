extends RefCounted

## The comfort presets stay apart from the simulation (CMF-6, ARC-3): neither
## the preset script nor a preset file names anything in `core/`, and no field
## holds a simulation quantity. Split from `test_comfort_preset.gd` (#2033).

const Table := preload("res://tests/test_comfort_preset.gd")
const CORE_DIR: String = "res://core"
## Simulation quantities a comfort preset must never hold (CMF-6).
const SIM_WORDS: Array[String] = ["speed", "damage", "timer", "health", "energy", "thrust"]


func test_presets_reference_nothing_in_core() -> String:
	var core_names: Array[String] = _core_class_names()
	if not core_names.has("Sim"):
		return "core classes were not read"
	var sources: Dictionary[String, String] = {
		Table.PRESET_SCRIPT: FileAccess.get_file_as_string(Table.PRESET_SCRIPT)}
	for preset_name: String in Table.new().expected:
		var file_path: String = Table.preset_path(preset_name)
		sources[file_path] = FileAccess.get_file_as_string(file_path)
	for path: String in sources:
		var text: String = sources[path]
		if text.is_empty():
			return "%s could not be read" % path
		if text.contains(CORE_DIR):
			return "%s refers to %s" % [path, CORE_DIR]
		for core_name: String in core_names:
			if RegEx.create_from_string("\\b%s\\b" % core_name).search(text) != null:
				return "%s refers to the core class %s" % [path, core_name]
	return ""


func test_preset_fields_hold_no_simulation_value() -> String:
	for field: String in Table.field_names():
		for word: String in SIM_WORDS:
			if field.contains(word):
				return "ComfortPreset.%s looks like a simulation value (%s)" % [field, word]
	return ""


static func _core_class_names() -> Array[String]:
	var names: Array[String] = []
	var dir: DirAccess = DirAccess.open(CORE_DIR)
	if dir == null:
		return names
	var declares: RegEx = RegEx.create_from_string("(?m)^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			var found: RegExMatch = declares.search(FileAccess.get_file_as_string(CORE_DIR.path_join(file)))
			if found != null:
				names.append(found.get_string(1))
	return names
