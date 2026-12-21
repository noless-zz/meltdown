class_name AcceptanceCheckJudges
extends RefCounted

## The samplers a step fills and the judge of each check that reads them (DEV-6, #817):
## the base of `AcceptanceChecks`, kept apart so that file stays under the size limit
## (#2027). `AcceptanceChecks` adds the step's life cycle and `run`; callers only use it.

## What a frame_budget, comfort_motion, view_not_flat (#737) or flight_test_result
## step samples here, or null when the step does not list it or it cannot run here.
var frames: AcceptanceFrameBudgetCheck = null
var cpu_parts: AcceptanceCpuParts = null  # A frame_budget step's CPU split, on every platform (#1855).
var warm: AcceptanceFrameWarm = null  # A frame_budget step's shader warm-up in its settle frames (#1953).
var perf: AcceptancePerfNotices = null  # A frame_budget step's performance levels and notices (#2239).
var comfort: AcceptanceComfortCheck = null
var view: AcceptanceViewFlatCheck = null
var flight: AcceptanceFlightTestCheck = null
var changes: AcceptancePresetChanges = null  # The step's mid-flight presets (#777), or null.
var pause: AcceptancePauseCheck = null  # The step's solo pause (#804), or null.
var hit_motion: AcceptanceHitMotionCheck = null  # The step's hit shake and spin (#849), or null.
var refresh_120: AcceptanceRefresh120 = null  # The choice a 120 Hz step replaced (#851), or null.
var map_route: AcceptanceMapRouteCheck = null  # The held map's escape route (#884), or null.
var escape_cue: AcceptanceEscapeCueCheck = null  # The cockpit's meltdown cue (#885), or null.
var map_markers: AcceptanceMapMarkersCheck = null  # The held map's exit and reactor (#913), or null.
var vignette: AcceptanceVignetteCheck = null  # The comfort vignette shown (#850), or null.
var lights: AcceptanceLightsSampler = null  # The lights in view on each frame (#1525), or null.
var wall_lights: AcceptanceWallLights = null  # The lights each wall piece pays for (#2634), or null.
var map_place: AcceptanceMapPlace = null  # The map's place for the step (#1712), or null.
var rock_soften: AcceptanceRockSoften = null  # The rock soften test's switch before the step (#2274), or null.
var step_skin: AcceptanceStepSkin = null  # The step's skin pack and the one before it (#2788), or null.
## Script errors logged before the step started, set by the runner once the
## samplers above exist; no_script_errors counts the rest.
var errors_at_start: int = 0
## True once a shaft step's `next_replay` has been started (#1065, `AcceptanceShaftStep.flies_on`).
var next_started: bool = false
## The drawn frames the step's check files asked for (#1480), made when their frame work starts,
## or null when no check has any; tests set their own before the step ends.
var drawn: AcceptanceFrameHook = null
var _frame_work_started: bool = false


func _judges() -> Dictionary[String, Callable]:
	return {
		AcceptanceStep.CHECK_COMFORT_MOTION: _comfort_motion,
		AcceptanceStep.CHECK_XR_SESSION: _xr_session,
		AcceptanceStep.CHECK_NO_SCRIPT_ERRORS: _no_script_errors,
		AcceptanceStep.CHECK_CONTROLLERS_BOUND: _controllers_bound,
		AcceptanceStep.CHECK_REFRESH_RATE: _refresh_rate,
		AcceptanceStep.CHECK_ESCAPE_SCREEN: _escape_screen,
		AcceptanceStep.CHECK_FRAME_BUDGET: _frame_budget,
		AcceptanceStep.CHECK_VIEW_NOT_FLAT: _view_not_flat,
		AcceptanceStep.CHECK_FLIGHT_TEST_RESULT: _flight_test_result,
		AcceptanceStep.CHECK_HELD_WHILE_PAUSED: _held_while_paused,
		AcceptanceStep.CHECK_HIT_VIEW_MOTION: _hit_view_motion,
		AcceptanceStep.CHECK_MAP_ROUTE: _map_route,
		AcceptanceStep.CHECK_ESCAPE_CUE: _escape_cue,
		AcceptanceStep.CHECK_MAP_MARKERS: _map_markers,
		AcceptanceStep.CHECK_VIGNETTE: _vignette,
		AcceptanceStep.CHECK_RUN_ADVANCES: _run_advances,
		AcceptanceStep.CHECK_SHAFT_CHOICE: _shaft_choice,
		AcceptanceStep.CHECK_COMPONENTS_BANK: _components_bank,
		AcceptanceStep.CHECK_COLLECTED: _collected,
		AcceptanceStep.CHECK_CREW_JOINS: _crew_joins,
		AcceptanceStep.CHECK_CRAFT_AND_FIT: _craft_and_fit,
		AcceptanceStep.CHECK_SUSPEND_RESUME: _suspend_resume,
		AcceptanceStep.CHECK_AUTO_LEVEL_OPTION: _auto_level_option,
		AcceptanceStep.CHECK_ABANDON_RUN: _abandon_run,
	}


