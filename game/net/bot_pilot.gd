class_name BotPilot
extends BotPilotSight

## Flies one ship of a `Sim` against its robots: turns to the nearest live
## robot, holds an engagement distance and fires when the robot is in range
## and in front of the nose (CMB-3, PLT-4). Used to check automatically that
## a level can be beaten (gate G2) without a person flying it. In a level it
## also picks the robot cheapest to aim at, weaves across the line of fire and
## falls back to cover when outnumbered (#492; `BotAim`, `BotDodge`, `BotCover`,
## `BotFallback`).
##
## It only reads the simulation and answers with a `ShipInput`, exactly what a
## pilot's controllers would give, so the server stays the only writer of
## state (MP-2). No randomness and no clock: the same flight gives the same
## inputs (ARC-1, ARC-2).
##
## The tuning constants, fields and the read-only queries of what the bot can
## see and hit live in the base `BotPilotSight` (#2125); every name still
## answers through `BotPilot`.


## With a `level`, the bot routes through its boxes rather than flying into
## rock (#289); without one it flies straight, as before.
func _init(sim: Sim, ship_index: int = 0, level: LevelDef = null) -> void:
	_sim = sim
	_ship_index = ship_index
	if level != null and level.error == "" and not level.union.boxes.is_empty():
		_route = LevelRoute.new(level)
		_walls = level.union
		_flank = BotFlank.new(sim, _walls, _route)
		_escape = BotEscape.new(sim, ship_index, _walls, _route)
		_dodge = BotDodge.new(_walls)
		_cover = BotCover.new(sim, level, _route)
		_fallback = BotFallback.new(sim, _cover)
		_stall = BotStall.new()


## A point to fly to and stop at once no robot is left, such as a level's exit.
func set_goal(point: Vector3) -> void:
	_goal = point
	_has_goal = true


## Before the reactor, hold at `miner` (millimetres, from `MinerRescue.trapped`)
## until it is rescued (#1084, `BotRescue`). Needs a level; without one it is ignored.
func set_rescue_goal(miner: Vector3i) -> void:
	_rescue = BotRescue.new(_sim, _route, miner) if _route != null else null


## Reads the sim as it stands before tick `tick` and returns the input to fly,
## limited to what a preset-1 pilot could send when `preset_one` is on.
func next_input(tick: int) -> ShipInput:
	var input: ShipInput = _free_input(tick)
	if not preset_one:
		return input
	input = BotComfort.limit(input)
	if _sim == null or _ship_index < 0 or _ship_index >= _sim.ships.size() \
			or _sim.ships[_ship_index].is_destroyed():
		return input
	# The same robot `_free_input` answers, so the guns and the nose agree.
	var ship: ShipState = _sim.ships[_ship_index]
	var target: RobotState = nearest_robot(ship.position)
	if _route != null:
		target = _target_in_level(ship, target)
	var in_sight: bool = target != null and (_route == null or shot_reaches(ship, target.position))
	return BotLookAim.apply(input, ship, target, in_sight)


func _free_input(_tick: int) -> ShipInput:
	if _sim == null or _ship_index < 0 or _ship_index >= _sim.ships.size():
		return ShipInput.new()
	var ship: ShipState = _sim.ships[_ship_index]
	# A destroyed ship takes no input (#601); sending none keeps replays of a
	# lost run honest about what the pilot could still do.
	if ship.is_destroyed():
		return ShipInput.new()
	var target: RobotState = nearest_robot(ship.position)
	if _route != null:
		return _routed_input(ship, _target_in_level(ship, target))
	if target == null:
		return ShipInput.new()
	var offset: Vector3 = target.position - ship.position
	var distance: float = offset.length()
	# Ship space: x right, y up, forward is -z. The basis is orthonormal, so
	# its transpose is its inverse.
	var local: Vector3 = ship.orientation.transposed() * offset
	var turn: Vector3 = turn_towards(local)
	var thrust: Vector3 = Vector3.ZERO
	if distance > 0.0:
		var to_target: Vector3 = offset / distance
		var closing: float = ship.velocity.dot(to_target)
		var wanted: float = (distance - ENGAGE_DISTANCE) * CLOSING_GAIN
		var push: float = clampf((wanted - closing) * THRUST_GAIN, -1.0, 1.0)
		thrust = local / distance * push
	var input: ShipInput = ShipInput.from_floats(thrust, turn)
	input.fire_primary = should_fire(ship, offset)
	return input


