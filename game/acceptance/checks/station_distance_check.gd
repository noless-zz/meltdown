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
## taken looking at the terminal, lower screen and all, from the place, in the
## step after the hop so that it has its words (`AcceptanceDrawnBase`, #3303). A
## screenshot that cannot be taken is noted and never fails the step. Whether
## the screen reads without looking steeply down stays human-checked.

const CHECK: String = "station_distance"
const HOPS_CHECK: GDScript = preload("res://acceptance/checks/base_hops_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_station_distance_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_station_distance_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	# From the file: the base has no places before it opens, and they say how many steps there are.
	var order: Array[String] = HubPlaces.load_for(HubRoomSpec.load_shipped()).order()
	var steps: Array[Callable] = [base.lose_run]
	for i: int in order.size():
		var show: Callable = _arrive.bind(base, order) if i == 0 else _hop.bind(base)
		var shown_and_taken: Array[Callable] = AcceptancePicture.show_and_take(base, LAYOUT_CHECK.SHOT_FOLDER,
			"%s_%s.png" % [step.id, order[i]], "screenshot_%s" % order[i], _measure_after.bind(base, order[i], show))
		steps.append(shown_and_taken[0])
		steps.append(_take_looking.bind(base, order[i], shown_and_taken[1]))
	steps.append(_hop.bind(base))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Waits out the arrival fade; the room's places must be the file's.
static func _arrive(base: AcceptanceDrawnBase, order: Array[String]) -> String:
	var hub: HubWiring = base.hub
	var problem: String = base.arrive()
	if problem != "":
		return problem
	if hub.hop == null or hub.stations == null or hub.room == null:
		return "the base has no places to hop between"
	if hub.hop.places.order() != order:
		return "the room's places are %s, the file's %s" % [hub.hop.places.order(), order]
	base.measured["screen_m"] = {}
	base.measured["screen_down_deg"] = {}
	base.summary = "every place stands the eye at least %.2f m from its lower screen" % hub.hop.places.lower_screen_min
	return ""


static func _hop(base: AcceptanceDrawnBase) -> String:
	return HOPS_CHECK._hop_right(base.runner.main, base.hub)


## Brings the pilot to station `id`'s place with `go` and measures its lower screen from there.
static func _measure_after(base: AcceptanceDrawnBase, id: String, go: Callable) -> String:
	var problem: String = go.call()
	if problem != "":
		return problem
	var hub: HubWiring = base.hub
	if hub.stations.highlighted_id() != id:
		return "at %s's place the station lit is %s" % [id, hub.stations.highlighted_id()]
	var at_screen: Variant = screen_in_room(hub.room, id)
	if at_screen == null:
		return "%s has no screen in the room" % id
	var to_screen: Vector3 = (at_screen as Vector3) - hub.room.pilot_eye.origin
	base.measured["screen_m"][id] = snappedf(to_screen.length(), 0.001)
	base.measured["screen_down_deg"][id] = snappedf(
		rad_to_deg(asin(clampf(-to_screen.y / maxf(to_screen.length(), 0.001), -1.0, 1.0))), 0.1)
	return ""


## Takes station `id`'s picture with `take`, then judges its distance, so a screen too near is seen in it.
static func _take_looking(base: AcceptanceDrawnBase, id: String, take: Callable) -> String:
	_look_at_terminal(base.hub.room, id, take)
	var least: float = base.hub.hop.places.lower_screen_min
	var distance: float = base.measured["screen_m"][id]
	return "" if distance >= least - 0.001 else "at %s's place the lower screen is %.2f m from the eye, under %.2f" % [
		id, distance, least]


## The centre of station `id`'s screen in room space, or of the hangar door's
## wall for the launch station (#2753), or the Fitting Bay's own point, whose work
## is on the ship (#3089), or null.
static func screen_in_room(room: HubRoom, id: String) -> Variant:
	var station: Node3D = room.get_node_or_null("Station_%s" % id) as Node3D
	if station != null and id in [HubDoorPanel.STATION, HubFitBay.STATION]:
		return station.position
	var screen: Node3D = station.get_node_or_null("Screen") as Node3D if station != null else null
	return station.transform * screen.position if screen != null else null


## Turns the camera from where it stands to the station's screen while `take`
## takes the picture, then back: a still look, as the pilot looks down at it.
static func _look_at_terminal(room: HubRoom, id: String, take: Callable) -> void:
	var camera: Camera3D = room.get_viewport().get_camera_3d() if room.is_inside_tree() else null
	var station: Node3D = room.get_node_or_null("Station_%s" % id) as Node3D
	if camera == null or station == null:
		take.call()
		return
	var saved: Transform3D = camera.global_transform
	var aim: Vector3 = station.global_transform * Vector3(0.0, HubRoomParts.LABEL_RISE_M * 0.3, 0.0)
	if not camera.global_position.is_equal_approx(aim):
		camera.look_at(aim)
	take.call()
	camera.global_transform = saved
