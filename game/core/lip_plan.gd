class_name LipPlan
extends RefCounted

## Where the lips around the openings of a box-union level lie (#1323, #1859,
## GFX-2, FLT-3): where one box opens into another, each straight edge of the
## hole that borders wall is lined by a band `width` wide on the hole's side,
## sunk `reach` deep into the space behind the opening. The view draws the
## bands (`LevelFrames`) and the simulation keeps them solid (`LevelLips`), both
## from this plan, so what a pilot sees is what a ship and a shot hit.
##
## Only edges that meet wall at one end at least are lined: a doorway's
## lintel and jambs meet each other, while the floor of a tunnel where it
## opens into a room below runs from side wall to side wall of the tunnel and
## is left alone, so a mouth gets one lip, not one on each side.
##
## A band never takes more than `MAX_SHARE` of the opening across from the
## edge it lines, so bands on opposite edges leave at least half of every
## opening clear; and it reaches at most `MAX_DEPTH_SHARE` of the space
## behind, so its back never lies in the plane of a wall there.

const EPSILON_M: float = LipCells.EPSILON_M
const MAX_SHARE: float = 0.25
const MAX_DEPTH_SHARE: float = 0.5

const WALL: int = 0
const FRAME: int = 1
const OPEN: int = 2

## Cells of the flat grid `framed_segments` scans.
const HOLE_CELL: int = 0
const WALL_CELL: int = 1
const OUTSIDE_CELL: int = 2


## The lip of one face of box `index` (the face at `plane` on `axis`, `facing`
## +1 for the min side and -1 for the max side) for lips `depth` deep and
## `width` wide, or an empty Dictionary when the face has none:
##   "bands":  the lip's bands, as Rect2 in the face's (u, v),
##   "reach":  how deep behind the face they reach, in metres,
##   "us", "vs": the face grid cut at every hole and band edge,
##   "kinds":  one row per v cell, one WALL, FRAME or OPEN per u cell.
## `near`, when given, is `LipCells.neighbours(union)`, built once for every
## face of the union: the plan is the same, only quicker (#2041).
static func face_plan(union: BoxUnion, index: int, axis: int, plane: float, facing: float,
		depth: float, width: float, near: Array[PackedInt32Array] = []) -> Dictionary:
	if depth <= EPSILON_M or width <= EPSILON_M:
		return {}
	# The same grid as `LipCells.face_cells`, built a step at a time: most faces
	# have no hole, or no wall left, and so no lip (#2041).
	var found: Dictionary = LipCells.face_holes(union, index, axis, plane, near)
	var holes: Array[Rect2] = found["holes"]
	if holes.is_empty():
		return {}
	var low: Vector2 = found["low"]
	var high: Vector2 = found["high"]
	var us: Array[float] = LipCells.cuts(low.x, high.x, holes, 0)
	var vs: Array[float] = LipCells.cuts(low.y, high.y, holes, 1)
	var wall: PackedByteArray = LipCells.wall_cells(us, vs, holes)
	if not wall.has(WALL_CELL):
		return {}
	var crossing: PackedInt32Array = found["crossing"]
	var segments: Array[Dictionary] = framed_segments(wall, us, vs)
	if segments.is_empty():
		return {}
	var band: float = width
	for segment: Dictionary in segments:
		band = minf(band, MAX_SHARE * float(segment["run"]))
	if band <= EPSILON_M:
		return {}
	var bands: Array[Rect2] = []
	for segment: Dictionary in segments:
		bands.append(_band(segment, us, vs, band))
	var fine_us: Array[float] = _with_cuts(us, bands, 0)
	var fine_vs: Array[float] = _with_cuts(vs, bands, 1)
	var kinds: Array[Array] = []
	var reach: float = depth
	for j: int in fine_vs.size() - 1:
		var row: Array[int] = []
		for i: int in fine_us.size() - 1:
			var cell: Rect2 = Rect2(fine_us[i], fine_vs[j], fine_us[i + 1] - fine_us[i], fine_vs[j + 1] - fine_vs[j])
			var kind: int = _kind(cell.get_center(), holes, bands)
			if kind == FRAME:
				reach = minf(reach, MAX_DEPTH_SHARE * room_behind(union, axis, plane, facing, cell, crossing))
			row.append(kind)
		kinds.append(row)
	if reach <= EPSILON_M:
		return {}
	return {"bands": bands, "reach": reach, "us": fine_us, "vs": fine_vs, "kinds": kinds}


