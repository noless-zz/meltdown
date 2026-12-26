class_name OpeningGraph
extends OpeningGraphWalk

## A level's boxes and the openings between them, worked out once so
## `DebrisEscape` can ask many times which openings some debris blocks and
## whether the start can still be reached from the reactor (#493), without a
## full `KnownRoute` search each time: it runs for every generated level.
##
## The openings, the boxes holding each end and the blocking rule are
## `KnownRoute.find`'s with every box explored: every pair of boxes i < j that
## share volume, in order of i then j, blocked by `OpeningClearance.blocked`.
## A route exists exactly when a box holding the reactor and a box holding the
## start are joined through openings that are not blocked, which is when
## `KnownRoute.find` finds one. All in whole millimetres (ARC-2).
##
## Solid box debris across a box's whole cross-section splits that box (#868,
## #869). Which entries split which box is `BoxSplit`'s rule, called here and
## never repeated; as in `KnownRoute`, a split counts only when it separates two
## of the box's own points (its openings' centres, and the reactor or start when
## inside it), and two points of a box are joined only when they lie in the same
## part of it. Without splits every point is in part zero, so the graph is what
## it was before.
##
## The lips around the openings are solid (`LevelLips`, #1952) and count with
## the debris, as in `KnownRoute`: built once here from the level's walls, so
## the generator never leaves an opening or a box that debris and a lip close
## together (`OpeningClearance.debris_closes`). The set is shared per walls
## (`LevelLipsMemo`).
##
## The fields and the reachability walk are `OpeningGraphWalk`'s, the base (#2079).

var _radius_mm: int = 0
## The solid lips of the level's walls, built once; `DebrisEscape` reuses them.
var lips: LevelLips = null
## `BoxSplit.splits` answers by (box corners, entry centre and size, ship
## radius, the lips near the box), shared by every graph: each level builds a graph several times (the
## generator's trimming, the validator, the sweep's guard check) and `BoxSplit`
## is the dearest step. The answer depends on nothing else, so a remembered one
## is the same on every device. Emptied when it grows past `MEMO_LIMIT`.
static var _split_memo: Dictionary = {}
const MEMO_LIMIT: int = 4096

## Each opening's shared region, longer along its crossing axis by the ship's way
## in and out (`OpeningWay`): where debris counts.
var _way_lows: Array[Vector3i] = []
var _way_highs: Array[Vector3i] = []
## Each box's own points, which a split must separate to count.
var _own: Array[Array] = []
## Each box's `_lips_near`, filled the first time it is asked for.
var _lip_keys: Array[PackedVector3Array] = []
var _lip_keyed: Array[bool] = []


## The graph of `level` for a ship of `ship_radius`, from the reactor to the start.
func _init(level: LevelDef, ship_radius: float) -> void:
	_radius_mm = roundi(ship_radius * RobotSpawn.SCALE)
	lips = LevelLipsMemo.of(level.union)
	var boxes: Array[BoxBounds] = level.union.boxes
	for box: BoxBounds in boxes:
		_mins.append(EscapePath.to_mm(box.min_corner))
		_maxs.append(EscapePath.to_mm(box.max_corner))
		_by_box.append([])
		_lip_keys.append(PackedVector3Array())
		_lip_keyed.append(false)
	for i: int in boxes.size():
		for j: int in range(i + 1, boxes.size()):
			var low: Vector3i = _mins[i].max(_mins[j])
			var high: Vector3i = _maxs[i].min(_maxs[j])
			if low.x < high.x and low.y < high.y and low.z < high.z:
				_by_box[i].append(_firsts.size())
				_by_box[j].append(_firsts.size())
				_firsts.append(i)
				_seconds.append(j)
				_centres.append((low + high) / 2)
				_add_way(i, j, low, high)
	# The points are rounded to millimetres first, as `KnownRoute` does.
	_from_mm = EscapePath.to_mm(level.reactor.position())
	_to_mm = EscapePath.to_mm(ExitIrisPoint.of_level(level))
	var from: Vector3 = Vector3(_from_mm) / float(RobotSpawn.SCALE)
	var to: Vector3 = Vector3(_to_mm) / float(RobotSpawn.SCALE)
	for i: int in boxes.size():
		if boxes[i].holds(from, 0.0):
			_from_boxes.append(i)
		if boxes[i].holds(to, 0.0):
			_to_boxes.append(i)
		var own: Array[Vector3i] = []
		for end: Vector3i in [_from_mm, _to_mm]:
			if BoxSplit.holds(_mins[i], _maxs[i], end):
				own.append(end)
		for k: int in _by_box[i]:
			own.append(_centres[k])
		_own.append(own)


func _add_way(i: int, j: int, low: Vector3i, high: Vector3i) -> void:
	var depth: int = OpeningClearance.crossing_axis(_mins[i], _maxs[i], _mins[j], _maxs[j])
	var way: Vector2i = OpeningWay.span(_mins[i], _maxs[i], _mins[j], _maxs[j], depth, _radius_mm)
	low[depth] = way.x
	high[depth] = way.y
	_way_lows.append(low)
	_way_highs.append(high)


## How many openings the level has.
func opening_count() -> int:
	return _firsts.size()


