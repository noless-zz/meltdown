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


## The lip of one face of box `index` (the face at `plane` on `axis`, `facing`
## +1 for the min side and -1 for the max side) for lips `depth` deep and
## `width` wide, or an empty Dictionary when the face has none:
##   "bands":  the lip's bands, as Rect2 in the face's (u, v),
##   "reach":  how deep behind the face they reach, in metres,
##   "us", "vs": the face grid cut at every hole and band edge,
##   "kinds":  one row per v cell, one WALL, FRAME or OPEN per u cell.
static func face_plan(union: BoxUnion, index: int, axis: int, plane: float, facing: float,
		depth: float, width: float) -> Dictionary:
	if depth <= EPSILON_M or width <= EPSILON_M:
		return {}
	var cells: Dictionary = LipCells.face_cells(union, index, axis, plane)
	var holes: Array[Rect2] = cells["holes"]
	if holes.is_empty():
		return {}
	var us: Array[float] = cells["us"]
	var vs: Array[float] = cells["vs"]
	var segments: Array[Dictionary] = framed_segments(cells["wall"], us, vs)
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
			var kind: int = WALL
			if LipCells.in_any(cell.get_center(), holes):
				kind = FRAME if LipCells.in_any(cell.get_center(), bands) else OPEN
			if kind == FRAME:
				reach = minf(reach, MAX_DEPTH_SHARE * room_behind(union, index, axis, plane, facing, cell))
			row.append(kind)
		kinds.append(row)
	if reach <= EPSILON_M:
		return {}
	return {"bands": bands, "reach": reach, "us": fine_us, "vs": fine_vs, "kinds": kinds}


## The straight edges of the holes in a face grid (`LipCells.face_cells`)
## that border wall and meet wall at one end at least. Each is a Dictionary:
##   "along": 1 for an edge running along v (wall beside it in u), 0 for u,
##   "line":  the cell index across the edge, on the hole's side,
##   "side":  -1 or +1, where the wall lies from the hole across the edge,
##   "from", "to": the first and last cell index along the edge,
##   "run":   the shortest stretch of hole straight across from the edge, in metres.
static func framed_segments(wall: Array[Array], us: Array[float], vs: Array[float]) -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	var columns: int = us.size() - 1
	var rows: int = vs.size() - 1
	for along: int in [1, 0]:
		var lines: int = columns if along == 1 else rows
		var length: int = rows if along == 1 else columns
		for line: int in lines:
			for side: int in [-1, 1]:
				var k: int = 0
				while k < length:
					if not _borders_wall(wall, along, line, k, side):
						k += 1
						continue
					var first: int = k
					while k < length and _borders_wall(wall, along, line, k, side):
						k += 1
					var last: int = k - 1
					if _is_wall(wall, along, line, first - 1) or _is_wall(wall, along, line, last + 1):
						segments.append({"along": along, "line": line, "side": side, "from": first, "to": last,
							"run": _run(wall, us, vs, along, line, side, first, last)})
	return segments


## The largest stretch of open space straight behind `cell` (a rectangle in
## the face's (u, v)), out of box `index` through its face at `plane`: how far
## the deepest other box over the whole cell reaches past the plane.
static func room_behind(union: BoxUnion, index: int, axis: int, plane: float, facing: float, cell: Rect2) -> float:
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var best: float = 0.0
	for other_index: int in union.boxes.size():
		if other_index == index:
			continue
		var other: BoxBounds = union.boxes[other_index]
		if not (other.min_corner[axis] < plane - EPSILON_M and plane + EPSILON_M < other.max_corner[axis]):
			continue
		if other.min_corner[u] > cell.position.x + EPSILON_M or other.max_corner[u] < cell.end.x - EPSILON_M:
			continue
		if other.min_corner[v] > cell.position.y + EPSILON_M or other.max_corner[v] < cell.end.y - EPSILON_M:
			continue
		var reach: float = plane - other.min_corner[axis] if facing > 0.0 else other.max_corner[axis] - plane
		best = maxf(best, reach)
	return best


## Cell (`line`, `k`) is hole and its neighbour on `side` across the edge is wall.
static func _borders_wall(wall: Array[Array], along: int, line: int, k: int, side: int) -> bool:
	if _is_wall(wall, along, line, k) or not _in_grid(wall, along, line, k):
		return false
	return _is_wall(wall, along, line + side, k)


static func _in_grid(wall: Array[Array], along: int, line: int, k: int) -> bool:
	var i: int = line if along == 1 else k
	var j: int = k if along == 1 else line
	return j >= 0 and j < wall.size() and i >= 0 and i < (wall[0] as Array).size()


static func _is_wall(wall: Array[Array], along: int, line: int, k: int) -> bool:
	if not _in_grid(wall, along, line, k):
		return false
	var i: int = line if along == 1 else k
	var j: int = k if along == 1 else line
	return wall[j][i]


## Shortest run of hole cells away from the wall, over the edge's cells.
static func _run(wall: Array[Array], us: Array[float], vs: Array[float], along: int, line: int, side: int,
		first: int, last: int) -> float:
	var cuts: Array[float] = us if along == 1 else vs
	var shortest: float = INF
	for k: int in range(first, last + 1):
		var step: int = line
		while _in_grid(wall, along, step, k) and not _is_wall(wall, along, step, k):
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
