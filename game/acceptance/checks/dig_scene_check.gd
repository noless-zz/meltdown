extends RefCounted

## The `dig_scene` check (#1959, RUN-1, RUN-3, CRW-2, CMF-3, CMF-8), lane-b's
## file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "dig_scene", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "dig_scene"]}
##
## The step's run has the shipped shafts (`AcceptanceRunStep.begin`). After the
## replay escapes the run's first level, scripted controller values go
## through the scene's own `apply_controls` and `advance_frame` until the
## escape screen's prompt shows, then A opens the shaft choice. The carrier's
## dig (`DigScene`) must then be playing from depth 1 to 2 with the shaft
## panel still hidden, its rock must move on every frame until it eases to a
## stop once the gauge is full (#2542, `dig_ends` checks the stop), the hangar's port
## must be open with rock from its bottom to its top on every frame
## (`AcceptanceOpenPort`, #2723), and after the dig's
## least time the readout must show the next depth and the panel must show. Pictures are saved beside the replay
## screenshots for the reviewer (decision record 0005):
## `<step id>_dig_start.png` as the dig starts and `<step id>_dig_arrived.png`
## once the dig has arrived. A screenshot that cannot be taken is noted and
## never fails the step. The panel is closed again without choosing. Whether
## the carrier reads as digging deeper, and comfort on preset 1, stay the
## owner's headset check (gate #1304).

const CHECK: String = "dig_scene"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if destroyed == null or level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var waited: int = 0
	while not destroyed.escape.sequence.prompt_shown() and waited < WAIT_FRAMES:
		LOOK_CHECK._frame(main, {})
		waited += 1
	if not destroyed.escape.sequence.prompt_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen's prompt never showed"]
	LOOK_CHECK._frame(main, {})
	LOOK_CHECK._frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	if not choice.is_open() or choice.dig == null:
		return [AcceptanceReport.RESULT_FAIL, "A on the escape screen did not open the shaft choice"]
	var verdict: Array = judge_dig(runner, step.id, choice, measurements)
	choice.close()
	if verdict[0] == AcceptanceReport.RESULT_PASS and choice.dig.visible:
		return [AcceptanceReport.RESULT_FAIL, "the dig still shows after the panel closed"]
	return verdict


## Watches the open `choice`'s dig until it has arrived.
static func judge_dig(runner: AcceptanceRunner, step_id: String, choice: ShaftChoiceWiring, measurements: Dictionary) -> Array:
	var dig: DigScene = choice.dig
	var motion: DigMotion = dig.motion
	measurements["still"] = motion.still
	measurements["depths"] = "%d,%d" % [motion.from_depth, motion.to_depth]
	if not dig.playing() or not dig.visible:
		return [AcceptanceReport.RESULT_FAIL, "the dig is not playing after the escape"]
	if choice.choosing() or choice.panel.visible:
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel shows at the start of the dig, not after it"]
	if motion.from_depth != 1 or motion.to_depth != 2:
		return [AcceptanceReport.RESULT_FAIL, "the dig goes from depth %d to %d, not 1 to 2" % [motion.from_depth,
			motion.to_depth]]
	var blocked: String = AcceptanceOpenPort.walls(dig.hangar_pieces(), dig.look)
	if blocked != "":
		return [AcceptanceReport.RESULT_FAIL, blocked]
	measurements["screenshot_start"] = _screenshot(runner, "%s_dig_start" % step_id)
	var frames: int = ceili(maxf(motion.min_seconds, motion.arrive_seconds) / ShipState.TICK_DT) + 1
	var last: PackedFloat32Array = dig.strip_heights()
	for frame: int in frames:
		var travel: float = motion.rock_travel()
		LOOK_CHECK._frame(runner.main, {})
		if not choice.is_open():
			return [AcceptanceReport.RESULT_FAIL, "frame %d: the shaft choice closed by itself" % frame]
		var now: PackedFloat32Array = dig.strip_heights()
		# Once the rock has eased to a stop it rightly stands still (#2542).
		if now == last and motion.rock_travel() - travel > 0.00001:
			return [AcceptanceReport.RESULT_FAIL, "frame %d: the rock stood still" % frame]
		var bare: String = AcceptanceOpenPort.rock(dig.hangar_pieces(), dig.look)
		if bare != "":
			return [AcceptanceReport.RESULT_FAIL, "frame %d: %s" % [frame, bare]]
		last = now
	measurements["readout"] = dig.readout_text()
	if dig.readout_text() != str(dig.look["readout_format"]) % 2:
		return [AcceptanceReport.RESULT_FAIL, "after %.1f s the readout shows %s" % [frames * ShipState.TICK_DT,
			dig.readout_text()]]
	if not motion.done(false):
		return [AcceptanceReport.RESULT_FAIL, "the dig has not played its %.1f s" % motion.min_seconds]
	if not choice.choosing() or not choice.panel.visible:
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel did not show once the dig had played"]
	measurements["screenshot_arrived"] = _screenshot(runner, "%s_dig_arrived" % step_id)
	return [AcceptanceReport.RESULT_PASS, "the %s dig went from depth 1 to 2 before the shaft choice" % [
		"still" if motion.still else "juddering"]]


## Draws the frame and saves it under `shot_name`; returns the path, or why there is none.
static func _screenshot(runner: AcceptanceRunner, shot_name: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = runner.screenshots.dir.path_join(LOOK_CHECK.SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s.png" % shot_name)
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]
