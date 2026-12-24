extends BotPilot

## The pilots of a lost-ship flight (#2962, COOP-3, MP-8), one role a ship, for
## `net_soak_lost_level.gd`. Until there is something in play they fight as the
## level's bots do. Then ship `LOST` rams a wall until it is destroyed, ship
## `TOWER` takes its pod in tow and brings it to the repair point, and ship
## `LEAVER`'s player is the one the flight drops and brings back.
##
## A pilot reads only its own peer's sim, and what it does is an input like any
## other, so peers need not agree on when it changes its mind (MP-2).

const TOWER: int = 0
const LOST: int = 1
const LEAVER: int = 2
## How long the dropped player stays away at least, 10 s.
const AWAY_TICKS: int = 600
## Ticks from the start of the flight's story until ship `LOST` rams: the
## leaver is then away nearly its 10 s, and comes back while the pod is in tow.
const RAM_AFTER_TICKS: int = 560
## It pushes to and fro along each of its axes in turn, so it stays near where
## it was and no corner can hold it unhurt.
const RAM_TURN_TICKS: int = 45
## With the reactor gone the ships wait this far from the repair point: near
## enough that no debris falls in the tower's way, far enough for a tow to last.
const WAIT_M: float = 45.0


## Flies the escape's fast route, round debris and fire, to any point.
class Courier:
	extends BotEscape
	var target: Vector3 = Vector3.ZERO

	func exit_point() -> Vector3:
		return target

	func fly_to(ship: ShipState, point: Vector3) -> ShipInput:
		target = point
		if _sim.reactor.destroyed:
			_plan_around_debris(ship)
			_weigh_fire()
		return _escape_input(ship, null, false)

	func hunt_reactor(ship: ShipState) -> ShipInput:
		return _reactor_input(ship, null, false)


## Whether the story waits for the reactor to be destroyed first.
var after_reactor: bool = false

var _courier: Courier = null
## Set once robots, parts and components were all in play; the reactor is next.
var _rushing: bool = false
## The tick this pilot saw the story start on, or -1.
var _begun_at: int = -1


func _init(sim: Sim, ship_index: int, level: LevelDef, p_after_reactor: bool) -> void:
	super(sim, ship_index, level)
	after_reactor = p_after_reactor
	_courier = Courier.new(sim, ship_index, level.union, LevelRoute.new(level))


## Robots alive, parts and components floating and the alarm risen, so the state
## a rejoin sends holds some of each.
static func in_play(sim: Sim) -> bool:
	return sim.robots.any(func(robot: RobotState) -> bool: return robot.is_alive()) \
			and not sim.salvage.is_empty() and not sim.components.is_empty() and sim.alarm.level > 0.0


func next_input(tick: int) -> ShipInput:
	var ship: ShipState = _sim.ships[_ship_index]
	if ship.is_destroyed() or ship.escaped:
		return ShipInput.new()
	_rushing = _rushing or in_play(_sim)
	if _begun_at < 0 and _rushing and (not after_reactor or _sim.reactor.destroyed):
		_begun_at = tick
	var told: bool = _sim.pods.ejected[LOST]
	for pod: EscapePod in _sim.pods.pods:
		# The nearest teammate takes it, so that one brings it home whatever its role.
		if pod.towed_by == _ship_index:
			return _courier.fly_to(ship, _sim.pods.repair_point)
		if pod.towed_by < 0 and _ship_index == TOWER:
			return _courier.fly_to(ship, pod.position)
	if _ship_index == LOST and not told and _begun_at >= 0 and tick >= _begun_at + RAM_AFTER_TICKS:
		var turn: int = (tick - _begun_at - RAM_AFTER_TICKS) / RAM_TURN_TICKS
		var push: Vector3 = Vector3.ZERO
		push[turn / 2 % 3] = 1.0 if turn % 2 == 0 else -1.0
		return ShipInput.from_floats(push, Vector3.ZERO, true)
	if after_reactor and _rushing and not told:
		if not _sim.reactor.destroyed:
			return _courier.hunt_reactor(ship)
		if _ship_index != LEAVER:
			var home: Vector3 = _sim.pods.repair_point
			return _courier.fly_to(ship, home) if ship.position.distance_to(home) > WAIT_M else ShipInput.new()
	return super(tick)
