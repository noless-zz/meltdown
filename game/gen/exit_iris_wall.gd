class_name ExitIrisWall
extends RefCounted

## The exit iris set into a wall (RUN-3, GEN-3, #1956): how far in front of its
## wall face the generator starts the ship, and the `exit_iris` check that the
## iris point (`ExitIrisPoint`) lies on a solid wall face behind the start with
## room for the whole iris disc. Read from `data/gen/exit_iris.json` (ARC-4):
##
##     {"start_distance_m": 3.0, "wall_tolerance_m": 0.05, "disc_radius_m": 3.0}
##
## `start_distance_m` is how far in front of the iris the ship starts, facing
## away from the wall. `wall_tolerance_m` is how far from a wall face the iris
## point may be and still count as on it. `disc_radius_m` is the iris disc that
## must fit on that face: no part of it may reach past the face's edges or over
## a box behind the wall, which would be an opening, not rock. The generator
## joins modules only where a wall is solid, so every generated start passes;
## the check is what holds it to that (GEN-3).
##
## `gen/` never opens files: `SeedLevel` reads the text and hands it over.
## Whole millimetres throughout, so every device decides alike (ARC-2).

## The check's name, as `LevelValidator.CHECKS` lists it.
const CHECK: String = "exit_iris"
const KEYS: Array[String] = ["start_distance_m", "wall_tolerance_m", "disc_radius_m"]
## Accepted range of each key, inclusive, metres.
const RANGES: Dictionary[String, Array] = {
	"start_distance_m": [1.0, 20.0],
	"wall_tolerance_m": [0.0, 1.0],
	"disc_radius_m": [0.5, 6.0],
}

## The values before #1956 made them data: the start 3 m inside its opening.
var start_distance_mm: int = 3000
var wall_tolerance_mm: int = 50
var disc_radius_mm: int = 3000
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the data file. On failure `error` is set and the defaults stay.
static func parse_json(text: String) -> ExitIrisWall:
	var rules: ExitIrisWall = ExitIrisWall.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		rules.error = "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		return rules
	if typeof(json.data) != TYPE_DICTIONARY:
		rules.error = "top level must be a JSON object"
		return rules
	var data: Dictionary = json.data
	for key: Variant in data:
		if not KEYS.has(key):
			rules.error = "unknown key \"%s\"" % str(key)
			return rules
	var read: Dictionary[String, int] = {}
	for key: String in KEYS:
		if not data.has(key):
			rules.error = "missing key \"%s\"" % key
			return rules
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT or not is_finite(float(value)):
			rules.error = "key \"%s\" must be a number" % key
			return rules
		var allowed: Array = RANGES[key]
		if float(value) < float(allowed[0]) or float(value) > float(allowed[1]):
			rules.error = "key \"%s\" must be %s..%s" % [key, allowed[0], allowed[1]]
			return rules
		read[key] = roundi(float(value) * RobotSpawn.SCALE)
	rules.start_distance_mm = read["start_distance_m"]
	rules.wall_tolerance_mm = read["wall_tolerance_m"]
	rules.disc_radius_mm = read["disc_radius_m"]
	return rules


## Why `level`'s iris is not set into a wall, starting with `CHECK`, or "".
func failure(level: LevelDef) -> String:
	var facing: Vector3i = level.start_facing_mm
	var axis: int = _only_axis(facing)
	if axis < 0:
		return "%s: the start faces %s, off the axes, so no wall lies square behind it" % [CHECK, facing]
	var iris: Vector3i = ExitIrisPoint.find_mm(level.union, level.start_position_mm, facing)
	# The wall is behind the iris, on the far side from the way the ship faces.
	var into_room: int = signi(facing[axis])
	var mins: Array[Vector3i] = []
	var maxs: Array[Vector3i] = []
	for box: BoxBounds in level.union.boxes:
		mins.append(Vector3i((box.min_corner * float(RobotSpawn.SCALE)).round()))
		maxs.append(Vector3i((box.max_corner * float(RobotSpawn.SCALE)).round()))
	var nearest: int = -1
	var front: int = -1
	for index: int in mins.size():
		var face: int = mins[index][axis] if into_room > 0 else maxs[index][axis]
		if not _across(mins[index], maxs[index], iris, axis, 0):
			continue
		var gap: int = absi(face - iris[axis])
		if nearest < 0 or gap < nearest:
			nearest = gap
		if gap <= wall_tolerance_mm and front < 0 and _across(mins[index], maxs[index], iris, axis, disc_radius_mm):
			front = index
	if nearest < 0 or nearest > wall_tolerance_mm:
		return "%s: the iris point %s is %s from a wall face, more than %.2f m" \
				% [CHECK, Vector3(iris) / float(RobotSpawn.SCALE),
				"far" if nearest < 0 else "%.2f m" % (nearest / float(RobotSpawn.SCALE)),
				wall_tolerance_mm / float(RobotSpawn.SCALE)]
	if front < 0:
		return "%s: the iris disc of %.2f m at %s does not fit on its wall face" \
				% [CHECK, disc_radius_mm / float(RobotSpawn.SCALE), Vector3(iris) / float(RobotSpawn.SCALE)]
	var wall: int = iris[axis]
	for index: int in mins.size():
		var behind: bool = mins[index][axis] < wall and maxs[index][axis] > wall - wall_tolerance_mm \
				if into_room > 0 else maxs[index][axis] > wall and mins[index][axis] < wall + wall_tolerance_mm
		if behind and index != front and _disc_meets(mins[index], maxs[index], iris, axis):
			return "%s: the iris disc at %s reaches into an opening of box %d" \
					% [CHECK, Vector3(iris) / float(RobotSpawn.SCALE), index]
	return ""


## The one axis `facing` lies along, or -1 when it lies along none or several.
static func _only_axis(facing: Vector3i) -> int:
	var found: int = -1
	for axis: int in 3:
		if facing[axis] != 0:
			if found >= 0:
				return -1
			found = axis
	return found


## Whether the box spans `point` widened by `margin` on the two axes other than
## `axis`.
static func _across(low: Vector3i, high: Vector3i, point: Vector3i, axis: int, margin: int) -> bool:
	for side: int in 3:
		if side != axis and (point[side] - margin < low[side] or point[side] + margin > high[side]):
			return false
	return true


## Whether the iris disc, round `point` across `axis`, overlaps the box's
## outline on the other two axes (more than touching it).
func _disc_meets(low: Vector3i, high: Vector3i, point: Vector3i, axis: int) -> bool:
	var squared: int = 0
	for side: int in 3:
		if side == axis:
			continue
		var gap: int = maxi(maxi(low[side] - point[side], 0), point[side] - high[side])
		squared += gap * gap
	return squared < disc_radius_mm * disc_radius_mm
