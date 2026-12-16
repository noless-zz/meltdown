extends RefCounted

## The move-only split of `main.gd` (#2490, DEV-1): the scene script stays under 200 lines and
## its start-up and per-frame work sit in `MainStart` and `MainFrame`.


func _line_count(path: String) -> int:
	# A trailing newline adds one empty element.
	return FileAccess.get_file_as_string(path).split("\n").size() - 1


func test_main_stays_under_200_lines() -> String:
	var lines: int = _line_count("res://main.gd")
	if lines >= 200:
		return "main.gd has %d lines" % lines
	return ""


func test_the_moved_functions_live_in_main_start_and_main_frame() -> String:
	var start: String = FileAccess.get_file_as_string("res://main_start.gd")
	var frame: String = FileAccess.get_file_as_string("res://main_frame.gd")
	for wanted: String in ["static func wire(main: MainScene)"]:
		if not start.contains(wanted):
			return "main_start.gd lacks %s" % wanted
	for wanted: String in ["static func apply_controls(main: MainScene", "static func advance_frame(main: MainScene",
			"static func end_one_tick_if_flown(main: MainScene)"]:
		if not frame.contains(wanted):
			return "main_frame.gd lacks %s" % wanted
	if FileAccess.get_file_as_string("res://main.gd").contains("func _end_one_tick_if_flown"):
		return "main.gd still has _end_one_tick_if_flown"
	return ""


func test_the_scene_still_reaches_the_moved_functions() -> String:
	var main: MainScene = (load("res://main.gd") as GDScript).new() as MainScene
	var missing: Array[String] = []
	for method: String in ["apply_controls", "advance_frame", "sample_controls", "restart_level", "use_level"]:
		if not main.has_method(method):
			missing.append(method)
	main.free()
	if not missing.is_empty():
		return "main.gd no longer has %s" % ", ".join(missing)
	return ""
