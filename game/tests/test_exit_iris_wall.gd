extends RefCounted

## The exit iris set into a wall behind the start (#1956, RUN-3, GEN-3, ARC-1,
## ARC-2): `ExitIrisPoint` finds the wall point straight behind the start,
## `ExitIrisWall` reads its data file and rejects an iris off a wall, too big
## for its face or over an opening, and the generator starts the ship the data
## file's distance in front of its opening's face. The 1,000-seed sweep in
## `test_level_validator.gd` runs the check on every seed it builds.

const SeedSweep := preload("res://tests/seed_sweep.gd")
## Seeds built again at every depth of the run curve (`run.json`'s cap).
const DEPTH_SEEDS: int = 12
const DEEPEST: int = 8


func _box(low: Vector3, high: Vector3) -> BoxBounds:
	return BoxBounds.new(low, high)


## A level of `boxes` with the start at `start_mm` facing `facing_mm`.
func _level(boxes: Array[BoxBounds], start_mm: Vector3i, facing_mm: Vector3i) -> LevelDef:
	var level: LevelDef = LevelDef.new()
	level.union = BoxUnion.new(boxes)
	level.start_position_mm = start_mm
	level.start_facing_mm = facing_mm
	return level


func _rules() -> ExitIrisWall:
	return ExitIrisWall.parse_json(SeedLevel.read_text(SeedLevel.EXIT_IRIS_FILE))


func test_the_point_is_on_the_wall_straight_behind_the_start() -> String:
	var union: BoxUnion = BoxUnion.new([_box(Vector3(-5, -5, -40), Vector3(5, 5, 0))])
	var found: Vector3i = ExitIrisPoint.find_mm(union, Vector3i(1000, -2000, -3000), Vector3i(0, 0, -1000))
	if found != Vector3i(1000, -2000, 0):
		return "facing -z from z = -3 m, the iris is at %s, not on the z = 0 wall" % found
	var sideways: Vector3i = ExitIrisPoint.find_mm(union, Vector3i(0, 0, -10000), Vector3i(1000, 0, 0))
	if sideways != Vector3i(-5000, 0, -10000):
		return "facing +x, the iris is at %s, not on the x = -5 m wall" % sideways
	var metres: Vector3 = ExitIrisPoint.find(union, Vector3(1, -2, -3), Vector3(0, 0, -2))
	return "" if metres.is_equal_approx(Vector3(1, -2, 0)) else "in metres: %s" % metres


func test_the_point_follows_the_line_through_an_opening_to_the_wall_beyond() -> String:
	var union: BoxUnion = BoxUnion.new([_box(Vector3(-5, -5, -20), Vector3(5, 5, 0)),
		_box(Vector3(-3, -3, -1), Vector3(3, 3, 12))])
	var found: Vector3i = ExitIrisPoint.find_mm(union, Vector3i(0, 0, -3000), Vector3i(0, 0, -1000))
	return "" if found == Vector3i(0, 0, 12000) else "through the opening the iris is at %s, not z = 12 m" % found


func test_a_start_outside_every_box_keeps_the_point_at_the_start() -> String:
	var union: BoxUnion = BoxUnion.new([_box(Vector3(-5, -5, -5), Vector3(5, 5, 5))])
	var start: Vector3i = Vector3i(0, 0, 9000)
	var found: Vector3i = ExitIrisPoint.find_mm(union, start, Vector3i(0, 0, -1000))
	var empty: Vector3i = ExitIrisPoint.find_mm(BoxUnion.new(), start, Vector3i(0, 0, -1000))
	return "" if found == start and empty == start else "outside: %s, no boxes: %s" % [found, empty]


