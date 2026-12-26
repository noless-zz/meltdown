class_name OpeningClearance
extends OpeningClearancePoints

## Whether solid meltdown debris blocks the opening between two boxes (MAP-2,
## RUN-4): an opening is blocked when the debris leaves less than a ship's
## diameter clear across it.
##
## The opening is the region the two boxes share. A ship crosses it along the
## crossing axis, chosen as `LevelValidator.opening_widths` chooses it (gen may
## not be used from core, so the rule is repeated here): an axis on which one box
## lies lower than the other at both ends, the one with the thinnest shared depth,
## else the thinnest shared axis; the lowest axis wins a tie. A ship flying
## straight across sweeps a cylinder of its radius through the whole depth, so it
## gets through when some line across the opening, its own radius in from the
## sides, passes every solid sphere by at least the ship's radius at the sphere's
## nearest point of that depth.
##
## For debris that depth is the ship's whole way in and out (`OpeningWay`), not
## only the shared region: a rock just in front of it or just behind it stands in
## the way too (#3099). The ship is also asked for `LEAST_ROOM_MM` to spare, since
## it cannot hold a line exactly: an opening called open is one the bot's
## `LevelRouteGap` finds a line through.
##
## In the plane across the opening that makes each sphere a disc the ship's line
## must stay out of, and the question is whether the opening's rectangle, shrunk by
## the ship's radius, is covered by those discs. If any of it is left, a point that
## is left lies on a corner of the rectangle, where a disc's edge meets a side, or
## where two discs' edges meet; only those few points are tested. Everything is in
## millimetres from whole-millimetre inputs, with basic arithmetic and square
## roots only, so the answer is the same on every device (ARC-1, ARC-2).
##
## A box entry (blast door, cave-in) is handled the same way (#458): the points
## the ship's line must stay out of are the box's cross-section grown by the
## ship's radius, shrunk for the box's distance along the crossing axis as a
## sphere's reach is, which is a rectangle with rounded corners. That is kept as
## two rectangles (one grown across u, one across v) and four corner discs. A
## point that is left then also lies where a rectangle's edge meets a side, a
## disc's edge or another rectangle's edge; the sides and the rectangles' edges
## are all lines of fixed u or fixed v, so every crossing of one such line with
## another, or with a disc's edge, is tested. With spheres only that is exactly
## the points tested before, so every sphere answer stands.
##
## The lips around the openings (`LevelLips`, #1859) are solid boxes too: given
## them, the question is whether debris and lips together leave the ship a line
## through, and with no debris whether the lips alone do.
##
## An opening already narrower than a ship without any debris is not called
## blocked: debris did not close it, and `EscapePath.length_mm` still counts it.


## True when the solid entries of `debris` (null for none), with `lips` when
## given, block the opening where boxes `low` and `high` (corners in mm, shared
## region `low`..`high`) meet, for a ship of `ship_radius_mm`. `first_min`..`first_max` and `second_min`..`second_max` are
## the two boxes' corners, which decide the crossing axis. With `debris_needed`,
## false at once when no solid entry of `debris` comes near enough to narrow the
## opening, before the lips are counted (see `debris_closes`).
static func blocked(first_min: Vector3i, first_max: Vector3i, second_min: Vector3i,
		second_max: Vector3i, debris: MeltdownDebris, ship_radius_mm: int, lips: LevelLips = null,
		debris_needed: bool = false) -> bool:
	var has_lips: bool = lips != null and lips.size() > 0
	if debris == null and not has_lips:
		return false
	var low: Vector3i = first_min.max(second_min)
	var high: Vector3i = first_max.min(second_max)
	var depth: int = crossing_axis(first_min, first_max, second_min, second_max)
	var u: int = (depth + 1) % 3
	var v: int = (depth + 2) % 3
	# The lips alone are judged on the shared region and an exact fit, as walls are.
	var way: Vector2i = Vector2i(low[depth], high[depth])
	if debris != null:
		way = OpeningWay.span(first_min, first_max, second_min, second_max, depth, ship_radius_mm)
		ship_radius_mm += OpeningWay.spare_mm(high[u] - low[u], high[v] - low[v], ship_radius_mm)
	var r: float = float(ship_radius_mm)
	# Rectangle the ship's centre line may cross at: low u, low v, high u, high v.
	var rect: PackedFloat64Array = [low[u] + r, low[v] + r, high[u] - r, high[v] - r]
	if rect[0] > rect[2] or rect[1] > rect[3]:
		return false
	# Discs as flat triples: centre u, centre v, squared reach. Rectangles the
	# line may not pass strictly inside as flat quadruples: low u, low v, high u,
	# high v.
	var discs: PackedFloat64Array = []
	var boxes: PackedFloat64Array = []
	var touching: bool = false
	var shapes: int = 0
	var count: int = 0 if debris == null else debris.size()
	for index: int in count:
		if not debris.is_solid(index):
			continue
		var at: Vector3i = debris.positions_mm[index]
		if debris.is_box(index):
			var extent: Vector3i = debris.sizes_mm[index]
			# Box faces in mm; a half millimetre is exact in a 64-bit float.
			var face_low: PackedFloat64Array = []
			var face_high: PackedFloat64Array = []
			for axis: int in 3:
				face_low.append(float(at[axis]) - float(extent[axis]) * 0.5)
				face_high.append(float(at[axis]) + float(extent[axis]) * 0.5)
			add_box(face_low, face_high, way, depth, r, discs, boxes)
			touching = touching or boxes.size() > shapes and meets_rect(face_low[u] - r, face_low[v] - r,
					face_high[u] + r, face_high[v] + r, rect)
			shapes = boxes.size()
			continue
		var gap: float = float(maxi(0, maxi(way.x - at[depth], at[depth] - way.y)))
		var reach: float = float(debris.radii_mm[index]) + r
		if gap >= reach:
			continue
		discs.append_array([float(at[u]), float(at[v]), reach * reach - gap * gap])
		touching = touching or meets_rect(at[u] - reach, at[v] - reach, at[u] + reach, at[v] + reach, rect)
	# Debris that reaches nowhere near the rectangle cannot narrow it: with
	# `debris_needed` the lips are then not counted at all.
	if debris_needed and not touching:
		return false
	# The lips go after the debris: which points are tested, and so the answer,
	# does not depend on the order of the shapes.
	if has_lips:
		LipClearance.left(lips, low, high, depth, r, ship_radius_mm, rect, discs, boxes)
		# Lips spanning the whole rectangle may have closed it outright.
		if rect[0] > rect[2] + 2.0 * EDGE_SLACK_MM or rect[1] > rect[3] + 2.0 * EDGE_SLACK_MM:
			return true
		var kept: Array[PackedFloat64Array] = LipClearance.pruned(rect, discs, boxes)
		discs = kept[0]
		boxes = kept[1]
	if discs.is_empty() and boxes.is_empty():
		return false
	var points: PackedFloat64Array = _candidates(rect, discs, boxes)
	for index: int in range(0, points.size(), 2):
		if _free(points[index], points[index + 1], rect, discs, boxes):
			return false
	return true


