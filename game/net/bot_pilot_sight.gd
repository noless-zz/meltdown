class_name BotPilotSight
extends ShipInputSource

## The base of `BotPilot`: its tuning constants, its fields and the read-only
## queries of which robot it can see and hit (#2125). A file of its own so
## `bot_pilot.gd`, which keeps the flying, stays well under the 300-line limit
## as bots learn each new weapon and robot (M7). Nothing here writes the
## simulation (MP-2), and nothing here is random or timed (ARC-1, ARC-2).

## Distance to the target the bot tries to hold, metres. Far enough that a
## robot's shots take a moment to arrive, close enough that every shipped
## primary weapon reaches.
const ENGAGE_DISTANCE: float = 15.0
## Aiming lives in `BotAim` (#492); the names stay here for callers.
const FIRE_CONE_HALF_ANGLE_DEG: float = BotAim.FIRE_CONE_HALF_ANGLE_DEG
const MAX_PITCH_RATE: float = BotAim.MAX_PITCH_RATE
const MAX_YAW_RATE: float = BotAim.MAX_YAW_RATE
## Closing speed wanted per metre away from `ENGAGE_DISTANCE`, per second.
const CLOSING_GAIN: float = 1.0
## Thrust per metre per second of closing speed still missing: full thrust
## once the error reaches 4 m/s.
const THRUST_GAIN: float = 0.25
## Fastest the bot flies along a route through a level, metres per second.
## Well under the ship's cap, so it can stop within an opening's width at full
## thrust when it turns a corner.
const ROUTE_SPEED: float = 10.0
## Slowest the bot flies towards an opening on its way to somewhere else,
## metres per second. Without it the bot slows ever more as it nears the
## opening's centre and hangs at the corner under fire (#334). Below the
## ship's wall damage threshold, so brushing a wall past the corner is free.
const CORNER_SPEED: float = 3.0
## Falling back and waiting live in `BotFallback` (#1135); the names stay here for callers.
const RETREAT_SHIELD: float = BotFallback.RETREAT_SHIELD
const OUTNUMBERED: int = BotFallback.OUTNUMBERED
const CLOSING_ROBOT_SPEED: float = BotFallback.CLOSING_ROBOT_SPEED
const MAX_WAIT_TICKS: int = BotFallback.MAX_WAIT_TICKS

var _sim: Sim = null
var _ship_index: int = 0
## Null without a level: the bot then flies straight at its target.
var _route: LevelRoute = null
## The level's walls, for the line of sight to a robot; null without a level.
var _walls: BoxUnion = null
var _goal: Vector3 = Vector3.ZERO
var _has_goal: bool = false
## Firing points round an intact reactor (#375); null without a level.
var _flank: BotFlank = null
## Reactor and exit steps (#360); null without a level.
var _escape: BotEscape = null
## Weaving across the line of fire (#492); null without a level.
var _dodge: BotDodge = null
## Places out of every robot's line of fire (#492); null without a level.
var _cover: BotCover = null
## Falling back and waiting (#1135); null without a level.
var _fallback: BotFallback = null
## Stalled (#658), the bot neither weaves nor turns to the robot; null without a level.
var _stall: BotStall = null
## A miner to hold at before the reactor (#1084); null unless a recording sets one.
var _rescue: BotRescue = null
## Preset-1 mode (#1609, CMF-5): no roll and slow turns, `BotComfort.limit`,
## and the guns aimed by look-aim as preset 1 has it (#1805, `BotLookAim`).
var preset_one: bool = false


static func lead_point(ship: ShipState, target: RobotState) -> Vector3:
	return BotAim.lead_point(ship, target)


## Whether any live, armed robot could hit `ship` now (`BotFallback.under_fire`).
func under_fire(ship: ShipState) -> bool:
	return BotFallback.under_fire(_sim, _walls, ship)


## Whether any live robot is closing on `ship` faster than CLOSING_ROBOT_SPEED.
func robots_closing(ship: ShipState) -> bool:
	return BotFallback.robots_closing(_sim, ship)


## In a level, of the robots a shot can reach the one `BotAim.cost` rates
## cheapest, or `nearest` when none can: a robot that can shoot back is the one
## to answer first.
func _target_in_level(ship: ShipState, nearest: RobotState) -> RobotState:
	var best: RobotState = null
	var best_cost: float = INF
	for robot: RobotState in _sim.robots:
		if not robot.is_alive() or not shot_reaches(ship, robot.position):
			continue
		var cost: float = BotAim.cost(ship, robot)
		if cost < best_cost:
			best = robot
			best_cost = cost
	return best if best != null else nearest


## Whether a shot from `ship`'s longest-reaching primary weapon, fired straight at
## `point`, would reach it inside the walls: a shot ends where it leaves open
## space (`ProjectileHits`, `LineOfSight`), so this checks the same line. An
## intact reactor in the way takes the shot, so a robot behind it is out of
## reach too, and so is one behind a lip, which stops shots (#1894). An empty
## slot never reaches anything.
func shot_reaches(ship: ShipState, point: Vector3) -> bool:
	var weapon: WeaponDef = ship.aim_primary()
	if weapon == null:
		return false
	if _sim.reactor != null and _sim.reactor.segment_entry(ship.position, point) >= 0.0:
		return false
	if _sim.lips.segment_entry(ship.position, point) >= 0.0:
		return false
	return BotFlank.reaches_walls(_walls, ship.position, point, weapon.projectile_speed)


static func turn_towards(local: Vector3) -> Vector3:
	return BotAim.turn_towards(local)


## The live robot nearest to `point`, or null when there is none. Only a
## strictly nearer robot replaces the best, so ties go to the lower index.
func nearest_robot(point: Vector3) -> RobotState:
	var best: RobotState = null
	var best_distance: float = INF
	for robot: RobotState in _sim.robots:
		if not robot.is_alive():
			continue
		var d: float = point.distance_squared_to(robot.position)
		if d < best_distance:
			best = robot
			best_distance = d
	return best


static func should_fire(ship: ShipState, offset: Vector3) -> bool:
	return BotAim.should_fire(ship, offset)
