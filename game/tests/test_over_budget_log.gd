extends RefCounted

## The over-budget frame lines of a frame_budget step (#1953, PRF-1, PRF-2,
## DEV-8): one short line per frame over the limit with its index, time,
## CPU parts, GPU time, draw calls and what was compiled or made; capped by
## the data file, longest frames kept, one line counting the rest; and no
## frame step's limit or allowance loosened (#1865).

const FRAME_90: float = 1.0 / 90.0


func _row(log: AcceptanceOverBudgetLog, index: int, frame_ms: float) -> void:
	log.add(index, index * FRAME_90, frame_ms, {"sim_tick": 0.4, "robots": 0.0, "view_update": 5.6,
		"draw_submission": 1.9}, 19.96, 412.0, {"draw": 2, "surface": 1}, 3)


func test_a_line_names_the_frame_its_parts_and_what_it_compiled() -> String:
	var log: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.new()
	_row(log, 306, 22.09)
	var lines: PackedStringArray = log.lines_over(12.11)
	if lines.size() != 1:
		return "expected one line, got %s" % lines
	for wanted: String in ["frame 306", "at 3.40 s", "22.09 ms", "limit 12.11", "sim_tick 0.40", "robots 0.00",
			"view_update 5.60", "draw_submission 1.90", "GPU 19.96 ms", "draws 412", "compiled draw 2, surface 1",
			"resources +3"]:
		if not lines[0].contains(wanted):
			return "'%s' lacks '%s'" % [lines[0], wanted]
	return ""


func test_what_was_not_read_says_so() -> String:
	var log: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.new()
	log.add(5, 0.05, 30.0, {"sim_tick": 0.1, "robots": 0.0}, AcceptanceOverBudgetLog.NOT_READ,
		AcceptanceOverBudgetLog.NOT_READ)
	var line: String = log.lines_over(12.0)[0]
	for wanted: String in ["view_update n/a", "draw_submission n/a", "GPU n/a", "draws n/a", "compiled none",
			"resources +0"]:
		if not line.contains(wanted):
			return "'%s' lacks '%s'" % [line, wanted]
	return ""


func test_frames_under_the_limit_write_nothing() -> String:
	var log: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.new()
	for index: int in 100:
		_row(log, index, 11.0)
	var measurements: Dictionary = {}
	var lines: PackedStringArray = log.report(12.11, measurements)
	if not lines.is_empty() or measurements.get(AcceptanceOverBudgetLog.MEASUREMENT_KEY) != []:
		return "lines %s, measurements %s" % [lines, measurements]
	return ""


func test_the_cap_keeps_the_longest_frames_in_order_and_counts_the_rest() -> String:
	var log: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.new(3)
	for index: int in 50:
		_row(log, index, 13.0 + (100.0 if index in [7, 31, 44] else 0.0) + index * 0.01)
	var lines: PackedStringArray = log.lines_over(12.11)
	if lines.size() != 4:
		return "expected 3 frames and a count, got %s" % lines
	for at: int in 3:
		if not lines[at].begins_with("over budget frame %d " % [7, 31, 44][at]):
			return "line %d is '%s'" % [at, lines[at]]
	if not lines[3].contains("47 more frames"):
		return "the count line is '%s'" % lines[3]
	return ""


func test_the_shipped_cap_is_read_and_a_bad_file_is_reported() -> String:
	var shipped: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.load_file()
	if shipped.error != "" or shipped.max_lines < 1 or shipped.max_lines > AcceptanceOverBudgetLog.MOST_LINES:
		return "shipped file: %s, %d lines" % [shipped.error, shipped.max_lines]
	var path: String = "user://over_budget_log_test.json"
	for text: String in ["{\"max_lines\": 0}", "{\"max_lines\": 2.5}", "{\"max_lines\": 5, \"x\": 1}", "[]",
			"{\"max_lines\": true}"]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var bad: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.load_file(path)
		var measurements: Dictionary = {}
		_row(bad, 1, 40.0)
		var lines: PackedStringArray = bad.report(12.0, measurements)
		if bad.error == "" or lines != PackedStringArray([bad.error]):
			DirAccess.remove_absolute(path)
			return "%s was taken: %s" % [text, lines]
	DirAccess.remove_absolute(path)
	return ""


func test_the_limit_is_the_judged_budget_or_the_rate_in_use() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.budget_slack_ms = 1.0
	var judged: float = AcceptanceOverBudgetLog.limit_ms({"budget_ms": 11.11}, step, null)
	var fallback: float = AcceptanceOverBudgetLog.limit_ms({}, step, null)
	if not is_equal_approx(judged, 12.11) or not is_equal_approx(fallback, 1000.0 / 90.0 + 1.0):
		return "judged %s, fallback %s" % [judged, fallback]
	return ""


## `AcceptanceCpuParts` keeps a row per measured frame with the parts it recorded.
func test_the_cpu_parts_feed_a_row_per_measured_frame() -> String:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new(FRAME_90 * 1.5, 1.0)
	parts.set("_last", [6.0, 0.5, 0.1] as Array[float])
	for frame: int in 4:
		parts.add_frame(0.03 if frame == 3 else FRAME_90)
	var rows: Array[Dictionary] = parts.over_budget.rows
	if rows.size() != 3 or int(rows[0]["index"]) != 2 or int(rows[2]["index"]) != 4:
		return "rows %s" % [rows]
	var line: String = parts.over_budget.lines_over(12.11)[0]
	if not line.contains("frame 4") or not line.contains("30.00 ms") or not line.contains("view_update 5.50"):
		return line
	return ""


## #1865: the warm-up and the log loosen nothing.
func test_no_frame_step_limit_is_loosened() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file("res://acceptance/suites/m1.json")
	for step: AcceptanceStep in suite.steps:
		if step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET) and (step.max_over_budget_share != 0.01
				or step.budget_slack_ms != 1.0 or step.judge_by_dropped_frames):
			return "%s: allowed %s, slack %s" % [step.id, step.max_over_budget_share, step.budget_slack_ms]
	var stats: FrameStats = FrameStats.load_budget(90.0)
	if stats.dropped_factor != 1.5 or stats.max_dropped_fraction != 0.01:
		return "frame_budget.json: %s, %s" % [stats.dropped_factor, stats.max_dropped_fraction]
	return ""
