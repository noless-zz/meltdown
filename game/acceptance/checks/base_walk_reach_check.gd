extends RefCounted

## The `base_walk_reach` check (#2538, part 2 of #2519; CRW-2, CMF-8, DEV-7,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/look.json`, on preset 3:
##
##     {"id": "base_walk_reach", "run": 12345, "preset": 3, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "base_walk_reach"]}
##
## Opens the base as `base_walk` does and walks, with the sticks as the
## player would, a loop round the ship on its cradle: from the seat through
## the gap between the ship and the Workbench, along the far wall past the
## ship's nose end, up the ship's other side and back to the seat (`ROUTE`).
## Every frame the eye must stay at the seat's height and the body on the
## floor, and no hop may cover the view; a picture is saved at each point.
## The owner asked to walk "around the whole base and only be blocked by
## objects", and to reach both sides of the ship.

const CHECK: String = "base_walk_reach"
const WALK_CHECK: GDScript = preload("res://acceptance/checks/base_walk_check.gd")
## [name, plan point (x, z) in room space]. Each leg is a straight line clear
## of everything drawn, so the steering never has to find its way round.
const ROUTE: Array[Array] = [["seat", Vector2(0.0, 0.0)], ["workbench_gap", Vector2(2.2, -1.0)],
	["ship_far_right", Vector2(2.2, -4.9)], ["far_wall", Vector2(-1.0, -4.9)], ["ship_far_left", Vector2(-1.9, -3.9)],
	["ship_left", Vector2(-2.2, -2.6)], ["ship_near_left", Vector2(-1.5, -1.4)], ["seat_back", Vector2(0.0, 0.0)]]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	WALK_CHECK.start_route(CHECK, step, runner, frames, ROUTE)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)
