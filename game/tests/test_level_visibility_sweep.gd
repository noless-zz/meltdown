extends RefCounted

## Room-and-portal visibility on generated levels (#1364, GFX-3, PRF-2): nothing
## hidden can be seen, since a brute-force walk of sight lines from sample eyes
## finds every box a line passes through drawn. A file of its own (#2147) so
## `test_level_visibility.gd` stays under 300 lines; the hand-built rooms and
## the settings are tested there, and its `_looking` is used here.

const Visibility := preload("res://tests/test_level_visibility.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const SEEDS: Array[int] = [11, 4242, 90210]
const G2_FILE: String = "res://data/levels/g2_level.json"
## Sight lines per eye: a grid this many across the window each way.
const RAYS_ACROSS: int = 9
## Sight lines aimed at random points inside each box, per eye.
const TARGETS_PER_BOX: int = 6
const EYES_PER_LEVEL: int = 24

static var _levels: Levels = null


func test_generated_levels_hide_nothing_that_can_be_seen() -> String:
	var settings: Dictionary = LevelVisibility.DEFAULTS.duplicate()
	# No margin: the search itself must be sound for the exact eye.
	settings["margin_m"] = 0.0
	var unions: Array[BoxUnion] = [LevelDef.parse_json(FileAccess.get_file_as_string(G2_FILE)).union]
	for level_seed: int in SEEDS:
		unions.append(_generated(level_seed))
	var drawn: int = 0
	var possible: int = 0
	for which: int in unions.size():
		var union: BoxUnion = unions[which]
		if union.boxes.size() < 3:
			return "level %d has %d boxes" % [which, union.boxes.size()]
		var visibility: LevelVisibility = LevelVisibility.new(union)
		var random: RandomNumberGenerator = RandomNumberGenerator.new()
		random.seed = 1364 + which
		for sample: int in EYES_PER_LEVEL:
			var box_index: int = random.randi_range(0, union.boxes.size() - 1)
			var eye: Vector3 = _point_in(union.boxes[box_index], random)
			var direction: Vector3 = Vector3(random.randf_range(-1, 1), random.randf_range(-1, 1),
					random.randf_range(-1, 1))
			if direction.length() < 0.1:
				direction = Vector3.FORWARD
			var basis: Basis = Visibility._looking(direction)
			var flags: Array[bool] = visibility.visible(eye, basis, settings)
			if not flags[box_index]:
				return "level %d: the eye's own box %d is hidden" % [which, box_index]
			for seen: int in _seen_by_rays(union, eye, basis, settings, random):
				if not flags[seen]:
					return "level %d: box %d is hidden but a sight line from %s reaches it" % [which, seen, eye]
			drawn += flags.count(true)
			possible += flags.size()
	if drawn >= possible:
		return "culling hid no box from any sample eye"
	return ""


func _generated(level_seed: int) -> BoxUnion:
	if _levels == null:
		_levels = Levels.new()
	return _levels.level_of(_levels.generate(level_seed)).union


## A point at least 0.2 m inside `box` (its centre when it is thinner).
static func _point_in(box: BoxBounds, random: RandomNumberGenerator) -> Vector3:
	var point: Vector3 = Vector3.ZERO
	for axis: int in 3:
		var low: float = box.min_corner[axis] + 0.2
		var high: float = box.max_corner[axis] - 0.2
		point[axis] = random.randf_range(low, high) if high > low else (box.min_corner[axis] + box.max_corner[axis]) * 0.5
	return point


## Every box a sight line passes through before it leaves the union, over a
## grid of lines across the view window. Exact: each box is open along a line
## for an interval, and the line is clear while those intervals join up.
static func _seen_by_rays(union: BoxUnion, eye: Vector3, basis: Basis, settings: Dictionary,
		random: RandomNumberGenerator) -> Array[int]:
	var tw: float = float(settings["tan_half_width"])
	var th: float = float(settings["tan_half_height"])
	var directions: Array[Vector3] = []
	for i: int in RAYS_ACROSS:
		for j: int in RAYS_ACROSS:
			var x: float = lerpf(-tw, tw, (float(i) + 0.5) / RAYS_ACROSS)
			var y: float = lerpf(-th, th, (float(j) + 0.5) / RAYS_ACROSS)
			directions.append(basis * Vector3(x, y, -1.0))
	# Lines aimed into every box too, where a grid would pass between openings.
	for box: BoxBounds in union.boxes:
		for target: int in TARGETS_PER_BOX:
			var local: Vector3 = basis.inverse() * (_point_in(box, random) - eye)
			if local.z < 0.0 and absf(local.x / local.z) <= tw and absf(local.y / local.z) <= th:
				directions.append(basis * local)
	var seen: Array[int] = []
	for direction: Vector3 in directions:
		for index: int in _boxes_along(union, eye, direction):
			if not seen.has(index):
				seen.append(index)
	return seen


static func _boxes_along(union: BoxUnion, eye: Vector3, direction: Vector3) -> Array[int]:
	var spans: Array[Vector3] = []  # (enter, leave, box)
	for index: int in union.boxes.size():
		var box: BoxBounds = union.boxes[index]
		var enter: float = -INF
		var leave: float = INF
		for axis: int in 3:
			if absf(direction[axis]) < 1e-9:
				if eye[axis] <= box.min_corner[axis] or eye[axis] >= box.max_corner[axis]:
					enter = INF
				continue
			var a: float = (box.min_corner[axis] - eye[axis]) / direction[axis]
			var b: float = (box.max_corner[axis] - eye[axis]) / direction[axis]
			enter = maxf(enter, minf(a, b))
			leave = minf(leave, maxf(a, b))
		if leave > enter + 1e-6 and leave > 0.0:
			spans.append(Vector3(enter, leave, index))
	var reach: float = 0.0
	var grew: bool = true
	while grew:
		grew = false
		for span: Vector3 in spans:
			if span.x < reach - 1e-6 and span.y > reach:
				reach = span.y
				grew = true
	var result: Array[int] = []
	for span: Vector3 in spans:
		if span.x < reach - 1e-4 and span.y > 1e-4:
			result.append(int(span.z))
	return result
