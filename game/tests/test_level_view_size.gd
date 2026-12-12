extends RefCounted

## Keeps `view/level_view.gd` and `tests/test_level_visibility.gd` under 260
## lines (#2147), since themes and room-and-portal work grow the level drawing
## (GFX-3, DEV-1), and checks that the reading moved to `LevelViewParts` is
## still reached through `LevelView`. A file of its own so the level view's
## tests keep their methods as they were.

const MAX_LINES: int = 260
const PATHS: Array[String] = ["res://view/level_view.gd", "res://tests/test_level_visibility.gd"]


func test_the_level_view_files_stay_under_260_lines() -> String:
	for path: String in PATHS:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_the_level_view_still_answers_for_its_parts() -> String:
	var view: LevelView = LevelView.new()
	var result: String = ""
	if not view is LevelViewParts:
		result = "LevelView no longer extends LevelViewParts"
	elif LevelView.WALLS_NAME != "Walls" or LevelView.BEVELS_NAME != "Bevels":
		result = "the box part names changed in the move"
	elif view.box_count() != 0 or view.box_node(0) != null or view.walls_of(0) != null \
			or view.bevels_of(0) != null or view.surfaces_of(0) != 0:
		result = "a view with nothing built reports a box"
	elif view.visibility() != null or view.ambient_bake() != null or view.shown_boxes() == null:
		result = "a new view's visibility, bake or shown boxes changed in the move"
	elif not view.quads().is_empty() or not view.frames().is_empty() or not view.bevels().is_empty() \
			or view.wall_pieces() != 0:
		result = "a new view already holds quads"
	view.free()
	return result
