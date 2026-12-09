class_name MapDrawIn
extends RefCounted

## Newly explored tunnels and rooms draw in on the held map (#1997, part 2 of
## #614; MAP-1, GFX-6): a box first explored while the map is open, or since it
## was last shown, grows along its longest side over `draw_in_seconds`, from
## the end nearest where the ship was when it found the box. Boxes the pilot has
## already seen drawn, and the boxes of a level's first frame, show at once.
## While the map is closed nothing is held back, so a closed map's mesh is
## today's; the wait starts on the next open.
##
## Only the explored lines wait: the route, blocked passages, ship, exit,
## reactor, fire and miner markers are `MapOverlays` and never pass through
## here (MAP-2). Times and the per-preset switch are `MapEffects` data; 0 or
## off is today's map. It reads the copies the hologram is handed and writes
## nothing back (ARC-3, MP-2); the preset is a plain number.

## The ship's last level-space position (a copy), where a box found next is entered.
var ship_at: Vector3 = Vector3.ZERO
var effects: MapEffects = null

var _preset: int = ComfortPresetFiles.START_NUMBER
var _union: BoxUnion = null
## The last `note`'s explored and revealed boxes and their segments.
var _explored: Array[int] = []
var _revealed: Array[int] = []
var _points: PackedVector3Array = PackedVector3Array()
var _dim: PackedVector3Array = PackedVector3Array()
## Each explored box -> its own outline, worked out once by the last `note`'s build.
var _outlines: Dictionary = {}
## The last draw-in frame's mesh and what its settled and dim surfaces were made
## for (the drawing boxes, fit and look); only its drawing surface changes per frame.
var _frame: ArrayMesh = null
var _frame_for: Array = []
## Boxes the pilot has seen fully drawn (or that showed at once): box -> true.
var _shown: Dictionary = {}
## Boxes found since the map was last shown: box -> where the ship was then.
var _entry: Dictionary = {}
## Boxes drawing in now: box -> seconds drawn so far.
var _drawing: Dictionary = {}


func _init(p_effects: MapEffects = null) -> void:
	effects = p_effects if p_effects != null else MapEffects.load_file()


func set_preset(number: int) -> void:
	_preset = number


## Seconds a box takes to draw in on the current preset; 0 draws it at once.
func seconds() -> float:
	return effects.draw_in_seconds_for(_preset)


## Whether any box is drawing in now.
func drawing() -> bool:
	return not _drawing.is_empty()


## How far `box` is drawn: 1 when shown (or never held back), its share of
## `seconds` while drawing, 0 while it waits for the map to open.
func progress(box: int) -> float:
	if _drawing.has(box):
		return clampf(float(_drawing[box]) / maxf(seconds(), 0.0001), 0.0, 1.0)
	return 0.0 if _entry.has(box) else 1.0


## Called by every `MapHologram.build` with the `explored` and `revealed` boxes
## of `union`, their segments `points` and `dim` and each explored box's own
## `outlines` (`MapWireframe.outlines`). A new union, an empty set or a first set
## starts over with every box shown at once; otherwise each box not seen before
## waits, entered at `ship_at`.
func note(union: BoxUnion, explored: Array[int], revealed: Array[int], points: PackedVector3Array,
		dim: PackedVector3Array, outlines: Dictionary) -> void:
	var fresh: bool = union != _union or explored.is_empty() or _shown.is_empty()
	for box: Variant in _shown:
		fresh = fresh or not explored.has(box)
	_union = union
	_explored = explored.duplicate()
	_revealed = revealed.duplicate()
	_points = points
	_dim = dim
	_outlines = outlines
	_frame = null
	if fresh:
		_shown.clear()
		_entry.clear()
		_drawing.clear()
		for box: int in explored:
			_shown[box] = true
		return
	for box: int in explored:
		if not _shown.has(box) and not _entry.has(box):
			_entry[box] = ship_at