## True when the solid entries of `debris` close the opening, the `lips` counted
## with them (#1952): debris and lips together leave the ship no line through,
## and the lips alone do. An opening the lips alone close was not closed by
## debris, as an opening narrower than a ship is not (see the class comment);
## the level validator never lets such an opening through ("passage"). Without
## lips this is `blocked`. The lips are counted only when some solid entry
## comes near the opening, and the second test runs only when the first closes
## it, which is rare, so the route searches cost about what they did.
static func debris_closes(first_min: Vector3i, first_max: Vector3i, second_min: Vector3i,
		second_max: Vector3i, debris: MeltdownDebris, ship_radius_mm: int, lips: LevelLips) -> bool:
	if debris == null:
		return false
	if not blocked(first_min, first_max, second_min, second_max, debris, ship_radius_mm, lips, true):
		return false
	if lips == null or lips.size() == 0:
		return true
	var key: Array = ["alone", first_min, first_max, second_min, second_max, ship_radius_mm]
	if not lips.clearance_memo.has(key):
		LevelLips.remember(lips.clearance_memo, key,
				blocked(first_min, first_max, second_min, second_max, null, ship_radius_mm, lips))
	return not lips.clearance_memo[key]


## Adds what a solid box with faces `face_low`..`face_high` (mm, per axis)
## keeps the ship's line out of, for a line that runs over `way` (lowest, highest)
## along `depth`: its cross-section grown by the reach left after its distance along
## `depth`, as two rectangles and four corner discs. Nothing when it is a
## ship's radius or more away along `depth`.
static func add_box(face_low: PackedFloat64Array, face_high: PackedFloat64Array, way: Vector2i,
		depth: int, r: float, discs: PackedFloat64Array, boxes: PackedFloat64Array) -> void:
	var u: int = (depth + 1) % 3
	var v: int = (depth + 2) % 3
	var near: float = face_low[depth]
	var far: float = face_high[depth]
	var gap: float = maxf(0.0, maxf(float(way.x) - far, near - float(way.y)))
	if gap >= r:
		return
	var reach_squared: float = r * r - gap * gap
	var reach: float = sqrt(reach_squared)
	var u0: float = face_low[u]
	var u1: float = face_high[u]
	var v0: float = face_low[v]
	var v1: float = face_high[v]
	boxes.append_array([u0 - reach, v0, u1 + reach, v1, u0, v0 - reach, u1, v1 + reach])
	for corner_u: float in [u0, u1]:
		for corner_v: float in [v0, v1]:
			discs.append_array([corner_u, corner_v, reach_squared])


## True when the bounds `u0`..`u1`, `v0`..`v1` of a shape meet the rectangle
## `rect` (low u, low v, high u, high v), with a millimetre of slack.
static func meets_rect(u0: float, v0: float, u1: float, v1: float, rect: PackedFloat64Array) -> bool:
	return u1 >= rect[0] - 1.0 and u0 <= rect[2] + 1.0 and v1 >= rect[1] - 1.0 and v0 <= rect[3] + 1.0


## The axis a ship crosses the shared region of two boxes along (see the class
## comment).
static func crossing_axis(first_min: Vector3i, first_max: Vector3i, second_min: Vector3i,
		second_max: Vector3i) -> int:
	var low: Vector3i = first_min.max(second_min)
	var high: Vector3i = first_max.min(second_max)
	var crossing: Array[int] = []
	for axis: int in 3:
		var first_lower: bool = first_min[axis] < second_min[axis] and first_max[axis] < second_max[axis]
		var second_lower: bool = second_min[axis] < first_min[axis] and second_max[axis] < first_max[axis]
		if first_lower or second_lower:
			crossing.append(axis)
	if crossing.is_empty():
		crossing = [0, 1, 2]
	var depth: int = crossing[0]
	for axis: int in crossing:
		if high[axis] - low[axis] < high[depth] - low[depth]:
			depth = axis
	return depth
