extends RefCounted

## The m6 `dock_scene` step (#1826, CRW-2, CMF-8, decision record 0005): after
## the replay a lost run opens the hub; the room stays fully covered under the
## docking scene while the stations' walk runs and for at least the scene's
## `min_seconds`, then fades in with the scene gone. Headless, the screenshots
## are noted as skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "dock_scene"
## The idle replay, the destroyed screen's fade, the restart and the arrival.
const FRAME_LIMIT: int = 20000

var _quit_codes: Array[int] = []


func test_the_step_passes_covering_the_room_for_the_scene_and_notes_the_screenshots() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var least: float = float(DockScene.load_file()["min_seconds"])
		if float(measured.get("covered_seconds", 0.0)) < least - 0.02:
			problem = "the room was covered for %s s, under %.1f s" % [measured.get("covered_seconds"), least]
		elif int(measured.get("walk_frames", 0)) < 1:
			problem = "no frame of the stations' walk was seen: %s" % measured
		for key: String in ["screenshot_start", "screenshot_mid", "screenshot_room"]:
			var shot: String = str(measured.get(key, ""))
			if problem == "" and DisplayServer.get_name() == "headless" and not shot.begins_with("skipped"):
				problem = "a headless run claims a screenshot: %s %s" % [key, shot]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


func _run() -> AcceptanceRunner:
	_quit_codes.clear()
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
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
