class_name AcceptanceChecks
extends AcceptanceCheckJudges

## The one place that maps a check name to the code that judges it (DEV-6, #817),
## with the samplers a step's checks fill while it runs. `AcceptanceRunner` makes
## one per step, feeds it frames and ticks, and asks it for each check's result,
## so a new check adds a judge here and the runner does not grow.
##
## The checks that read the state a replay ended in (`AcceptanceStep.REPLAY_CHECKS`)
## go to `AcceptanceStateChecks`; every other known check has a judge in `_judges`,
## or in a check file under `acceptance/checks/` (`AcceptanceCheckFiles`, #1297).
## A unit test pins that they together cover `AcceptanceCheckFiles.known_checks()`.

const UNKNOWN_CHECK: String = "unknown check"


## The samplers that start with the step, before its comfort preset is set.
static func begin(step: AcceptanceStep, xr_available: bool, on_headset: bool, grab: Callable) -> AcceptanceChecks:
	var checks: AcceptanceChecks = AcceptanceChecks.new()
	if step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET) \
			and AcceptanceFrameBudgetCheck.measures_here(xr_available, on_headset):
		checks.frames = AcceptanceFrameBudgetCheck.new(step)
	if step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET):
		checks.cpu_parts = AcceptanceCpuParts.new(step.settle_seconds, step.measure_seconds)
		if AcceptanceHeadlessParts.wanted(): checks.cpu_parts.headless = AcceptanceHeadlessParts.new()  # #2720.
		checks.perf = AcceptancePerfNotices.new()
	checks.view = AcceptanceViewFlatCheck.for_step(step, xr_available, on_headset, grab)
	checks.lights = AcceptanceLightsSampler.for_step(step, on_headset)
	checks.wall_lights = AcceptanceWallLights.for_step(step)
	return checks


## The samplers that read the scene, once the step's comfort preset is set.
func begin_scene(step: AcceptanceStep, main: Node) -> void:
	comfort = AcceptanceComfortCheck.for_step(step, main)
	flight = AcceptanceFlightTestCheck.for_step(step, main)
	changes = AcceptancePresetChanges.for_step(step)
	pause = AcceptancePauseCheck.for_step(step)
	hit_motion = AcceptanceHitMotionCheck.for_step(step)
	map_route = AcceptanceMapRouteCheck.for_step(step)
	escape_cue = AcceptanceEscapeCueCheck.for_step(step)
	map_markers = AcceptanceMapMarkersCheck.for_step(step)
	vignette = AcceptanceVignetteCheck.for_step(step)
	refresh_120 = AcceptanceRefresh120.apply(main, step)  # After the preset, so its rate is asked again.
	AcceptanceRunStep.begin(main, step)  # A run step's run, or none (#989).
	map_place = AcceptanceMapPlace.apply(main, step)
	rock_soften = AcceptanceRockSoften.apply(step, main)  # Draws the test tunnel too (#2587).
	AcceptanceWallViewTunnel.draw_for(step, main)  # Before the flight, so its walls are the tunnel's (#2651).
	step_skin = AcceptanceStepSkin.apply(step)  # Before the first sampled frame (#2788).
	if step_skin != null and step_skin.problem != "":
		frames = null  # A refused pack leaves `default` on: nothing is measured in its place.
		cpu_parts = null
		perf = null
	if cpu_parts != null: cpu_parts.begin(main)
	warm = AcceptanceFrameWarm.for_step(step)


## After the step's checks ran: the scene gets back what the step changed.
func end_step(main: Node) -> void:
	if frames != null:
		frames.times.end(main.get_tree() if main != null and main.is_inside_tree() else null)
	if cpu_parts != null: cpu_parts.end()
	if warm != null: warm.end()
	if drawn != null:
		drawn.end()
	if refresh_120 != null:
		refresh_120.restore(main)
		refresh_120 = null
	if map_place != null:
		map_place.restore(main)
		map_place = null
	if rock_soften != null:
		rock_soften.restore()
		rock_soften = null
	if step_skin != null:
		step_skin.restore()  # The pack before the step, on a pass, a failure or a time-out (#2788).


