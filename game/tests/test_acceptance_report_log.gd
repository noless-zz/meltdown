extends RefCounted

## The report in the log as numbered parts (#1856, DEV-6, DEV-8): no part longer than a logcat
## line, the parts joined give the report back whole, and the tool fixtures the PC tests read
## are what the runner writes. Set MELTDOWN_WRITE_FIXTURES=1 to write them anew.

const SCRATCH: String = "user://test_acceptance_report_log"
## Logcat keeps a message up to about 4068 bytes; the tag and header take some of that.
const LOGCAT_BYTES: int = 4000


func test_no_log_line_is_longer_than_logcat_keeps() -> String:
	for line: String in AcceptanceLongReport.report().to_log_lines():
		if line.to_utf8_buffer().size() > LOGCAT_BYTES:
			return "a %d byte line: %s..." % [line.to_utf8_buffer().size(), line.left(80)]
	return ""


func test_parts_are_numbered_and_name_the_suite() -> String:
	var report: AcceptanceReport = AcceptanceLongReport.report()
	var lines: PackedStringArray = report.to_log_lines()
	var count: int = lines.size() - 2
	var text: String = report.to_log_json()
	if count != ceili(float(text.length()) / AcceptanceReport.LOG_PART_CHARS):
		return "%d parts for %d characters" % [count, text.length()]
	if lines[0] != "%s suite=m6 parts=%d" % [AcceptanceReport.LOG_BEGIN, count]:
		return "begin line: %s" % lines[0]
	for i: int in count:
		var head: String = "%s %d/%d " % [AcceptanceReport.LOG_PART, i + 1, count]
		if not lines[i + 1].begins_with(head):
			return "line %d does not start with '%s': %s" % [i + 1, head, lines[i + 1].left(60)]
		if lines[i + 1].length() - head.length() > AcceptanceReport.LOG_PART_CHARS:
			return "part %d holds %d characters" % [i + 1, lines[i + 1].length() - head.length()]
	if lines[-1] != AcceptanceReport.LOG_END:
		return "end line: %s" % lines[-1]
	return ""


func test_joined_parts_give_the_whole_report() -> String:
	var report: AcceptanceReport = AcceptanceLongReport.report()
	var lines: PackedStringArray = report.to_log_lines()
	var joined: String = ""
	for i: int in range(1, lines.size() - 1):
		joined += lines[i].substr(lines[i].find(" ", AcceptanceReport.LOG_PART.length() + 1) + 1)
	if joined != report.to_log_json():
		return "the joined parts differ from the report's JSON"
	var parsed: Variant = JSON.parse_string(joined)
	if typeof(parsed) != TYPE_DICTIONARY:
		return "the joined parts are not a JSON object"
	if JSON.stringify(parsed, "", true) != JSON.stringify(JSON.parse_string(report.to_json()), "", true):
		return "the log's report and the file's report differ"
	var steps: Array = (parsed as Dictionary)["steps"]
	if steps.size() != AcceptanceLongReport.STEPS:
		return "%d steps read back" % steps.size()
	var longest: String = steps[AcceptanceLongReport.LONGEST_STEP - 1]["message"]
	if longest != AcceptanceLongReport.step_message(AcceptanceLongReport.LONGEST_STEP - 1):
		return "the longest message came back as %d characters" % longest.length()
	return ""


func test_tool_fixtures_are_what_the_runner_writes() -> String:
	var dir: String = ProjectSettings.globalize_path(SCRATCH)
	var lines: PackedStringArray = AcceptanceLongReport.write_run(dir)
	var written: String = FileAccess.get_file_as_string(dir.path_join(AcceptanceLongReport.file_name()))
	DirAccess.remove_absolute(dir.path_join(AcceptanceLongReport.file_name()))
	DirAccess.remove_absolute(dir)
	if written == "":
		return "the runner wrote no report file"
	var log_text: String = "\n".join(lines) + "\n"
	var fixtures: String = AcceptanceLongReport.fixture_dir()
	var json_path: String = fixtures.path_join(AcceptanceLongReport.file_name())
	var log_path: String = fixtures.path_join(AcceptanceLongReport.LOG_NAME)
	if OS.get_environment("MELTDOWN_WRITE_FIXTURES") == "1":
		DirAccess.make_dir_recursive_absolute(fixtures)
		_write(json_path, written)
		_write(log_path, log_text)
	if FileAccess.get_file_as_string(json_path) != written:
		return "%s is not what the runner writes; run the tests with MELTDOWN_WRITE_FIXTURES=1" % json_path
	if FileAccess.get_file_as_string(log_path) != log_text:
		return "%s is not what the runner says; run the tests with MELTDOWN_WRITE_FIXTURES=1" % log_path
	return ""


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
