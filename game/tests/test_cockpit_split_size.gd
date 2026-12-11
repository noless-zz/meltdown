extends RefCounted

## Keeps `xr/cockpit_frame.gd` and `xr/cockpit_spec.gd` under 260 lines
## (#2080, DEV-1), so the next cockpit change has room, and checks the parts
## moved to `CockpitFrameShapes` and `CockpitSpecKeys` are still reached through
## the original classes. A file of its own so the cockpit tests keep their tests
## as they were.

const MAX_LINES: int = 260
const FILES: Array[String] = ["res://xr/cockpit_frame.gd", "res://xr/cockpit_spec.gd"]
const COCKPIT_DIR: String = "res://xr/cockpits/"


func test_frame_and_spec_files_stay_under_260_lines() -> String:
	for path: String in FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_the_moved_spec_parts_are_still_reached_through_cockpit_spec() -> String:
	var spec: CockpitSpec = CockpitSpec.new()
	if not (spec is CockpitSpecKeys):
		return "CockpitSpec no longer extends CockpitSpecKeys"
	if CockpitSpec.KEYS != CockpitSpecKeys.KEYS or CockpitSpec.RANGES != CockpitSpecKeys.RANGES:
		return "CockpitSpec.KEYS or RANGES is not the base's"
	if CockpitSpec.MIN_GLASS_TRANSMISSION != 0.8 or CockpitSpec.GLASS_TINT_KEY != "glass_tint":
		return "a moved constant changed value"
	if CockpitSpec.SHAPE_DISTANCE_KEYS.size() != 3 or CockpitSpec.COLOR_KEYS.size() != 2:
		return "a moved key list changed"
	if not CockpitSpec._is_number(1) or CockpitSpec._is_number(true):
		return "_is_number no longer tells numbers from bools"
	if CockpitSpec._color_error([0.1, 0.2, 0.3]) != "" or CockpitSpec._color_error([1, 2]) == "":
		return "_color_error no longer checks colours"
	return ""


func test_every_cockpit_file_still_builds_through_the_moved_shapes() -> String:
	var names: PackedStringArray = DirAccess.get_files_at(COCKPIT_DIR)
	var built: int = 0
	for file_name: String in names:
		if not file_name.ends_with(".json"):
			continue
		var spec: CockpitSpec = CockpitSpec.load_file(COCKPIT_DIR + file_name)
		if spec.error != "":
			return spec.error
		var frame: CockpitFrame = CockpitFrame.new(spec)
		var failure: String = _shapes_failure(frame, file_name)
		frame.free()
		if failure != "":
			return failure
		built += 1
	if built < 4:
		return "only %d cockpit files were built, not 4" % built
	return ""


func _shapes_failure(frame: CockpitFrame, file_name: String) -> String:
	if not (frame is CockpitFrameShapes):
		return "CockpitFrame no longer extends CockpitFrameShapes"
	if CockpitFrame.CELL_DEG != CockpitFrameShapes.CELL_DEG or CockpitFrame.OVERLAP != 1.05:
		return "CockpitFrame.CELL_DEG or OVERLAP is not the base's"
	var parts: Dictionary[String, Vector2] = {
		"Ledge": frame.ledge_band(), "Pillars": frame.pillar_band(), "Rim": frame.rim_band(),
	}
	for part_name: String in parts:
		var has_band: bool = parts[part_name] != Vector2.ZERO
		if has_band != (frame.instance_count(part_name) > 0):
			return "%s: %s band %s but %d pieces" % [
				file_name, part_name, parts[part_name], frame.instance_count(part_name)]
	return ""