func _comfort_motion(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return comfort.run(measurements) if comfort != null else [AcceptanceReport.RESULT_FAIL, "not sampled"]


func _xr_session(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceXrSessionCheck.run(runner.xr_available(), runner.xr_begun, runner.xr_waited,
		AcceptanceRunner.XR_WAIT_FRAMES, step.required, measurements)


func _no_script_errors(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return runner.errors.judge(errors_at_start, measurements)


func _controllers_bound(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return runner.controllers.run(runner.xr_available(), step.required, measurements)


func _refresh_rate(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceRefreshCheck.run(runner.main, runner.xr_available(), step.required, measurements,
		step.refresh_120)


func _escape_screen(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceEscapeScreenCheck.run(runner.main, runner.flown(), measurements)


func _frame_budget(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if step_skin != null and step_skin.problem != "":
		return [AcceptanceReport.RESULT_FAIL, step_skin.problem]  # Never `default`'s frames in its place (#2788).
	var verdict: Array = AcceptanceFrameBudgetCheck.run(runner.main, runner.xr_available(), runner.on_headset,
		step, frames, measurements)
	if warm != null: warm.report(measurements)
	if cpu_parts != null: cpu_parts.over_budget.log_step(step, runner.main, measurements)  # #1953.
	if perf != null: verdict = [verdict[0], "%s; %s" % [verdict[1], perf.report(measurements)]]
	return verdict if cpu_parts == null else [verdict[0], "%s; %s" % [verdict[1], cpu_parts.report(measurements)]]


func _view_not_flat(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceViewFlatCheck.run(runner.xr_available(), runner.on_headset, step, view, measurements)


func _flight_test_result(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return flight.run(measurements)


func _held_while_paused(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return pause.judge(measurements) if pause != null else [AcceptanceReport.RESULT_FAIL, "no pause flown"]


func _hit_view_motion(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return hit_motion.run(measurements) if hit_motion != null else [AcceptanceReport.RESULT_FAIL, "not sampled"]


func _map_route(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return map_route.run(measurements) if map_route != null else [AcceptanceReport.RESULT_FAIL, "not sampled"]


func _escape_cue(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return escape_cue.run(measurements) if escape_cue != null else [AcceptanceReport.RESULT_FAIL, "not sampled"]


func _map_markers(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return map_markers.run(measurements) if map_markers != null else [AcceptanceReport.RESULT_FAIL, "not sampled"]


func _vignette(_step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return vignette.run(measurements) if vignette != null else [AcceptanceReport.RESULT_FAIL, "not sampled"]


func _run_advances(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceRunStep.run(step, runner.main, runner.flown(), measurements)


func _shaft_choice(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceShaftChoiceCheck.run(step, runner.main, runner.flown(), measurements)


func _components_bank(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceComponentsBankCheck.run(step, runner.main, runner.flown(), measurements)


func _collected(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceCollectedCheck.run(step, runner.main, runner.flown(), measurements)
func _crew_joins(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceCrewJoinsCheck.run(step, runner.main, runner.flown(), measurements)


func _craft_and_fit(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceCraftAndFitCheck.run(runner.main, runner.flown(), measurements)


func _suspend_resume(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceSuspendResumeCheck.run(step, runner.main, runner.flown(), measurements)


func _auto_level_option(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceAutoLevelCheck.run(runner.main, measurements)


func _abandon_run(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceAbandonRunCheck.run(step, runner.main, runner.flown(), measurements)
