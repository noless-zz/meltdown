extends RefCounted

## The move-only split of `hub_text.gd` (#2444, DEV-1): the hub text stays under 200 lines and
## what a station draws, the aim and the Workbench's faces sit in `HubTextDrawing`, which
## `HubText` extends, so every caller still reaches them on the hub text.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const MOVED: Array[String] = ["flips_pages", "flip", "page_shown", "show_on", "point_item", "back", "slot_at",
	"point_slot", "drawing", "ship_mounts", "point_mount", "fit_options", "point_option", "log_board", "select_slot", "shows_tree", "shows_locker"]


func _line_count(path: String) -> int:
	# A trailing newline adds one empty element.
	return FileAccess.get_file_as_string(path).split("\n").size() - 1


func test_hub_text_stays_under_200_lines() -> String:
	var lines: int = _line_count("res://meta/hub_text.gd")
	if lines >= 200:
		return "hub_text.gd has %d lines" % lines
	return ""


func test_the_moved_functions_live_in_hub_text_drawing() -> String:
	var text: String = FileAccess.get_file_as_string("res://meta/hub_text.gd")
	var drawing: String = FileAccess.get_file_as_string("res://meta/hub_text_drawing.gd")
	for method: String in MOVED:
		var wanted: String = "func %s(" % method
		if not drawing.contains(wanted):
			return "hub_text_drawing.gd lacks %s" % method
		if text.contains(wanted):
			return "hub_text.gd still has %s" % method
	return ""


func test_the_hub_text_still_answers_to_the_moved_functions() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	if not (hub is HubTextDrawing and hub is HubTextState):
		return "HubText no longer extends HubTextDrawing and HubTextState"
	for method: String in MOVED:
		if not hub.has_method(method):
			return "the hub text no longer has %s" % method
	return ""
