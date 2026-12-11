extends RefCounted

## Keeps `acceptance/acceptance_view_flat_check.gd` and
## `acceptance/acceptance_step.gd` under 260 lines (#2115), since every new
## acceptance check adds a name and the `view_not_flat` check grows with #734,
## and checks that what moved to `AcceptanceViewFlatFields` and
## `AcceptanceStepChecks` is still reached through the original classes. A file
## of its own so the existing acceptance tests keep their tests as they were.

const MAX_LINES: int = 260
const PATHS: Array[String] = ["res://acceptance/acceptance_view_flat_check.gd",
	"res://acceptance/acceptance_step.gd"]


func test_acceptance_files_stay_under_260_lines() -> String:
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


func test_view_flat_check_still_answers_for_its_fields() -> String:
	if AcceptanceViewFlatCheck.DATA_PATH != "res://acceptance/view_flat.json" \
			or AcceptanceViewFlatCheck.KEY_SECONDS != "view_seconds" \
			or AcceptanceViewFlatCheck.MAX_INTERVAL_SECONDS != 2.0 \
			or AcceptanceViewFlatCheck.MAX_SECONDS != 600.0:
		return "the view_not_flat constants are not reached through AcceptanceViewFlatCheck"
	if AcceptanceViewFlatCheck.STEP_KEYS != ["view_seconds"] \
			or AcceptanceViewFlatCheck.DATA_KEYS.size() != 5:
		return "the view_not_flat key lists changed"
	var check: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.from_file()
	if not (check is AcceptanceViewFlatFields):
		return "AcceptanceViewFlatCheck no longer extends AcceptanceViewFlatFields"
	if check.error != "":
		return "the shipped data file no longer loads: %s" % check.error
	if check.interval_seconds != 2.0 or check.sample_size != 64 or check.colour_levels != 16 \
			or check.flat_stddev_below != 0.02 or check.flat_colours_below != 12:
		return "the data file's values are not read as before"
	var grey: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	grey.fill(Color(0.5, 0.5, 0.5))
	var measured: Dictionary = AcceptanceViewFlatCheck.measure(grey, 8, 16)
	if float(measured["stddev"]) != 0.0 or int(measured["colours"]) != 1:
		return "measure on one grey is %s" % measured
	var taken: Array[Dictionary] = [{"stddev": 0.3, "colours": 40}, {"stddev": 0.1, "colours": 9}]
	var spread: Dictionary = AcceptanceViewFlatCheck.spread_of(taken)
	if float(spread["lowest_luminance_stddev"]) != 0.1 or int(spread["most_colours"]) != 40:
		return "spread_of gives %s" % spread
	var bad: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.from_file("res://no_such_view_flat.json")
	if not bad.error.begins_with("res://no_such_view_flat.json: cannot read"):
		return "a missing data file reports \"%s\"" % bad.error
	return ""


func test_acceptance_step_still_answers_for_its_check_names() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	if not (step is AcceptanceStepChecks):
		return "AcceptanceStep no longer extends AcceptanceStepChecks"
	if AcceptanceStep.CHECK_VIEW_NOT_FLAT != "view_not_flat" \
			or AcceptanceStep.CHECK_XR_SESSION != "xr_session" \
			or AcceptanceStep.CHECK_SLOT_CHOICE_APPLIED != "slot_choice_applied":
		return "the check names are not reached through AcceptanceStep"
	if AcceptanceStep.KNOWN_CHECKS.size() != 40 or AcceptanceStep.REPLAY_CHECKS.size() != 16:
		return "the check lists changed: %d known, %d replay" % [AcceptanceStep.KNOWN_CHECKS.size(),
			AcceptanceStep.REPLAY_CHECKS.size()]
	if AcceptanceStep.NO_PRESET != 0 or AcceptanceStep.MAX_PRESET != 4 or step.pause_by != "focus":
		return "the step's own constants and defaults are not as before"
	step.checks.append(AcceptanceStep.CHECK_FRAME_BUDGET)
	if not step.has_check("frame_budget") or step.has_check(AcceptanceStep.CHECK_VIEW_NOT_FLAT):
		return "has_check no longer reads the step's checks"
	return ""
