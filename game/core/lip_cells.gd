class_name LipCells
extends RefCounted

## One face of a box-union level cut into a grid of wall and hole cells (GEN-5,
## #1859). The walls the view draws and the solid lips the simulation keeps
## (`LevelLips`) both start from this grid, so the drawn lip and the solid lip
## are cut from the same cells (GFX-2, MP-2). Pure arithmetic on the boxes, the
## same on every device (ARC-1, ARC-2). `LevelFaces` in the view reads it too.

## Lengths below this are treated as zero, so a box that only just reaches a
## face does not leave a sliver of wall.
const EPSILON_M: float = 1e-4
## How close two boxes must come to be `neighbours`: twice `EPSILON_M`, so
## rounding never drops a box that comes within `EPSILON_M` of another.
const NEAR_M: float = 2.0 * EPSILON_M


## One face of box `index` (the face at `plane` on `axis`) cut into a grid
## over every hole edge, so each cell is wholly wall or wholly hole:
##   "us", "vs":  sorted cut positions on the face's axes (axis + 1) % 3 and
##                (axis + 2) % 3,
##   "wall":      one row per v cell, one bool per u cell, true where wall,
##   "holes":     the parts of the face inside other boxes, as Rect2 in (u, v).
static func face_cells(union: BoxUnion, index: int, axis: int, plane: float) -> Dictionary:
	var found: Dictionary = face_holes(union, index, axis, plane)
	var holes: Array[Rect2] = found["holes"]
	var low: Vector2 = found["low"]
	var high: Vector2 = found["high"]
	var us: Array[float] = cuts(low.x, high.x, holes, 0)
	var vs: Array[float] = cuts(low.y, high.y, holes, 1)
	return {"us": us, "vs": vs, "wall": wall_grid(us, vs, holes), "holes": holes}


## The holes in one face of box `index` (the face at `plane` on `axis`), the
## first step of `face_cells`, so a face with none costs no grid:
##   "holes":    as in `face_cells`,
##   "low", "high": the face's corners in (u, v),
##   "crossing": every other box near the face that reaches through its
##               plane, in box order; only these can lie behind an opening
##               (`LipPlan.room_behind`).
## `near`, when given, is `neighbours(union)`: only a box's neighbours can open
## or lie behind one of its faces, so only those are looked at.
static func face_holes(union: BoxUnion, index: int, axis: int, plane: float,
		near: Array[PackedInt32Array] = []) -> Dictionary:
	var box: BoxBounds = union.boxes[index]
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var face_low: Vector2 = Vector2(box.min_corner[u], box.min_corner[v])
	var face_high: Vector2 = Vector2(box.max_corner[u], box.max_corner[v])
	var holes: Array[Rect2] = []
	var crossing: PackedInt32Array = []
	var below: float = plane - EPSILON_M
	var above: float = plane + EPSILON_M
	var boxes: Array[BoxBounds] = union.boxes
	var others: PackedInt32Array = near[index] if not near.is_empty() else PackedInt32Array(range(boxes.size()))
	for other_index: int in others:
		if other_index == index:
			continue
		var other: BoxBounds = boxes[other_index]
		var other_low: Vector3 = other.min_corner
		var other_high: Vector3 = other.max_corner
		# Strictly inside on the face's own axis: a box whose wall lies in the
		# same plane does not open this one.
		if not (other_low[axis] < below and above < other_high[axis]):
			continue
		crossing.append(other_index)
		var low: Vector2 = Vector2(maxf(face_low.x, other_low[u]), maxf(face_low.y, other_low[v]))
		var high: Vector2 = Vector2(minf(face_high.x, other_high[u]), minf(face_high.y, other_high[v]))
		if high.x - low.x > EPSILON_M and high.y - low.y > EPSILON_M:
			holes.append(Rect2(low, high - low))
	return {"holes": holes, "low": face_low, "high": face_high, "crossing": crossing}


