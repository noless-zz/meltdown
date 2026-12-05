class_name LevelFrameSides
extends RefCounted

## The sides of the frame bands of `LevelFrames` (#1323, #1849, GFX-2): a
## band is a short box sunk behind its opening, and every side of it that can
## be seen gets a quad.
##
## - A reveal: where a frame cell meets the open hole or the border of its
##   face, the whole depth of the band, facing away from the frame.
## - An outer side: where a frame cell meets the wall of its face, the band's
##   side lies along the edge of the opening. Behind a plain doorway the
##   tunnel's own wall covers it, but where the space behind the opening is
##   wider than the opening (a room starting within the band's depth), that
##   side stands in open space. Without a quad there the lip was seen through
##   from that space, which the owner saw looking down into a gate (#1849). The
##   quad covers only the parts that border open space, so no hidden quad is
##   drawn into the tunnel's wall.
##
## All quads face away from the band, so the walls' back-face culling shows
## each one from the space it borders, from whichever room it is seen.

const EPSILON_M: float = LevelFaces.EPSILON_M
## How far past an outer side a point is tested for open space: well above
## `EPSILON_M`, well below any box.
const PROBE_M: float = 1e-3


## Every reveal and outer side of the band cells in `kinds` (rows by v, one
## `LevelFrames` kind per u cell), between `near` and `far` on `axis`.
static func sides(union: BoxUnion, kinds: Array[Array], us: Array[float], vs: Array[float], index: int,
		axis: int, near: float, far: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var rows: int = kinds.size()
	var columns: int = (kinds[0] as Array).size()
	for along: int in [1, 0]:
		var lines: int = columns if along == 1 else rows
		var length: int = rows if along == 1 else columns
		var across_axis: int = u if along == 1 else v
		var length_axis: int = v if along == 1 else u
		var across: Array[float] = us if along == 1 else vs
		var lengthwise: Array[float] = vs if along == 1 else us
		for line: int in lines:
			for side: int in [-1, 1]:
				var at: float = across[line] if side < 0 else across[line + 1]
				for outer: bool in [false, true]:
					for run: Vector2i in _runs(kinds, along, line, length, side, outer):
						var low: Vector3 = Vector3.ZERO
						var high: Vector3 = Vector3.ZERO
						low[across_axis] = at
						high[across_axis] = at
						low[length_axis] = lengthwise[run.x]
						high[length_axis] = lengthwise[run.y]
						low[axis] = near
						high[axis] = far
						if outer:
							result.append_array(open_parts(union, index, across_axis, side, low, high))
						else:
							var normal: Vector3 = Vector3.ZERO
							normal[across_axis] = float(side)
							result.append(LevelFaces.make_quad(index, across_axis, normal, low, high))
	return result


## The parts of the side from `low` to `high` (flat on `across_axis`) that
## border open space on `side` of it, as quads facing that way: the side cut
## at every box edge, keeping each cell whose middle, just past the side,
## lies inside a box of `union`.
static func open_parts(union: BoxUnion, index: int, across_axis: int, side: int, low: Vector3,
		high: Vector3) -> Array[Dictionary]:
	var u: int = (across_axis + 1) % 3
	var v: int = (across_axis + 2) % 3
	var us: Array[float] = _cuts(union, u, low[u], high[u])
	var vs: Array[float] = _cuts(union, v, low[v], high[v])
	var open: Array[Array] = []
	var any: bool = false
	for j: int in vs.size() - 1:
		var row: Array[bool] = []
		for i: int in us.size() - 1:
			var probe: Vector3 = Vector3.ZERO
			probe[across_axis] = low[across_axis] + float(side) * PROBE_M
			probe[u] = (us[i] + us[i + 1]) * 0.5
			probe[v] = (vs[j] + vs[j + 1]) * 0.5
			var inside: bool = in_open_space(union, probe)
			any = any or inside
			row.append(inside)
		open.append(row)
	if not any:
		return []
	return LevelFaces.merge(open, us, vs, index, across_axis, low[across_axis], float(side))


## `point` lies strictly inside a box of `union`.
static func in_open_space(union: BoxUnion, point: Vector3) -> bool:
	for box: BoxBounds in union.boxes:
		var inside: bool = true
		for component: int in 3:
			if point[component] <= box.min_corner[component] or point[component] >= box.max_corner[component]:
				inside = false
				break
		if inside:
			return true
	return false


## `low`, `high` and every box edge of `union` on `component` between them,
## sorted and distinct.
static func _cuts(union: BoxUnion, component: int, low: float, high: float) -> Array[float]:
	var raw: Array[float] = [low, high]
	for box: BoxBounds in union.boxes:
		for edge: float in [box.min_corner[component], box.max_corner[component]]:
			if edge > low + EPSILON_M and edge < high - EPSILON_M:
				raw.append(edge)
	raw.sort()
	var cuts: Array[float] = []
	for value: float in raw:
		if cuts.is_empty() or value - cuts[cuts.size() - 1] > EPSILON_M:
			cuts.append(value)
	return cuts


## The runs of frame cells on `line` whose neighbour on `side` is, for a
## reveal, open hole or off the face, or for an outer side, wall: each as
## (first cell, one past the last).
static func _runs(kinds: Array[Array], along: int, line: int, length: int, side: int,
		outer: bool) -> Array[Vector2i]:
	var runs: Array[Vector2i] = []
	var k: int = 0
	while k < length:
		if not _borders(kinds, along, line, k, side, outer):
			k += 1
			continue
		var first: int = k
		while k < length and _borders(kinds, along, line, k, side, outer):
			k += 1
		runs.append(Vector2i(first, k))
	return runs


static func _borders(kinds: Array[Array], along: int, line: int, k: int, side: int, outer: bool) -> bool:
	if _kind(kinds, along, line, k) != LevelFrames.FRAME:
		return false
	var next: int = _kind(kinds, along, line + side, k)
	if outer:
		return next == LevelFrames.WALL
	return next == LevelFrames.OPEN or next == -1


static func _kind(kinds: Array[Array], along: int, line: int, k: int) -> int:
	var i: int = line if along == 1 else k
	var j: int = k if along == 1 else line
	if j < 0 or j >= kinds.size() or i < 0 or i >= (kinds[0] as Array).size():
		return -1
	return kinds[j][i]
