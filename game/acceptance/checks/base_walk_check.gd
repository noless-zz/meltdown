extends RefCounted

## The `base_walk` check (#1774, part 7 of #1757; CMF-8, CRW-2, PLT-5,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`, on preset 3:
##
##     {"id": "base_walk", "run": 12345, "preset": 3, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "base_walk"]}
##
## After the replay the ship is lost and restart pressed, as a lost run opens
## the hub in the home base room, and the arrival fade is waited out. Then the
## pilot walks with the left stick and turns with the right, as the player
## would, to the seat, through the doorway into the tavern, and back to the
## seat (`ROUTE`). Every frame his eye must stay at the seat's height and his
## body on the floor, and no hop may cover the view. A screenshot
## `<step id>_<point>.png` is saved at each point; one that cannot be taken is
## noted and never fails the step. Whether walking is comfortable stays
## human-checked.

const CHECK: String = "base_walk"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_walk_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_walk_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
## [name, plan point (x, z) in room space]: the seat, the doorway, the tavern
## between its tables, and back.
const ROUTE: Array[Array] = [["seat", Vector2(0.0, 0.0)], ["doorway", Vector2(-3.55, 0.65)],
	["tavern", Vector2(-4.6, 0.3)], ["doorway_back", Vector2(-3.55, 0.65)], ["seat_back", Vector2(0.0, 0.0)]]
## Close enough to a point to call it reached, metres.
const REACHED_M: float = 0.05
## Frames one leg may take: the longest is under 4 m at 1.4 m/s, plus turning.
const LEG_FRAMES_MAX: int = 900
## Facing error the turn stick corrects, degrees, and the error a full push answers.
const TURN_FROM_DEG: float = 5.0
const TURN_FULL_DEG: float = 30.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge_route(step, runner, measurements, ROUTE)


## The check's whole run, walking `route` ([[name, plan point]]) instead of
## `ROUTE`: `base_walk_reach` walks round the ship this way (#2538).
static func judge_route(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary, route: Array[Array]) -> Array:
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
		verdict = judge_walk(main, hub, measurements, func(point: String) -> String:
			return LAYOUT_CHECK._screenshot(runner, "%s_%s" % [step.id, point]), route)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Walks `route` with the sticks; `shoot` takes a point's picture. [result, message].
static func judge_walk(main: Node, hub: HubWiring, measurements: Dictionary, shoot: Callable,
		route: Array[Array] = ROUTE) -> Array:
	if hub.hop == null or hub.hop.walk == null or hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no walk"]
	var shots: Dictionary = {}
	var reached: Array[String] = []
	for point: Array in route:
		var problem: String = _walk_to(main, hub, point[1])
		if problem == "" and point[0] == "tavern" and not _in_tavern(hub):
			problem = "the tavern point %s is not in the tavern" % point[1]
		if problem != "":
			measurements["reached"] = reached
			return [AcceptanceReport.RESULT_FAIL, "walking to the %s: %s" % [point[0], problem]]
		reached.append(point[0])
		shots[point[0]] = shoot.call(point[0])
	measurements["reached"] = reached
	measurements["screenshots"] = shots
	return [AcceptanceReport.RESULT_PASS, "walked %s, upright and on the floor" % " > ".join(reached)]


## Frames of the sticks steering towards `target` until the pilot is there;
## "" or what went wrong.
static func _walk_to(main: Node, hub: HubWiring, target: Vector2) -> String:
	var walk: BaseWalk = hub.hop.walk
	for frame: int in LEG_FRAMES_MAX:
		var to: Vector2 = target - walk.position
		if to.length() <= REACHED_M:
			main.call("apply_controls", ControllerSampler.idle_values())
			main.call("advance_frame", ROOM_CHECK.FRAME)
			return ""
		var values: Dictionary = ControllerSampler.idle_values()
		values["left_stick"] = _walk_stick(walk, to)
		values["right_stick"] = Vector2(_turn_stick(walk, to), 0.0)
		main.call("apply_controls", values)
		main.call("advance_frame", ROOM_CHECK.FRAME)
		if not hub.hop.walking:
			return "the hub does not walk on this preset"
		if not is_zero_approx(hub.hop.eye().origin.y) or not hub.hop.eye().basis.y.is_equal_approx(Vector3.UP):
			return "the eye left the upright seat height: %s" % hub.hop.eye()
		if not walk.floor_.can_stand(walk.position):
			return "the pilot stands off the floor or in a prop at %s" % walk.position
		if ROOM_CHECK.room_fade(hub.launching) > 0.0 or hub.hop.hopping():
			return "a hop covered the view at %s" % walk.position
	return "still %.2f m short after %d frames, at %s" % [(target - walk.position).length(), LEG_FRAMES_MAX, walk.position]


## The walk stick pushing towards `to` (plan) in the pilot's own frame, easing in on arrival.
static func _walk_stick(walk: BaseWalk, to: Vector2) -> Vector2:
	var facing: float = deg_to_rad(walk.facing_deg)
	var ahead: Vector2 = Vector2(-sin(facing), -cos(facing))
	var right: Vector2 = Vector2(-ahead.y, ahead.x)
	var local: Vector2 = Vector2(to.dot(right), to.dot(ahead))
	return local.normalized() * minf(1.0, to.length() / 0.2)


## The turn stick facing the pilot along `to`: right for a target on his right.
static func _turn_stick(walk: BaseWalk, to: Vector2) -> float:
	if to.length() < 0.3:
		return 0.0
	var wanted: float = rad_to_deg(atan2(-to.x, -to.y))
	var error: float = wrapf(wanted - walk.facing_deg, -180.0, 180.0)
	return 0.0 if absf(error) < TURN_FROM_DEG else clampf(-error / TURN_FULL_DEG, -1.0, 1.0)


static func _in_tavern(hub: HubWiring) -> bool:
	for room: Dictionary in hub.room.spec.side_rooms:
		if (room["rect"] as Rect2).has_point(hub.hop.walk.position):
			return true
	return false


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
