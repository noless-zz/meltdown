extends RefCounted

## The m6 `base_layout` step (#1767, CRW-2, GFX-2, decision record 0005): a
## lost run opens the hub in the home base room, which holds the tavern behind
## its doorway, the places later parts find and the walkable floor, and three
## pictures are taken: from the seat, of the doorway and of the tavern through
## it. Headless, they are noted as skipped and never fail the step. The base's
## frame budget is timed in `m6/perf.json` too.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PERF_PART: String = "res://acceptance/suites/m6/perf.json"
const STEP_ID: String = "base_layout"
const SHOTS: Array[String] = ["seat", "doorway", "tavern"]
## The idle replay, the destroyed screen's fade and the restart.
const FRAME_LIMIT: int = 20000


func test_the_step_passes_with_the_tavern_and_notes_its_pictures() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not (measured.get("side_rooms", []) as Array).has("tavern") or int(measured.get("floor_areas", 0)) < 3:
			problem = "no tavern or floor measured: %s" % measured
		for shot: String in SHOTS:
			var got: String = str(measured.get("screenshot_%s" % shot, ""))
			if DisplayServer.get_name() == "headless" and not got.begins_with("skipped"):
				problem = "a headless run claims a %s screenshot: %s" % [shot, got]
			elif DisplayServer.get_name() != "headless" and not (got.begins_with("skipped")
					or got.ends_with("%s_%s.png" % [STEP_ID, shot])):
				problem = "the %s screenshot was saved under another name: %s" % [shot, got]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func test_the_perf_part_times_the_base() -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PERF_PART))
	for step: Variant in (parsed as Dictionary).get("steps", []):
		if (step["checks"] as Array).has("base_station_frames"):
			return ""
	return "m6/perf.json has no step timing the base's frames"


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
