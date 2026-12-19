extends RefCounted

## The `base_layout` check (#1767, part 1 of #1757; CRW-2, GFX-2, ARC-4,
## decision record 0005), lane-a's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "base_layout", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "base_layout"]}
##
## After the replay the ship is lost and restart pressed, as a lost run opens
## the hub in the home base room (`hub_room_check.gd`), and the arrival fade is
## waited out. The room must hold the tavern behind its doorway, every place
## later parts find by id (`HubRoomPlaces.ANCHOR_IDS`) and its walkable floor.
## Three frames are then saved beside the replay screenshots: `<step
## id>_seat.png`, the main room wide from the seat; `<step id>_doorway.png`,
## the view from the seat turned to the doorway; and `<step id>_tavern.png`,
## the tavern seen through the doorway from a standing pilot's eye in front of
## it. Only the camera moves, and it is put back after each; a screenshot that
## cannot be taken is noted and never fails the step. Whether the room reads as
## a base with a door to a second room stays human-checked in the headset.

const CHECK: String = "base_layout"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_layout_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_layout_fitting.json"
const SHOT_FOLDER: String = "m6"
const WIDE_FOV_DEG: float = 100.0
## A standing pilot's eye above the floor, for the view through the doorway.
const STANDING_EYE_M: float = 1.6
## How far in front of the doorway that view is taken.
const BEFORE_DOOR_M: float = 1.4
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")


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
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		if arrival != "":
			verdict = [AcceptanceReport.RESULT_FAIL, arrival]
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = judge_layout(hub.room, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var tavern: Dictionary = hub.room.spec.side_rooms[0]
		var door: Vector3 = (hub.room.get_node("Prop_%s" % tavern["doorway"]) as Node3D).position
		var centre: Vector2 = (tavern["rect"] as Rect2).get_center()
		var inside: Vector3 = Vector3(centre.x, 0.0, centre.y)
		var floor_y: float = -hub.room.spec.eye_height
		var out: Vector3 = door - inside  # Square out of the wall, into the main room.
		out.y = 0.0
		if HubRoomSide.along_axis(tavern["wall"]) == 1:
			out.z = 0.0
		else:
			out.x = 0.0
		var standing: Vector3 = door + out.normalized() * BEFORE_DOOR_M
		standing.y = floor_y + STANDING_EYE_M
		measurements["screenshot_seat"] = _view(runner, hub.room, "%s_seat" % step.id, Vector3.ZERO, Vector3(0.0, -0.2, -1.0))
		measurements["screenshot_doorway"] = _view(runner, hub.room, "%s_doorway" % step.id, Vector3.ZERO,
			door + Vector3(0.0, 0.3, 0.0))
		measurements["screenshot_tavern"] = _view(runner, hub.room, "%s_tavern" % step.id, standing,
			Vector3(inside.x, floor_y + 1.0, inside.z))
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Whether `room` holds the tavern behind its doorway, every place by id and
## the walkable floor; [result, message].
static func judge_layout(room: HubRoom, measurements: Dictionary) -> Array:
	var spec: HubRoomSpec = room.spec
	var rooms: Array[String] = []
	for side: Dictionary in spec.side_rooms:
		rooms.append(side["id"])
	measurements["side_rooms"] = rooms
	measurements["floor_areas"] = spec.floor_areas.size()
	if not rooms.has("tavern"):
		return [AcceptanceReport.RESULT_FAIL, "the base has no tavern: side rooms %s" % [rooms]]
	for node_name: String in [HubRoomShell.SIDE_FLOOR, HubRoomShell.SIDE_CEILING]:
		if room.get_node_or_null(node_name) == null:
			return [AcceptanceReport.RESULT_FAIL, "the tavern has no %s" % node_name]
	for id: String in HubRoomPlaces.ANCHOR_IDS:
		if room.get_node_or_null("Prop_%s" % id) == null:
			return [AcceptanceReport.RESULT_FAIL, "the room has no %s" % id]
	if spec.floor_areas.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the room gives no walkable floor"]
	return [AcceptanceReport.RESULT_PASS, "the base opens to the tavern through its doorway; %d places, %d floor areas" %
		[HubRoomPlaces.ANCHOR_IDS.size(), spec.floor_areas.size()]]


## Saves the room as `shot_name`.png, seen from `eye` (room space) towards
## `target`, `fov` degrees tall; returns the path, or why there is none. A node's new transform
## reaches the renderer only when the scene tree next flushes, which no forced
## draw does, so the head camera's pose is set on the rendering server for the
## picture and its own pose put back after it.
static func _view(runner: AcceptanceRunner, room: HubRoom, shot_name: String, eye: Vector3, target: Vector3,
		fov: float = WIDE_FOV_DEG) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	var camera: Camera3D = room.get_viewport().get_camera_3d() if room.is_inside_tree() else null
	if camera == null:
		return "skipped: no camera draws the room"
	var saved_fov: float = camera.fov
	var wanted: Transform3D = Transform3D(Basis(), room.to_global(eye)).looking_at(room.to_global(target))
	RenderingServer.camera_set_transform(camera.get_camera_rid(), wanted)
	camera.fov = fov
	var shot: String = _screenshot(runner, shot_name)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), camera.global_transform)
	camera.fov = saved_fov
	return shot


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
