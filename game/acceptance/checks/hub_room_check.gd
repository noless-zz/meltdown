extends RefCounted

## The `hub_room` check (#1298, CRW-2, CMF-11, GFX-4, decision record 0012),
## lane-c's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "hub_room", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "hub_room"]}
##
## After the replay the ship is lost and the end screen's restart pressed
## through the scene's own `apply_controls` and `advance_frame`, as a lost run
## opens the hub, with the profile and fitting kept in scratch files. The hub
## must then be open in the home base room, with its five stations present and
## each in reach of the seat or of its place (#1772), at most 8 lights, and the camera drawing the room
## alone. Closing the hub must hide the room and give the camera back its view.
## The pilot's ship must stand on the cradle. With the room open, two frames
## are drawn and saved beside the replay screenshots, so a reviewer can see the
## lit hangar and ship (decision record 0005): `<step id>_room.png`, a wide
## view from the seat, and `<step id>_room_ship.png`, the view turned towards
## the ship on its cradle (#1397). The camera is put back as it was after each.
## Arriving fades the room in (#1396), so before any picture the check flies
## idle frames until that fade is clear (`wait_for_arrival`, #1425); the other
## base checks that photograph the room wait the same way.
## A screenshot that cannot be taken is noted and never fails the step. It moves the run on,
## so it is the step's last check. How the room looks and feels stays
## human-checked in the headset.

const CHECK: String = "hub_room"
const PROFILE_FILE: String = "user://meltdown_acceptance_hub_room_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_hub_room_fitting.json"
const SHOT_FOLDER: String = "m6"
const FRAME: float = 1.0 / 72.0
## Long enough for the destroyed screen's fade and its restart prompt.
const LOSE_SECONDS: float = 5.0
## The wide view's field of view: the stations, walls and shaft mouth in one frame.
const WIDE_FOV_DEG: float = 100.0
## Frames past the look's `fade_in_seconds` the arrival may take before the
## check gives up: frame rounding, and the frame the hub opens on.
const ARRIVAL_SLACK_FRAMES: int = 4
## Frames the arrival may be held while the stations' pictures are built
## (#1567, `HubLaunch.holding`); those do not count against the cap above.
const HOLD_FRAMES_MAX: int = 600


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
	var verdict: Array = judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var arrival: String = wait_for_arrival(main, hub)
		if arrival != "":
			verdict = [AcceptanceReport.RESULT_FAIL, arrival]
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		measurements["ship"] = hub.room.ship() != null
		measurements["room_fade"] = room_fade(hub.launching)  # What covers the room as the picture is taken.
		measurements["screenshot"] = _view(runner, hub.room, "%s_room" % step.id, false)
		measurements["screenshot_ship"] = _view(runner, hub.room, "%s_room_ship" % step.id, true)
		if hub.room.ship() == null:
			verdict = [AcceptanceReport.RESULT_FAIL, "the cradle holds no ship"]
	hub.close()
	if verdict[0] == AcceptanceReport.RESULT_PASS and hub.room.visible:
		verdict = [AcceptanceReport.RESULT_FAIL, "closing the hub left the room showing"]
	_remove_scratch()
	return verdict


## Loses the ship, presses restart and judges the room the hub opens in.
static func judge_open_room(main: Node, hub: HubWiring, measurements: Dictionary) -> Array:
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	for i: int in ceili(LOSE_SECONDS / FRAME):
		_frame(main, {})
	_frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	_frame(main, {})
	if not hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "losing the ship did not open the hub"]
	var room: HubRoom = hub.room
	if room == null or not room.visible:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened without its room: %s" %
			("no room" if room == null else room.spec.error)]
	if not room.hides_mine():
		return [AcceptanceReport.RESULT_FAIL, "the camera still draws the mine behind the room"]
	var points: Dictionary[String, Vector3] = room.station_points()
	measurements["stations"] = points.size()
	measurements["lights"] = room.light_count()
	for id: String in HubRoomSpec.STATION_IDS:
		if not points.has(id):
			return [AcceptanceReport.RESULT_FAIL, "the room has no %s station" % id]
		var from_eye: Vector3 = points[id]  # Reach is from the seat, or from the station's place (#1772).
		if hub.hop != null:
			from_eye = hub.hop.places.eye(hub.hop.places.index_of(id)).affine_inverse() * from_eye
		var problem: String = room.spec.reach_problem(from_eye)
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "the %s station is out of reach: %s" % [id, problem]]
	if room.light_count() > HubRoomSpec.MAX_LIGHTS:
		return [AcceptanceReport.RESULT_FAIL, "the room has %d lights, over %d" % [room.light_count(),
			HubRoomSpec.MAX_LIGHTS]]
	return [AcceptanceReport.RESULT_PASS, "a lost run opens the hub in the room; %d stations in reach, %d lights" %
		[points.size(), room.light_count()]]


## With the hub just opened: flies idle frames through the scene until the
## room's arrival fade is clear, so a picture shows the lit room and not a
## near-black frame. "" once clear, or why not.
static func wait_for_arrival(main: Node, hub: HubWiring) -> String:
	return wait_until_clear(hub.launching, func() -> void: _frame(main, {}))


## Calls `fly` (one frame each) until `launch`'s fade over the room is clear,
## at most the look's `fade_in_seconds` plus `ARRIVAL_SLACK_FRAMES` frames,
## not counting frames the cover is held while the base is built (at most
## `HOLD_FRAMES_MAX`). "" once clear; otherwise a line naming the fade. The
## fade is only read, through the room quad's colour, or the fade's own alpha
## without a quad.
static func wait_until_clear(launch: HubLaunch, fly: Callable) -> String:
	var cap: int = ceili(launch.fade.fade_in_seconds / FRAME) + ARRIVAL_SLACK_FRAMES
	var counted: int = 0
	var held: int = 0
	while counted < cap:
		if room_fade(launch) <= 0.0:
			return ""
		if launch.holding() and held < HOLD_FRAMES_MAX:
			held += 1
		else:
			counted += 1
		fly.call()
	if room_fade(launch) <= 0.0:
		return ""
	return "the room's arrival fade was still at %.2f after %d frames (fade_in_seconds %.2f)" % [
		room_fade(launch), cap, launch.fade.fade_in_seconds]


## How much of the fade's colour covers the room this frame, 0..1.
static func room_fade(launch: HubLaunch) -> float:
	return launch.room_overlay.get_alpha() if launch.room_overlay != null else launch.alpha()


static func _frame(main: Node, buttons: Dictionary) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)


## Saves the room as `shot_name`.png, seen wide from the seat or turned
## towards the ship; returns the path, or why there is none.
static func _view(runner: AcceptanceRunner, room: HubRoom, shot_name: String, towards_ship: bool) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	var camera: Camera3D = room.get_viewport().get_camera_3d() if room.is_inside_tree() else null
	if camera == null:
		return "skipped: no camera draws the room"
	var saved_transform: Transform3D = camera.global_transform
	var saved_fov: float = camera.fov
	if towards_ship and room.ship() != null:
		camera.look_at(room.ship().global_position)
	elif not towards_ship:
		camera.fov = WIDE_FOV_DEG
	var shot: String = _screenshot(runner, shot_name)
	camera.global_transform = saved_transform
	camera.fov = saved_fov
	return shot


## Draws the frame and saves it; returns the path, or why there is none.
static func _screenshot(runner: AcceptanceRunner, shot_name: String) -> String:
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s.png" % shot_name)
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
