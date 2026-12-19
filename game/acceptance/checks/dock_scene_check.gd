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
## the docking scene playing, its hangar's port open with rock all over it
## behind the doors (`AcceptanceOpenPort`, #2723); the scene must last its `min_seconds`; then the
## room fades in and the scene ends. On every fully covered frame the bay's
## doors, clamps and cradle must be drawn, and once the cover starts to clear
## they must stand at their end places with the doors shut
## (`AcceptanceDockPieces`, #2653). From the first clear frame the room is
## watched for `watch_seconds` more (`dock_scene.json` beside this file, #2623):
## an arrival hop once showed only after that frame (#2544), so no frame of the
## watch may show a launch or hop cover, or the pilot anywhere but at the place
## the base opened him at. Pictures are saved beside the replay
## screenshots for the reviewer (decision record 0005): `<step id>_dock_start.png`
## on the first frame, `<step id>_dock_mid.png` half way through the least
## time, `<step id>_dock_room.png` once the room is clear, and
## `<step id>_dock_settled.png` at the end of the watch. A screenshot
## that cannot be taken is noted and never fails the step. It moves the run
## on, so it is the step's last check. How the scene looks and whether the
## wait feels long stay the owner's headset check (gate #1304).

const CHECK: String = "dock_scene"
const DATA_FILE: String = "res://acceptance/checks/dock_scene.json"
const WATCH_KEY: String = "watch_seconds"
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
	var watch: Variant = load_watch_seconds()
	if watch is String:
		return [AcceptanceReport.RESULT_FAIL, watch]
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	if bay.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the docking scene's file is rejected: %s" % bay.error]
	measurements["bay_pieces"] = bay.pieces.size()
	var seat: Transform3D = _eye(hub)  # Where the base opened him, under the full cover.
	var motion: DockMotion = launch.dock.motion
	measurements["still"] = motion.still
	if not launch.docking():
		return [AcceptanceReport.RESULT_FAIL, "the docking scene is not playing as the base opens"]
	var pieces: Array[MeshInstance3D] = launch.dock.hangar_pieces()
	var blocked: String = AcceptanceOpenPort.walls(pieces, launch.dock.hangar_look)
	if blocked == "":
		blocked = AcceptanceOpenPort.rock(pieces, launch.dock.hangar_look)
	if blocked != "":
		return [AcceptanceReport.RESULT_FAIL, blocked]
	measurements["screenshot_start"] = ROOM_CHECK._screenshot(runner, "%s_dock_start" % step.id)
	var mid: int = ceili(motion.min_seconds * 0.5 / FRAME)
	var walk_frames: int = 0
	var covered: int = 0
	var clear_at: int = 0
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
		var lost: String = bay.undrawn(launch.dock) if cover >= 1.0 else bay.misplaced(launch.dock)
		if lost != "":
			return [AcceptanceReport.RESULT_FAIL, "frame %d of the docking scene, %s: %s" % [
				frame, "playing" if cover >= 1.0 else "ending", lost]]
		if cover <= 0.0:
			clear_at = frame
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
	var moved: String = _watch(runner.main, hub, seat, clear_at, ceili(float(watch) / FRAME))
	if moved != "":
		return [AcceptanceReport.RESULT_FAIL, moved]
	measurements["watched_seconds"] = float(watch)
	measurements["screenshot_settled"] = ROOM_CHECK._screenshot(runner, "%s_dock_settled" % step.id)
	return [AcceptanceReport.RESULT_PASS,
		"the room stayed covered %.2f s (walk %d frames) under the %s docking scene, then still for %.1f s" % [
			covered * FRAME, walk_frames, "still" if motion.still else "flying", float(watch)]]


## Judges the clear frame `clear_at` and the `frames` after it, flying each;
## "" when all show the room from `seat`, or a line naming the first that does not.
static func _watch(main: Node, hub: HubWiring, seat: Transform3D, clear_at: int, frames: int) -> String:
	for after: int in frames + 1:
		if after > 0:
			ROOM_CHECK._frame(main, {})
		var problem: String = _frame_problem(hub, seat)
		if problem != "":
			return "frame %d, %.2f s after the room cleared: %s" % [clear_at + after, after * FRAME, problem]
	return ""


## "" when this frame shows the clear room with the pilot at `seat`, by the
## rule of `test_hub_arrival_no_blip.gd`.
static func _frame_problem(hub: HubWiring, seat: Transform3D) -> String:
	if not hub.is_open() or not hub.room.visible:
		return "the base's room is hidden"
	var launch: HubLaunch = hub.launching
	if launch.is_launching():
		return "a launch runs (cover %.3f)" % launch.fade.cover()
	if launch.cover > 0.0 or (hub.hop != null and hub.hop.hopping()):
		return "a hop runs (cover %.3f)" % launch.cover
	if ROOM_CHECK.room_fade(launch) > 0.0:
		return "the room is covered again at %.3f" % ROOM_CHECK.room_fade(launch)
	if not _eye(hub).is_equal_approx(seat) or not hub.room.pilot_eye.is_equal_approx(seat):
		return "the pilot is at %s, not at %s where the base opened him" % [hub.room.pilot_eye.origin, seat.origin]
	return ""


## The pilot's eye in the room: the hops' when the room has places, else the seat's.
static func _eye(hub: HubWiring) -> Transform3D:
	return hub.hop.eye() if hub.hop != null else hub.room.pilot_eye


## The seconds the clear room is watched, or a line naming what the file gets wrong.
static func load_watch_seconds(path: String = DATA_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return "%s is missing or not a JSON object" % path
	var seconds: Variant = (parsed as Dictionary).get(WATCH_KEY)
	if typeof(seconds) != TYPE_FLOAT or float(seconds) <= 0.0:
		return "%s: \"%s\" must be a number above 0" % [path, WATCH_KEY]
	return seconds


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
