class_name AcceptanceReport
extends RefCounted

## The outcome of one acceptance suite run (DEV-6): which build ran on which
## device, and each step's result, message and measurements. It is written as
## JSON so a script can read it from app storage or from the device log.

const RESULT_PASS: String = "pass"
const RESULT_FAIL: String = "fail"
const RESULT_SKIPPED: String = "skipped"
const RESULTS: Array[String] = [RESULT_PASS, RESULT_FAIL, RESULT_SKIPPED]
## The message of a suite with no steps (#1297): it is skipped, not passed.
const NO_STEPS: String = "no steps"

## The report is echoed to the log between these lines, so it can be cut out
## of `adb logcat` or a CI log without knowing anything else about the output.
const LOG_BEGIN: String = "MELTDOWN_ACCEPTANCE_BEGIN"
const LOG_END: String = "MELTDOWN_ACCEPTANCE_END"
## Starts each numbered part of the report in the log (#1856).
const LOG_PART: String = "MELTDOWN_ACCEPTANCE_PART"
## The most characters of the report one log line holds. Logcat cuts a message near 4000 bytes,
## and a character takes at most 4 bytes in UTF-8, so a part is never cut.
const LOG_PART_CHARS: int = 900

var build_commit: String = ""
var device_name: String = ""
var suite_name: String = ""
## One Dictionary per step, in the order the steps ran: id, result, message,
## measurements, screenshots when the step took any (#718), and skipped_checks,
## the names of its checks that were skipped, when there are any (#2650).
var steps: Array[Dictionary] = []
## Why the last `write_file` failed, or "".
var write_error: String = ""


func _init(p_suite_name: String = "", p_build_commit: String = "", p_device_name: String = "") -> void:
	suite_name = p_suite_name
	build_commit = p_build_commit
	device_name = p_device_name


## Records one step. Returns false, recording nothing, if `result` is not one
## of RESULTS: an unknown result must not count as a pass. `screenshots` holds
## one entry per tick, with its path or why it was skipped
## (`AcceptanceScreenshots.finish_step`); it never changes the result, and
## neither does `skipped_checks`.
func add_step(id: String, result: String, message: String = "", measurements: Dictionary = {},
		screenshots: Array[Dictionary] = [], skipped_checks: Array[String] = []) -> bool:
	if not RESULTS.has(result):
		return false
	var step: Dictionary = {
		"id": id,
		"result": result,
		"message": message,
		"measurements": measurements.duplicate(true),
	}
	if not screenshots.is_empty():
		step["screenshots"] = screenshots.duplicate(true)
	if not skipped_checks.is_empty():
		step["skipped_checks"] = skipped_checks.duplicate()
	steps.append(step)
	return true


## True only if at least one step ran and none failed. A run in which every
## step was skipped proved nothing, so it does not pass.
func passed() -> bool:
	var ran: bool = false
	for step: Dictionary in steps:
		if step["result"] == RESULT_FAIL:
			return false
		if step["result"] == RESULT_PASS:
			ran = true
	return ran


## The step result from its checks' results: any fail fails, otherwise any
## pass passes, otherwise (every check skipped, or none) it is skipped.
static func combine(results: Array[String]) -> String:
	if results.has(RESULT_FAIL):
		return RESULT_FAIL
	return RESULT_PASS if results.has(RESULT_PASS) else RESULT_SKIPPED


## A step's result as its log line says it: `pass (skipped: rock_soften)` for a pass that
## did not judge everything asked of it (#2650), otherwise the result alone.
static func result_text(result: String, skipped_checks: Array[String]) -> String:
	if result != RESULT_PASS or skipped_checks.is_empty():
		return result
	return "%s (skipped: %s)" % [result, ", ".join(skipped_checks)]


## The suite's step counts in words, the passes with a skipped check counted apart (#2650):
## `108 passed, 3 of them with a check skipped, 0 failed, 2 skipped`.
func totals() -> String:
	var counts: Dictionary[String, int] = {RESULT_PASS: 0, RESULT_FAIL: 0, RESULT_SKIPPED: 0}
	var partly: int = 0
	for step: Dictionary in steps:
		counts[step["result"]] += 1
		if step["result"] == RESULT_PASS and step.has("skipped_checks"):
			partly += 1
	var text: String = "%d passed" % counts[RESULT_PASS]
	if partly > 0:
		text += ", %d of them with a check skipped" % partly
	text += ", %d failed" % counts[RESULT_FAIL]
	if counts[RESULT_SKIPPED] > 0:
		text += ", %d skipped" % counts[RESULT_SKIPPED]
	return text


## True for the report of a suite with no steps yet, such as a milestone
## suite whose parts are still empty (#1297): it neither passes nor fails a run.
func skipped() -> bool:
	return steps.is_empty()


## True only if some report passed and every other one passed or was skipped.
static func all_passed(reports: Array[AcceptanceReport]) -> bool:
	var any_passed: bool = false
	for report: AcceptanceReport in reports:
		if report.skipped():
			continue
		if not report.passed():
			return false
		any_passed = true
	return any_passed


## Writes the report as `<suite>-<commit>.json` in `dir`. Returns the path
## written, or "" with the reason in `write_error`.
func write_file(dir: String, short_commit: String) -> String:
	var path: String = dir.path_join("%s-%s.json" % [suite_name, short_commit])
	DirAccess.make_dir_recursive_absolute(dir)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		write_error = "cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())]
		return ""
	file.store_string(to_json() + "\n")
	file.close()
	write_error = ""
	return path


func to_dictionary() -> Dictionary:
	var data: Dictionary = {
		"suite": suite_name,
		"build_commit": build_commit,
		"device": device_name,
		"passed": passed(),
		"steps": steps.duplicate(true),
	}
	if skipped():
		data["result"] = RESULT_SKIPPED
		data["message"] = NO_STEPS
	return data


## Keys are sorted at every level, measurements included, so two reports of
## the same run are byte-identical and can be compared with a plain diff.
func to_json() -> String:
	return JSON.stringify(to_dictionary(), "\t", true)


## The report for the log (#1856): `<LOG_BEGIN> suite=<name> parts=<n>`, then the compact JSON
## in n numbered lines `<LOG_PART> <i>/<n> <text>` of at most LOG_PART_CHARS characters, then
## LOG_END. Joining the parts' texts in order gives `to_log_json()`. The pretty JSON one line per
## line was thousands of lines for the 95 steps of m6, written in one frame, and the headset's
## log lost some; the parts are a few hundred, and the PC script names any that are missing.
## The PC scripts read the file `write_file` wrote first; the log is their fallback.
func to_log_lines() -> PackedStringArray:
	var text: String = to_log_json()
	var count: int = maxi(1, ceili(float(text.length()) / LOG_PART_CHARS))
	var lines: PackedStringArray = PackedStringArray(["%s suite=%s parts=%d" % [LOG_BEGIN, suite_name, count]])
	for i: int in count:
		lines.append("%s %d/%d %s" % [LOG_PART, i + 1, count, text.substr(i * LOG_PART_CHARS, LOG_PART_CHARS)])
	lines.append(LOG_END)
	return lines


## The report as one line of JSON, keys sorted as in `to_json`.
func to_log_json() -> String:
	return JSON.stringify(to_dictionary(), "", true)
