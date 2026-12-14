extends RefCounted

## lane-a's `m6/iris` part (#2230, RUN-3, GFX-1, decision record 0005): the
## `exit_iris_round` step flies `bot_generated_escape` on seed 43 through the
## acceptance runner and takes screenshots from the ship of the curved iris
## ahead of it shut, half open and open, for the headset check that it reads
## as a round pressure iris, and a last one close in through the open iris,
## where the carrier's hangar fills the opening (#2231). The test runs the
## step and holds each screenshot tick to the iris's state on that tick in the
## flown scene, and the hangar to the iris's place.

const PART_PATH: String = "res://acceptance/suites/m6/iris.json"
const STEP_ID: String = "exit_iris_round"
const REPLAY: String = "res://acceptance/replays/bot_generated_escape.replay"
const FRAME_LIMIT: int = 30000
## [least, most] openness each screenshot must show, in tick order.
const SHOWN: Array[Array] = [[0.0, 0.0], [0.35, 0.65], [0.75, 1.0], [0.8, 1.0]]


func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_part_is_included_and_flies_the_escape() -> String:
	if not AcceptanceSuite.load_named("m6")[0].includes.has("m6/iris"):
		return "m6 does not include m6/iris"
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % STEP_ID):
		return "%s has no step %s" % [PART_PATH, STEP_ID]
	var step: AcceptanceStep = _step()
	if step == null or step.replay_path != REPLAY or step.level_seed != 43:
		return "the step does not fly %s on seed 43" % REPLAY
	if step.screenshot_ticks.size() != SHOWN.size():
		return "the step takes %d screenshots, not shut, half open, open and the hangar" % step.screenshot_ticks.size()
	return ""


func test_the_screenshots_show_it_shut_half_open_open_and_the_hangar() -> String:
	var step: AcceptanceStep = _step()
	if step == null:
		return "no step %s" % STEP_ID
	var runner: AcceptanceRunner = _run(step)
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var wiring: EscapeCueWiring = (runner.main.get("meltdown") as MeltdownWiring).escape
		problem = _shown(step, wiring)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	return problem


## Why a screenshot tick of `step` does not show the iris as `SHOWN` asks, or
## "": its openness on each tick from the flown scene's record of when it
## began to open, ahead of the ship before the escape.
func _shown(step: AcceptanceStep, wiring: EscapeCueWiring) -> String:
	if wiring.exit_iris == null or wiring.opening_tick < 0 or wiring.escape_tick < 0:
		return "the flight did not open the iris and escape"
	if wiring.exit_hangar == null or not wiring.exit_hangar.transform.is_equal_approx(wiring.exit_iris.transform):
		return "no hangar stands behind the iris for the last screenshot"
	var per_second: float = float(ReactorState.TICKS_PER_SECOND)
	for index: int in SHOWN.size():
		var tick: int = step.screenshot_ticks[index]
		var opening: float = float(tick - wiring.opening_tick) / per_second if tick >= wiring.opening_tick else -1.0
		var openness: float = ExitIris.openness_at(float(tick) / per_second, opening, -1.0, wiring.exit_iris.look)
		var bounds: Array = SHOWN[index]
		if tick >= wiring.escape_tick or openness < float(bounds[0]) or openness > float(bounds[1]):
			return "tick %d shows the iris %.2f open (opening from tick %d, escape on %d), wanted %s" % [
				tick, openness, wiring.opening_tick, wiring.escape_tick, bounds]
	return ""


func _run(step: AcceptanceStep) -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file("res://acceptance/suites/m6.json")
	var kept: Array[AcceptanceStep] = [step]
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