## The openings entry `index` of `debris` could narrow, lowest first: those
## whose shared region, with the ship's way in and out, its bounding box grown by
## the ship's radius and the room it needs to spare meets. That is
## `OpeningClearance`'s reach made coarser: a sphere's disc on the opening's
## plane reaches at most its radius plus those, a box's cross-section grows by
## at most those, and each must come within that of the way along the crossing
## axis too. An entry near no opening can never block one.
func openings_near(debris: MeltdownDebris, index: int) -> Array[int]:
	var half: Vector3i = debris.sizes_mm[index] / 2 if debris.is_box(index) \
			else Vector3i.ONE * debris.radii_mm[index]
	# One millimetre more covers the rounding of an odd size's half.
	var reach: Vector3i = half + Vector3i.ONE * (_radius_mm + OpeningClearance.LEAST_ROOM_MM + 1)
	var at: Vector3i = debris.positions_mm[index]
	var found: Array[int] = []
	for k: int in _firsts.size():
		var low: Vector3i = _way_lows[k] - reach
		var high: Vector3i = _way_highs[k] + reach
		if at.x >= low.x and at.x <= high.x and at.y >= low.y and at.y <= high.y \
				and at.z >= low.z and at.z <= high.z:
			found.append(k)
	return found


## True when the solid entries of `solid`, with the lips, close opening `k`.
func blocks(k: int, solid: MeltdownDebris) -> bool:
	var i: int = _firsts[k]
	var j: int = _seconds[k]
	return OpeningClearance.debris_closes(_mins[i], _maxs[i], _mins[j], _maxs[j], solid, _radius_mm,
			lips)


## The splits entry `index` of `debris` makes once solid, as (box, entry, axis,
## place in mm), by box then axis: `BoxSplit.splits` on that entry alone, kept
## only where it separates two of the box's own points. Empty for a sphere, fire
## or an entry that splits nothing. Splits never depend on other entries, so
## the splits of any set of fallen entries are those of each one.
func splits_by(debris: MeltdownDebris, index: int) -> Array[Vector4i]:
	var found: Array[Vector4i] = []
	if not debris.is_box(index) or debris.is_fire(index):
		return found
	var one: MeltdownDebris = MeltdownDebris.new()
	one.positions_mm.append(debris.positions_mm[index])
	one.radii_mm.append(0)
	one.sizes_mm.append(debris.sizes_mm[index])
	one.after_ticks.append(1)
	one.skipped.append(false)
	one.elapsed_ticks = 1
	# Doubled so an odd size's half stays whole, as `BoxSplit` tests overlap.
	var low: Vector3i = 2 * one.positions_mm[0] - one.sizes_mm[0]
	var high: Vector3i = 2 * one.positions_mm[0] + one.sizes_mm[0]
	for box: int in _mins.size():
		# This runs for every entry of every level, so boxes the entry could not
		# split are skipped before `BoxSplit` builds anything (see `_may_split`).
		if not _may_split(low, high, 2 * _mins[box], 2 * _maxs[box]):
			continue
		for cut: Vector3i in _box_splits(box, one):
			var own: Array[Vector3i] = []
			own.assign(_own[box])
			if BoxSplit.separates(cut, own):
				found.append(Vector4i(box, index, cut.y, cut.z))
	return found


## `BoxSplit.splits` of box `box` for the one entry of `one`, remembered.
func _box_splits(box: int, one: MeltdownDebris) -> Array[Vector3i]:
	var key: Array = [_mins[box], _maxs[box], one.positions_mm[0], one.sizes_mm[0], _radius_mm,
			_lips_near(box)]
	if _split_memo.has(key):
		return _split_memo[key]
	if _split_memo.size() >= MEMO_LIMIT:
		_split_memo.clear()
	var cuts: Array[Vector3i] = BoxSplit.splits(_mins[box], _maxs[box], one, _radius_mm, lips)
	_split_memo[key] = cuts
	return cuts


## The corners of every lip `BoxSplit` could count for box `box` (those whose
## grid cubes meet the box grown by the ship's radius and its room to spare), in
## lip order: with the box and the entry they decide its answer, so two levels
## that share them share it.
func _lips_near(box: int) -> PackedVector3Array:
	if _lip_keyed[box]:
		return _lip_keys[box]
	var corners: PackedVector3Array = []
	var scale: float = float(RobotSpawn.SCALE)
	var reach: Vector3 = Vector3.ONE * (float(_radius_mm + OpeningClearance.LEAST_ROOM_MM) / scale)
	for index: int in lips.near(Vector3(_mins[box]) / scale - reach, Vector3(_maxs[box]) / scale + reach):
		corners.append_array([lips.lows[index], lips.highs[index]])
	_lip_keys[box] = corners
	_lip_keyed[box] = true
	return corners


## False when an entry spanning `low`..`high` (doubled mm) surely splits no box
## spanning `box_low`..`box_high` (doubled mm); `BoxSplit` decides the rest. That
## is `BoxSplit`'s reach made coarser, as `openings_near` coarsens
## `OpeningClearance`'s: the entry must share volume with the box, and on some
## axis come within a ship's diameter (with the room it needs to spare, and one
## millimetre more for rounding) of the box's walls on both sides across both
## other axes, since the ship's line keeps a radius from the walls and the entry.
func _may_split(low: Vector3i, high: Vector3i, box_low: Vector3i, box_high: Vector3i) -> bool:
	for axis: int in 3:
		if high[axis] <= box_low[axis] or low[axis] >= box_high[axis]:
			return false
	var gap: int = 2 * (2 * (_radius_mm + OpeningClearance.LEAST_ROOM_MM) + 1)
	for axis: int in 3:
		var spans: bool = true
		for across: int in 3:
			if across != axis and (low[across] > box_low[across] + gap \
					or high[across] < box_high[across] - gap):
				spans = false
		if spans:
			return true
	return false
