class_name LevelDefBoxes
extends RefCounted

## A level's walls as `LevelDef` reads and checks them: the boxes, when two of
## them are joined, and that every box is reached from box 0. Separate from
## `LevelDef` (#2075) so the level file's other keys have room to grow without
## the file passing 300 lines; `LevelDef` extends it, so `LevelDef.joined`,
## `LevelDef.MIN_OVERLAP_M` and `LevelDef._check_keys` keep working for callers.

const BOX_KEYS: Array[String] = ["min", "max"]
## Two boxes are joined when they overlap by at least this much on every axis:
## the opening between them is at least this wide both ways, and each reaches
## this far into the other across the shared face.
const MIN_OVERLAP_M: float = 2.0

## The level's walls; empty when the text was rejected.
var union: BoxUnion = BoxUnion.new()


## True if boxes `a` and `b` overlap by at least `MIN_OVERLAP_M` on every axis.
static func joined(a: BoxBounds, b: BoxBounds) -> bool:
	for axis: int in 3:
		var overlap: float = minf(a.max_corner[axis], b.max_corner[axis]) \
				- maxf(a.min_corner[axis], b.min_corner[axis])
		if overlap < MIN_OVERLAP_M:
			return false
	return true


## Indices of the boxes joined to box `index`, lowest first.
func neighbours(index: int) -> Array[int]:
	var found: Array[int] = []
	for other: int in union.boxes.size():
		if other != index and joined(union.boxes[index], union.boxes[other]):
			found.append(other)
	return found


func _read_boxes(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		return "key \"boxes\" must be a non-empty list"
	var entries: Array = value
	var boxes: Array[BoxBounds] = []
	for index: int in entries.size():
		var what: String = "box %d" % index
		if typeof(entries[index]) != TYPE_DICTIONARY:
			return "%s: must be a JSON object" % what
		var entry: Dictionary = entries[index]
		var problem: String = _check_keys(entry, BOX_KEYS)
		var read: Array[Vector3i] = []
		if problem == "":
			problem = RobotSpawn.read_mm(entry["min"], "min", read)
		if problem == "":
			problem = RobotSpawn.read_mm(entry["max"], "max", read)
		if problem != "":
			return "%s: %s" % [what, problem]
		for axis: int in 3:
			if read[0][axis] >= read[1][axis]:
				return "%s: min must be below max on every axis" % what
		var scale: float = float(RobotSpawn.SCALE)
		boxes.append(BoxBounds.new(Vector3(read[0]) / scale, Vector3(read[1]) / scale))
	union = BoxUnion.new(boxes)
	return ""


## Every box reachable from box 0 through joined boxes, visited in index order.
func _check_connected() -> String:
	var reached: Array[bool] = []
	reached.resize(union.boxes.size())
	reached.fill(false)
	reached[0] = true
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var index: int = queue.pop_front()
		for other: int in neighbours(index):
			if not reached[other]:
				reached[other] = true
				queue.append(other)
	for index: int in reached.size():
		if not reached[index]:
			return "box %d: not connected to box 0" % index
	return ""


## "" or the first unknown key, then the first missing one, in `keys` order.
## Keys in `optional` may appear but need not.
static func _check_keys(data: Dictionary, keys: Array[String],
		optional: Array[String] = []) -> String:
	for key: Variant in data:
		if not keys.has(key) and not optional.has(key):
			return "unknown key \"%s\"" % str(key)
	for key: String in keys:
		if not data.has(key):
			return "missing key \"%s\"" % key
	return ""
