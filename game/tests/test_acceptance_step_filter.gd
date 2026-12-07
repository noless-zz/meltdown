extends RefCounted

## Named steps only (#1937, DEV-6, DEV-8): `--acceptance-steps=` and its intent extra keep only
## the steps named, in suite order, drop suites left with none, and stop the run before anything
## flies when a name is in no suite. The PC script's wait for named steps is tested in
## `tools/test_device_acceptance.sh`.

var _quit_codes: Array[int] = []


static func _step(id: String) -> String:
	return "{\"id\": \"%s\", \"checks\": [\"xr_session\"]}" % id


## Two made-up suites: "one" with a, b, c and "two" with d, e.
static func _suites() -> Array[AcceptanceSuite]:
	var one: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"one\", \"steps\": [%s, %s, %s]}"
		% [_step("a"), _step("b"), _step("c")])
	var two: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"two\", \"steps\": [%s, %s]}"
		% [_step("d"), _step("e")])
	var found: Array[AcceptanceSuite] = [one, two]
	return found


static func _shape(found: Array[AcceptanceSuite]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for suite: AcceptanceSuite in found:
		var ids: PackedStringArray = PackedStringArray()
		for step: AcceptanceStep in suite.steps:
			ids.append(step.id)
		parts.append("%s:%s" % [suite.name, ",".join(ids)])
	return " ".join(parts)


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


func test_named_steps_alone_load_all_and_nothing_is_said_without_names() -> String:
	if AcceptanceStepFilter.suite_for("", PackedStringArray(["a"])) != AcceptanceSuite.ALL:
		return "named steps with no suite did not load all"
	if AcceptanceStepFilter.suite_for("m6", PackedStringArray(["a"])) != "m6" or AcceptanceStepFilter.suite_for("", PackedStringArray()) != "":
		return "the suite asked for was changed"
	var said: Array[String] = []  # An Array, not a PackedStringArray: the lambda must append to this one.
	AcceptanceStepFilter.announce(PackedStringArray(), func(line: String) -> void: said.append(line))
	return "" if said.is_empty() else "a run with no names said %s" % said


func test_names_come_from_the_argument_then_the_intent_extra() -> String:
	var cases: Array[Array] = [
		[PackedStringArray(), "", ""],
		[PackedStringArray(["--acceptance=m6"]), "", ""],
		[PackedStringArray(), " steep_view_frames ", "steep_view_frames"],
		[PackedStringArray(["--acceptance-steps=a,b"]), "c", "a,b"],
		[PackedStringArray(["--acceptance-steps=a", "--acceptance-steps= b , c "]), "", "b,c"],
		[PackedStringArray(["--acceptance-steps="]), "x", "x"],
		[PackedStringArray(["--acceptance-steps=a,,b,a, "]), "", "a,b"],
	]
	for case: Array in cases:
		var names: PackedStringArray = AcceptanceStepFilter.requested(case[0], case[1])
		if ",".join(names) != case[2]:
			return "%s with extra '%s' gave '%s', not '%s'" % [case[0], case[1], ",".join(names), case[2]]
	return ""


func test_only_named_steps_in_suite_order_and_empty_suites_dropped() -> String:
	var kept: String = _shape(AcceptanceStepFilter.keep(_suites(), PackedStringArray(["c", "a"])))
	if kept != "one:a,c":
		return "asking for c, a kept '%s', not 'one:a,c'" % kept
	kept = _shape(AcceptanceStepFilter.keep(_suites(), PackedStringArray(["e", "b"])))
	if kept != "one:b two:e":
		return "asking for e, b kept '%s', not 'one:b two:e'" % kept
	return ""


func test_no_names_keeps_every_step() -> String:
	var kept: String = _shape(AcceptanceStepFilter.keep(_suites(), PackedStringArray()))
	return "" if kept == "one:a,b,c two:d,e" else "no names kept '%s'" % kept


func test_unknown_name_is_one_error_naming_it_and_the_suites() -> String:
	var kept: Array[AcceptanceSuite] = AcceptanceStepFilter.keep(_suites(), PackedStringArray(["a", "nope", "zz"]))
	if kept.size() != 1 or kept[0].error == "" or not kept[0].steps.is_empty():
		return "an unknown name did not give one failed suite: %s" % _shape(kept)
	var message: String = AcceptanceSuite.unreadable(kept)
	for part: String in ["'nope'", "'zz'", "one, two"]:
		if not message.contains(part):
			return "the error does not name %s: %s" % [part, message]
	if message.contains("'a'"):
		return "the error names a step that exists: %s" % message
	return ""


func test_an_unreadable_suite_is_reported_as_it_is() -> String:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("no_such_suite")
	var kept: Array[AcceptanceSuite] = AcceptanceStepFilter.keep(found, PackedStringArray(["a"]))
	if kept.size() != 1 or not kept[0].error.contains("no_such_suite"):
		return "a missing suite's error was replaced: %s" % AcceptanceSuite.unreadable(kept)
	return ""


## The three steps #1865 and #1863 wait on, looked up in `all` as the PC script does without -Suite.
func test_shipped_m6_steps_found_in_all_in_suite_order() -> String:
	var names: PackedStringArray = PackedStringArray(["steep_view_frames", "base_layout_frames", "tavern_crowd_frames"])
	var kept: Array[AcceptanceSuite] = AcceptanceStepFilter.keep(AcceptanceSuite.load_named(AcceptanceSuite.ALL), names)
	var shape: String = _shape(kept)
	if shape != "m6:base_layout_frames,tavern_crowd_frames,steep_view_frames":
		return "all with the three m6 steps kept '%s'" % shape
	kept = AcceptanceStepFilter.keep(AcceptanceSuite.load_named("m6"), PackedStringArray(["steep_view_frames"]))
	shape = _shape(kept)
	return "" if shape == "m6:steep_view_frames" else "m6 with steep_view_frames kept '%s'" % shape


func test_runner_stops_before_any_step_on_an_unknown_name() -> String:
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	_quit_codes.clear()
	var names: PackedStringArray = PackedStringArray(["nope"])
	AcceptanceStepFilter.announce(names, runner._say)
	runner.setup(null, AcceptanceStepFilter.keep(_suites(), names), null)
	runner.process_frame()
	var said: String = "\n".join(runner.messages)
	var problem: String = ""
	if not runner.finished or _quit_codes != [AcceptanceRunner.EXIT_FAIL]:
		problem = "the run did not stop with exit 1: %s" % said
	elif not said.contains("cannot run: steps: no step named 'nope'"):
		problem = "no line names the unknown step: %s" % said
	elif said.contains(": step ") or not runner.reports.is_empty():
		problem = "a step started or a report was made: %s" % said
	runner.free()
	return problem


func test_runner_flies_and_reports_only_the_named_steps() -> String:
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	var names: PackedStringArray = PackedStringArray(["d", "b"])
	var scene: Node = (load("res://main.tscn") as PackedScene).instantiate()
	runner.setup(scene, AcceptanceStepFilter.keep(_suites(), names, runner._say), null)
	var frames: int = 0
	while not runner.finished and frames < 2000:
		runner.process_frame()
		frames += 1
	var said: String = "\n".join(runner.messages)
	var started: PackedStringArray = PackedStringArray()
	for line: String in runner.messages:
		var fields: PackedStringArray = line.get_slice(": step ", 1).split(" ")
		if line.contains(": step ") and fields.size() > 1 and fields[1].begins_with("suite="):
			started.append(fields[0])
	var reported: PackedStringArray = PackedStringArray()
	for report: AcceptanceReport in runner.reports:
		reported.append(report.suite_name)
	var problem: String = ""
	if not runner.finished:
		problem = "the run did not finish in %d frames" % frames
	elif not said.contains("only steps d, b, in suite order"):
		problem = "no line says the run is limited: %s" % said
	elif ",".join(started) != "b,d":
		problem = "steps started: %s, not b,d" % ",".join(started)
	elif ",".join(reported) != "one,two":
		problem = "reports: %s, not one,two" % ",".join(reported)
	elif not said.contains("suite=one index=1 count=1") or not said.contains("suite=two index=1 count=1"):
		problem = "the step lines do not count only the named steps: %s" % said
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	scene.free()
	runner.free()
	return problem
