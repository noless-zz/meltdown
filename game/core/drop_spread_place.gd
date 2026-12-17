class_name DropSpreadPlace
extends RefCounted

## Finds clear places for the heaps of one robot's drop (#2563, `DropSpread`).
## Kept apart from `DropSpread` so the rules and the tick stay short.
##
## A place is clear when a sphere of `clearance_m` there sits inside the box
## the robot died in and touches no lip, no solid debris and no intact
## reactor: the solids ships are kept out of (`ShipContact`). Along each line
## the place is first cut where the line meets one of them, then pulled back a
## clearance at a time until the sphere is clear. Each heap tries its own ring
## direction first, then a few others, in a fixed order, so the result depends
## only on the level, the spot and the seeded draws (ARC-1, ARC-2).

## Tilt of the off-ring directions a heap tries when its ring direction is
## blocked, as in a shaft or a narrow tunnel.
const TILT: float = PI / 4.0

var _sim: Sim
var _spread: DropSpread
var _spot: Vector3
## The box the robot died in, or null in open space.
var _box: BoxBounds = null
## The spot and every place given so far; each new place keeps `min_gap_m`
## from all of them.
var _taken: Array[Vector3] = []


func _init(sim: Sim, spread: DropSpread, spot: Vector3) -> void:
	_sim = sim
	_spread = spread
	_spot = spot
	if sim.walls != null:
		_box = sim.walls.box_for(spot, 0.0)
	_taken.append(spot)


## The place for a heap whose ring direction is `angle` round the vertical,
## `reach` metres out at most, or the spot when no direction tried has room.
## `step` is the angle between two heaps' ring directions.
func find(angle: float, step: float, reach: float) -> Vector3:
	var tries: Array[Vector3] = [
		_ring(angle, 0.0), _ring(angle + step * 0.5, 0.0),
		_ring(angle, TILT), _ring(angle, -TILT), Vector3.UP, Vector3.DOWN]
	for direction: Vector3 in tries:
		var distance: float = _free_distance(direction, reach)
		if distance <= 0.0 or distance < _spread.min_gap_m:
			continue
		var target: Vector3 = _spot + direction * distance
		if _apart(target):
			_taken.append(target)
			return target
	return _spot


## How far out along `direction` a heap may go, at most `reach`: cut where
## the line nears a wall, lip, debris or the reactor, then pulled back until
## the place is clear. 0 when no distance of at least `min_gap_m` is.
func _free_distance(direction: Vector3, reach: float) -> float:
	var clearance: float = _spread.clearance_m
	var distance: float = minf(reach, _box_distance(direction))
	var far: Vector3 = _spot + direction * (reach + clearance)
	var length: float = reach + clearance
	var entries: Array[float] = [_sim.lips.segment_entry(_spot, far) if _sim.lips != null else -1.0]
	if _sim.debris != null:
		entries.append(_sim.debris.segment_entry(_spot, far))
	var reactor: ReactorState = _sim.reactor
	if reactor != null and not reactor.destroyed:
		entries.append(DebrisShapes.sphere_entry(_spot, far, reactor.position(),
			reactor.radius() + clearance))
	for entry: float in entries:
		if entry >= 0.0:
			distance = minf(distance, entry * length - clearance)
	while distance > 0.0 and distance >= _spread.min_gap_m:
		if _clear_at(_spot + direction * distance):
			return distance
		distance -= clearance
	return 0.0


## How far `direction` runs from the spot before a sphere of `clearance_m`
## would leave the robot's box; INF in open space.
func _box_distance(direction: Vector3) -> float:
	if _box == null:
		return INF
	var clearance: float = _spread.clearance_m
	var best: float = INF
	for axis: int in 3:
		var along: float = direction[axis]
		if absf(along) < 1e-6:
			continue
		var wall: float = _box.max_corner[axis] - clearance if along > 0.0 \
			else _box.min_corner[axis] + clearance
		best = minf(best, (wall - _spot[axis]) / along)
	return maxf(best, 0.0)


## True when a sphere of `clearance_m` at `point` is inside the robot's box
## and touches no lip, solid debris or intact reactor.
func _clear_at(point: Vector3) -> bool:
	var clearance: float = _spread.clearance_m
	if _box != null and not _box.holds(point, clearance):
		return false
	var reactor: ReactorState = _sim.reactor
	if reactor != null and not reactor.destroyed \
			and point.distance_to(reactor.position()) < reactor.radius() + clearance:
		return false
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
		Vector3.FORWARD, Vector3.BACK]
	for axis: Vector3 in axes:
		var reach: Vector3 = point + axis * clearance
		if _sim.lips != null and _sim.lips.segment_entry(point, reach) >= 0.0:
			return false
		if _sim.debris != null and _sim.debris.segment_entry(point, reach) >= 0.0:
			return false
	return true


func _apart(target: Vector3) -> bool:
	for other: Vector3 in _taken:
		if target.distance_to(other) < _spread.min_gap_m:
			return false
	return true


static func _ring(angle: float, tilt: float) -> Vector3:
	return Vector3(cos(angle) * cos(tilt), sin(tilt), sin(angle) * cos(tilt))
