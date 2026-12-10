extends RefCounted

## Keeps `view/robot_look.gd` and `view/salvage_view.gd` under 260 lines
## (#2067), so skin follow-ups (SKN-1) have room to grow, and checks that what
## moved to `RobotLookFields` and `SalvageViewLook` is still reached through the
## original classes. A file of its own so `test_robot_look.gd` and
## `test_salvage_view.gd` keep their tests as they were.

const MAX_LINES: int = 260
const PINNED_FILES: Array[String] = ["res://view/robot_look.gd", "res://view/salvage_view.gd"]
const ROBOT_LOOK_FILE: String = "res://view/robot_look.json"


func test_robot_look_and_salvage_view_stay_under_260_lines() -> String:
	for path: String in PINNED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_moved_names_still_resolve_on_the_original_classes() -> String:
	if not (RobotLook.new() is RobotLookFields):
		return "RobotLook no longer extends RobotLookFields"
	if RobotLook.SHAPES != RobotLookFields.SHAPES or RobotView.SHAPES != RobotLook.SHAPES:
		return "RobotLook.SHAPES no longer reaches the moved list"
	if RobotLook._color("c", [0.2, 0.4, 0.6]) != "" or RobotLook._to_color([0.2, 0.4, 0.6]) != Color(0.2, 0.4, 0.6):
		return "RobotLook's colour checks no longer reach RobotLookFields"
	var view: SalvageView = SalvageView.new()
	var extends_look: bool = view is SalvageViewLook
	view.free()
	if not extends_look:
		return "SalvageView no longer extends SalvageViewLook"
	if SalvageView.SHAPES != SalvageViewLook.SHAPES or SalvageView.MODEL_KEY != SalvageViewLook.MODEL_KEY:
		return "SalvageView's look constants no longer reach SalvageViewLook"
	return ""


func test_shipped_look_files_parse_the_same_through_both_names() -> String:
	var robots: Dictionary = RobotLook.parse(FileAccess.get_file_as_string(ROBOT_LOOK_FILE))
	if robots.has("error"):
		return "%s rejected: %s" % [ROBOT_LOOK_FILE, robots["error"]]
	var text: String = FileAccess.get_file_as_string(SalvageView.DEFAULT_LOOK_FILE)
	var through_view: Dictionary = SalvageView.parse_look(text)
	if through_view.has("error"):
		return "%s rejected: %s" % [SalvageView.DEFAULT_LOOK_FILE, through_view["error"]]
	if through_view != SalvageViewLook.parse_look(text):
		return "SalvageView.parse_look and SalvageViewLook.parse_look disagree"
	return ""
