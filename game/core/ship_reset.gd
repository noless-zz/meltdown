class_name ShipReset
extends RefCounted

## The reset-to-start input's bookkeeping, kept out of `Sim` for its size: where
## each ship returns, and whether it may return now (RUN-3).
##
## Fixed for the run once the first tick starts, like the walls, so not part of
## the hash. Pure data and arithmetic (ARC-1, ARC-2).

## Start position and orientation of each ship, by ship index. `Sim` exposes
## these as `start_positions` and `start_orientations`; each ship's exit is
## worked out from them (`exit_point`), since the exit is the entrance.
var positions: Array[Vector3] = []
var orientations: Array[Basis] = []
## The level's exit, found once from `_exits_walls` and ship 0's start pose;
## emptied whenever a pose changes. Derived from the walls and starts, so never hashed.
var _exits: Array[Vector3] = []
var _exits_walls: BoxUnion = null


## Takes every ship's current pose as its start. Called when the ships are
## created and again just before the first tick, so a caller that places a ship
## before flying is honoured.
func record(ships: Array[ShipState]) -> void:
	positions.clear()
	orientations.clear()
	_exits.clear()
	for ship: ShipState in ships:
		positions.append(ship.position)
		orientations.append(ship.orientation)


func set_pose(index: int, position: Vector3, orientation: Basis) -> void:
	positions[index] = position
	orientations[index] = orientation
	_exits.clear()


## Where ship `index` escapes (RUN-3, #1957): the level's one iris, set into the
## wall straight behind ship 0's start (`ExitIrisPoint`), which the generator,
## the validator and the view find from the same walls and start. Every ship
## escapes there (#2741): co-op starts the others beside ship 0
## (`CoopStart`), and an iris found behind each of their own starts sat off
## the middle of the drawn iris. In open space each ship's own start, as before
## #1957; with a start that has no wall behind it, ship 0's start.
func exit_point(index: int, walls: BoxUnion) -> Vector3:
	if walls == null:
		return positions[index]
	if _exits.is_empty() or _exits_walls != walls:
		_exits.clear()
		_exits_walls = walls
		_exits.append(ExitIrisPoint.find(walls, positions[0], -orientations[0].z))
	return _exits[0]


## False only while the meltdown countdown runs: the start is then a few metres
## from the exit, so a reset would skip the flight back RUN-3 asks for.
static func allowed(reactor: ReactorState) -> bool:
	return reactor == null or not reactor.destroyed or reactor.meltdown_ticks_left <= 0


## Moves `ship` (index `index`) to its start at rest, unless `reactor` is in its
## meltdown or destroyed (a wreck stays where it was lost, #601). Pose and
## velocity only: hull, shield and energy are kept, so a reset is a way home
## and not a free repair. Returns whether the ship moved.
func apply(ship: ShipState, index: int, reactor: ReactorState) -> bool:
	if ship.is_destroyed() or not allowed(reactor):
		return false
	ship.position = positions[index]
	ship.orientation = orientations[index]
	ship.velocity = Vector3.ZERO
	return true
