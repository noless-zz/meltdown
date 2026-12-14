extends RefCounted

## The `launch_iris` check (#2364, RUN-3, CMF-3, CMF-8, ARC-3, decision record
## 0005), lane-a's file under `acceptance/checks/`. In `suites/m6/iris.json`:
##
##     {"id": "launch_iris", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "launch_iris"]}
##
## After the replay a lost run opens the base, as `launch_fade` does, and the
## pilot presses the launch station's launch row through the scene's own
## `apply_controls` and `advance_frame`. From the press until the level starts:
## the iris view (`HubLaunch.iris_view`) must come up with its blades shut,
## open fully before the launch's fade begins, and fade out with the view; it
## and the camera must not move; the level must start behind a full fade.
## Frames from the cockpit are saved as `<step id>_half_open.png` and
## `<step id>_open.png` (skipped on a headless display, never failing the
## step). It moves the run on, so it is the step's last check.

const CHECK: String = "launch_iris"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const FADE_CHECK: GDScript = preload("res://acceptance/checks/launch_fade_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_launch_iris_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_launch_iris_fitting.json"
const FRAME: float = 1.0 / 72.0
## Longer than the longest launch a fade file allows (`LaunchFade.RANGES` and `OPTIONAL_RANGES`).
const MAX_SECONDS: float = 20.0
const A: Dictionary = {DestroyedWiring.RESTART_BUTTON: true}


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = judge_launch(runner, step.id, hub, measurements)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## With the hub just opened: waits out the arrival, presses Launch and judges
## the iris view on every frame until the level starts.
static func judge_launch(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	var main: Node = runner.main
	var camera: Node3D = main.get_node_or_null("XRRig/Camera") as Node3D
	var launch: HubLaunch = hub.launching
	if camera == null or launch.iris_view == null or launch.room_overlay == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no camera, room fade or iris view"]
	var problem: String = FADE_CHECK._arrive(main, launch)
	if problem == "":
		problem = FADE_CHECK._select_launch(main, hub)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var ended: LocalSession = main.get("session")
	FADE_CHECK._frame(main, {}, Vector2.ZERO)
	FADE_CHECK._frame(main, A, Vector2.ZERO)
	if not launch.is_launching():
		return [AcceptanceReport.RESULT_FAIL, "pressing the launch row did not start the launch"]
	var tracked: Transform3D = camera.transform
	var placed: Transform3D = camera.global_transform
	var view_at: Transform3D = launch.iris_view.global_transform
	var seen: Dictionary = {"shut_shown": false, "open_before_fade": false, "last": 0.0, "half": "", "open": ""}
	var frames: int = 0
	while main.get("session") == ended and frames < ceili(MAX_SECONDS / FRAME):
		var view: ExitIrisLaunch = launch.iris_view
		var openness: float = view.iris.openness if view.visible else 0.0
		if launch.is_launching() and openness < float(seen["last"]) - 0.0001:
			return [AcceptanceReport.RESULT_FAIL, "the iris closed again during the launch"]
		if not camera.transform.is_equal_approx(tracked) or not camera.global_transform.is_equal_approx(placed) \
				or not view.global_transform.is_equal_approx(view_at):
			return [AcceptanceReport.RESULT_FAIL, "the camera or the iris view moved during the launch"]
		var before_fade: bool = launch.fade.alpha() == 0.0
		seen["shut_shown"] = seen["shut_shown"] or (launch.fade.scene_alpha() >= 1.0 and openness < 0.01)
		seen["open_before_fade"] = seen["open_before_fade"] or (before_fade and openness >= 1.0 and view.visible)
		if seen["half"] == "" and before_fade and openness >= 0.5:
			seen["half"] = _shot(runner, "%s_half_open" % step_id)
		if seen["open"] == "" and before_fade and openness >= 1.0:
			seen["open"] = _shot(runner, "%s_open" % step_id)
		seen["last"] = openness if launch.is_launching() else seen["last"]
		FADE_CHECK._frame(main, {}, Vector2.ZERO)
		frames += 1
	measurements["launch_seconds"] = snappedf((frames + 1) * FRAME, 0.01)
	measurements["screenshot_half_open"] = seen["half"]
	measurements["screenshot_open"] = seen["open"]
	if main.get("session") == ended or hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "pressing launch did not leave the base for the level"]
	if not seen["shut_shown"] or not seen["open_before_fade"]:
		return [AcceptanceReport.RESULT_FAIL, "the iris was not seen shut and then open before the fade (%s)" % seen]
	var dark: float = (main.get("fade_overlay") as FadeOverlay).get_alpha()
	if dark < 1.0 or launch.iris_view.visible:
		return [AcceptanceReport.RESULT_FAIL, "the level started before the view was dark (%.2f)" % dark]
	return [AcceptanceReport.RESULT_PASS, "the iris opened from shut before the fade; dark after %.2f s; camera still" %
		measurements["launch_seconds"]]


## A frame from the cockpit as the pilot sees it; skipped on a headless display.
static func _shot(runner: AcceptanceRunner, shot_name: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	return LAYOUT_CHECK._screenshot(runner, shot_name)


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
