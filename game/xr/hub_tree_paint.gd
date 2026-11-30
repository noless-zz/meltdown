class_name HubTreePaint
extends RefCounted

## The part of the Workbench's screen the filled tech tree actually paints
## (#1556, CRW-2, GFX-2): the shapes only, so a unit test can hold the share
## to the look file without drawing anything. The shapes are what
## `HubTreeView` draws: each node's frame (a built node's square, a ready
## node's round frame, a locked node's smaller icon), the selected node's
## ring, every edge, the branch bands' stripes, and a branch band only when it
## stands out from the screen by the look file's `min_band_contrast`; a band
## the eye barely sees is backdrop, not picture. Words are left out, though an
## icon under a word still counts. Since #1647 the selected node's card stands
## beside the picture (`HubStationTemplate`), so `HubTreePicture` plans the
## picture side alone and gives no icons, rings or words.
##
## Counting is tens of milliseconds in GDScript, far past a 90 Hz frame
## (PRF-2), so `plan` counts nothing and `HubTreePicture` calls `share_of` only
## where the share is read (the tests and the `workbench_look` check), as the
## Fitting Bay does (#1555).

## The share is counted on a grid this fine: a 19 mm locked icon spans about
## nine cells, a 2.5 mm edge one or two.
const SHARE_STEP_M: float = 0.002

## How many times `share_of` has counted, so a test can show a redraw does not.
static var counts: int = 0


## The shapes `drawing` (a hub text's tree drawing) paints on a face of `face`
## metres, with `bands` the band rectangles placed, `stripes` their stripes,
## `band_colors` each band's branch colour in the same order, the caption's
## `icons` (rectangles), `rings` (x, y, outer radius) and `words`
## (rectangles), the look `look` and the screen's colour `screen_color`.
## Cheap: it only gathers rectangles, discs, rings and segments.
static func plan(drawing: Dictionary, face: Vector2, bands: Array[Rect2], stripes: Array[Rect2],
		band_colors: Array[Color], icons: Array[Rect2], rings: Array[Vector3], words: Array[Rect2],
		look: Dictionary, screen_color: Color) -> Dictionary:
	var rects: Array[Rect2] = stripes.duplicate()
	var least: float = look["min_band_contrast"]
	for i: int in bands.size():
		if HubScreenMeasure.contrast(band_colors[i], screen_color) >= least:
			rects.append(bands[i])
	var discs: Array[Vector3] = []
	var hoops: Array[Vector4] = []
	var size: float = drawing.get("node_size_m", 0.0)
	for node: Dictionary in drawing.get("nodes", []):
		var at: Vector2 = node["at"]
		match str(node["state"]):
			HubTreeView.BUILT:
				rects.append(around(at, size * HubTreeView.SQUARE))
			HubTreeView.READY:
				discs.append(Vector3(at.x, at.y, size * HubTreeView.ROUND * 0.5))
			_:
				rects.append(around(at, size * HubTreeView.LOCKED_SCALE))
		if node["selected"]:
			var outer: float = size * HubTreeView.SELECTED_RING * 0.5
			hoops.append(Vector4(at.x, at.y, outer * HubIcon.RING_INNER * 2.0, outer))
	var lines: Array[Vector4] = []
	for edge: Dictionary in drawing.get("edges", []):
		var from: Vector2 = edge["from"]
		var to: Vector2 = edge["to"]
		lines.append(Vector4(from.x, from.y, to.x, to.y))
	var marks: Array[Vector4] = []
	for ring: Vector3 in rings:
		marks.append(Vector4(ring.x, ring.y, ring.z * HubIcon.RING_INNER * 2.0, ring.z))
	return {"face": face, "rects": rects, "discs": discs, "hoops": hoops, "lines": lines,
		"half_width": float(drawing.get("edge_width_m", 0.0)) * 0.5, "icons": icons, "marks": marks,
		"words": words}


