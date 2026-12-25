class_name LevelRoute
extends LevelRouteSegments

## A route through a hand-built level's boxes for a sphere of given radius, so
## the bot pilot can reach a target round a corner instead of flying into rock
## (CMB-3, GEN-5, #289).
##
## The route is the shortest chain of joined boxes (`LevelDef.neighbours`)
## from the boxes holding the start to the boxes holding the target, passing
## through the centre of each opening. Both ends of each leg lie in one box
## with room for the sphere, and a box is convex, so every leg is clear.
## The centre of an opening is at least half of `LevelDef.MIN_OVERLAP_M` from
## the walls of both boxes, so this holds for radii up to that.
##
## Only reads the level; no randomness, and boxes are visited in index order,
## so the same inputs give the same route (ARC-1, ARC-2).
##
## During the meltdown `close_blocked` shuts the openings that solid debris
## blocks (RUN-4, #443), by `OpeningClearance.blocked`, the test `KnownRoute`
## uses, and a straight segment then also has to pass the solid debris. A solid
## box entry across a box's whole cross-section splits that box (`BoxSplit`, the
## helper `KnownRoute` uses, #870): the chain then moves between parts of boxes,
## and from one opening of a split box to the next only within the same part.
##
## Once `weigh_fire` is called (the bot's escape, #498), a route through fire
## that burns before the ship gets there gives way to a fire-free one that is
## not much longer (`FireDetour`). Until then fire changes nothing.
##
## The lips around the openings are solid (`LevelLips`, #1894): a straight
## segment must miss them too, and an opening is crossed square-on through the
## points `LipPassage.opening_points` gives, skipping ahead while a straight
## line is clear (`LipPassage.pull`).
##
## Debris in the middle of an open opening is passed beside it (`LevelRouteGap`,
## #3008), and where the ship does not fit only when no other way is left.
##
## The straight-segment tests are `LevelRouteSegments`'s, the base (#2079).

var _union: BoxUnion = null
## The solid lips of `_union`, built from it as the simulation builds them.
var _lips: LevelLips = null
## `_neighbours[i]` lists the boxes joined to box i, lowest first.
var _neighbours: Array = []
## Openings shut by debris, as `_pair_key(i, j)` for joined boxes i < j.
var _closed: Dictionary[int, bool] = {}
## The ways past debris in the middle of openings that are still open.
var _gaps: LevelRouteGaps = LevelRouteGaps.new()
## The debris last passed to `close_blocked`; null until then.
var _debris: MeltdownDebris = null
## `_cuts[i]` lists the splits (`BoxSplit`) solid debris makes in box i.
var _cuts: Array[Array] = []
## Ship radius last passed to `close_blocked`, metres.
var _debris_radius: float = 0.0
## The debris whose fire the route weighs; null until `weigh_fire`.
var _fire: MeltdownDebris = null
## Speed the ship is assumed to fly at when judging whether a fire will burn
## by the time it gets there, metres per second.
var _fire_speed: float = 0.0
## A fire-free route is taken when at most this many times as long.
var _detour_factor: float = 1.0


func _init(level: LevelDef) -> void:
	_union = level.union
	_lips = LevelLips.build(_union)
	for index: int in _union.boxes.size():
		_neighbours.append(level.neighbours(index))
		_cuts.append([] as Array[Vector3i])


