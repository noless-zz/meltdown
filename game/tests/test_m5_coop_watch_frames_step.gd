extends RefCounted

## The m5 `coop_watch_frames` step (#3199, PRF-1, PRF-2, PRF-9, decision record 0005): the
## runner flies it headless, every seat and rate is measured, nothing is judged there, and
## the scene has its own back. The verdicts are `test_coop_watch_frames_judge.gd`'s.

const StepTest: GDScript = preload("res://tests/test_m5_coop_watch_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_watch_frames_check.gd")
const FRAME_LIMIT: int = 5000


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	for found: AcceptanceStep in suites[0].steps:
		if found.id == Check.CHECK:
			return found
	return null


func test_the_step_is_in_the_suite_and_draws_no_second_picture_of_its_own() -> String:
	var step: AcceptanceStep = _step()
	if step == null or not step.has_check(Check.CHECK):
		return "m5 has no %s step with its check" % Check.CHECK
	if not AcceptanceEyeMirror.measures_frame_times(step):
		return "the eye mirror would be drawn in the frames it times"
	var found: Dictionary = Check.settings()
	if found.has("error"):
		return found["error"]
	var needed: float = CoopWatchWindow.SEATS.size() * CoopWatchFrames.RATES.size() \
		* (float(found["settle_seconds"]) + float(found["measure_seconds"]))
	return "" if needed * 1.5 < step.time_limit_seconds else "%.0f s of windows in a step of %.0f s" % [
		needed, step.time_limit_seconds]


func test_the_runner_measures_every_seat_and_rate_and_puts_the_scene_back() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(_step())
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var session: LocalSession = main.get("session") as LocalSession
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var watch: CoopWatchWiring = (main.get("destroyed") as DestroyedWiring).watch
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif main.get("session") != session or watch.fade.up() or watch.picture.is_watching():
		problem = "the step left the scene in the co-op game"
	elif watch.picture.look != WatchPictureLook.load_file():
		problem = "the step left its own rate in the scene: %s" % watch.picture.look
	else:
		problem = _measured(runner.reports[0].steps[0]["measurements"])
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


## What the report lacks, or "".
static func _measured(found: Dictionary) -> String:
	for seat: String in CoopWatchWindow.SEATS:
		for every: int in CoopWatchFrames.RATES:
			var name: String = "%s_every_%d" % [seat, every]
			var numbers: Dictionary = found.get(name, {})
			var frames: int = int(numbers.get("frames", 0))
			if frames < 30 or absi(int(numbers["pictures"]) - frames / every) > 1:
				return "%s: %s pictures in %d frames" % [name, numbers.get("pictures"), frames]
			if int(numbers["robots"]) < 1:
				return "%s: no robot is left" % name
			if numbers["gpu_result"] != AcceptanceReport.RESULT_SKIPPED:
				return "%s: judged off the headset" % name
			if numbers["judged"] != (every == int(WatchPictureLook.load_file()["every_frames"])):
				return "%s: judged is %s" % [name, numbers["judged"]]
			if (seat == CoopWatchWindow.HOST) != numbers.has("parts_summary"):
				return "%s: the hosting parts are %s" % [name, numbers.get("parts_summary", "missing")]
	return ""