## Flying in a level: towards the robot, or the goal when none is left, by
## way of the next waypoint when the straight way is not clear. Thrust aims at
## the velocity wanted, not only the closing speed, so drift across the route
## is cancelled and the ship stays off the walls at corners. While the robot is
## in sight the nose stays on it and the bot fires on the way, so a robot that
## sees the ship round a corner is shot back at rather than given free shots
## (#334); thrust is in ship space, so the route is flown whichever way the
## nose points. When it waits or falls back instead is `BotFallback`'s call.
func _routed_input(ship: ShipState, target: RobotState) -> ShipInput:
	var shooter: RobotState = _cover.threat(ship)
	var threatened: bool = shooter != null
	_fallback.update(ship, threatened)
	var in_sight: bool = target != null and shot_reaches(ship, target.position)
	if _escape.takes_over(self, ship):
		if _rescue != null and not _sim.reactor.destroyed and _rescue.active():
			return _rescue.next_input(ship)
		return _escape.next_input(ship, target, in_sight)
	var flank_point: Vector3 = _flank.point_for(ship, target, in_sight)
	var flanking: bool = flank_point != Vector3.INF
	var aim: Vector3 = _goal
	var hold: float = 0.0
	var shelter: Vector3 = _fallback.shelter(ship)
	if shelter != Vector3.INF:
		aim = shelter
	elif flanking:
		aim = flank_point
	elif target != null:
		aim = target.position
		# Out of reach (behind the reactor, say), holding off would only
		# trade shots one way: close in until a shot gets through.
		hold = ENGAGE_DISTANCE if in_sight else 0.0
	elif not _has_goal:
		return ShipInput.new()
	var waypoint: Vector3 = _flank.around_reactor(ship.position,
		_route.next_waypoint(ship.position, aim, ship.radius), ship.radius)
	var min_speed: float = -ROUTE_SPEED
	if waypoint != aim:
		hold = 0.0
		min_speed = CORNER_SPEED
	var offset: Vector3 = waypoint - ship.position
	var distance: float = offset.length()
	var wanted: Vector3 = Vector3.ZERO
	var stalled: bool = _stall.update(ship.position) or _escape.presses_on()
	var waiting: bool = _fallback.waits(ship, target != null, in_sight, threatened, flanking, stalled)
	if not waiting and distance > 0.0:
		var speed: float = clampf((distance - hold) * CLOSING_GAIN, min_speed, ROUTE_SPEED)
		wanted = offset / distance * speed
	if threatened and not stalled:
		wanted += _dodge.velocity(ship, shooter.position)
	else:
		_dodge.reset()
	var push: Vector3 = ((wanted - ship.velocity) * THRUST_GAIN).limit_length(1.0)
	var basis_inverse: Basis = ship.orientation.transposed()
	var lead: Vector3 = lead_point(ship, target) - ship.position if in_sight else offset
	if flanking:
		# Nose on the robot, so the first tick the line opens is a shot.
		lead = target.position - ship.position
	var turn: Vector3 = turn_towards(basis_inverse * lead)
	if in_sight and not flanking and not stalled:
		turn = BotAim.track(ship, target)
	var input: ShipInput = ShipInput.from_floats(basis_inverse * push, turn)
	# Only when a shot gets there: one at a robot behind rock would hit the rock.
	input.fire_primary = in_sight and should_fire(ship, lead)
	return input