## For each box of `union`, the other boxes that meet it or lie within
## `NEAR_M` of it on every axis, in box order. A box that makes a hole in a
## face reaches through it, and one behind an opening covers a cell of the
## face to within `EPSILON_M` (`LipPlan.room_behind`), so both are neighbours
## of the face's box: a face looked at through its neighbours alone has the
## same holes and the same room behind (#2041).
static func neighbours(union: BoxUnion) -> Array[PackedInt32Array]:
	var boxes: Array[BoxBounds] = union.boxes
	var found: Array[PackedInt32Array] = []
	for index: int in boxes.size():
		var low: Vector3 = boxes[index].min_corner - Vector3.ONE * NEAR_M
		var high: Vector3 = boxes[index].max_corner + Vector3.ONE * NEAR_M
		var near: PackedInt32Array = []
		for other_index: int in boxes.size():
			var other: BoxBounds = boxes[other_index]
			if other_index != index and other.min_corner.x <= high.x and other.min_corner.y <= high.y \
					and other.min_corner.z <= high.z and low.x <= other.max_corner.x \
					and low.y <= other.max_corner.y and low.z <= other.max_corner.z:
				near.append(other_index)
		found.append(near)
	return found


## One row per v cell of the grid `us` x `vs`, one bool per u cell, true where
## the cell's centre lies in none of `holes`.
static func wall_grid(us: Array[float], vs: Array[float], holes: Array[Rect2]) -> Array[Array]:
	var flat: PackedByteArray = wall_cells(us, vs, holes)
	var columns: int = us.size() - 1
	var wall: Array[Array] = []
	for j: int in vs.size() - 1:
		var row: Array[bool] = []
		for i: int in columns:
			row.append(flat[j * columns + i] == 1)
		wall.append(row)
	return wall


## `wall_grid` as flat bytes, row after row: 1 for a wall cell, 0 for a hole.
## The lip plan reads it so, without nested arrays (#2041).
static func wall_cells(us: Array[float], vs: Array[float], holes: Array[Rect2]) -> PackedByteArray:
	var flat: PackedByteArray = []
	flat.resize((us.size() - 1) * (vs.size() - 1))
	var at: int = 0
	for j: int in vs.size() - 1:
		for i: int in us.size() - 1:
			var centre: Vector2 = Vector2((us[i] + us[i + 1]) * 0.5, (vs[j] + vs[j + 1]) * 0.5)
			# `in_any`, written out: this runs for every cell of every face.
			var is_wall: int = 1
			for hole: Rect2 in holes:
				if centre.x > hole.position.x and centre.x < hole.end.x and centre.y > hole.position.y \
						and centre.y < hole.end.y:
					is_wall = 0
					break
			flat[at] = is_wall
			at += 1
	return flat


## Sorted, distinct cut positions from `low` to `high`, with every edge of
## `holes` on `component` (0 for x, 1 for y) that lies between.
static func cuts(low: float, high: float, holes: Array[Rect2], component: int) -> Array[float]:
	var raw: PackedFloat64Array = [low, high]
	for hole: Rect2 in holes:
		raw.append(hole.position[component])
		raw.append(hole.end[component])
	return _sorted_distinct(raw)


## `raw` sorted, with values closer than `EPSILON_M` to the one before dropped.
static func distinct(raw: Array[float]) -> Array[float]:
	return _sorted_distinct(PackedFloat64Array(raw))


## `distinct`, sorting a packed copy: the engine's own sort, much quicker in
## GDScript than sorting an `Array` (#2041).
static func _sorted_distinct(raw: PackedFloat64Array) -> Array[float]:
	raw.sort()
	var result: Array[float] = []
	var last: float = 0.0
	for value: float in raw:
		if result.is_empty() or value - last > EPSILON_M:
			result.append(value)
			last = value
	return result


static func in_any(point: Vector2, holes: Array[Rect2]) -> bool:
	for hole: Rect2 in holes:
		if point.x > hole.position.x and point.x < hole.end.x and point.y > hole.position.y and point.y < hole.end.y:
			return true
	return false
