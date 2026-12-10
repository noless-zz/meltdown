class_name LevelLips
extends RefCounted

## The lips around a level's openings, solid (#1859, FLT-3, GFX-2): each band
## of `LipPlan` is an axis-aligned box that ships bounce off as off a wall and
## shots stop on, so the lip a pilot sees is the lip that is hit. The view
## draws the same bands from the same plan and the same sizes (`DEPTH_M`,
## `WIDTH_M`), so drawn and solid lips cannot drift apart (owner's decision on
## #1849: "make lip solid ... keep the lip on doors").
##
## Built once from the walls when a run fixes them (`SimRules.set_walls`, #1894),
## so a replay rebuilds the same boxes from its walls alone (ARC-2); the level
## validator and `OpeningClearance` count the same boxes. The boxes are
## kept in a coarse grid of `CELL_M` cubes, so a ship or a shot tests only the
## few lips near it; candidates are tested in box order, so the result never
## depends on the grid (ARC-1).

## How deep a lip reaches behind its opening: the wall's thickness, in metres.
const DEPTH_M: float = 0.6
## How far a lip reaches into its opening, in metres; at most `DEPTH_M`, so a
## lip never pokes further into the space than the wall it stands for.
const WIDTH_M: float = 0.3
## Side of a grid cube, in metres: larger than a lip and than a shot's step in
## one tick, so most tests look at one or two cubes.
const CELL_M: float = 8.0

## Per lip box: its low and high corners, in metres.
var lows: Array[Vector3] = []
var highs: Array[Vector3] = []
## Grid cube to the indices of the boxes that reach into it, ascending.
var _grid: Dictionary[Vector3i, PackedInt32Array] = {}
## `BoxSplit`'s answers for these lips, by (box corners, entry centre and size,
## ship radius in mm): the route searches ask the same of every box each time
## (#1952), and with the walls fixed the answer depends on nothing else. A cache
## only, never part of any state or hash; emptied past `SPLIT_MEMO_LIMIT`.
var split_memo: Dictionary = {}
const SPLIT_MEMO_LIMIT: int = 4096
## `OpeningClearance`'s work on these lips, the same kind of cache: what the
## lips leave of an opening and whether they alone close it, by the opening's
## corners and the ship radius in mm. Emptied past `SPLIT_MEMO_LIMIT`.
var clearance_memo: Dictionary = {}


## `memo[key] = value`, emptying `memo` first when it is full.
static func remember(memo: Dictionary, key: Variant, value: Variant) -> void:
	if memo.size() >= SPLIT_MEMO_LIMIT:
		memo.clear()
	memo[key] = value


## The solid lips of `union` for lips `depth` deep and `width` wide; none for a
## null union or a single box.
static func build(union: BoxUnion, depth: float = DEPTH_M, width: float = WIDTH_M) -> LevelLips:
	var lips: LevelLips = LevelLips.new()
	if union == null or union.boxes.size() < 2:
		return lips
	var near: Array[PackedInt32Array] = LipCells.neighbours(union)
	for index: int in union.boxes.size():
		var box: BoxBounds = union.boxes[index]
		for axis: int in 3:
			lips._add_face(union, near, index, axis, box.min_corner[axis], 1.0, depth, width)
			lips._add_face(union, near, index, axis, box.max_corner[axis], -1.0, depth, width)
	return lips


func size() -> int:
	return lows.size()


func centre(index: int) -> Vector3:
	return (lows[index] + highs[index]) * 0.5


func half_size(index: int) -> Vector3:
	return (highs[index] - lows[index]) * 0.5


## Where the segment `from`..`to` first enters a lip, as a fraction 0..1, or
## -1.0 if it enters none. A start inside a lip is an entry at 0, as for debris.
func segment_entry(from: Vector3, to: Vector3) -> float:
	var best: float = -1.0
	for index: int in near(from.min(to), from.max(to)):
		var t: float = DebrisShapes.box_entry(from, to, centre(index), half_size(index))
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best


## Pushes `ship` out of every lip it overlaps, in box order, exactly as solid
## debris does (`MeltdownDebris.contain_impact`): the overshoot is mirrored
## back out, the velocity into the lip is reflected and scaled by the ship's
## restitution, and the wall damage applies once. Returns the velocity carried
## into the lips, or Vector3.ZERO when nothing was hit.
func contain_impact(ship: ShipState) -> Vector3:
	var impact: Vector3 = Vector3.ZERO
	var reach: Vector3 = Vector3.ONE * ship.radius
	var candidates: PackedInt32Array = near(ship.position - reach, ship.position + reach)
	if candidates.is_empty():
		return impact
	var bounce: float = ship.bounce_factor()
	for index: int in candidates:
		impact += DebrisShapes.push_out_of_box(ship, centre(index), half_size(index), bounce)
	var impact_speed: float = impact.length()
	if impact_speed > 0.0:
		ship.take_wall_hit(impact_speed)
	return impact


## Indices of the lips whose grid cubes meet the box `low`..`high`, ascending
## and each once. A superset of the lips that box touches.
func near(low: Vector3, high: Vector3) -> PackedInt32Array:
	var found: PackedInt32Array = []
	if lows.is_empty():
		return found
	var first: Vector3i = _cube(low)
	var last: Vector3i = _cube(high)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			for z: int in range(first.z, last.z + 1):
				var key: Vector3i = Vector3i(x, y, z)
				if _grid.has(key):
					found.append_array(_grid[key])
	found.sort()
	var unique: PackedInt32Array = []
	for index: int in found:
		if unique.is_empty() or unique[unique.size() - 1] != index:
			unique.append(index)
	return unique


func _add_face(union: BoxUnion, near: Array[PackedInt32Array], index: int, axis: int, plane: float,
		facing: float, depth: float, width: float) -> void:
	var plan: Dictionary = LipPlan.face_plan(union, index, axis, plane, facing, depth, width, near)
	if plan.is_empty():
		return
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var back: float = plane - facing * float(plan["reach"])
	for band: Rect2 in plan["bands"]:
		var low: Vector3 = Vector3.ZERO
		var high: Vector3 = Vector3.ZERO
		low[axis] = minf(plane, back)
		high[axis] = maxf(plane, back)
		low[u] = band.position.x
		high[u] = band.end.x
		low[v] = band.position.y
		high[v] = band.end.y
		_add_box(low, high)


func _add_box(low: Vector3, high: Vector3) -> void:
	var index: int = lows.size()
	lows.append(low)
	highs.append(high)
	var first: Vector3i = _cube(low)
	var last: Vector3i = _cube(high)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			for z: int in range(first.z, last.z + 1):
				var key: Vector3i = Vector3i(x, y, z)
				# Read, append and store back: a packed array held in a
				# Dictionary is copied on write.
				var held: PackedInt32Array = _grid.get(key, PackedInt32Array())
				held.append(index)
				_grid[key] = held


static func _cube(point: Vector3) -> Vector3i:
	return Vector3i(floori(point.x / CELL_M), floori(point.y / CELL_M), floori(point.z / CELL_M))
