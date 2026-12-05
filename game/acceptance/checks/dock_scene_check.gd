extends RefCounted

## The `dock_scene` check (#1826, CRW-2, CMF-3, CMF-8, PRF-7), lane-b's file
## under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "dock_scene", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "dock_scene"]}
##
## After the replay the ship is lost and the end screen's restart pressed, as
## the `hub_room` check does, so the hub opens in the home base room. From then
## until the stations' opening walk is done the room's cover must be full and
## the docking scene playing; the scene must last its `min_seconds`; then the
## room fades in and the scene ends. Pictures are saved beside the replay
## screenshots for the reviewer (decision record 0005): `<step id>_dock_start.png`
## on the first frame, `<step id>_dock_mid.png` half way through the least
## time, and `<step id>_dock_room.png` once the room is clear. A screenshot
## that cannot be taken is noted and never fails the step. It moves the run
## on, so it is the step's last check. How the scene looks and whether the
## wait feels long stay the owner's headset check (gate #1304).

const CHECK: String = "dock_scene"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_dock_scene_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_dock_scene_fitting.json"
const FRAME: float = 1.0 / 72.0
## Far more frames than the scene, the walk and the fade in take together.
const MAX_FRAMES: int = 2000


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
		verdict = _judge_arrival(step, runner, hub, measurements)
	hub.close()
	_remove_scratch()
	return verdict


## Flies the arrival frame by frame from the hub opening until the room is clear.
static func _judge_arrival(step: AcceptanceStep, runner: AcceptanceRunner, hub: HubWiring, measurements: Dictionary) -> Array:
	var launch: HubLaunch = hub.launching
	if launch.dock == null:
		return [AcceptanceReport.RESULT_FAIL, "the base opened without a docking scene"]
	var motion: DockMotion = launch.dock.motion
	measurements["still"] = motion.still
	if not launch.docking():
		return [AcceptanceReport.RESULT_FAIL, "the docking scene is not playing as the base opens"]
	measurements["screenshot_start"] = ROOM_CHECK._screenshot(runner, "%s_dock_start" % step.id)
	var mid: int = ceili(motion.min_seconds * 0.5 / FRAME)
	var walk_frames: int = 0
	var covered: int = 0
	for frame: int in MAX_FRAMES:
		var walking: bool = hub.stations != null and hub.stations.opening()
		var cover: float = ROOM_CHECK.room_fade(launch)
		if walking:
			walk_frames += 1
		if walking and (cover < 1.0 or not launch.docking()):
			return [AcceptanceReport.RESULT_FAIL, "frame %d: the walk runs with the room's cover at %.3f, scene %s" % [
				frame, cover, "playing" if launch.docking() else "stopped"]]
		if cover >= 1.0:
			covered += 1
		if cover <= 0.0:
			break
		if frame == mid:
			measurements["screenshot_mid"] = ROOM_CHECK._screenshot(runner, "%s_dock_mid" % step.id)
		ROOM_CHECK._frame(runner.main, {})
	measurements["walk_frames"] = walk_frames
	measurements["covered_seconds"] = snappedf(covered * FRAME, 0.01)
	if ROOM_CHECK.room_fade(launch) > 0.0:
		return [AcceptanceReport.RESULT_FAIL, "the room never cleared after %d frames" % MAX_FRAMES]
	if covered * FRAME < motion.min_seconds - FRAME:
		return [AcceptanceReport.RESULT_FAIL, "the room was covered %.2f s, under the scene's %.1f s" % [
			covered * FRAME, motion.min_seconds]]
	if launch.docking() or launch.dock.visible:
		return [AcceptanceReport.RESULT_FAIL, "the docking scene still shows over the clear room"]
	measurements["screenshot_room"] = ROOM_CHECK._screenshot(runner, "%s_dock_room" % step.id)
	return [AcceptanceReport.RESULT_PASS, "the room stayed covered %.2f s (walk %d frames) under the %s docking scene" % [
		covered * FRAME, walk_frames, "still" if motion.still else "flying"]]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
