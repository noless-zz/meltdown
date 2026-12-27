class_name LevelRouteGaps
extends RefCounted

## The ways past debris in the middle of a level's open openings (`LevelRouteGap`,
## #3008), for `LevelRoute`: which openings have one, the points to cross by, and
## what a ship that is inside one must do next. Apart from `LevelRoute`, which is
## near its size limit. Gaps are kept in the order they were added, so the same
## debris gives the same answers (ARC-1, ARC-2).

## By (lower box, higher box), each from the lower to the higher.
var _gaps: Dictionary[Vector2i, LevelRouteGap] = {}


func clear() -> void:
	_gaps.clear()


func is_empty() -> bool:
	return _gaps.is_empty()


## Keeps the gap between boxes `low` and `high`; null keeps none.
func add(low: int, high: int, gap: LevelRouteGap) -> void:
	if gap != null:
		_gaps[Vector2i(low, high)] = gap


## The gap in the opening between boxes `a` and `b`, either way round, or null
## when the opening is crossed through its centre.
func between(a: int, b: int) -> LevelRouteGap:
	return _gaps.get(Vector2i(mini(a, b), maxi(a, b)))


## Whether debris leaves a ship no line it fits along between `a` and `b`, though
## the opening counts as open.
func is_impassable(a: int, b: int) -> bool:
	var gap: LevelRouteGap = between(a, b)
	return gap != null and not gap.passable()


## The points across the opening from box `a` to box `b` past its debris; none
## when it is crossed through its centre.
func points(a: int, b: int) -> Array[Vector3]:
	var gap: LevelRouteGap = between(a, b)
	if gap == null:
		return []
	return gap.points(a < b)


## The end of the gap that a ship at `from` is still inside, on the side of the
## first of `boxes`: the ship then counts as past the opening already, but must
## not turn off before it is clear of the debris. None when it is in no gap. One
## rock can fill two openings of a short box, whose gaps then end on opposite
## sides: an end that `clear` (from, to) lets the ship leave straight to `next`
## comes first, then the shorter way. Flying towards the end taken only makes
## its way shorter still, so the ship does not turn back. Without this the ship
## turns off beside the rock and strikes it where the opening's box bends (#3108).
func way_out(from: Vector3, boxes: Array[int], next: Vector3, clear: Callable) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if boxes.is_empty():
		return out
	var least: float = INF
	var leads_on: bool = false
	for pair: Vector2i in _gaps:
		if pair.x != boxes[0] and pair.y != boxes[0]:
			continue
		var other: int = pair.y if pair.x == boxes[0] else pair.x
		if boxes.size() > 1 and boxes[1] == other:
			continue
		var way: Array[Vector3] = points(other, boxes[0])
		if way.is_empty() or not _gaps[pair].holds(from):
			continue
		var length: float = from.distance_to(way[2]) + way[2].distance_to(next)
		var is_clear: bool = clear.call(way[2], next)
		if (is_clear and not leads_on) or (is_clear == leads_on and length < least):
			leads_on = is_clear
			least = length
			out.clear()
			if from.distance_to(way[2]) > LevelRouteGap.REACHED_M:
				out.append(way[2])
	return out


## Whether the way from `from` to `to` is along the line of a gap.
func carry(from: Vector3, to: Vector3) -> bool:
	for gap: LevelRouteGap in _gaps.values():
		if gap.carries(from, to):
			return true
	return false
