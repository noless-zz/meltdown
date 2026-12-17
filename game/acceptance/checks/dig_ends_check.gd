extends RefCounted

## The `dig_ends` check (#2542, RUN-1, RUN-3, CRW-2, CMF-3, DEV-7), lane-c's
## file under `acceptance/checks/`. In `suites/m6/story.json`:
##
##     {"id": "dig_ends", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "dig_ends"]}
##
## The replay escapes the run's first level and A on the escape screen starts
## the carrier's dig, as in `dig_scene`. The rock must move while the gauge
## fills; once it is full it must ease to a stop by `stop_seconds` later, and
## then stand still, the hangar's judder with it, for `HOLD_FRAMES` frames
## while the shaft panel shows. Nothing loads during the dig today (#1980),
## so the "Arriving" sign must stay hidden. Pictures are saved for the
## reviewer (decision record 0005): `<step id>_filling.png` just before the
## gauge is full and `<step id>_stopped.png` after the stop. A screenshot that
## cannot be taken is noted and never fails the step. The panel is closed
## again without choosing. Whether the dig reads as a dig that finishes stays
## the owner's headset check (`carrier_dig`, gate #1304).

const CHECK: String = "dig_ends"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
const DIG_CHECK: GDScript = preload("res://acceptance/checks/dig_scene_check.gd")
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
## How long the rock must then stand still: a second.
const HOLD_FRAMES: int = 60
## The filling picture is taken this long before the gauge is full.
const FILLING_LEAD_SECONDS: float = 0.25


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
	if not choice.is_open() or choice.dig == null or not choice.dig.playing():
		return [AcceptanceReport.RESULT_FAIL, "A on the escape screen did not start the dig"]
	var verdict: Array = judge_stop(runner, step.id, choice, measurements)
	choice.close()
	return verdict


## Watches the open `choice`'s dig fill its gauge and its rock stop.
static func judge_stop(runner: AcceptanceRunner, step_id: String, choice: ShaftChoiceWiring,
		measurements: Dictionary) -> Array:
	var dig: DigScene = choice.dig
	var motion: DigMotion = dig.motion
	measurements["still"] = motion.still
	measurements["stop_seconds"] = motion.stop_seconds
	var first: PackedFloat32Array = dig.strip_heights()
	var frames: int = 0
	while motion.elapsed < motion.arrive_seconds - FILLING_LEAD_SECONDS and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		frames += 1
	if dig.strip_heights() == first:
		return [AcceptanceReport.RESULT_FAIL, "the rock did not move while the gauge filled"]
	measurements["screenshot_filling"] = DIG_CHECK._screenshot(runner, "%s_filling" % step_id)
	while motion.elapsed < motion.stop_end() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		frames += 1
	measurements["stopped_at_s"] = snappedf(motion.elapsed, 0.001)
	if motion.speed() != 0.0:
		return [AcceptanceReport.RESULT_FAIL, "%.2f s after the gauge filled the rock still moves at %.2f m/s" % [
			motion.elapsed - motion.arrive_seconds, motion.speed()]]
	LOOK_CHECK._frame(runner.main, {})
	var held: PackedFloat32Array = dig.strip_heights()
	for frame: int in HOLD_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		if not choice.is_open() or not dig.visible:
			return [AcceptanceReport.RESULT_FAIL, "frame %d after the stop: the dig closed by itself" % frame]
		if dig.strip_heights() != held:
			return [AcceptanceReport.RESULT_FAIL, "frame %d after the stop: the rock or the hangar moved" % frame]
		if dig.arriving_shown():
			return [AcceptanceReport.RESULT_FAIL, "the Arriving sign shows with nothing loading"]
	if dig.readout_text() != str(dig.look["readout_format"]) % motion.to_depth:
		return [AcceptanceReport.RESULT_FAIL, "after the stop the readout shows %s" % dig.readout_text()]
	if not choice.choosing() or not choice.panel.visible:
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel did not show after the stop"]
	measurements["screenshot_stopped"] = DIG_CHECK._screenshot(runner, "%s_stopped" % step_id)
	return [AcceptanceReport.RESULT_PASS, "the rock eased to a stop %.2f s after the gauge filled and held still" % (
		motion.stop_seconds)]
