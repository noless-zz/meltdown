class_name LightBudgetPick
extends RefCounted

## The light budget's choice of which candidates to light (#2445, GFX-4,
## PRF-2, PRF-8): the at most `count` nearest the viewer, nearest first, equal
## distances in candidate order, exactly as `LightBudget.nearest` sorts them.
##
## It replaces a sort with a closure every frame. When the candidates, their
## places, the viewer and the count are all as last frame, the last choice is
## kept and nothing is picked again. Otherwise one pass keeps the nearest
## `count` in order by insertion, which for the budget's six slots costs less
## than sorting every candidate. Its arrays are kept between frames and filled
## in place. Pure view: reads light positions, writes nothing (MP-2).

## Times the choice was made afresh since this was made, for tests and reports.
var picks: int = 0
## The lights chosen by the last `pick`, nearest first. Read, do not change.
var kept: Array[Light3D] = []

var _candidates: Array[Light3D] = []
## The candidates' instance ids: compared instead of the lights, since one of
## last frame's may have been freed since, and an id is never reused.
var _ids: PackedInt64Array = PackedInt64Array()
var _points: PackedVector3Array = PackedVector3Array()
var _distances: PackedFloat64Array = PackedFloat64Array()
var _order: PackedInt32Array = PackedInt32Array()
var _viewer: Vector3 = Vector3.ZERO
var _count: int = -1


## Chooses from the first `size` lights of `wanting`, whose places are the
## first `size` of `points`, the at most `count` nearest `viewer`, into `kept`.
## Returns true when it chose afresh, false when nothing changed.
func pick(wanting: Array[Light3D], points: PackedVector3Array, size: int, viewer: Vector3, count: int) -> bool:
	count = clampi(count, 0, size)
	if _unchanged(wanting, points, size, viewer, count):
		return false
	_remember(wanting, points, size, viewer, count)
	picks += 1
	_order.resize(count)
	var held: int = 0
	for index: int in size:
		var distance: float = _distances[index]
		if held == count and (count == 0 or distance >= _distances[_order[held - 1]]):
			continue  # Not nearer than the farthest held; an equal one came later.
		var at: int = mini(held, count - 1)  # With all held, the farthest drops out.
		while at > 0 and distance < _distances[_order[at - 1]]:
			_order[at] = _order[at - 1]
			at -= 1
		_order[at] = index
		held = mini(held + 1, count)
	kept.resize(held)
	for slot: int in held:
		kept[slot] = _candidates[_order[slot]]
	return true


func _unchanged(wanting: Array[Light3D], points: PackedVector3Array, size: int, viewer: Vector3,
		count: int) -> bool:
	if count != _count or size != _ids.size() or viewer != _viewer:
		return false
	for index: int in size:
		if wanting[index].get_instance_id() != _ids[index] or points[index] != _points[index]:
			return false
	return true


func _remember(wanting: Array[Light3D], points: PackedVector3Array, size: int, viewer: Vector3,
		count: int) -> void:
	_viewer = viewer
	_count = count
	_candidates.resize(size)
	_ids.resize(size)
	_points.resize(size)
	_distances.resize(size)
	for index: int in size:
		_candidates[index] = wanting[index]
		_ids[index] = wanting[index].get_instance_id()
		_points[index] = points[index]
		_distances[index] = viewer.distance_squared_to(points[index])
