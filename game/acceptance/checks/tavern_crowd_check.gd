extends RefCounted

## The `tavern_crowd` check (#1769, part 2 of #1757; CRW-1, CRW-2, GFX-2,
## decision record 0005), lane-a's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "tavern_crowd", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "tavern_crowd"]}
##
## After the replay the ship is lost and restart pressed, as a lost run opens
## the hub in the home base room (`hub_room_check.gd`), and the arrival fade is
## waited out. The room must hold the tavern's crowd. Then crews of each size
## in `COUNTS` are seated in turn, their roles taken in turn from the crowd
## file's, and each must show exactly that many figures; the tavern is saved
## as `<step id>_<count>.png` from a standing pilot's eye in front of its
## doorway, as `base_layout` takes it. The run's own crew is seated again at
## the end. A screenshot that cannot be taken is noted and never fails the
## step. Whether each miner reads as a person, and a full tavern as a crowd,
## stays human-checked in the headset.

const CHECK: String = "tavern_crowd"
const COUNTS: Array[int] = [0, 1, 5, 60]
const PROFILE_FILE: String = "user://meltdown_acceptance_tavern_crowd_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_tavern_crowd_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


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
		verdict = judge_crowds(runner, step.id, hub.room, measurements)
		hub.room.seat_crew(CrewRoster.roles_of(level_start.run.profile), CrewRoster.ranks_of(level_start.run.profile))
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Seats each crew size of `COUNTS` in `room` and pictures it; [result, message].
static func judge_crowds(runner: AcceptanceRunner, step_id: String, room: HubRoom, measurements: Dictionary) -> Array:
	var crowd: HubTavernCrowd = room.crowd
	if crowd == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no tavern crowd"]
	measurements["places"] = crowd.places.size()
	var role_ids: Array[String] = []
	role_ids.assign(crowd.spec.roles.keys())
	role_ids.sort()
	var shown: Dictionary[String, int] = {}
	for count: int in COUNTS:
		var roles: Array[String] = []
		for i: int in count:
			roles.append(role_ids[i % role_ids.size()])
		shown[str(count)] = room.seat_crew(roles)
		crowd.settle()  # Seating draws over the next frames (#2584); the picture is taken now.
		measurements["screenshot_%d" % count] = _picture(runner, room, "%s_%d" % [step_id, count])
	measurements["shown"] = shown
	for count: int in COUNTS:
		if shown[str(count)] != count:
			return [AcceptanceReport.RESULT_FAIL, "a crew of %d showed %d figures" % [count, shown[str(count)]]]
	return [AcceptanceReport.RESULT_PASS, "crews of %s showed that many figures among %d places" %
		[COUNTS, crowd.places.size()]]


## The tavern through its doorway from a standing eye in front of it.
static func _picture(runner: AcceptanceRunner, room: HubRoom, shot_name: String) -> String:
	var tavern: Dictionary = room.spec.side_rooms[0]
	var door: Vector3 = (room.get_node("Prop_%s" % tavern["doorway"]) as Node3D).position
	var centre: Vector2 = (tavern["rect"] as Rect2).get_center()
	var floor_y: float = -room.spec.eye_height
	var out: Vector3 = door - Vector3(centre.x, 0.0, centre.y)
	out.y = 0.0
	if HubRoomSide.along_axis(tavern["wall"]) == 1:
		out.z = 0.0
	else:
		out.x = 0.0
	var eye: Vector3 = door + out.normalized() * LAYOUT_CHECK.BEFORE_DOOR_M
	eye.y = floor_y + LAYOUT_CHECK.STANDING_EYE_M
	return LAYOUT_CHECK._view(runner, room, shot_name, eye, Vector3(centre.x, floor_y + 0.9, centre.y))


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
