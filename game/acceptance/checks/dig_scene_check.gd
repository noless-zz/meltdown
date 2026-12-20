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
## once the dig has arrived, each after it has been drawn (`AcceptanceDrawnBase`,
## #2728). A screenshot that cannot be taken is noted and
## never fails the step. The panel is closed again without choosing. Whether
## the carrier reads as digging deeper, and comfort on preset 1, stay the
## owner's headset check (gate #1304).

const CHECK: String = "dig_scene"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	base.run(frames, [LOOK_CHECK.open_choice.bind(runner.main, frames), _start_of_dig.bind(base, step.id),
		_watch.bind(base), _arrived.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The dig as it starts, and its first picture.
static func _start_of_dig(base: AcceptanceDrawnBase, step_id: String) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	if choice.dig == null:
		return "the shaft choice has no dig"
	var dig: DigScene = choice.dig
	var motion: DigMotion = dig.motion
	base.measured["still"] = motion.still
	base.measured["depths"] = "%d,%d" % [motion.from_depth, motion.to_depth]
	if not dig.playing() or not dig.visible:
		return "the dig is not playing after the escape"
	if choice.choosing() or choice.panel.visible:
		return "the shaft panel shows at the start of the dig, not after it"
	if motion.from_depth != 1 or motion.to_depth != 2:
		return "the dig goes from depth %d to %d, not 1 to 2" % [motion.from_depth, motion.to_depth]
	var blocked: String = AcceptanceOpenPort.walls(dig.hangar_pieces(), dig.look)
	if blocked != "":
		return blocked
	base.measured["screenshot_start"] = _screenshot(base.runner, "%s_dig_start" % step_id)
	return ""


## Watches the dig until it has arrived and the shaft panel shows.
static func _watch(base: AcceptanceDrawnBase) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var dig: DigScene = choice.dig
	var motion: DigMotion = dig.motion
	var frames: int = ceili(maxf(motion.min_seconds, motion.arrive_seconds) / ShipState.TICK_DT) + 1
	var last: PackedFloat32Array = dig.strip_heights()
	for frame: int in frames:
		var travel: float = motion.rock_travel()
		LOOK_CHECK._frame(base.runner.main, {})
		if not choice.is_open():
			return "frame %d: the shaft choice closed by itself" % frame
		var now: PackedFloat32Array = dig.strip_heights()
		# Once the rock has eased to a stop it rightly stands still (#2542).
		if now == last and motion.rock_travel() - travel > 0.00001:
			return "frame %d: the rock stood still" % frame
		var bare: String = AcceptanceOpenPort.rock(dig.hangar_pieces(), dig.look)
		if bare != "":
			return "frame %d: %s" % [frame, bare]
		last = now
	base.measured["readout"] = dig.readout_text()
	if dig.readout_text() != str(dig.look["readout_format"]) % 2:
		return "after %.1f s the readout shows %s" % [frames * ShipState.TICK_DT, dig.readout_text()]
	if not motion.done(false):
		return "the dig has not played its %.1f s" % motion.min_seconds
	if not choice.choosing() or not choice.panel.visible:
		return "the shaft panel did not show once the dig had played"
	base.summary = "the %s dig went from depth 1 to 2 before the shaft choice" % ["still" if motion.still else "juddering"]
	return ""


## The picture of the arrived dig, which goes when the panel closes.
static func _arrived(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_arrived"] = _screenshot(base.runner, "%s_dig_arrived" % step_id)
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	choice.close()
	return "the dig still shows after the panel closed" if choice.dig.visible else ""


## Draws the frame and saves it under `shot_name`; returns the path, or why there is none.
static func _screenshot(runner: AcceptanceRunner, shot_name: String) -> String:
	return LOOK_CHECK.photograph(runner, shot_name)["shot"]
