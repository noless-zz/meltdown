extends RefCounted

## The docking scene on arriving at the home base (#1826, CRW-2, CMF-3, CMF-8,
## PRF-7, ARC-3): the room stays fully covered until the stations' walk is
## done, the scene plays all that time and at least `min_seconds`, keeps
## moving every frame, holds its last pose when the walk outlasts the flight,
## flies only on presets 2 to 4, and fades out as the room fades in.

const FRAME: float = 1.0 / 72.0
const LONG_WAIT_SECONDS: float = 10.0


## A launch attached to a camera in a rig and a room, as `HubWiring.attach` does.
static func _launch() -> HubLaunch:
	var rig: Node3D = Node3D.new()
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(0.3, 1.6, -0.2)
	rig.add_child(camera)
	var room: HubRoom = HubRoom.new()
	rig.add_child(room)
	var launch: HubLaunch = HubLaunch.new()
	launch.attach(camera, room)
	return launch


static func _free(launch: HubLaunch) -> void:
	var rig: Node = launch.dock.get_parent() if launch.dock != null else null
	if rig != null:
		rig.free()


## Flies frames with the walk running for `walk_seconds`; returns per frame
## [cover, travel, clamps, lights, docking, content position, scene transform].
static func _arrive(launch: HubLaunch, preset: int, walk_seconds: float, max_seconds: float) -> Array:
	launch.arrive(preset)
	var seen: Array = []
	var t: float = 0.0
	while t < max_seconds:
		launch.advance(FRAME, t < walk_seconds)
		t += FRAME
		var dock: DockScene = launch.dock
		seen.append([launch.alpha(), dock.motion.travel(), dock.motion.clamps(), dock.motion.lights(),
			launch.docking(), (dock.get_node("Channel") as Node3D).position, dock.transform])
		if launch.alpha() <= 0.0:
			break
	return seen


func test_the_shipped_look_loads_and_keeps_preset_1_still() -> String:
	var look: Dictionary = DockScene.load_file()
	if look.has("error"):
		return "the shipped dock scene is rejected: %s" % look["error"]
	# #2543 shortened the flight to the least time, so the clamps are shut before the scene can end.
	if float(look["min_seconds"]) != 2.0 or float(look["flight_seconds"]) != 2.0:
		return "the shipped times are %s s least and %s s flight, #2543 asks 2 and 2" % [
			look["min_seconds"], look["flight_seconds"]]
	var dock: DockScene = DockScene.new(look)
	var result: String = ""
	if not dock.still_for(1) or dock.still_for(2) or dock.still_for(3) or dock.still_for(4):
		result = "preset 1 must be still and presets 2 to 4 fly"
	dock.free()
	return result


func test_a_look_without_a_still_preset_1_is_rejected() -> String:
	var path: String = "user://t1826_dock.json"
	var values: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DockScene.DEFAULT_FILE))
	values["still_presets"] = [2]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()
	var look: Dictionary = DockScene.load_file(path)
	DirAccess.remove_absolute(path)
	if not look.has("error") or not "preset 1" in str(look["error"]):
		return "a look that flies preset 1 was accepted: %s" % look.get("error", "")
	if not (look["still_presets"] as Array).has(1.0):
		return "the fallback does not keep preset 1 still"
	return ""


func test_the_motion_lasts_at_least_min_seconds_and_until_the_walk_is_done() -> String:
	var motion: DockMotion = DockMotion.new(DockScene.load_file())
	motion.start(false)
	motion.advance(motion.min_seconds - FRAME)
	if motion.done(false):
		return "the scene could end before min_seconds"
	motion.advance(FRAME * 2.0)
	if motion.done(true):
		return "the scene could end while the walk runs"
	if not motion.done(false):
		return "the scene does not end once min_seconds passed and the walk is done"
	return ""


func test_the_room_stays_fully_covered_for_a_short_walk_until_min_seconds() -> String:
	var launch: HubLaunch = _launch()
	if launch.dock == null:
		_free(launch)
		return "a launch with a camera and a room has no docking scene"
	var seen: Array = _arrive(launch, 3, 0.2, 10.0)
	var least: float = launch.dock.motion.min_seconds
	var result: String = _full_then_clear(seen, least)
	if result == "" and launch.dock.visible:
		result = "the scene still shows after the room is clear"
	_free(launch)
	return result


