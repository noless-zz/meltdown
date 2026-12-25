class_name LipPassage
extends RefCounted

## How a route flies past the solid lips around a level's openings (#1894,
## FLT-3): a lip narrows its opening by `LevelLips.WIDTH_M` on each framed
## edge, so a ship that cuts an opening's corner at a slant strikes it. A route
## therefore crosses each opening square-on: from a point in front of it, along
## the crossing axis through its centre, to a point behind it. Where a straight
## line already misses every lip, the route takes the straight line (`pull`).
##
## Only reads the level; plain arithmetic in a fixed order, so the same inputs
## give the same points (ARC-1, ARC-2).

## Room left between the ship and the back of a lip at the points in front of
## and behind an opening, metres.
const MARGIN_M: float = 0.25
## Room a straight line keeps from every lip beyond the ship's radius, metres:
## the bot steers towards its next point rather than along the line, so its
## flight bows off a line that only just misses a lip.
const LINE_MARGIN_M: float = 0.5


## Whether a sphere of `radius` flying from `from` to `to` would touch a lip of
## `lips`, with `LINE_MARGIN_M` to spare. Each lip is grown by that much with
## square corners, a little more than the sphere sweeps past its edges, as
## `LevelRoute` grows a door.
static func meets(lips: LevelLips, from: Vector3, to: Vector3, radius: float) -> bool:
	if lips == null or lips.size() == 0:
		return false
	var reach: Vector3 = Vector3.ONE * (radius + LINE_MARGIN_M)
	for index: int in lips.near(from.min(to) - reach, from.max(to) + reach):
		if DebrisShapes.box_entry(from, to, lips.centre(index), lips.half_size(index) + reach) >= 0.0:
			return true
	return false


## The points to fly through to pass from box `a` into box `b` for a sphere of
## `radius`: in front of the opening in `a`, its centre, and behind it in `b`,
## all on the line through the centre along the crossing axis
## (`OpeningClearance.crossing_axis`). The points in front and behind sit past
## the lips' depth, but never closer to a wall of their box than `radius`. Just
## the centre when neither box lies lower than the other on that axis (one box
## holds the other's span), as there is then no front or back.
static func opening_points(a: BoxBounds, b: BoxBounds, radius: float) -> Array[Vector3]:
	var centre: Vector3 = LevelRoute.opening_centre(a, b)
	var axis: int = OpeningClearance.crossing_axis(EscapePath.to_mm(a.min_corner),
		EscapePath.to_mm(a.max_corner), EscapePath.to_mm(b.min_corner), EscapePath.to_mm(b.max_corner))
	var direction: float = 0.0
	if a.min_corner[axis] < b.min_corner[axis] and a.max_corner[axis] < b.max_corner[axis]:
		direction = 1.0
	elif b.min_corner[axis] < a.min_corner[axis] and b.max_corner[axis] < a.max_corner[axis]:
		direction = -1.0
	if direction == 0.0:
		return [centre]
	var low: float = maxf(a.min_corner[axis], b.min_corner[axis])
	var high: float = minf(a.max_corner[axis], b.max_corner[axis])
	var away: float = (high - low) * 0.5 + LevelLips.DEPTH_M + radius + MARGIN_M
	var front: Vector3 = centre
	var back: Vector3 = centre
	if direction > 0.0:
		front[axis] = maxf(centre[axis] - away, minf(centre[axis], a.min_corner[axis] + radius))
		back[axis] = minf(centre[axis] + away, maxf(centre[axis], b.max_corner[axis] - radius))
	else:
		front[axis] = minf(centre[axis] + away, maxf(centre[axis], a.max_corner[axis] - radius))
		back[axis] = maxf(centre[axis] - away, minf(centre[axis], b.min_corner[axis] + radius))
	return [front, centre, back]


## The points to fly through along the chain of joined boxes `boxes` of
## `union`, ending with `to`: each opening crossed square-on
## (`opening_points`), except that the points behind one opening and in front
## of the next are left out when `clear` lets the ship fly straight from the
## one's centre to the next's (or from the last centre to `to`). Square-on
## points in a short box would otherwise lie past the next opening and send
## the ship back and forth. `clear` takes (from, to) and returns bool. `gaps`,
## when given, takes two box indices and returns the points to cross that opening
## by instead, or an empty list to cross it through its centre (`LevelRouteGap`).
static func route_points(union: BoxUnion, boxes: Array[int], to: Vector3, radius: float,
		clear: Callable, gaps: Callable = Callable()) -> Array[Vector3]:
	var openings: Array[Array] = []
	for i: int in boxes.size() - 1:
		var gap: Array[Vector3] = []
		if gaps.is_valid():
			gap = gaps.call(boxes[i], boxes[i + 1])
		openings.append(gap if not gap.is_empty() \
			else opening_points(union.boxes[boxes[i]], union.boxes[boxes[i + 1]], radius))
	var points: Array[Vector3] = []
	for i: int in openings.size():
		var here: Array = openings[i]
		var centre: Vector3 = here[here.size() / 2]
		if here.size() == 3 and not (i > 0 and _joined(openings[i - 1], centre, clear)):
			points.append(here[0])
		points.append(centre)
		var next: Vector3 = to if i == openings.size() - 1 else openings[i + 1][openings[i + 1].size() / 2]
		if here.size() == 3 and not bool(clear.call(centre, next)):
			points.append(here[2])
	points.append(to)
	return points


## Whether the centre of the opening whose points are `previous` and the
## centre `centre` are joined by a clear straight line.
static func _joined(previous: Array, centre: Vector3, clear: Callable) -> bool:
	return bool(clear.call(previous[previous.size() / 2], centre))


## `points` from the furthest one in a row that `clear` says can be flown to
## straight from `from`: the first point always stays when no later one is
## clear, and the search stops at the first that is not, so a route never skips
## past a corner it cannot see round. `clear` takes (from, to) and returns bool.
static func pull(from: Vector3, points: Array[Vector3], clear: Callable) -> Array[Vector3]:
	var first: int = 0
	for index: int in range(1, points.size()):
		if not bool(clear.call(from, points[index])):
			break
		first = index
	return points.slice(first)