## The straight edges of the holes in a face grid (`LipCells.wall_cells`)
## that border wall and meet wall at one end at least. Each is a Dictionary:
##   "along": 1 for an edge running along v (wall beside it in u), 0 for u,
##   "line":  the cell index across the edge, on the hole's side,
##   "side":  -1 or +1, where the wall lies from the hole across the edge,
##   "from", "to": the first and last cell index along the edge,
##   "run":   the shortest stretch of hole straight across from the edge, in metres.
static func framed_segments(wall: PackedByteArray, us: Array[float], vs: Array[float]) -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	var columns: int = us.size() - 1
	var rows: int = vs.size() - 1
	for along: int in [1, 0]:
		var lines: int = columns if along == 1 else rows
		var length: int = rows if along == 1 else columns
		var cuts: Array[float] = us if along == 1 else vs
		var grid: PackedByteArray = _lined(wall, columns, along, lines, length)
		for line: int in lines:
			var here: int = (line + 1) * length
			for side: int in [-1, 1]:
				var there: int = (line + 1 + side) * length
				var k: int = 0
				while k < length:
					if grid[here + k] != HOLE_CELL or grid[there + k] != WALL_CELL:
						k += 1
						continue
					var first: int = k
					while k < length and grid[here + k] == HOLE_CELL and grid[there + k] == WALL_CELL:
						k += 1
					var last: int = k - 1
					if (first > 0 and grid[here + first - 1] == WALL_CELL) \
							or (k < length and grid[here + k] == WALL_CELL):
						segments.append({"along": along, "line": line, "side": side, "from": first, "to": last,
							"run": _run(grid, cuts, length, line, side, first, last)})
	return segments


## The largest stretch of open space straight behind `cell` (a rectangle in
## the face's (u, v)), out through the face at `plane` on `axis`: how far
## the deepest other box over the whole cell reaches past the plane. Only the
## boxes in `crossing` are looked at: those through the face's plane, in box
## order (`LipCells.face_holes`), the only ones that can reach past it.
static func room_behind(union: BoxUnion, axis: int, plane: float, facing: float, cell: Rect2,
		crossing: PackedInt32Array) -> float:
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var best: float = 0.0
	for other_index: int in crossing:
		var other: BoxBounds = union.boxes[other_index]
		if other.min_corner[u] > cell.position.x + EPSILON_M or other.max_corner[u] < cell.end.x - EPSILON_M:
			continue
		if other.min_corner[v] > cell.position.y + EPSILON_M or other.max_corner[v] < cell.end.y - EPSILON_M:
			continue
		var reach: float = plane - other.min_corner[axis] if facing > 0.0 else other.max_corner[axis] - plane
		best = maxf(best, reach)
	return best


## WALL, FRAME or OPEN for a cell centred on `centre`: `LipCells.in_any`
## against the holes and then the bands, written out, as it runs for every
## cell of every lipped face (#2041).
static func _kind(centre: Vector2, holes: Array[Rect2], bands: Array[Rect2]) -> int:
	for hole: Rect2 in holes:
		if centre.x > hole.position.x and centre.x < hole.end.x and centre.y > hole.position.y \
				and centre.y < hole.end.y:
			for band: Rect2 in bands:
				if centre.x > band.position.x and centre.x < band.end.x and centre.y > band.position.y \
						and centre.y < band.end.y:
					return FRAME
			return OPEN
	return WALL


## `wall` laid out line by line for edges running `along` (see
## `framed_segments`): cell (`line`, `k`) at `(line + 1) * length + k`, with a
## line of `OUTSIDE_CELL` before the first line and after the last, so the
## edge scan reads flat bytes rather than nested arrays (#2041).
static func _lined(wall: PackedByteArray, columns: int, along: int, lines: int, length: int) -> PackedByteArray:
	var pad: PackedByteArray = []
	pad.resize(length)
	pad.fill(OUTSIDE_CELL)
	var grid: PackedByteArray = pad.duplicate()
	if along == 0:
		# Already line by line: the rows themselves.
		grid.append_array(wall)
	else:
		grid.resize((lines + 1) * length)
		for line: int in lines:
			var start: int = (line + 1) * length
			for k: int in length:
				grid[start + k] = wall[k * columns + line]
	grid.append_array(pad)
	return grid


## Shortest run of hole cells away from the wall, over the edge's cells, in
## the `_lined` grid.
static func _run(grid: PackedByteArray, cuts: Array[float], length: int, line: int, side: int,
		first: int, last: int) -> float:
	var shortest: float = INF
	for k: int in range(first, last + 1):
		var step: int = line
		while grid[(step + 1) * length + k] == HOLE_CELL:
			step -= side
		# Hole cells run from `line` up to, not including, `step`.
		var near: float = cuts[line] if side < 0 else cuts[line + 1]
		var far: float = cuts[step] if side < 0 else cuts[step + 1]
		shortest = minf(shortest, absf(near - far))
	return shortest


## The band `band` wide on the hole's side of `segment`, as a Rect2 in (u, v).
static func _band(segment: Dictionary, us: Array[float], vs: Array[float], band: float) -> Rect2:
	var along: int = segment["along"]
	var line: int = segment["line"]
	var side: int = segment["side"]
	var across: Array[float] = us if along == 1 else vs
	var lengthwise: Array[float] = vs if along == 1 else us
	var edge: float = across[line] if side < 0 else across[line + 1]
	var low: float = edge if side < 0 else edge - band
	var start: float = lengthwise[int(segment["from"])]
	var end: float = lengthwise[int(segment["to"]) + 1]
	if along == 1:
		return Rect2(low, start, band, end - start)
	return Rect2(start, low, end - start, band)


## `base` with every band edge on `component` added, sorted and distinct.
static func _with_cuts(base: Array[float], bands: Array[Rect2], component: int) -> Array[float]:
	var raw: Array[float] = base.duplicate()
	for band: Rect2 in bands:
		raw.append(band.position[component])
		raw.append(band.end[component])
	return LipCells.distinct(raw)