func test_the_data_file_is_read_and_bad_files_name_the_key() -> String:
	var rules: ExitIrisWall = _rules()
	if rules.error != "" or rules.start_distance_mm != 3000 or rules.wall_tolerance_mm != 50 \
			or rules.disc_radius_mm != 3000:
		return "exit_iris.json read as %d, %d, %d (%s)" \
				% [rules.start_distance_mm, rules.wall_tolerance_mm, rules.disc_radius_mm, rules.error]
	var cases: Dictionary = {
		"[]": "top level",
		"{\"start_distance_m\": 3, \"wall_tolerance_m\": 0.05}": "missing key \"disc_radius_m\"",
		"{\"start_distance_m\": 3, \"wall_tolerance_m\": 0.05, \"disc_radius_m\": 3, \"x\": 1}": "unknown key \"x\"",
		"{\"start_distance_m\": 0.2, \"wall_tolerance_m\": 0.05, \"disc_radius_m\": 3}": "\"start_distance_m\" must be",
		"{\"start_distance_m\": 3, \"wall_tolerance_m\": \"a\", \"disc_radius_m\": 3}": "\"wall_tolerance_m\" must be a number",
	}
	for text: String in cases:
		var bad: ExitIrisWall = ExitIrisWall.parse_json(text)
		if not bad.error.contains(cases[text]):
			return "%s gave \"%s\"" % [text, bad.error]
	var broken: SeedLevel = SeedLevel.load_inputs("", {SeedLevel.EXIT_IRIS_FILE: "{}"})
	if not broken.error.begins_with("exit_iris.json: "):
		return "a broken exit_iris.json gave the loader \"%s\"" % broken.error
	return ""


func test_an_iris_flush_in_a_solid_wall_passes() -> String:
	var level: LevelDef = _level([_box(Vector3(-5, -5, -40), Vector3(5, 5, 0))],
		Vector3i(0, 0, -3000), Vector3i(0, 0, -1000))
	var problem: String = _rules().failure(level)
	return "" if problem == "" else problem


func test_an_iris_off_every_wall_fails() -> String:
	var level: LevelDef = _level([_box(Vector3(-5, -5, -5), Vector3(5, 5, 5))],
		Vector3i(0, 0, 9000), Vector3i(0, 0, -1000))
	var problem: String = _rules().failure(level)
	return "" if problem.begins_with("exit_iris: ") and problem.contains("from a wall face") else "off the wall: \"%s\"" % problem


func test_a_disc_wider_than_its_wall_face_fails() -> String:
	var level: LevelDef = _level([_box(Vector3(-2, -5, -40), Vector3(2, 5, 0))],
		Vector3i(0, 0, -3000), Vector3i(0, 0, -1000))
	var problem: String = _rules().failure(level)
	return "" if problem.contains("does not fit on its wall face") else "a 4 m wide face: \"%s\"" % problem


func test_a_disc_reaching_over_an_opening_fails() -> String:
	# Box 1 opens off box 0's end wall 2 m to the side of the iris: inside its 3 m disc.
	var level: LevelDef = _level([_box(Vector3(-10, -10, -40), Vector3(10, 10, 0)),
		_box(Vector3(2, -2, -1), Vector3(8, 2, 10))], Vector3i(0, 0, -3000), Vector3i(0, 0, -1000))
	var problem: String = _rules().failure(level)
	if not problem.contains("reaches into an opening of box 1"):
		return "an opening 2 m off the iris: \"%s\"" % problem
	# Moved 3 m off, it only touches the disc's edge, and solid rock between passes.
	level.union = BoxUnion.new([_box(Vector3(-10, -10, -40), Vector3(10, 10, 0)),
		_box(Vector3(3, -2, -1), Vector3(8, 2, 10)), _box(Vector3(-2, -2, 1), Vector3(2, 2, 10))])
	problem = _rules().failure(level)
	return "" if problem == "" else "an opening 3 m off and a tunnel behind 1 m of rock: \"%s\"" % problem


func test_a_start_facing_off_the_axes_fails() -> String:
	var level: LevelDef = _level([_box(Vector3(-10, -10, -40), Vector3(10, 10, 0))],
		Vector3i(0, 0, -3000), Vector3i(0, 707, -707))
	var problem: String = _rules().failure(level)
	return "" if problem.contains("off the axes") else "a slanted start: \"%s\"" % problem