## Shuts every opening between joined boxes that the solid entries of `debris`
## block for a ship of `ship_radius`, and opens again any they no longer block.
## Held entries are never solid, so they block nothing. Call it again when more
## entries turn solid; the route reads `debris` live for straight segments.
func close_blocked(debris: MeltdownDebris, ship_radius: float) -> void:
	_closed.clear()
	_gaps.clear()
	_debris = debris
	_debris_radius = ship_radius
	for i: int in _union.boxes.size():
		_cuts[i] = [] as Array[Vector3i]
	if debris == null:
		return
	var radius_mm: int = roundi(ship_radius * RobotSpawn.SCALE)
	for i: int in _union.boxes.size():
		var a: BoxBounds = _union.boxes[i]
		_cuts[i] = BoxSplit.splits(EscapePath.to_mm(a.min_corner), EscapePath.to_mm(a.max_corner),
			debris, radius_mm, _lips)
		for j: int in _neighbours[i]:
			if j <= i:
				continue
			var b: BoxBounds = _union.boxes[j]
			if OpeningClearance.blocked(EscapePath.to_mm(a.min_corner), EscapePath.to_mm(a.max_corner),
					EscapePath.to_mm(b.min_corner), EscapePath.to_mm(b.max_corner), debris, radius_mm,
					_lips):
				_closed[_pair_key(i, j)] = true
				continue
			_gaps.add(i, j, LevelRouteGap.find(a, b, debris, _lips, ship_radius))


## Whether `close_blocked` shut the opening between boxes `a` and `b`.
func is_closed(a: int, b: int) -> bool:
	return _closed.has(_pair_key(mini(a, b), maxi(a, b)))


## The way past debris in the opening between `a` and `b`; null through its centre.
func gap_between(a: int, b: int) -> LevelRouteGap:
	return _gaps.between(a, b)


## From now on, routes through fire entries of `debris` that burn, or will
## by the time a ship flying at `speed` gets there, give way to a fire-free
## route at most `detour_factor` times as long. Pass null to stop.
func weigh_fire(debris: MeltdownDebris, speed: float, detour_factor: float) -> void:
	_fire = debris
	_fire_speed = speed
	_detour_factor = detour_factor


## The points to fly through from `from` to `to`, ending with `to`. Just
## `[to]` when the straight segment is held, or when no chain joins the two
## ends (the caller then flies straight, as without a level). With fire
## weighed, a fire-free route not much longer may replace it, unless it crosses
## a split box, which `FireDetour` does not know about; gaps it is told are closed.
func waypoints(from: Vector3, to: Vector3, radius: float) -> Array[Vector3]:
	var points: Array[Vector3] = _plain_waypoints(from, to, radius)
	if _fire == null:
		return points
	var detour: Array[Vector3] = FireDetour.reroute(_union, _neighbours, _has_debris, _fire, from, to,
		_holding(from, radius), _holding(to, radius), points, _fire_speed, _detour_factor)
	return points if detour.is_empty() or _crosses_split(from, detour) else detour


## `waypoints` without regard to fire.
func _plain_waypoints(from: Vector3, to: Vector3, radius: float) -> Array[Vector3]:
	if _clear(from, to, radius):
		return [to]
	var clear: Callable = func(a: Vector3, b: Vector3) -> bool: return _clear(a, b, radius)
	var boxes: Array[int] = chain(from, to, radius)
	var points: Array[Vector3] = LipPassage.route_points(_union, boxes, to, radius, clear, _gaps.points)
	if _gaps.is_empty():
		return LipPassage.pull(from, points, clear)
	points = _gaps.way_out(from, boxes, points[0], clear) + points
	clear = func(a: Vector3, b: Vector3) -> bool: return _gaps.carry(a, b) or _clear(a, b, radius)
	return LipPassage.pull(from, points, clear)


## Whether solid debris closes the opening between `a` and `b` or fills its middle.
func _has_debris(a: int, b: int) -> bool:
	return is_closed(a, b) or _gaps.between(a, b) != null


## Whether a sphere of `radius` flies straight from `from` to `to` held by the
## walls and clear of solid debris and the lips.
func _clear(from: Vector3, to: Vector3, radius: float) -> bool:
	return segment_held(_union, from, to, radius) and not meets_debris(_debris, from, to, radius) \
		and not LipPassage.meets(_lips, from, to, radius)


## The first point of `waypoints`: where to fly next.
func next_waypoint(from: Vector3, to: Vector3, radius: float) -> Vector3:
	return waypoints(from, to, radius)[0]


