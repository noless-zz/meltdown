class_name ExitIrisPoint
extends RefCounted

## Where a level's exit iris sits (RUN-3, #1956): on the wall straight behind
## the ship's start, the point where a line from the start, backwards along the
## way the ship faces, leaves the level's boxes. The iris faces the way the ship
## does, into the room.
##
## It is worked out from the walls and the start pose alone, both of which every
## replay already records, so the generator, the validator and the view find the
## same point from the same inputs with no new data to carry or hash (ARC-1,
## ARC-2). The generator puts each start a set distance in front of a wall face
## (`ExitIrisWall`), so for a generated level this is that face's point; the
## validator rejects a level where it is not on a wall.
##
## Whole millimetres in and out, like the start line, so every device rounds the
## same way. A start held by no box has no wall behind it: the point is the
## start itself, where the exit was drawn before #1956.

## Slack when asking whether a box holds a point on its face, millimetres.
const SLACK_MM: float = 0.5


## The iris point for a ship starting at `start_mm` facing `facing_mm` (any
## non-zero length) in `union`.
static func find_mm(union: BoxUnion, start_mm: Vector3i, facing_mm: Vector3i) -> Vector3i:
	if union == null or union.boxes.is_empty() or facing_mm == Vector3i.ZERO:
		return start_mm
	var back: Vector3 = -Vector3(facing_mm).normalized()
	var origin: Vector3 = Vector3(start_mm)
	var mins: Array[Vector3] = []
	var maxs: Array[Vector3] = []
	for box: BoxBounds in union.boxes:
		mins.append((box.min_corner * float(RobotSpawn.SCALE)).round())
		maxs.append((box.max_corner * float(RobotSpawn.SCALE)).round())
	# Walk back box by box: where one box ends, another that holds that point
	# may carry the line on, through an opening. At most one step per box.
	var reached: float = 0.0
	for step: int in mins.size():
		var point: Vector3 = origin + back * reached
		var further: float = reached
		for index: int in mins.size():
			if _holds(mins[index], maxs[index], point):
				further = maxf(further, _leaves(mins[index], maxs[index], origin, back))
		if further <= reached + SLACK_MM:
			break
		reached = further
	if reached <= 0.0:
		return start_mm
	return Vector3i((origin + back * reached).round())


## `find_mm` in metres, for a ship at `start` facing `facing`.
static func find(union: BoxUnion, start: Vector3, facing: Vector3) -> Vector3:
	var start_mm: Vector3i = Vector3i((start * float(RobotSpawn.SCALE)).round())
	var facing_mm: Vector3i = Vector3i((facing.normalized() * float(RobotSpawn.SCALE)).round())
	return Vector3(find_mm(union, start_mm, facing_mm)) / float(RobotSpawn.SCALE)


## The exit of `level` (#1957): its iris point, in metres, as `Sim.exit_point`
## finds it for a ship started at the level's start. The generator aims its
## escape routes and countdowns here, like the simulation's exit rule.
static func of_level(level: LevelDef) -> Vector3:
	if level.union == null:
		return level.start_position()
	return Vector3(find_mm(level.union, level.start_position_mm, level.start_facing_mm)) \
		/ float(RobotSpawn.SCALE)


static func _holds(low: Vector3, high: Vector3, point: Vector3) -> bool:
	for axis: int in 3:
		if point[axis] < low[axis] - SLACK_MM or point[axis] > high[axis] + SLACK_MM:
			return false
	return true


## How far along `back` from `origin` the line leaves the box.
static func _leaves(low: Vector3, high: Vector3, origin: Vector3, back: Vector3) -> float:
	var nearest: float = INF
	for axis: int in 3:
		if absf(back[axis]) < 0.000001:
			continue
		var face: float = high[axis] if back[axis] > 0.0 else low[axis]
		nearest = minf(nearest, (face - origin[axis]) / back[axis])
	return nearest
