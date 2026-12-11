class_name LevelValidatorOpenings
extends RefCounted

## The static helpers of `LevelValidator`, which extends this class: how two
## boxes share volume and how wide their opening is, whether the lips close it
## (#1859), and which boxes a walk over the links reaches. A file of its own
## so `level_validator.gd` stays under 260 lines as checks are added (#2128);
## every helper is still reached as `LevelValidator.<name>`.


static func _done(on_check: Callable, check: String) -> void:
	if on_check.is_valid():
		on_check.call(check)


## True when the solid lips around the openings (#1859) leave a ship of
## `ship_radius` no straight line across the opening of boxes `a` and `b`.
static func lips_close(a: BoxBounds, b: BoxBounds, lips: LevelLips, ship_radius: float) -> bool:
	return OpeningClearance.blocked(_mm(a.min_corner), _mm(a.max_corner), _mm(b.min_corner),
			_mm(b.max_corner), null, roundi(ship_radius * RobotSpawn.SCALE), lips)


static func _mm(point: Vector3) -> Vector3i:
	return Vector3i((point * float(RobotSpawn.SCALE)).round())


## Size of the region two boxes share on each axis; zero or less on an axis
## where they do not overlap.
static func shared_size(a: BoxBounds, b: BoxBounds) -> Vector3:
	var size: Vector3 = Vector3.ZERO
	for axis: int in 3:
		size[axis] = minf(a.max_corner[axis], b.max_corner[axis]) - maxf(a.min_corner[axis], b.min_corner[axis])
	return size


## The opening's two widths, narrower first: the shared region's sides other
## than the one along the crossing axis (see the class comment).
static func opening_widths(a: BoxBounds, b: BoxBounds, shared: Vector3) -> Vector2:
	var crossing: Array[int] = []
	for axis: int in 3:
		var a_lower: bool = a.min_corner[axis] < b.min_corner[axis] and a.max_corner[axis] < b.max_corner[axis]
		var b_lower: bool = b.min_corner[axis] < a.min_corner[axis] and b.max_corner[axis] < a.max_corner[axis]
		if a_lower or b_lower:
			crossing.append(axis)
	if crossing.is_empty():
		crossing = [0, 1, 2]
	var depth: int = crossing[0]
	for axis: int in crossing:
		if shared[axis] < shared[depth]:
			depth = axis
	var first: float = shared[(depth + 1) % 3]
	var second: float = shared[(depth + 2) % 3]
	return Vector2(minf(first, second), maxf(first, second))


## Boxes not reachable from `from` through `links`, lowest index first.
static func _unreached(from: int, links: Array[Array]) -> Array[int]:
	var reached: Array[bool] = []
	reached.resize(links.size())
	reached.fill(false)
	reached[from] = true
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var index: int = queue.pop_front()
		for other: int in links[index]:
			if not reached[other]:
				reached[other] = true
				queue.append(other)
	var missing: Array[int] = []
	for index: int in reached.size():
		if not reached[index]:
			missing.append(index)
	return missing