## One rendered frame. The frame the step starts on is not a frame budget sample.
func add_frame(frame_seconds: float, step_was_running: bool) -> void:
	if step_was_running and frames != null:
		frames.add(frame_seconds)
	if step_was_running and cpu_parts != null: cpu_parts.add_frame(frame_seconds)
	if view != null:
		view.add(frame_seconds)
	if flight != null:
		flight.add_frame(frame_seconds)
	if step_was_running and lights != null:
		lights.add_frame(frame_seconds)
	if step_skin != null: step_skin.add_frame(step_was_running)


## Before the frame that flies the replay's `tick`: a preset change or the
## pause, or its end, due then.
func before_tick(main: Node, tick: int) -> void:
	if changes != null:
		changes.apply(main, tick, comfort)
	if pause != null:
		pause.before_frame(main, tick)
	if map_place != null:
		map_place.before_tick(main)
	ViewPartTimes.lap(&"acceptance")  # The scene's frame comes next and laps its own parts (#2654).


## After a replay frame: the view's rotation for comfort_motion, its hit
## motion for hit_view_motion, the map's route for map_route and its markers
## for map_markers, the cockpit cue for escape_cue, the vignette for
## vignette, and what the pause held.
func after_tick(main: Node) -> void:
	if comfort != null:
		comfort.sample_main(main, ShipState.TICK_DT)
	if hit_motion != null:
		hit_motion.sample_main(main)
	if map_route != null:
		map_route.sample_main(main)
	if escape_cue != null:
		escape_cue.sample_main(main)
	if map_markers != null:
		map_markers.sample_main(main)
	if vignette != null:
		vignette.sample_main(main, ShipState.TICK_DT)
	if pause != null:
		pause.after_frame(main)
	if lights != null:
		lights.sample_main(main)
	if wall_lights != null: wall_lights.sample_main(main)
	if warm != null: warm.after_tick(main)


## True while a sampler still needs frames.
func sampling() -> bool:
	return (frames != null and not frames.done()) or (view != null and not view.done()) \
		or (flight != null and not flight.done())


## Whether a check of `step` still waits on the headset's session, controllers or refresh rate.
func waits_for_xr(step: AcceptanceStep, runner: AcceptanceRunner) -> bool:
	if not runner.xr_available():
		return false
	if step.has_check(AcceptanceStep.CHECK_XR_SESSION) and not runner.xr_begun:
		return true
	if step.has_check(AcceptanceStep.CHECK_CONTROLLERS_BOUND) and not runner.controllers.settled():
		return true
	var reads_rate: bool = step.has_check(AcceptanceStep.CHECK_REFRESH_RATE) \
		or step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET)
	return reads_rate and not AcceptanceRefreshCheck.settled(runner.main)


## True while the step still needs frames once its replay has flown: a sampler, the headset's
## session (counted in `runner.xr_waited`), then a check's drawn frames (#1480), started here once.
## After a flown replay the scene's processing stays off while the drawn frames are waited for, so
## the session holds still on the replay's last tick at any frame rate (#1864); samplers and the
## headset waits still get the scene's frames (the refresh rate settles in `main._process`).
func still_waits(step: AcceptanceStep, runner: AcceptanceRunner, flown: bool = false) -> bool:
	if sampling():
		return true
	if waits_for_xr(step, runner) and runner.xr_waited < AcceptanceRunner.XR_WAIT_FRAMES:
		runner.xr_waited += 1
		return true
	if not _frame_work_started:
		_frame_work_started = true
		drawn = AcceptanceFrameHook.start_work(step, runner, drawn)
	var waits: bool = drawn != null and drawn.still_waiting()
	if flown and waits:
		runner.main.set_process(false)  # Back on once the wait ends: the runner, a time-out or the reset.
	return waits


## Every check name `run` can judge: the replay checks, those with a judge here and the check files'.
func judged_checks() -> Array[String]:
	var names: Array[String] = AcceptanceStep.REPLAY_CHECKS.duplicate()
	names.append_array(_judges().keys())
	names.append_array(AcceptanceCheckFiles.judges().keys())
	return names


## [result, message] for one check of `step`, adding its measurements.
func run(check: String, step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if AcceptanceStep.REPLAY_CHECKS.has(check):
		return AcceptanceStateChecks.run(check, step, runner.main.get("session"), runner.flown(), measurements)
	var judge: Callable = _judges().get(check, AcceptanceCheckFiles.judges().get(check, Callable()))
	if not judge.is_valid():
		return [AcceptanceReport.RESULT_FAIL, UNKNOWN_CHECK]
	return judge.call(step, runner, measurements)
