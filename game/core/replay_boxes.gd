class_name ReplayBoxes
extends RefCounted

## The walls a replay's ships fly inside: every box of the level, in order, in
## whole millimetres so the text stays exact (#2074). A file of its own so
## `Replay` stays under 260 lines while new inputs and lines keep arriving;
## `Replay` extends it, so every name below is still reached as before.

## Whether the run has walls; if so, the first box's corners in millimetres.
var has_box: bool = false
var box_min_mm: Vector3i = Vector3i.ZERO
var box_max_mm: Vector3i = Vector3i.ZERO
## Corners of every box in order, in millimetres. Change them with `set_box`,
## `add_box` or `set_boxes`.
var box_mins_mm: Array[Vector3i] = []
var box_maxs_mm: Array[Vector3i] = []


## Gives the run walls of one box, from corners in millimetres, replacing any
## boxes it had.
func set_box(min_mm: Vector3i, max_mm: Vector3i) -> void:
	box_mins_mm.clear()
	box_maxs_mm.clear()
	add_box(min_mm, max_mm)


## Adds a box after the run's other boxes, from corners in millimetres.
func add_box(min_mm: Vector3i, max_mm: Vector3i) -> void:
	box_mins_mm.append(min_mm)
	box_maxs_mm.append(max_mm)
	has_box = true
	box_min_mm = box_mins_mm[0]
	box_max_mm = box_maxs_mm[0]


## Gives the run walls of every box in order, `mins_mm[i]` and `maxs_mm[i]`
## being the corners of box i in millimetres. Returns false, changing nothing,
## unless both lists hold the same number of boxes, at least one.
func set_boxes(mins_mm: Array[Vector3i], maxs_mm: Array[Vector3i]) -> bool:
	if mins_mm.is_empty() or mins_mm.size() != maxs_mm.size():
		return false
	box_mins_mm.clear()
	box_maxs_mm.clear()
	for index: int in mins_mm.size():
		add_box(mins_mm[index], maxs_mm[index])
	return true


## The first box of the walls, or null without a box line.
func bounds() -> BoxBounds:
	if not has_box:
		return null
	return ReplayBoxLine.box(box_mins_mm[0], box_maxs_mm[0])


## Every box of the walls, in order, or null without a box line.
func walls() -> BoxUnion:
	if not has_box:
		return null
	return ReplayBoxLine.union(box_mins_mm, box_maxs_mm)
