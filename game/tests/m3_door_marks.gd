extends RefCounted

## Counts, while the bot flies, the doors that make a mark on the held map the
## tick they fall: the boxes the ship has passed through so far, as the map's
## `ExploredBoxes` keeps them, and the door alone down, searched as
## `AcceptanceMapRouteCheck` searches it. Reads the session; writes nothing.
##
## Split out of `m3_seed_pick.gd` (#2153), which keeps it as `DoorMarks`, so
## that file stays under the 300-line limit; it is used only by `fly` there.

var marked: int = 0
var _session: LocalSession = null
var _explored: ExploredBoxes = null
var _walls: BoxUnion = null
var _seen: Array[int] = []


func _init(session: LocalSession) -> void:
	_session = session
	_walls = session.replay.walls()
	_explored = ExploredBoxes.new(_walls)


func after_tick() -> void:
	var ship: ShipState = _session.current_ship()
	_explored.visit(ship.position)
	for door: int in AcceptanceMapRouteCheck._fallen_doors(_session.sim.debris):
		if _seen.has(door):
			continue
		_seen.append(door)
		var own: KnownRoute = EscapePath.known_route(_walls, _explored.explored(), ship.position,
			ReplayStartLine.position(_session.replay, 0),
			AcceptanceMapRouteCheck._only(_session.sim.debris, door), ship.radius, _session.sim.lips)
		if own.blocked_openings.size() + own.blocked_splits.size() > 0:
			marked += 1
