extends RefCounted

## The `station_distance` check (#2232; CMF-1, CMF-8, ARC-3, decision record
## 0005), lane-a's file under `acceptance/checks/`. In `suites/m6/stations.json`,
## on preset 1:
##
##     {"id": "station_distance", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "station_distance"]}
##
## The owner found the terminal's lower screen too close to his body. A lost
## run opens the home base as `base_hops` does; the stick hops the pilot
## through every station's place once, and at each the room's own eye-to-screen
## distance (the pilot's eye at the place to the centre of the station's
## `Screen`) must be at least the places file's `lower_screen_min_m`. The
## distance and how far below the level the eye looks to the screen's centre
## are measured per station, and a screenshot `<step id>_<station>.png` is
## taken looking at the terminal, lower screen and all, from the place. A
## screenshot that cannot be taken is noted and never fails the step. Whether
## the screen reads without looking steeply down stays human-checked.

const CHECK: String = "station_distance"
const HOPS_CHECK: GDScript = preload("res://acceptance/checks/base_hops_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_station_distance_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_station_distance_fitting.json"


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
		verdict = judge_places(main, hub, measurements, func(id: String) -> String:
			return _look_at_terminal(runner, hub.room, id, "%s_%s" % [step.id, id]))
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Hops through every place, measuring the lower screen from each; `shoot`
## takes station id's picture. [result, message].
static func judge_places(main: Node, hub: HubWiring, measurements: Dictionary, shoot: Callable) -> Array:
	if hub.hop == null or hub.stations == null or hub.room == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no places to hop between"]
	var least: float = hub.hop.places.lower_screen_min
	var distances: Dictionary = {}
	var down: Dictionary = {}
	var shots: Dictionary = {}
	for i: int in hub.hop.places.places.size():
		var id: String = hub.stations.highlighted_id()
		var at_screen: Variant = screen_in_room(hub.room, id)
		if at_screen == null:
			return [AcceptanceReport.RESULT_FAIL, "%s has no screen in the room" % id]
		var to_screen: Vector3 = (at_screen as Vector3) - hub.room.pilot_eye.origin
		distances[id] = snappedf(to_screen.length(), 0.001)
		down[id] = snappedf(rad_to_deg(asin(clampf(-to_screen.y / maxf(to_screen.length(), 0.001), -1.0, 1.0))), 0.1)
		shots[id] = shoot.call(id)
		if to_screen.length() < least - 0.001:
			measurements["screen_m"] = distances
			return [AcceptanceReport.RESULT_FAIL, "at %s's place the lower screen is %.2f m from the eye, under %.2f" % [
				id, to_screen.length(), least]]
		var problem: String = HOPS_CHECK._hop_right(main, hub)
		if problem != "":
			measurements["screen_m"] = distances
			return [AcceptanceReport.RESULT_FAIL, problem]
	measurements["screen_m"] = distances
	measurements["screen_down_deg"] = down
	measurements["screenshots"] = shots
	return [AcceptanceReport.RESULT_PASS, "every place stands the eye at least %.2f m from its lower screen" % least]


## The centre of station `id`'s screen in room space, or of the hangar door's
## wall for the launch station (#2753), or the Fitting Bay's own point, whose work
## is on the ship (#3089), or null.
static func screen_in_room(room: HubRoom, id: String) -> Variant:
	var station: Node3D = room.get_node_or_null("Station_%s" % id) as Node3D
	if station != null and id in [HubDoorPanel.STATION, HubFitBay.STATION]:
		return station.position
	var screen: Node3D = station.get_node_or_null("Screen") as Node3D if station != null else null
	return station.transform * screen.position if screen != null else null


## Turns the camera from where it stands to the station's screen for one
## picture, then back: a still look, as the pilot looks down at it.
static func _look_at_terminal(runner: AcceptanceRunner, room: HubRoom, id: String, shot_name: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	var camera: Camera3D = room.get_viewport().get_camera_3d() if room.is_inside_tree() else null
	var station: Node3D = room.get_node_or_null("Station_%s" % id) as Node3D
	if camera == null or station == null:
		return "skipped: no camera draws the room"
	var saved: Transform3D = camera.global_transform
	var aim: Vector3 = station.global_transform * Vector3(0.0, HubRoomParts.LABEL_RISE_M * 0.3, 0.0)
	if not camera.global_position.is_equal_approx(aim):
		camera.look_at(aim)
	var shot: String = LAYOUT_CHECK._screenshot(runner, shot_name)
	camera.global_transform = saved
	return shot


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