func test_a_long_walk_holds_the_cover_and_the_last_pose_but_never_freezes() -> String:
	var launch: HubLaunch = _launch()
	var seen: Array = _arrive(launch, 2, LONG_WAIT_SECONDS, LONG_WAIT_SECONDS + 3.0)
	var result: String = _full_then_clear(seen, LONG_WAIT_SECONDS)
	var flight: float = launch.dock.motion.flight_seconds
	for i: int in seen.size():
		if result != "" or not seen[i][4]:
			break
		var t: float = (i + 1) * FRAME
		if i > 0 and seen[i][3] == seen[i - 1][3]:
			result = "frame %d (%.2f s): the guide lights did not move" % [i + 1, t]
		elif t >= flight + FRAME and (seen[i][1] != 0.0 or seen[i][2] != 1.0):
			result = "at %.2f s, past the %.1f s flight, travel %.2f clamps %.2f: not the last pose" % [
				t, flight, seen[i][1], seen[i][2]]
		elif t < flight - FRAME and i > 0 and seen[i][1] >= seen[i - 1][1]:
			result = "at %.2f s the flight did not come closer" % t
	_free(launch)
	return result


func test_preset_1_sees_the_scene_from_a_still_camera() -> String:
	var launch: HubLaunch = _launch()
	var seen: Array = _arrive(launch, 1, 5.0, 8.0)
	var result: String = ""
	var first: Transform3D = seen[0][6]
	for i: int in seen.size():
		if seen[i][1] != 0.0 or seen[i][5] != Vector3.ZERO:
			result = "frame %d: the channel glides on preset 1 (travel %.2f)" % [i + 1, seen[i][1]]
		elif seen[i][6] != first:
			result = "frame %d: the scene moved or turned on preset 1" % [i + 1]
		if result != "":
			break
	if result == "" and seen[seen.size() - 1][2] != 1.0:
		result = "the clamps did not close on preset 1"
	_free(launch)
	return result


func test_presets_2_to_4_fly_straight_in_and_never_turn() -> String:
	for preset: int in [2, 3, 4]:
		var launch: HubLaunch = _launch()
		var seen: Array = _arrive(launch, preset, 5.0, 8.0)
		var first: Transform3D = seen[0][6]
		var result: String = ""
		if seen[0][1] <= 0.0:
			result = "preset %d does not fly" % preset
		for i: int in seen.size():
			var at: Vector3 = seen[i][5]
			if result == "" and (seen[i][6] != first or at.x != 0.0 or at.y != 0.0):
				result = "preset %d, frame %d: the flight turned or slid sideways" % [preset, i + 1]
		if result == "" and absf(first.basis.y.dot(Vector3.UP) - 1.0) > 0.0001:
			result = "preset %d: the scene is not level" % preset
		_free(launch)
		if result != "":
			return result
	return ""


func test_a_launch_or_resume_ends_the_scene() -> String:
	var launch: HubLaunch = _launch()
	launch.arrive(3)
	launch.advance(FRAME, true)
	launch.left()
	var result: String = ""
	if launch.docking() or launch.dock.visible:
		result = "a resume left the docking scene playing"
	_free(launch)
	return result


## The cover is full on every frame up to `until` seconds, then only lightens to clear.
static func _full_then_clear(seen: Array, until: float) -> String:
	var shown: float = 1.0
	for i: int in seen.size():
		var t: float = (i + 1) * FRAME
		var cover: float = seen[i][0]
		if t < until - 0.5 * FRAME:
			if cover < 1.0:
				return "at %.2f s the room's cover is %.3f, before the %.2f s the scene must last" % [t, cover, until]
			if not seen[i][4]:
				return "at %.2f s the docking scene stopped while the room was covered" % t
		elif cover > shown or (cover == shown and cover > 0.0 and t > until + 1.5 * FRAME):  # A frame's rounding.
			return "at %.2f s the cover went from %.3f to %.3f after the wait" % [t, shown, cover]
		shown = cover
	if shown > 0.0:
		return "the room never cleared: %.3f" % shown
	return ""
