extends RefCounted

## Keeps `xr/control_label_set.gd` and `xr/controller_model.gd` under 260 lines
## (#2126), since remapping (#1610, PLT-5) adds to both, and checks that the
## constants and static helpers moved to `ControlLabelSetStyle` and
## `ControllerModelParts` are still reached through the original classes. A
## file of its own so the existing label and model tests keep theirs as they were.

const MAX_LINES: int = 260
const PATHS: Array[String] = ["res://xr/control_label_set.gd", "res://xr/controller_model.gd"]


func test_label_set_and_controller_model_stay_under_260_lines() -> String:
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


func test_label_set_still_answers_for_its_style() -> String:
	var labels: ControlLabelSet = ControlLabelSet.new("left")
	var is_style: bool = labels is ControlLabelSetStyle
	labels.free()
	if not is_style:
		return "ControlLabelSet no longer extends ControlLabelSetStyle"
	if ControlLabelSet.LABEL_FONT_SIZE != 32 or ControlLabelSet.LABEL_OUTLINE_SIZE != 4:
		return "the font constants are not reached through ControlLabelSet"
	if ControlLabelSet.LABEL_POSITIONS.size() != 7 or ControlLabelSet.POINT_OF["stick"] != "stick_click":
		return "the label tables are not reached through ControlLabelSet"
	if ControlLabelSet.BASE_RENDER_PRIORITY != Material.RENDER_PRIORITY_MAX \
			or ControlLabelSet.LEADER_PREFIX != ControlLabelLeader.PREFIX \
			or ControlLabelSet.BACKING_PREFIX != ControlLabelBacking.PREFIX:
		return "the layer and node-name constants are not reached through ControlLabelSet"
	var size: Vector2 = ControlLabelSet.text_size("Fire", 0.001)
	if size.x <= 0.0 or size != ControlLabelSetStyle.text_size("Fire", 0.001):
		return "text_size is not reached through ControlLabelSet"
	var point: Vector3 = ControlLabelSet.control_point("stick", ControllerModel.CONTROL_POINTS)
	if point != ControllerModel.CONTROL_POINTS["stick_click"]:
		return "control_point is not reached through ControlLabelSet"
	return ""


func test_controller_model_still_answers_for_its_parts() -> String:
	var model: ControllerModel = ControllerModel.new("right")
	var is_parts: bool = model is ControllerModelParts
	model.free()
	if not is_parts:
		return "ControllerModel no longer extends ControllerModelParts"
	if ControllerModel.LABEL_POSITIONS != ControlLabelSet.LABEL_POSITIONS:
		return "LABEL_POSITIONS no longer matches ControlLabelSet's"
	if ControllerModel.HANDLE_RADIUS != 0.018 or ControllerModel.STICK_OFFSET != Vector3(-0.01, 0.033, -0.03):
		return "the shape constants are not reached through ControllerModel"
	if ControllerModel.CONTROL_POINTS.size() != 8 or ControllerModel.GENERIC_PARTS.size() != 7:
		return "the control points or part names are not reached through ControllerModel"
	if ControllerModel.VENDOR_MODEL_CLASS != "OpenXRFbRenderModel" \
			or ControllerModel.RUNTIME_MODELS_NAME != "RuntimeModels":
		return "the runtime and vendor model names are not reached through ControllerModel"
	return ""
