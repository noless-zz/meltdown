class_name OpeningGraphWalk
extends RefCounted

## The boxes and openings of an `OpeningGraph` and the walk that asks whether
## the start can be reached from the reactor through the openings left open.
## `OpeningGraph` fills these fields when it is built and adds the debris
## questions (which openings an entry nears, blocks or splits); the walk only
## reads them. Apart so `opening_graph.gd` stays under 260 lines (#2079,
## DEV-1); `OpeningGraph` extends it, so `connected` is still the graph's own.

var _mins: Array[Vector3i] = []
var _maxs: Array[Vector3i] = []
## The two boxes of each opening.
var _firsts: Array[int] = []
var _seconds: Array[int] = []
var _from_boxes: Array[int] = []
var _to_boxes: Array[int] = []
## The openings of each box, lowest first.
var _by_box: Array[Array] = []
## The centre of each opening's shared region.
var _centres: Array[Vector3i] = []
## The reactor and the exit iris behind the start (#1957), rounded to millimetres.
var _from_mm: Vector3i = Vector3i.ZERO
var _to_mm: Vector3i = Vector3i.ZERO


## True when the start can be reached from the reactor through the openings
## not marked in `closed` (one flag per opening), with the boxes split by
## `splits` (as `splits_by` gives them, in any order).
func connected(closed: Array[bool], splits: Array[Vector4i] = []) -> bool:
	if _from_boxes.is_empty() or _to_boxes.is_empty():
		return false
	if splits.is_empty():
		return _boxes_connected(closed)
	var cuts: Array[Array] = []
	for box: int in _mins.size():
		var none: Array[Vector3i] = []
		cuts.append(none)
	for split: Vector4i in splits:
		cuts[split.x].append(Vector3i(split.y, split.z, split.w))
	# A node is a part of a box: (box, part along x, y, z).
	var reached: Dictionary[Vector4i, bool] = {}
	var queue: Array[Vector4i] = []
	for box: int in _from_boxes:
		var node: Vector4i = _node(cuts, box, _from_mm)
		if not reached.has(node):
			reached[node] = true
			queue.append(node)
	var goals: Dictionary[Vector4i, bool] = {}
	for box: int in _to_boxes:
		goals[_node(cuts, box, _to_mm)] = true
	while not queue.is_empty():
		var node: Vector4i = queue.pop_back()
		if goals.has(node):
			return true
		for k: int in _by_box[node.x]:
			if closed[k] or _node(cuts, node.x, _centres[k]) != node:
				continue
			var other: int = _seconds[k] if _firsts[k] == node.x else _firsts[k]
			var next: Vector4i = _node(cuts, other, _centres[k])
			if not reached.has(next):
				reached[next] = true
				queue.append(next)
	return false


## `connected` with no box split, where every part is the whole box: the walk
## over boxes it always was, kept apart since it runs for most levels and the
## sweep's time is watched.
func _boxes_connected(closed: Array[bool]) -> bool:
	var reached: Array[bool] = []
	reached.resize(_mins.size())
	reached.fill(false)
	var queue: Array[int] = _from_boxes.duplicate()
	for box: int in queue:
		reached[box] = true
	while not queue.is_empty():
		var box: int = queue.pop_back()
		if _to_boxes.has(box):
			return true
		for k: int in _by_box[box]:
			if closed[k]:
				continue
			var other: int = _seconds[k] if _firsts[k] == box else _firsts[k]
			if not reached[other]:
				reached[other] = true
				queue.append(other)
	return false


## The part of box `box` that `point_mm` lies in, as (box, part along x, y, z):
## `BoxSplit.part`, which takes a typed list, so it is called only for a box
## that has splits; every other box is all part zero.
static func _node(cuts: Array[Array], box: int, point_mm: Vector3i) -> Vector4i:
	if cuts[box].is_empty():
		return Vector4i(box, 0, 0, 0)
	var part: Vector3i = BoxSplit.part(cuts[box], point_mm)
	return Vector4i(box, part.x, part.y, part.z)
