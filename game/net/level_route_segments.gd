class_name LevelRouteSegments
extends RefCounted

## The straight-segment geometry of `LevelRoute`: whether a sphere flies a
## segment held by the walls, whether it meets debris, and where an opening's
## centre is. Static and stateless, so it lives apart from the route's search and debris state and
## keeps `level_route.gd` under 260 lines (#2079, DEV-1). `LevelRoute` extends
## it, so `LevelRoute.segment_held`, `LevelRoute.opening_centre` and
## `LevelRoute.EPSILON` still work for every caller.

## Slack on the segment test, as a fraction of the segment, so that legs
## ending exactly on a shrunk wall still count as held.
const EPSILON: float = 0.000001


## True if a sphere of `radius` is held whole by the union at every point of
## the segment from `from` to `to`: the parts of the segment inside each box
## shrunk by `radius` together cover all of it.
static func segment_held(union: BoxUnion, from: Vector3, to: Vector3, radius: float) -> bool:
	var spans: Array[Vector2] = []
	for box: BoxBounds in union.boxes:
		var span: Vector2 = _span_in(box, from, to, radius)
		if span.x <= span.y:
			spans.append(span)
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var covered: float = 0.0
	for span: Vector2 in spans:
		if span.x > covered + EPSILON:
			return false
		covered = maxf(covered, span.y)
	return covered >= 1.0 - EPSILON


## Whether a sphere of `radius` flying from `from` to `to` would touch solid
## debris. Always false with null, so routes before `LevelRoute.close_blocked`
## is called, and on levels without debris, are unchanged.
## A box entry is grown by `radius` on every side with square corners, a little
## more than the sphere sweeps past its edges, so the bot never takes a straight
## line that would graze a door; at worst it flies through the openings instead.
static func meets_debris(debris: MeltdownDebris, from: Vector3, to: Vector3, radius: float) -> bool:
	if debris == null:
		return false
	for index: int in debris.size():
		if not debris.is_solid(index):
			continue
		var entry: float = DebrisShapes.box_entry(from, to, debris.position(index),
			debris.box_size(index) * 0.5 + Vector3.ONE * radius) if debris.is_box(index) \
			else Projectile.segment_entry(from, to, debris.position(index), debris.radius(index) + radius)
		if entry >= 0.0:
			return true
	return false


## Centre of the opening between two joined boxes: the middle of their overlap.
static func opening_centre(a: BoxBounds, b: BoxBounds) -> Vector3:
	var low: Vector3 = Vector3(maxf(a.min_corner.x, b.min_corner.x),
		maxf(a.min_corner.y, b.min_corner.y), maxf(a.min_corner.z, b.min_corner.z))
	var high: Vector3 = Vector3(minf(a.max_corner.x, b.max_corner.x),
		minf(a.max_corner.y, b.max_corner.y), minf(a.max_corner.z, b.max_corner.z))
	return (low + high) * 0.5


## The part of the segment inside `box` shrunk by `radius`, as segment
## parameters (start, end) in 0..1; start > end when there is none.
static func _span_in(box: BoxBounds, from: Vector3, to: Vector3, radius: float) -> Vector2:
	var start: float = 0.0
	var end: float = 1.0
	for axis: int in 3:
		var low: float = box.min_corner[axis] + radius
		var high: float = box.max_corner[axis] - radius
		var delta: float = to[axis] - from[axis]
		if absf(delta) < EPSILON:
			if from[axis] < low or from[axis] > high:
				return Vector2(1.0, 0.0)
			continue
		var t_low: float = (low - from[axis]) / delta
		var t_high: float = (high - from[axis]) / delta
		start = maxf(start, minf(t_low, t_high))
		end = minf(end, maxf(t_low, t_high))
		if start > end:
			return Vector2(1.0, 0.0)
	return Vector2(start, end)