## The part of the face `planned` (`plan`'s) paints: each spot counted once
## however many shapes lie over it, words left out unless an icon is under
## them. Counted at the middles of `SHARE_STEP_M` cells, so the answer is the
## same for the same drawing. Call it where the share is read, not per redraw.
static func share_of(planned: Dictionary) -> float:
	counts += 1
	var face: Vector2 = planned["face"]
	var columns: int = maxi(1, roundi(face.x / SHARE_STEP_M))
	var lines: int = maxi(1, roundi(face.y / SHARE_STEP_M))
	var cell: Vector2 = Vector2(face.x / columns, face.y / lines)
	var shapes: PackedByteArray = PackedByteArray()
	shapes.resize(columns * lines)
	var icons: PackedByteArray = shapes.duplicate()
	var words: PackedByteArray = shapes.duplicate()
	var grid: Dictionary = {"face": face, "columns": columns, "lines": lines, "cell": cell}
	for rect: Rect2 in planned["rects"]:
		_paint(shapes, grid, rect, func(_spot: Vector2) -> bool: return true)
	for disc: Vector3 in planned["discs"]:
		_paint(shapes, grid, around(Vector2(disc.x, disc.y), disc.z * 2.0), func(spot: Vector2) -> bool:
			return spot.distance_squared_to(Vector2(disc.x, disc.y)) <= disc.z * disc.z)
	for hoop: Vector4 in planned["hoops"]:
		_paint(shapes, grid, around(Vector2(hoop.x, hoop.y), hoop.w * 2.0), HubTreePaint._in_hoop.bind(hoop))
	var half: float = planned["half_width"]
	for line: Vector4 in planned["lines"]:
		var from: Vector2 = Vector2(line.x, line.y)
		var to: Vector2 = Vector2(line.z, line.w)
		var reach: Rect2 = Rect2(from, Vector2.ZERO).expand(to).grow(half)
		_paint(shapes, grid, reach, func(spot: Vector2) -> bool:
			return spot.distance_squared_to(Geometry2D.get_closest_point_to_segment(spot, from, to)) <= half * half)
	for rect: Rect2 in planned["icons"]:
		_paint(icons, grid, rect, func(_spot: Vector2) -> bool: return true)
	for mark: Vector4 in planned["marks"]:
		_paint(icons, grid, around(Vector2(mark.x, mark.y), mark.w * 2.0), HubTreePaint._in_hoop.bind(mark))
	for rect: Rect2 in planned["words"]:
		_paint(words, grid, rect, func(_spot: Vector2) -> bool: return true)
	var painted: int = 0
	for i: int in shapes.size():
		if icons[i] != 0 or (shapes[i] != 0 and words[i] == 0):
			painted += 1
	return float(painted) / float(columns * lines)


## The square `across` metres wide round `at`.
static func around(at: Vector2, across: float) -> Rect2:
	return Rect2(at - Vector2.ONE * across * 0.5, Vector2.ONE * across)


## Marks every cell of `grid` inside `reach` whose middle `inside` takes.
static func _paint(cells: PackedByteArray, grid: Dictionary, reach: Rect2, inside: Callable) -> void:
	var face: Vector2 = grid["face"]
	var cell: Vector2 = grid["cell"]
	var columns: int = grid["columns"]
	var low: Vector2 = ((reach.position + face * 0.5) / cell - Vector2(0.5, 0.5)).ceil()
	var high: Vector2 = ((reach.end + face * 0.5) / cell - Vector2(0.5, 0.5)).floor()
	for line: int in range(maxi(0, int(low.y)), mini(int(grid["lines"]) - 1, int(high.y)) + 1):
		for column: int in range(maxi(0, int(low.x)), mini(columns - 1, int(high.x)) + 1):
			var spot: Vector2 = -face * 0.5 + Vector2(column + 0.5, line + 0.5) * cell
			if inside.call(spot):
				cells[line * columns + column] = 1


## Whether `spot` lies on the ring `hoop` (x, y the middle, z inner, w outer radius).
static func _in_hoop(spot: Vector2, hoop: Vector4) -> bool:
	var far: float = spot.distance_squared_to(Vector2(hoop.x, hoop.y))
	return far <= hoop.w * hoop.w and far >= hoop.z * hoop.z