## Box indices of the shortest chain of joined boxes from a box holding `from`
## to a box holding `to`, both ends included; empty if there is none. A
## breadth-first search from every start box at once, in index order, so the
## chain starts at the start box nearest the target in hops and ties go to
## lower indices. The search runs over parts of boxes (`BoxSplit.part`): an
## opening leads on from a box only from the part its centre lies in, so a
## chain never passes a split. With no splits every part is zero and each box
## is one node, as before splits were known. Openings where debris leaves
## the ship too little room are used only when there is no chain without them.
func chain(from: Vector3, to: Vector3, radius: float) -> Array[int]:
	var boxes: Array[int] = _chain(from, to, radius, false)
	if boxes.is_empty() and not _gaps.is_empty():
		boxes = _chain(from, to, radius, true)
	return boxes


func _chain(from: Vector3, to: Vector3, radius: float, last_resort: bool) -> Array[int]:
	var goals: Array[Vector4i] = _nodes(_holding(to, radius), EscapePath.to_mm(to))
	var previous: Dictionary[Vector4i, Vector4i] = {}
	var queue: Array[Vector4i] = []
	for node: Vector4i in _nodes(_holding(from, radius), EscapePath.to_mm(from)):
		previous[node] = Vector4i(-1, 0, 0, 0)
		queue.append(node)
	var found: Vector4i = Vector4i(-1, 0, 0, 0)
	while not queue.is_empty():
		var node: Vector4i = queue.pop_front()
		if goals.has(node):
			found = node
			break
		for other: int in _neighbours[node.x]:
			if is_closed(node.x, other):
				continue
			if not last_resort and _gaps.is_impassable(node.x, other):
				continue
			var centre: Vector3i = EscapePath.to_mm(opening_centre(_union.boxes[node.x],
				_union.boxes[other]))
			if _node(node.x, centre) != node:
				continue
			var next: Vector4i = _node(other, centre)
			if not previous.has(next):
				previous[next] = node
				queue.append(next)
	var boxes: Array[int] = []
	while found.x >= 0:
		boxes.push_front(found.x)
		found = previous[found]
	return boxes


## The node of box `box` holding `point_mm`: (box, part along x, y, z).
func _node(box: int, point_mm: Vector3i) -> Vector4i:
	var cuts: Array[Vector3i] = []
	cuts.assign(_cuts[box])
	var part: Vector3i = BoxSplit.part(cuts, point_mm)
	return Vector4i(box, part.x, part.y, part.z)


func _nodes(boxes: Array[int], point_mm: Vector3i) -> Array[Vector4i]:
	var nodes: Array[Vector4i] = []
	for box: int in boxes:
		nodes.append(_node(box, point_mm))
	return nodes


## Whether some leg of `points`, flown from `from`, has its two ends in
## different parts of a split box that holds both.
func _crosses_split(from: Vector3, points: Array[Vector3]) -> bool:
	var point: Vector3 = from
	for next: Vector3 in points:
		for box: int in _union.boxes.size():
			if _cuts[box].is_empty() or not _union.boxes[box].holds(point, 0.0) \
					or not _union.boxes[box].holds(next, 0.0):
				continue
			if _node(box, EscapePath.to_mm(point)) != _node(box, EscapePath.to_mm(next)):
				return true
		point = next
	return false


func _pair_key(low: int, high: int) -> int:
	return low * _union.boxes.size() + high


## Boxes holding a sphere of `radius` at `point`, lowest first; when none
## does (a point pressed against a wall), the one `BoxUnion.box_for` picks.
func _holding(point: Vector3, radius: float) -> Array[int]:
	var found: Array[int] = []
	for index: int in _union.boxes.size():
		if _union.boxes[index].holds(point, radius):
			found.append(index)
	if found.is_empty():
		var nearest: BoxBounds = _union.box_for(point, radius)
		if nearest != null:
			found.append(_union.boxes.find(nearest))
	return found
