class_name ShipBump
extends RefCounted

## Keeps ships from flying through each other in co-op (#2743, FLT-3, MP-1).
## Once every ship has moved, each pair that touches is pushed apart, half
## each, and bounces as off a wall: the speed at which they close is turned
## back by the ships' restitution, speed along the contact is kept, and each
## ship takes the wall damage of that closing speed and gets its own
## WALL_IMPACT, so nothing outside the core needs to know it was a ship.
##
## The ships weigh the same, so both change speed by the same amount and two
## ships of different restitution bounce by the mean of theirs.
##
## Kept out of `SimTick`, which holds only the order of the tick. Stateless: one
## ship makes no pairs, so a solo run is untouched (ARC-1, ARC-2).

## The most times a pushed ship is put back inside the level in one tick.
const SETTLE_PASSES: int = 4


## Parts every touching pair of live ships in `sim`, in index order, and
## reports the hits in `events`. `from` is where each ship started this tick. A
## pushed ship is put back inside the level before the next pair is looked at:
## at the speeds ships fly one push is no longer than a ship's radius, so it
## cannot carry a ship's centre through a wall, but two in a row could.
static func apply(sim: Sim, from: Array[Vector3], events: Array[SimEvent]) -> void:
	for a: int in sim.ships.size():
		for b: int in range(a + 1, sim.ships.size()):
			if not (_solid(sim.ships[a]) and _solid(sim.ships[b])):
				continue
			if _part(sim, a, b, from[a] - from[b], events):
				_settle(sim, a, events)
				_settle(sim, b, events)


## Puts pushed ship `index` back inside the level. One pass is enough for a ship
## that flew there, but a bump can leave one between a wall and the reactor or
## debris, where the bounce off the one ends inside the other; each further pass
## halves what is left.
static func _settle(sim: Sim, index: int, events: Array[SimEvent]) -> void:
	for settle_pass: int in SETTLE_PASSES:
		var before: Vector3 = sim.ships[index].position
		ShipContact.contain(sim, index, events)
		if sim.ships[index].position == before:
			return


## An escaped ship has left the level, and a destroyed one is an escape pod or
## a wreck that a teammate must be able to reach (COOP-3).
static func _solid(ship: ShipState) -> bool:
	return not ship.escaped and not ship.is_destroyed()


## Parts ships `a` and `b`, whose offset at the start of the tick was `before`.
## True if they touched.
static func _part(sim: Sim, a: int, b: int, before: Vector3, events: Array[SimEvent]) -> bool:
	var first: ShipState = sim.ships[a]
	var second: ShipState = sim.ships[b]
	var reach: float = first.radius + second.radius
	var normal: Vector3 = _contact_normal(before, first.position - second.position, reach)
	if normal == Vector3.ZERO:
		return false
	var overlap: float = reach - (first.position - second.position).dot(normal)
	if overlap > 0.0:
		first.position += normal * overlap * 0.5
		second.position -= normal * overlap * 0.5
	var closing: float = (second.velocity - first.velocity).dot(normal)
	if closing > 0.0:
		var bounce: float = (first.bounce_factor() + second.bounce_factor()) * 0.5
		var change: Vector3 = normal * closing * (1.0 + bounce) * 0.5
		first.velocity += change
		second.velocity -= change
		first.take_wall_hit(closing)
		second.take_wall_hit(closing)
		events.append(SimEvent.new(SimEvent.Kind.WALL_IMPACT, a, closing, normal))
		events.append(SimEvent.new(SimEvent.Kind.WALL_IMPACT, b, closing, -normal))
	return overlap > 0.0 or closing > 0.0


## The unit direction from the second ship to the first where they touch, or
## zero when they do not. `before` and `after` are the first ship's offset from
## the second at the start and the end of the tick. The way between is looked at
## too: two ships with the best engines, boosting head-on, close by more than
## `reach` in one tick and would otherwise swap places unseen.
static func _contact_normal(before: Vector3, after: Vector3, reach: float) -> Vector3:
	if before.length_squared() > reach * reach:
		var at: float = Projectile.segment_entry(before, after, Vector3.ZERO, reach)
		return Vector3.ZERO if at < 0.0 else before.lerp(after, at).normalized()
	# Already touching at the start: a ship restored on top of another, or two
	# pressed together.
	if after.length_squared() >= reach * reach:
		return Vector3.ZERO
	# Ships at the very same place have no line between them; up is as good as
	# any and the same on every device.
	return Vector3.UP if after == Vector3.ZERO else after.normalized()
