class_name AcceptanceLongReport
extends RefCounted

## A suite report as long as the m6 run of 4 Dec (#1856): 95 steps with long messages, some
## failing, written by the runner's own code. `test_acceptance_report_log.gd` checks the tool
## fixtures under `tools/fixtures/device_acceptance/long_report/` are exactly what it writes,
## and `tools/device_acceptance_report_checks.sh` reads those fixtures back on the PC side.

const SUITE: String = "m6"
const COMMIT: String = "cdfc30454c48"
const DEVICE: String = "Quest 3 (Android)"
const STEPS: int = 95
## The step whose message alone is longer than a logcat line.
const LONGEST_STEP: int = 50
const LONGEST_CHARS: int = 5000
const LOG_NAME: String = "long_report.log"
const EXIT_LINE: String = "Meltdown: acceptance: exit 1"


static func step_id(index: int) -> String:
	return "step_%02d" % (index + 1)


## Every tenth step fails, so the PC table shows messages.
static func step_result(index: int) -> String:
	return AcceptanceReport.RESULT_FAIL if (index + 1) % 10 == 0 else AcceptanceReport.RESULT_PASS


## Long, with characters outside ASCII, so the parts are cut by characters, not bytes.
static func step_message(index: int) -> String:
	if index + 1 == LONGEST_STEP:
		return "frame_times: " + "°≥ 11.4 ms; ".repeat(LONGEST_CHARS / 12)
	var words: PackedStringArray = PackedStringArray()
	for i: int in 20 + index % 15:
		words.append("check_%d: %d.%d° at the seat — \"quoted\" ≥ 0.9 deg" % [i, index, i])
	return "; ".join(words)


static func report() -> AcceptanceReport:
	var made: AcceptanceReport = AcceptanceReport.new(SUITE, COMMIT, DEVICE)
	for index: int in STEPS:
		var measurements: Dictionary = {
			"ticks": 60 * (index + 1),
			"summary": "%d frames: p99 %d.%d ms" % [900 + index, 10 + index % 4, index % 10],
			"frame_ms": [11.1, 11.4, 13.9, 10.2],
		}
		made.add_step(step_id(index), step_result(index), step_message(index), measurements)
	return made


## What the runner prints for the suite: each step's start and end line, then the report as
## `AcceptanceRunOutput.write_report` writes it to `dir` and says it, then the exit line.
static func write_run(dir: String) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in STEPS:
		var fields: String = AcceptanceRunOutput.step_fields(SUITE, index, STEPS)
		lines.append("%s: step %s %s" % [AcceptanceRunner.LOG_PREFIX, step_id(index), fields])
		lines.append("%s: step %s %s %s" % [AcceptanceRunner.LOG_PREFIX, step_id(index), step_result(index), fields])
	var said: Array[String] = []
	AcceptanceRunOutput.write_report(report(), dir, COMMIT, func(line: String) -> void: said.append(line))
	lines.append_array(PackedStringArray(said))
	lines.append(EXIT_LINE)
	return lines


static func file_name() -> String:
	return "%s-%s.json" % [SUITE, COMMIT]


## The fixture folder, as an absolute path: `tools/` is beside the Godot project.
static func fixture_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../tools/fixtures/device_acceptance/long_report").simplify_path()
