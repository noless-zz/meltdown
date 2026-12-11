extends RefCounted

## Keeps `view/skin_preview_props.gd` and `acceptance/checks/no_screen_pass_check.gd`
## under 260 lines (#2068), so the skin preview's next target and the check's
## next effect start from room to grow, and checks that what moved to
## `SkinPreviewPropsDraw` and `ScreenPassScan` is still reached by the old
## names. A file of its own so the preview and check tests keep theirs as they were.

const MAX_LINES: int = 260
const SPLIT_FILES: Array[String] = [
	"res://view/skin_preview_props.gd",
	"res://acceptance/checks/no_screen_pass_check.gd",
]
## Files made by the split: one class each, under the usual 300 lines.
const NEW_FILES: Array[String] = [
	"res://view/skin_preview_props_draw.gd",
	"res://acceptance/screen_pass_scan.gd",
]
const NEW_MAX_LINES: int = 300
const CHECK_SCRIPT: String = "res://acceptance/checks/no_screen_pass_check.gd"


static func _lines(path: String) -> int:
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		return -1
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	return lines


func test_the_split_files_stay_under_260_lines_and_the_new_ones_under_300() -> String:
	for path: String in SPLIT_FILES:
		var lines: int = _lines(path)
		if lines < 0 or lines > MAX_LINES:
			return "%s is %d lines, over %d (or unreadable)" % [path, lines, MAX_LINES]
	for path: String in NEW_FILES:
		var lines: int = _lines(path)
		if lines < 0 or lines >= NEW_MAX_LINES:
			return "%s is %d lines, not under %d (or unreadable)" % [path, lines, NEW_MAX_LINES]
	return ""


func test_the_preview_props_still_answer_rings_and_exits() -> String:
	if SkinPreviewProps.EXITS != SkinPreviewPropsDraw.EXITS or SkinPreviewProps.EXITS.keys() != ["shut", "open"]:
		return "SkinPreviewProps.EXITS is not the draw base's shut and open"
	if SkinPreviewProps.RINGS != SkinPreviewPropsDraw.RINGS or SkinPreviewProps.RINGS.keys() != ["far", "near"]:
		return "SkinPreviewProps.RINGS is not the draw base's far and near"
	var parsed: Variant = SkinPreviewProps.parse([{"kind": "exit", "id": "open", "position": [0, 0, -3]},
		{"kind": "ring", "id": "near", "position": [1, 0, -3]}])
	if not parsed is Array or (parsed as Array).size() != 2:
		return "an exit and a ring no longer parse: %s" % str(parsed)
	return ""


func test_the_check_still_answers_the_scan_names_and_loads_as_a_check() -> String:
	var check: GDScript = load(CHECK_SCRIPT) as GDScript
	if check == null or check.get_base_script() == null or check.get_base_script().get_global_name() != &"ScreenPassScan":
		return "the check does not extend ScreenPassScan"
	if check.ALLOW_FILE != ScreenPassScan.ALLOW_FILE or check.SCANNED_ROOTS != ScreenPassScan.SCANNED_ROOTS:
		return "the check's ALLOW_FILE or SCANNED_ROOTS differ from the scan's"
	var hits: Array[Dictionary] = check.scan_text("render_mode blend_mul;\n// SCREEN_TEXTURE\n")
	if hits.size() != 1 or str(hits[0]["pattern"]) != "blend_mul":
		return "scan_text through the check found %s" % str(hits)
	if str(check.parse_allow("{\"allowed\": []}")["error"]) != "":
		return "parse_allow through the check refused an empty list"
	if not AcceptanceCheckFiles.judges().has(check.CHECK) or not AcceptanceCheckFiles.judges().has(check.CHECK_AT_BASE):
		return "the check files no longer register no_screen_pass: %s" % AcceptanceCheckFiles.problem()
	return ""
