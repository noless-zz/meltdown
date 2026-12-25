class_name LocalSessionFrames
extends RefCounted

## The copies of the simulation that `LocalSession` hands the view: the ship,
## projectiles, robots and floating parts before and after the latest tick.
## Separate from `LocalSession` (#2073) so the tick, pause and replay code
## there has room for M5's host and server modes (MP-2, MP-3). `LocalSession`
## extends this class, so every accessor keeps its name on the session.
##
## Everything here is a copy taken from a `Sim` the caller passes in; nothing
## the view does with it reaches the simulation (MP-2).

## Sets of robot and floating part copies, overwritten in turn, oldest first, so a
## tick makes no new objects (#2719). More than the two being drawn, because views
## hold on to what they were last shown: `RobotHitTracker` tells a new tick by its
## objects being other ones, and `DropCompare` keeps the part it describes. A frame
## flies at most `LocalSession.MAX_TICKS_PER_ADVANCE` ticks and one more (a snap's
## split, `MainFrame.advance_frame`); with the before and after of the last frame
## that is the number kept, so nothing a view took changes before its next frame.
const KEPT_TICKS: int = 8

## The ship this player flies: 0 alone or hosting; a joiner's place in a
## co-op game once the host welcomes it (#2297 part 4).
var own_ship: int = 0
## Draws the own ship over a co-op correction (#2959); null in solo play.
var own_shift: OwnShipShift = null
## Hands over what only the host's answer holds of the own ship (#2961); null in solo play.
var late_events: LateEvents = null
var _previous_ship: ShipState
var _current_ship: ShipState
## Copies of `sim.projectiles` after the latest tick, oldest first.
var _current_projectiles: Array[Projectile] = []
## The copy of each live projectile, by the simulation's projectile. A
## projectile keeps one copy for its whole flight, so the view can tell a bolt
## it already drew from a new one and blend it between ticks.
var _projectile_copies: Dictionary[Projectile, Projectile] = {}
## True when the sim drawn is a co-op client's prediction, which replaces
## every projectile object on each replay (`ProjectileMatch`); set by `fly_hosted`.
var rolls_back: bool = false
## Copies of `sim.robots` after the tick before the latest one and after it.
var _previous_robots: Array[RobotState] = []
var _current_robots: Array[RobotState] = []
## Copies of `sim.salvage` after the tick before the latest one and after it.
var _previous_salvage: Array[SalvageItem] = []
var _current_salvage: Array[SalvageItem] = []
## The `KEPT_TICKS` sets, each an `Array[RobotState]` or `Array[SalvageItem]`, and
## the one the latest tick was written to.
var _robot_sets: Array[Array] = []
var _salvage_sets: Array[Array] = []
var _latest_set: int = 0


## Ship state after the tick before the latest one. A copy: writing to it
## changes nothing in the simulation.
func previous_ship() -> ShipState:
	return _previous_ship


## Ship state after the latest tick. A copy, like `previous_ship()`. In co-op its
## position is where the ship is drawn, which runs to the simulated one after a
## correction (`own_shift`, #2959).
func current_ship() -> ShipState:
	return _current_ship


## Every live projectile after the latest tick, oldest first. A new array of
## copies: changing the array or a projectile in it leaves the simulation as it
## was (MP-2). The same projectile is the same copy from tick to tick.
func current_projectiles() -> Array[Projectile]:
	return _current_projectiles.duplicate()


## Every robot after the tick before the latest one, in the simulation's
## order. A new array of copies: changing it leaves the simulation as it was. A
## copy holds its tick's values until the next frame is drawn; a caller that needs
## one for longer takes its own (`KEPT_TICKS`).
func previous_robots() -> Array[RobotState]:
	return _previous_robots.duplicate()


## Every robot after the latest tick, like `previous_robots()`.
func current_robots() -> Array[RobotState]:
	return _current_robots.duplicate()


## Every floating part after the tick before the latest one, in the
## simulation's order. A new array of copies, like `previous_robots()`.
func previous_salvage() -> Array[SalvageItem]:
	return _previous_salvage.duplicate()


## Every floating part after the latest tick, like `previous_salvage()`.
func current_salvage() -> Array[SalvageItem]:
	return _current_salvage.duplicate()


## Takes the ship's two snapshots afresh from `from`, as separate copies.
func _take_ship_snapshots(from: Sim) -> void:
	if own_shift != null:
		own_shift.drop()
	_current_ship = SessionSnapshots.ship(from.ships[mini(own_ship, from.ships.size() - 1)])
	_previous_ship = SessionSnapshots.ship(from.ships[mini(own_ship, from.ships.size() - 1)])


## Takes every snapshot of a sim that has not ticked yet: the ship twice, and
## the robots and floating parts once, shared as before and after.
func _take_start_snapshots(from: Sim) -> void:
	_take_ship_snapshots(from)
	_robot_sets.clear()
	_salvage_sets.clear()
	for index: int in KEPT_TICKS:
		_robot_sets.append([] as Array[RobotState])
		_salvage_sets.append([] as Array[SalvageItem])
	_take_next_set(from)
	_previous_robots = _current_robots
	_previous_salvage = _current_salvage


## Rolls every snapshot on by one tick: the current copies become the
## previous ones, and `from` gives the new current ones.
func _take_tick_snapshots(from: Sim) -> void:
	_previous_ship = _current_ship
	_current_ship = SessionSnapshots.ship(from.ships[mini(own_ship, from.ships.size() - 1)])
	if own_shift != null:
		own_shift.draw(_current_ship, from.walls, from.debris, from.reactor)
	_snapshot_projectiles(from)
	_previous_robots = _current_robots
	_previous_salvage = _current_salvage
	_take_next_set(from)


## Writes the robots and floating parts of `from` over the oldest set of copies
## and makes it the current one.
func _take_next_set(from: Sim) -> void:
	_latest_set = (_latest_set + 1) % KEPT_TICKS
	_current_robots = SessionSnapshots.robots(from.robots, _robot_sets[_latest_set])
	_current_salvage = SessionSnapshots.salvage(from.salvage, _salvage_sets[_latest_set])


## Refreshes `_current_projectiles` from `from.projectiles`, keeping each
## projectile's copy from tick to tick.
func _snapshot_projectiles(from: Sim) -> void:
	_projectile_copies = SessionSnapshots.projectiles(from.projectiles, _projectile_copies, rolls_back)
	var listed: Array[Projectile] = []
	listed.assign(_projectile_copies.values())
	_current_projectiles = listed
