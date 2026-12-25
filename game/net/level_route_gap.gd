class_name LevelRouteGap
extends RefCounted

## The way past solid debris that fills only the middle of an opening (#3008,
## RUN-4, GEN-3). `OpeningClearance` calls such an opening open when a ship fits
## beside the rock, but `LevelRoute` crossed every opening through its centre, so
## the bot hovered in front of it until the countdown ended.
##
## A gap is a straight line along the opening's crossing axis, like the line
## `LipPassage.opening_points` gives, moved sideways to where the ship has the
## most room from the debris, the lips and the opening's sides. It starts and
## ends past the debris, so the ship lines up in front before it goes in. The
## room can be a few centimetres, so a ship flies in only once it is lined up
## (`holds`), and not by the wider margins of a straight line elsewhere.
##
## Only reads the level and the debris; a fixed grid visited in a fixed order,
## so the same inputs give the same line (ARC-1, ARC-2).

## The centre line is left alone while it has this much room from debris, metres:
## enough for a ship that hovers in front of it to find it clear.
const CENTRE_ROOM_M: float = 0.1
## A line with less room than this is flown only when there is no other way,
## metres: a ship holds a point to about a centimetre, so it may touch.
const LEAST_ROOM_M: float = 0.02
## How far off the line a ship may always be, metres, even where the room is less
## and it may brush the rock: held to a room of 2 cm it drifted over the limit
## again and again, and turned back each time (level seed 39).
const LINED_UP_M: float = 0.1
## Spacing of the first grid over the opening, metres. Room changes by at most
## a metre per metre, so no place is missed by more than the grid's diagonal.
const GRID_M: float = 0.25
## Grids of five by five laid round each good place, each half as coarse as the last.
const REFINEMENTS: int = 6
## How near its end the ship counts as out of the gap, metres.
const REACHED_M: float = 0.5

## The line's ends and the point between them, from the first box to the second.
var first_end: Vector3 = Vector3.ZERO
var middle: Vector3 = Vector3.ZERO
var second_end: Vector3 = Vector3.ZERO
## What the ship's hull keeps clear on the line, metres.
var room: float = -INF

var _axis: int = 0
var _u: int = 1
var _v: int = 2
var _radius: float = 0.0
## Where the ship's centre may cross: the opening less the radius.
var _low: Vector3 = Vector3.ZERO
var _high: Vector3 = Vector3.ZERO
## Spheres near the line as (u, v, distance along the axis, reach).
var _balls: Array[Vector4] = []
## Boxes near the line as (u, v, half u, half v), grown by the radius.
var _debris_boxes: Array[Vector4] = []
var _lip_boxes: Array[Vector4] = []


## The gap between joined boxes `a` and `b` for a ship of `radius`, or null when
## no solid debris stands in the way of the centre line, or when one box holds
## the other's span, as there is then no front or back.
static func find(a: BoxBounds, b: BoxBounds, debris: MeltdownDebris, lips: LevelLips,
		radius: float) -> LevelRouteGap:
	var line: Array[Vector3] = LipPassage.opening_points(a, b, radius)
	if line.size() != 3:
		return null
	var gap: LevelRouteGap = LevelRouteGap.new()
	gap._radius = radius
	gap._axis = OpeningClearance.crossing_axis(EscapePath.to_mm(a.min_corner),
		EscapePath.to_mm(a.max_corner), EscapePath.to_mm(b.min_corner), EscapePath.to_mm(b.max_corner))
	gap._u = (gap._axis + 1) % 3
	gap._v = (gap._axis + 2) % 3
	gap._low = a.min_corner.max(b.min_corner) + Vector3.ONE * radius
	gap._high = a.max_corner.min(b.max_corner) - Vector3.ONE * radius
	gap.first_end = line[0]
	gap.middle = line[1]
	gap.second_end = line[2]
	gap._reach_past(debris, a, b)
	gap._collect(debris, lips)
	if gap._debris_room(gap.middle[gap._u], gap.middle[gap._v]) >= CENTRE_ROOM_M:
		return null
	gap._search()
	return gap


## Whether a ship fits along the line. `OpeningClearance` looks at the shared
## region only and to the millimetre, so it can call an opening open that this
## does not; a ship that must can mostly still squeeze through, touching.
func passable() -> bool:
	return room >= LEAST_ROOM_M


## The points to fly through, as `LipPassage.opening_points` gives them.
func points(forward: bool) -> Array[Vector3]:
	if forward:
		return [first_end, middle, second_end]
	return [second_end, middle, first_end]


## Whether a ship at `point` is lined up: between the ends and no further from
## the line than its room, or than `LINED_UP_M` where that is more.
func holds(point: Vector3) -> bool:
	var low: float = minf(first_end[_axis], second_end[_axis]) - LEAST_ROOM_M
	var high: float = maxf(first_end[_axis], second_end[_axis]) + LEAST_ROOM_M
	if point[_axis] < low or point[_axis] > high:
		return false
	return Vector2(point[_u] - middle[_u], point[_v] - middle[_v]).length() \
		<= maxf(room, LINED_UP_M)


## Whether the way from `from` to `to` is along this gap's line.
func carries(from: Vector3, to: Vector3) -> bool:
	return (to == first_end or to == middle or to == second_end) and holds(from)


