extends RefCounted

## The capped-length run sweep (#1932, RUN-1, GEN-3, DEV-6): it flies runs of
## the run file's cap, reports per run the levels finished and how the run
## ended, and leaves the run sweep and gate G4's pinned run on the seeded 3-5
## draw. Levels are stubbed: a bot flying eight levels is the nightly job's.

const CappedSweep := preload("res://tests/bot_capped_run_sweep.gd")
const RunSweep := preload("res://tests/bot_run_sweep.gd")
const EscapeSweep := preload("res://tests/bot_escape_sweep.gd")


static func _run_text() -> String:
	return FileAccess.get_file_as_string(RunSweep.RUN_FILE)


static func _result(escaped: bool, destroyed: bool) -> EscapeSweep.SeedResult:
	var flown: EscapeSweep.SeedResult = EscapeSweep.SeedResult.new()
	flown.escaped = escaped
	flown.cleared = escaped
	flown.outcome = "ESCAPED" if escaped else "RUNNING"
	flown.destroyed = destroyed
	return flown


func test_the_cap_is_read_from_the_run_file() -> String:
	var read: Dictionary = CappedSweep.read_cap(_run_text())
	if read["error"] != "":
		return "error %s" % read["error"]
	var parsed: Variant = JSON.parse_string(_run_text())
	if int(read["cap"]) != int(parsed["cap"]):
		return "cap %d, the run file says %d" % [read["cap"], parsed["cap"]]
	var broken: Dictionary = CappedSweep.read_cap("{}")
	if broken["error"] == "" or int(broken["cap"]) != 0:
		return "an empty run file gave %s" % [broken]
	return ""


func test_every_run_plans_the_cap_and_reports_how_it_ended() -> String:
	# Run seeds 1 and 2 escape every level; run seed 3 times out on level 6,
	# run seed 4 has its ship destroyed on level 8.
	var stub: Callable = func(run_seed: int, index: int, _level_seed: int,
			_robot_scale: float) -> EscapeSweep.SeedResult:
		if run_seed == 3 and index == 5:
			return _result(false, false)
		if run_seed == 4 and index == 7:
			return _result(false, true)
		return _result(true, false)
	var result: Dictionary = CappedSweep.run(1, 4, stub)
	if not result["errors"].is_empty():
		return "errors: %s" % [result["errors"]]
	var cap: int = int(CappedSweep.read_cap(_run_text())["cap"])
	if int(result["cap"]) != cap or cap <= RunPlan.LEGACY_MAX_LEVELS:
		return "cap %d, expected the run file's %d, past the old draw" % [result["cap"], cap]
	var expected: Array[String] = [
		'"seed":1,"planned":%d,"flown":%d,"escaped":%d,"ended":"completed"' % [cap, cap, cap],
		'"seed":2,"planned":%d,"flown":%d,"escaped":%d,"ended":"completed"' % [cap, cap, cap],
		'"seed":3,"planned":%d,"flown":6,"escaped":5,"ended":"RUNNING"' % cap,
		'"seed":4,"planned":%d,"flown":8,"escaped":7,"ended":"RUNNING ship destroyed"' % cap,
	]
	var lines: Array = result["lines"]
	if lines.size() != expected.size():
		return "%d lines, expected %d" % [lines.size(), expected.size()]
	for i: int in expected.size():
		var line: String = lines[i]
		if not line.begins_with(CappedSweep.RUN_TAG + " {") or not line.contains(expected[i]):
			return "line %d is %s, expected %s" % [i, line, expected[i]]
	var flown: int = 2 * cap + 6 + 8
	var summary: String = '%s {"cap":%d,"runs":4,"completed":2,"rate":0.5000,"levels_flown":%d,"levels_escaped":%d,"lost_by_level":[0,0,0,0,0,1,0,1],"lost_by_outcome":{"destroyed":1,"timed_out":1,"not_flown":0}}' \
			% [CappedSweep.SUMMARY_TAG, cap, flown, flown - 2]
	if CappedSweep.summary(result) != summary:
		return "summary %s, expected %s" % [CappedSweep.summary(result), summary]
	return ""


func test_the_run_sweep_and_the_pinned_run_keep_the_old_draw() -> String:
	var stub: Callable = func(_run_seed: int, _index: int, _level_seed: int,
			_robot_scale: float) -> EscapeSweep.SeedResult:
		return _result(true, false)
	var result: Dictionary = RunSweep.run(1, 5, stub)
	for i: int in 5:
		var planned: String = '"planned":%d,' % RunPlan.legacy_count(i + 1)
		if not String(result["lines"][i]).contains(planned):
			return "run seed %d: %s, expected %s" % [i + 1, result["lines"][i], planned]
	return ""


func test_options_default_to_a_few_runs_and_refuse_a_fitting() -> String:
	var defaults: Dictionary = CappedSweep.parse_options(PackedStringArray())
	if defaults["error"] != "" or defaults["runs"] != CappedSweep.DEFAULT_RUNS \
			or defaults["first"] != 1 or defaults["shaft"] != 0:
		return "defaults %s" % [defaults]
	var given: Dictionary = CappedSweep.parse_options(PackedStringArray(
			["--runs=2", "--first=7", "--shaft=1"]))
	if given["error"] != "" or given["runs"] != 2 or given["first"] != 7 or given["shaft"] != 1:
		return "given %s" % [given]
	var fitted: Dictionary = CappedSweep.parse_options(PackedStringArray(
			["--profile=a.json", "--fitting=b.json"]))
	if fitted["error"] == "":
		return "a profile and fitting were accepted"
	if CappedSweep.parse_options(PackedStringArray(["--levels=3"]))["error"] == "":
		return "an unknown option was accepted"
	return ""