func test_the_validator_lists_and_runs_the_check_only_when_given_rules() -> String:
	if LevelValidator.CHECKS.find(ExitIrisWall.CHECK) != LevelValidator.CHECKS.find("start") + 1:
		return "CHECKS: %s" % [LevelValidator.CHECKS]
	var level: LevelDef = _level([_box(Vector3(-2, -5, -40), Vector3(2, 5, 0))],
		Vector3i(0, 0, -3000), Vector3i(0, 0, -1000))
	var validator: LevelValidator = SeedSweep.load_validator()
	var without: Array[String] = validator.validate(level, 1.0, false)
	validator.exit_iris = _rules()
	var with: Array[String] = validator.validate(level, 1.0, false)
	if without.any(func(message: String) -> bool: return message.begins_with("exit_iris")):
		return "without rules the validator still checked the iris: %s" % [without]
	if not with.any(func(message: String) -> bool: return message.begins_with("exit_iris")):
		return "with rules the validator let a 4 m face pass: %s" % [with]
	return ""


func test_a_generated_start_stands_the_data_distance_in_front_of_its_opening() -> String:
	var inputs: SeedLevel = SeedLevel.load_inputs()
	if inputs.validator.exit_iris != inputs.exit_iris:
		return "the loader did not hand the validator the iris rules"
	for level_seed: int in [0, 42, 43]:
		var generator: MineGenerator = inputs.generate(level_seed)
		var level: LevelDef = inputs.level_of(generator)
		var opening: ModuleConnector = generator.open_connectors[0]
		var iris: Vector3i = ExitIrisPoint.find_mm(level.union, level.start_position_mm, level.start_facing_mm)
		if iris != opening.position_mm:
			return "seed %d: the iris is at %s, its opening's face at %s" % [level_seed, iris, opening.position_mm]
		var away: Vector3i = level.start_position_mm - iris
		if away != level.start_facing_mm * 3:
			return "seed %d: the start is %s from the iris, facing %s" % [level_seed, away, level.start_facing_mm]
		if inputs.exit_iris.failure(level) != "":
			return "seed %d: %s" % [level_seed, inputs.exit_iris.failure(level)]
	var farther: SeedLevel = SeedLevel.load_inputs("", {SeedLevel.EXIT_IRIS_FILE:
		"{\"start_distance_m\": 5, \"wall_tolerance_m\": 0.05, \"disc_radius_m\": 3}"})
	var moved: LevelDef = farther.level_of(farther.generate(42))
	var gap: Vector3i = moved.start_position_mm - ExitIrisPoint.find_mm(moved.union,
		moved.start_position_mm, moved.start_facing_mm)
	return "" if gap == moved.start_facing_mm * 5 else "at 5 m in the data the start is %s from the iris" % gap


func test_the_iris_holds_at_every_depth_of_the_run_curve() -> String:
	var inputs: SeedLevel = SeedLevel.load_inputs()
	for level_seed: int in DEPTH_SEEDS:
		var generator: MineGenerator = inputs.generate(level_seed)
		var first: Vector3i = Vector3i.ZERO
		for depth: int in range(1, DEEPEST + 1):
			var level: LevelDef = inputs.level_of(generator, 1.0, depth)
			var problem: String = inputs.exit_iris.failure(level)
			if problem != "":
				return "seed %d at depth %d: %s" % [level_seed, depth, problem]
			var iris: Vector3i = ExitIrisPoint.find_mm(level.union, level.start_position_mm, level.start_facing_mm)
			if depth == 1:
				first = iris
			elif iris != first:
				return "seed %d: the iris moved from %s to %s at depth %d" % [level_seed, first, iris, depth]
	return ""


func test_the_same_seed_puts_the_iris_in_the_same_place() -> String:
	var a: SeedLevel = SeedLevel.load_inputs()
	var b: SeedLevel = SeedLevel.load_inputs()
	for level_seed: int in [5, 77]:
		var one: LevelDef = a.level_of(a.generate(level_seed))
		var two: LevelDef = b.level_of(b.generate(level_seed))
		var first: Vector3i = ExitIrisPoint.find_mm(one.union, one.start_position_mm, one.start_facing_mm)
		var second: Vector3i = ExitIrisPoint.find_mm(two.union, two.start_position_mm, two.start_facing_mm)
		if first != second:
			return "seed %d: %s then %s" % [level_seed, first, second]
	return ""
