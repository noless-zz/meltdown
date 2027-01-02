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
## `<step id>_<point>.png` is saved at each point, in the step after the leg so
## that it has its words (`AcceptanceDrawnBase`, #3303); one that cannot be taken is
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


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	start_route(CHECK, step, runner, frames, ROUTE)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The whole walk of `check` along `route` ([[name, plan point]]), which leaves what it
## judged for `AcceptanceDrawnBase.judge`: `base_walk_reach` walks round the ship this way (#2538).
static func start_route(check: String, step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook,
		route: Array[Array]) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(check, runner, frames, PROFILE_FILE, FITTING_FILE)
	var steps: Array[Callable] = [base.lose_run, _arrive.bind(base)]
	for point: Array in route:
		steps.append_array(AcceptancePicture.show_and_take(base, LAYOUT_CHECK.SHOT_FOLDER, "%s_%s.png" % [step.id, point[0]],
			"screenshot_%s" % point[0], _walk_leg.bind(base, point[0], point[1])))
	base.run(frames, steps)


static func _arrive(base: AcceptanceDrawnBase) -> String:
	var problem: String = base.arrive()
	if problem != "":
		return problem
	if base.hub.hop == null or base.hub.hop.walk == null or base.hub.stations == null:
		return "the base has no walk"
	base.measured["reached"] = [] as Array[String]
	return ""


## Walks to the point `name` of the route with the sticks.
static func _walk_leg(base: AcceptanceDrawnBase, name: String, point: Vector2) -> String:
	var problem: String = _walk_to(base.runner.main, base.hub, point)
	if problem == "" and name == "tavern" and not _in_tavern(base.hub):
		problem = "the tavern point %s is not in the tavern" % point
	if problem != "":
		return "walking to the %s: %s" % [name, problem]
	var reached: Array[String] = base.measured["reached"]
	reached.append(name)
	base.summary = "walked %s, upright and on the floor" % " > ".join(reached)
	return ""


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
