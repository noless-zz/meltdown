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


## One face of box `index` (the face at `plane` on `axis`) cut into a grid
## over every hole edge, so each cell is wholly wall or wholly hole:
##   "us", "vs":  sorted cut positions on the face's axes (axis + 1) % 3 and
##                (axis + 2) % 3,
##   "wall":      one row per v cell, one bool per u cell, true where wall,
##   "holes":     the parts of the face inside other boxes, as Rect2 in (u, v).
static func face_cells(union: BoxUnion, index: int, axis: int, plane: float) -> Dictionary:
	var box: BoxBounds = union.boxes[index]
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var face_low: Vector2 = Vector2(box.min_corner[u], box.min_corner[v])
	var face_high: Vector2 = Vector2(box.max_corner[u], box.max_corner[v])
	var holes: Array[Rect2] = []
	for other_index: int in union.boxes.size():
		if other_index == index:
			continue
		var other: BoxBounds = union.boxes[other_index]
		# Strictly inside on the face's own axis: a box whose wall lies in the
		# same plane does not open this one.
		if not (other.min_corner[axis] < plane - EPSILON_M and plane + EPSILON_M < other.max_corner[axis]):
			continue
		var low: Vector2 = Vector2(maxf(face_low.x, other.min_corner[u]), maxf(face_low.y, other.min_corner[v]))
		var high: Vector2 = Vector2(minf(face_high.x, other.max_corner[u]), minf(face_high.y, other.max_corner[v]))
		if high.x - low.x > EPSILON_M and high.y - low.y > EPSILON_M:
			holes.append(Rect2(low, high - low))
	var us: Array[float] = cuts(face_low.x, face_high.x, holes, 0)
	var vs: Array[float] = cuts(face_low.y, face_high.y, holes, 1)
	var wall: Array[Array] = []
	for j: int in vs.size() - 1:
		var row: Array[bool] = []
		for i: int in us.size() - 1:
			var centre: Vector2 = Vector2((us[i] + us[i + 1]) * 0.5, (vs[j] + vs[j + 1]) * 0.5)
			row.append(not in_any(centre, holes))
		wall.append(row)
	return {"us": us, "vs": vs, "wall": wall, "holes": holes}


## Sorted, distinct cut positions from `low` to `high`, with every edge of
## `holes` on `component` (0 for x, 1 for y) that lies between.
static func cuts(low: float, high: float, holes: Array[Rect2], component: int) -> Array[float]:
	var raw: Array[float] = [low, high]
	for hole: Rect2 in holes:
		raw.append(hole.position[component])
		raw.append(hole.end[component])
	return distinct(raw)


## `raw` sorted, with values closer than `EPSILON_M` to the one before dropped.
static func distinct(raw: Array[float]) -> Array[float]:
	var sorted: Array[float] = raw.duplicate()
	sorted.sort()
	var result: Array[float] = []
	for value: float in sorted:
		if result.is_empty() or value - result[result.size() - 1] > EPSILON_M:
			result.append(value)
	return result


static func in_any(point: Vector2, holes: Array[Rect2]) -> bool:
	for hole: Rect2 in holes:
		if point.x > hole.position.x and point.x < hole.end.x and point.y > hole.position.y and point.y < hole.end.y:
			return true
	return false
