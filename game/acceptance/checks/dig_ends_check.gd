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
## gauge is full and `<step id>_stopped.png` after the stop, each after the
## frames that changed the scene have been drawn (`AcceptanceDrawnBase`, #2804):
## photographed inside the changing frame, the DEPTH readout had no letters and
## the gauge stood where the last drawn frame left it. A screenshot that
## cannot be taken is noted and never fails the step. The panel is closed
## again without choosing. Whether the dig reads as a dig that finishes stays
## the owner's headset check (`carrier_dig`, gate #1304).

const CHECK: String = "dig_ends"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
## 30 s of frames bounds each wait; the dig itself is a few seconds.
const WAIT_FRAMES: int = 1800
## How long the rock must then stand still: a second.
const HOLD_FRAMES: int = 60
## The filling picture is taken this long before the gauge is full.
const FILLING_LEAD_SECONDS: float = 0.25


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	base.run(frames, [LOOK_CHECK.open_choice.bind(runner.main, frames), _fill.bind(base),
		_stop.bind(base, step.id), _stopped.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Plays the open choice's dig until just before its gauge is full.
static func _fill(base: AcceptanceDrawnBase) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	if choice.dig == null or not choice.dig.playing():
		return "A on the escape screen did not start the dig"
	var dig: DigScene = choice.dig
	var motion: DigMotion = dig.motion
	base.measured["still"] = motion.still
	base.measured["stop_seconds"] = motion.stop_seconds
	var first: PackedFloat32Array = dig.strip_heights()
	var frames: int = 0
	while motion.elapsed < motion.arrive_seconds - FILLING_LEAD_SECONDS and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		frames += 1
	return "the rock did not move while the gauge filled" if dig.strip_heights() == first else ""


## The filling picture, then the gauge fills and the rock must stop and stand still.
static func _stop(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_filling"] = LOOK_CHECK.photograph(base.runner, "%s_filling" % step_id)["shot"]
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var dig: DigScene = choice.dig
	var motion: DigMotion = dig.motion
	var frames: int = 0
	while motion.elapsed < motion.stop_end() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		frames += 1
	base.measured["stopped_at_s"] = snappedf(motion.elapsed, 0.001)
	if motion.speed() != 0.0:
		return "%.2f s after the gauge filled the rock still moves at %.2f m/s" % [
			motion.elapsed - motion.arrive_seconds, motion.speed()]
	LOOK_CHECK._frame(base.runner.main, {})
	var held: PackedFloat32Array = dig.strip_heights()
	for frame: int in HOLD_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		if not choice.is_open() or not dig.visible:
			return "frame %d after the stop: the dig closed by itself" % frame
		if dig.strip_heights() != held:
			return "frame %d after the stop: the rock or the hangar moved" % frame
		if dig.arriving_shown():
			return "the Arriving sign shows with nothing loading"
	return ""


## After the stop: the depth dug down to, the shaft panel, and their picture.
static func _stopped(base: AcceptanceDrawnBase, step_id: String) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var dig: DigScene = choice.dig
	base.measured["screenshot_stopped"] = LOOK_CHECK.photograph(base.runner, "%s_stopped" % step_id)["shot"]
	if dig.motion.speed() != 0.0:
		return "the rock moves again after the stop"
	if dig.readout_text() != str(dig.look["readout_format"]) % dig.motion.to_depth:
		return "after the stop the readout shows %s" % dig.readout_text()
	if not choice.choosing() or not choice.panel.visible:
		return "the shaft panel did not show after the stop"
	base.summary = "the rock eased to a stop %.2f s after the gauge filled and held still" % dig.motion.stop_seconds
	return ""
