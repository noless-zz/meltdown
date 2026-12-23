class_name ShipContact
extends RefCounted

## Keeps one ship out of solid debris, an intact reactor and the lips around
## the openings (#1859), and inside the walls, at the end of its move (FLT-3,
## RUN-2, RUN-4), then lets burning debris burn it where it ends up
## (`MeltdownFire`). Kept out of `Sim` so its tick stays short.


## Pushes ship `index` of `sim` out of solid debris, an intact reactor and the
## lips, keeps it inside the walls, reports each hit as a WALL_IMPACT event in
## `events`, and lets burning debris burn it where it ends up.
static func apply(sim: Sim, index: int, events: Array[SimEvent]) -> void:
	contain(sim, index, events)
	if sim.debris != null:
		MeltdownFire.burn(sim.debris, sim.ships[index])


## `apply` without the fire, for a ship moved a second time in one tick
## (`ShipBump`), which must not burn twice. Debris and reactor go first so the
## walls have the last word: a push out of them never leaves the level, and a
## ship pressed into a wall is pushed out again next tick.
static func contain(sim: Sim, index: int, events: Array[SimEvent]) -> void:
	var ship: ShipState = sim.ships[index]
	if sim.debris != null:
		_report(sim.debris.contain_impact(ship), index, events)
	if sim.reactor != null:
		_report(reactor_impact(sim.reactor, ship), index, events)
	_report(sim.lips.contain_impact(ship), index, events)
	if sim.walls != null:
		_report(sim.walls.contain_impact(ship), index, events)


## Pushes `ship` out of `reactor`'s sphere as out of a solid debris sphere
## (#1802): the overshoot is mirrored out, the velocity into it is reflected
## and scaled by the ship's restitution, and the wall damage applies. A
## destroyed reactor lets ships through, as it lets shots through, so its wreck
## can never block the escape route. Returns the velocity carried into the
## reactor, or Vector3.ZERO when nothing was hit.
static func reactor_impact(reactor: ReactorState, ship: ShipState) -> Vector3:
	if reactor.destroyed:
		return Vector3.ZERO
	var impact: Vector3 = DebrisShapes.push_out_of_sphere(
		ship, reactor.position(), reactor.radius(), ship.bounce_factor())
	var impact_speed: float = impact.length()
	if impact_speed > 0.0:
		ship.take_wall_hit(impact_speed)
	return impact


static func _report(impact: Vector3, index: int, events: Array[SimEvent]) -> void:
	if impact != Vector3.ZERO:
		events.append(SimEvent.new(
			SimEvent.Kind.WALL_IMPACT, index, impact.length(), -impact.normalized()))
