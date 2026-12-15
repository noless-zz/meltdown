extends RefCounted

## The m6 `launch_iris` step (#2364, RUN-3, CMF-3, CMF-8, decision record
## 0005): after the replay a lost run opens the base, and the launch row shows
## the hangar iris opening from shut, before the fade, from a still view; the
## level then starts behind a full fade.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "launch_iris"
## The idle replay, the destroyed screen's fade, the restart and the launch.
const FRAME_LIMIT: int = 20000

var _quit_codes: Array[int] = []


func test_the_step_shows_the_iris_open_before_the_fade() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if kept.size() != 1:
		problem = "the suite has %d launch_iris steps" % kept.size()
	elif runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var want: float = (main.get("hub") as HubWiring).launching.fade.launch_seconds()
		if absf(float(measured.get("launch_seconds", 0.0)) - want) > 0.1:
			problem = "the launch took %s s, expected %.2f s" % [measured.get("launch_seconds"), want]
		elif str(measured.get("screenshot_half_open", "")) == "" or str(measured.get("screenshot_open", "")) == "":
			problem = "no frame of the iris half open and open was taken or skipped: %s" % measured
		elif (main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)