## One frame of `delta` seconds with the map `open` or not. True when the lines
## must be redrawn: a box began, moved on or finished drawing. A close shows
## whatever was drawing; waiting boxes begin on the first open frame at 0.
func advance(open: bool, delta: float) -> bool:
	if not open or seconds() <= 0.0:
		var was_drawing: bool = drawing()
		_settle(_drawing.keys())
		if open:
			_settle(_entry.keys())
		return was_drawing
	var redraw: bool = drawing()
	var done: Array = []
	for box: Variant in _drawing:
		_drawing[box] = float(_drawing[box]) + maxf(delta, 0.0)
		if float(_drawing[box]) >= seconds():
			done.append(box)
	_settle(done)
	for box: Variant in _entry:
		if not _drawing.has(box):
			_drawing[box] = 0.0
			redraw = true
	return redraw


## The map's lines for the last `note` on a map of edge `size_m` in `look`,
## fitted by `fit`: today's `MapShapes.outline` while nothing draws in, else the
## settled boxes, the drawn parts of the rest and, on a revealed map, their dim
## outline beneath. The settled and dim lines are joined from the build's
## outlines when the drawing boxes change, not every frame (#2032; PRF-2).
func mesh(size_m: float, look: Dictionary, fit: Transform3D) -> ArrayMesh:
	if not drawing():
		_frame = null
		return MapShapes.outline(_points, size_m, look, _dim)
	var boxes: Array = _drawing.keys()
	boxes.sort()
	var made_for: Array = [boxes, fit, look]
	if _frame == null or not _same(made_for, _frame_for):
		var under: PackedVector3Array = PackedVector3Array()
		if not _revealed.is_empty():
			under = MapWireframe.joined(_outlines, boxes, _dim)
		_frame = MapShapes.outline_fitted(fit, MapWireframe.joined(_outlines, settled(_explored)), look, under,
			PackedVector3Array())
		_frame_for = made_for
	MapShapes.set_drawing(_frame, fit, partial_segments(), look)
	return _frame


## The boxes of `explored` that are fully drawn now.
func settled(explored: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for box: int in explored:
		if not _drawing.has(box):
			result.append(box)
	return result


## The segments of the boxes drawing in, each cut to its drawn part (level space).
func partial_segments() -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	var boxes: Array = _drawing.keys()
	boxes.sort()
	for box: int in boxes:
		result.append_array(cut(_outlines[box], _union.boxes[box], _entry[box], progress(box)))
	return result


## `segments` (endpoint pairs) of `box` kept up to `fraction` of the way along
## the box's longest side, from the end nearest `entered`. 0 keeps none, 1 all.
static func cut(segments: PackedVector3Array, box: BoxBounds, entered: Vector3, fraction: float) -> PackedVector3Array:
	if fraction >= 1.0:
		return segments
	var result: PackedVector3Array = PackedVector3Array()
	if fraction <= 0.0:
		return result
	var size: Vector3 = box.max_corner - box.min_corner
	var axis: int = size.max_axis_index()
	var length: float = size[axis] * fraction
	var from_low: bool = entered[axis] <= (box.min_corner[axis] + box.max_corner[axis]) * 0.5
	var low: float = box.min_corner[axis] if from_low else box.max_corner[axis] - length
	var high: float = low + length
	for i: int in range(0, segments.size(), 2):
		var a: Vector3 = segments[i]
		var b: Vector3 = segments[i + 1]
		var a_at: float = clampf(a[axis], low, high)
		var b_at: float = clampf(b[axis], low, high)
		if absf(a[axis] - b[axis]) > MapWireframe.EPSILON_M:
			if absf(a_at - b_at) <= MapWireframe.EPSILON_M:
				continue
			a[axis] = a_at
			b[axis] = b_at
		elif a[axis] < low - MapWireframe.EPSILON_M or a[axis] > high + MapWireframe.EPSILON_M:
			continue
		result.append(a)
		result.append(b)
	return result


## Whether a frame made for `made_for` ([drawing boxes, fit, look]) still fits `old`.
static func _same(made_for: Array, old: Array) -> bool:
	return old.size() == 3 and made_for[0] == old[0] and made_for[1] == old[1] and is_same(made_for[2], old[2])


func _settle(boxes: Array) -> void:
	for box: Variant in boxes:
		_drawing.erase(box)
		_entry.erase(box)
		_shown[box] = true
