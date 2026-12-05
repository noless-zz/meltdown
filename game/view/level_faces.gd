class_name LevelFaces
extends RefCounted

## The wall quads of a box-union level (GEN-5): each face of each box, minus
## every part of it that lies inside another box of the union, so the openings
## where boxes overlap stay open. Pure geometry, kept apart from `LevelView` so
## it can be checked without building meshes.
##
## A quad is a Dictionary:
##   "box":    index of the box whose face it is part of,
##   "axis":   0, 1 or 2, the axis the face is perpendicular to,
##   "normal": unit vector along that axis, pointing into the box,
##   "min", "max": opposite corners; equal on `axis` (the face's plane).
##
## Quads are listed box by box, face by face (axis 0..2, min side then max
## side), so the same union always gives the same list.

## Lengths below this are treated as zero, so a box that only just reaches a
## face does not leave a sliver of wall.
const EPSILON_M: float = LipCells.EPSILON_M


## Every wall quad of `union`. Read only; the union is not changed.
static func quads(union: BoxUnion) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index: int in union.boxes.size():
		var box: BoxBounds = union.boxes[index]
		for axis: int in 3:
			result.append_array(_face_quads(union, index, axis, box.min_corner[axis], 1.0))
			result.append_array(_face_quads(union, index, axis, box.max_corner[axis], -1.0))
	return result


## Area of a quad in square metres.
static func area(quad: Dictionary) -> float:
	var size: Vector3 = quad["max"] - quad["min"]
	var axis: int = quad["axis"]
	return size[(axis + 1) % 3] * size[(axis + 2) % 3]


## The wall left of one face of box `index`: the face at `plane` on `axis`,
## with `facing` +1 for the min side (normal along +axis) and -1 for the max side.
static func _face_quads(union: BoxUnion, index: int, axis: int, plane: float, facing: float) -> Array[Dictionary]:
	var cells: Dictionary = face_cells(union, index, axis, plane)
	return merge(cells["wall"], cells["us"], cells["vs"], index, axis, plane, facing)


## One face of box `index` cut into wall and hole cells; see
## `LipCells.face_cells`, which the simulation's solid lips read too (#1859).
## `LevelFrames` reads the same grid to find the edges of the openings.
static func face_cells(union: BoxUnion, index: int, axis: int, plane: float) -> Dictionary:
	return LipCells.face_cells(union, index, axis, plane)


static func cuts(low: float, high: float, holes: Array[Rect2], component: int) -> Array[float]:
	return LipCells.cuts(low, high, holes, component)


static func in_any(point: Vector2, holes: Array[Rect2]) -> bool:
	return LipCells.in_any(point, holes)


## Joins the true cells of `wall` into as few rectangles as a row-first
## greedy pass finds: fewer, larger quads mean fewer triangles on the headset.
## The quads lie in `plane` and face along `facing` on `axis`.
static func merge(wall: Array[Array], us: Array[float], vs: Array[float], index: int, axis: int,
		plane: float, facing: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var used: Array[Array] = []
	for row: Array in wall:
		var flags: Array[bool] = []
		flags.resize(row.size())
		flags.fill(false)
		used.append(flags)
	var normal: Vector3 = Vector3.ZERO
	normal[axis] = facing
	for j: int in wall.size():
		for i: int in wall[j].size():
			if not wall[j][i] or used[j][i]:
				continue
			var i_end: int = i + 1
			while i_end < wall[j].size() and wall[j][i_end] and not used[j][i_end]:
				i_end += 1
			var j_end: int = j + 1
			while j_end < wall.size() and _row_free(wall[j_end], used[j_end], i, i_end):
				j_end += 1
			for jj: int in range(j, j_end):
				for ii: int in range(i, i_end):
					used[jj][ii] = true
			var low: Vector3 = Vector3.ZERO
			var high: Vector3 = Vector3.ZERO
			low[axis] = plane
			high[axis] = plane
			low[(axis + 1) % 3] = us[i]
			high[(axis + 1) % 3] = us[i_end]
			low[(axis + 2) % 3] = vs[j]
			high[(axis + 2) % 3] = vs[j_end]
			result.append(make_quad(index, axis, normal, low, high))
	return result


static func _row_free(row: Array, used: Array, from: int, to: int) -> bool:
	for i: int in range(from, to):
		if not row[i] or used[i]:
			return false
	return true


## A quad in the layout above.
static func make_quad(box: int, axis: int, normal: Vector3, low: Vector3, high: Vector3) -> Dictionary:
	return {"box": box, "axis": axis, "normal": normal, "min": low, "max": high}
