class_name SimHistory
extends RefCounted

## The last `capacity` ticks of a `Sim`, each a `SimSnapshot`, for rolling back
## to the last tick the host agreed and replaying from it (#2290, MP-6). Saving
## a tick past the capacity forgets the oldest, so memory stays bounded however
## long the session runs.

## Ticks kept at most. One second at 60 Hz covers a 150 ms link with room.
const DEFAULT_CAPACITY: int = 60

var capacity: int = DEFAULT_CAPACITY
## Set by a failed `restore` to say why; empty after a good one.
var error: String = ""

## Kept snapshots, oldest first.
var _snapshots: Array[SimSnapshot] = []


func _init(p_capacity: int = DEFAULT_CAPACITY) -> void:
	capacity = maxi(p_capacity, 1)


## Keeps `sim` as it stands now. Saving a tick that is already kept, or one
## before it (after a rollback), first forgets that tick and every later one,
## since they belong to a timeline that no longer happens.
func save(sim: Sim) -> void:
	while not _snapshots.is_empty() and _snapshots.back().tick >= sim.tick:
		_snapshots.pop_back()
	_snapshots.append(SimSnapshot.take(sim))
	while _snapshots.size() > capacity:
		_snapshots.pop_front()


## Puts `sim` back to `tick`. Returns false, changes nothing and sets `error`
## when that tick is not kept.
func restore(sim: Sim, tick: int) -> bool:
	for snapshot: SimSnapshot in _snapshots:
		if snapshot.tick == tick:
			snapshot.restore(sim)
			error = ""
			return true
	if _snapshots.is_empty():
		error = "cannot restore tick %d: no tick is kept" % tick
	else:
		error = "cannot restore tick %d: only ticks %d to %d are kept (capacity %d)" % [
				tick, oldest(), newest(), capacity]
	return false


## Whether `tick` is kept.
func has(tick: int) -> bool:
	for snapshot: SimSnapshot in _snapshots:
		if snapshot.tick == tick:
			return true
	return false


## Number of ticks kept.
func size() -> int:
	return _snapshots.size()


## The oldest and newest ticks kept; -1 when none.
func oldest() -> int:
	return _snapshots.front().tick if not _snapshots.is_empty() else -1


func newest() -> int:
	return _snapshots.back().tick if not _snapshots.is_empty() else -1