## Moves the ends out past every solid entry that reaches into the opening's
## width near them, but never nearer to a wall of their box than the radius.
func _reach_past(debris: MeltdownDebris, a: BoxBounds, b: BoxBounds) -> void:
	var near: float = minf(first_end[_axis], second_end[_axis])
	var far: float = maxf(first_end[_axis], second_end[_axis])
	var low: float = near
	var high: float = far
	for index: int in debris.size():
		if not debris.is_solid(index):
			continue
		var half: Vector3 = _half(debris, index) + Vector3.ONE * (_radius + LipPassage.MARGIN_M)
		var at: Vector3 = debris.position(index)
		if at[_axis] - half[_axis] > far or at[_axis] + half[_axis] < near \
				or at[_u] - half[_u] > _high[_u] or at[_u] + half[_u] < _low[_u] \
				or at[_v] - half[_v] > _high[_v] or at[_v] + half[_v] < _low[_v]:
			continue
		low = minf(low, at[_axis] - half[_axis])
		high = maxf(high, at[_axis] + half[_axis])
	low = minf(near, maxf(low, minf(a.min_corner[_axis], b.min_corner[_axis]) + _radius))
	high = maxf(far, minf(high, maxf(a.max_corner[_axis], b.max_corner[_axis]) - _radius))
	var forward: bool = first_end[_axis] < second_end[_axis]
	first_end[_axis] = low if forward else high
	second_end[_axis] = high if forward else low


static func _half(debris: MeltdownDebris, index: int) -> Vector3:
	return debris.box_size(index) * 0.5 if debris.is_box(index) else Vector3.ONE * debris.radius(index)


## Keeps the debris and lips a ship on some line between the ends could touch.
func _collect(debris: MeltdownDebris, lips: LevelLips) -> void:
	var low: float = minf(first_end[_axis], second_end[_axis])
	var high: float = maxf(first_end[_axis], second_end[_axis])
	for index: int in debris.size():
		if not debris.is_solid(index):
			continue
		var at: Vector3 = debris.position(index)
		if debris.is_box(index):
			_add_box(_debris_boxes, at, debris.box_size(index) * 0.5, low, high)
			continue
		var along: float = maxf(0.0, maxf(low - at[_axis], at[_axis] - high))
		var reach: float = debris.radius(index) + _radius
		if along < reach:
			_balls.append(Vector4(at[_u], at[_v], along, reach))
	if lips == null:
		return
	var from: Vector3 = _low - Vector3.ONE * _radius
	var to: Vector3 = _high + Vector3.ONE * _radius
	from[_axis] = low - _radius
	to[_axis] = high + _radius
	for index: int in lips.near(from, to):
		_add_box(_lip_boxes, lips.centre(index), lips.half_size(index), low, high)


func _add_box(boxes: Array[Vector4], at: Vector3, half: Vector3, low: float, high: float) -> void:
	if at[_axis] + half[_axis] + _radius > low and at[_axis] - half[_axis] - _radius < high:
		boxes.append(Vector4(at[_u], at[_v], half[_u] + _radius, half[_v] + _radius))


## The room a ship on the line through (`u`, `v`) has from the debris, negative
## inside it. A box is grown with square corners, as `LevelRoute` grows it.
func _debris_room(u: float, v: float) -> float:
	var least: float = INF
	for ball: Vector4 in _balls:
		least = minf(least, Vector3(u - ball.x, v - ball.y, ball.z).length() - ball.w)
	return minf(least, _box_room(_debris_boxes, u, v))


static func _box_room(boxes: Array[Vector4], u: float, v: float) -> float:
	var least: float = INF
	for box: Vector4 in boxes:
		least = minf(least, maxf(absf(u - box.x) - box.z, absf(v - box.y) - box.w))
	return least


func _room_at(u: float, v: float) -> float:
	var sides: float = minf(minf(u - _low[_u], _high[_u] - u), minf(v - _low[_v], _high[_v] - v))
	return minf(sides, minf(_debris_room(u, v), _box_room(_lip_boxes, u, v)))


## Finds the line with the most room: a grid over the whole opening, then finer
## ones round every place that could still hold the best.
func _search() -> void:
	var rooms: Dictionary[Vector2, float] = {}
	var best: float = -INF
	var steps_u: int = maxi(0, floori((_high[_u] - _low[_u]) / GRID_M))
	var steps_v: int = maxi(0, floori((_high[_v] - _low[_v]) / GRID_M))
	for i: int in steps_u + 1:
		for j: int in steps_v + 1:
			var place: Vector2 = Vector2(_low[_u] + i * GRID_M, _low[_v] + j * GRID_M)
			rooms[place] = _room_at(place.x, place.y)
			best = maxf(best, rooms[place])
	var line: Vector2 = Vector2.ZERO
	for place: Vector2 in rooms:
		if rooms[place] < best - GRID_M or _beaten(rooms, place):
			continue
		var found: Vector2 = _refined(place)
		var its_room: float = _room_at(found.x, found.y)
		if its_room > room:
			room = its_room
			line = found
	for end: int in 3:
		var point: Vector3 = [first_end, middle, second_end][end]
		point[_u] = line.x
		point[_v] = line.y
		if end == 0:
			first_end = point
		elif end == 1:
			middle = point
		else:
			second_end = point


## Whether a neighbour on the first grid has more room than `place`.
static func _beaten(rooms: Dictionary[Vector2, float], place: Vector2) -> bool:
	for i: int in range(-1, 2):
		for j: int in range(-1, 2):
			if rooms.get(place + Vector2(i, j) * GRID_M, -INF) > rooms[place]:
				return true
	return false


func _refined(place: Vector2) -> Vector2:
	var best: Vector2 = place
	var its_room: float = _room_at(place.x, place.y)
	var step: float = GRID_M
	for round_index: int in REFINEMENTS:
		step *= 0.5
		var centre: Vector2 = best
		for i: int in range(-2, 3):
			for j: int in range(-2, 3):
				var at: Vector2 = centre + Vector2(i, j) * step
				var found: float = _room_at(at.x, at.y)
				if found > its_room:
					its_room = found
					best = at
	return best
