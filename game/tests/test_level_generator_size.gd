extends RefCounted

## Keeps `core/level_def.gd` and `gen/mine_generator.gd` under 260 lines
## (#2075), since every generator change touches them, and checks that the
## names moved to `LevelDefBoxes` and `MineGeneratorBoxes` are still reached
## through the original classes. A file of its own so `test_level_def.gd` and
## the generator tests keep their tests as they were.

const MAX_LINES: int = 260
const FILES: Array[String] = ["res://core/level_def.gd", "res://gen/mine_generator.gd"]


func test_level_def_and_mine_generator_stay_under_260_lines() -> String:
	for path: String in FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_level_def_still_answers_for_its_boxes() -> String:
	var level: LevelDef = LevelDef.new()
	if not (level is LevelDefBoxes):
		return "LevelDef no longer extends LevelDefBoxes"
	if LevelDef.MIN_OVERLAP_M != 2.0 or LevelDef.BOX_KEYS != ["min", "max"]:
		return "the moved constants are not reached through LevelDef"
	var a: BoxBounds = BoxBounds.new(Vector3(0, 0, 0), Vector3(10, 10, 10))
	var b: BoxBounds = BoxBounds.new(Vector3(8, 0, 0), Vector3(20, 10, 10))
	var c: BoxBounds = BoxBounds.new(Vector3(9, 0, 0), Vector3(20, 10, 10))
	if not LevelDef.joined(a, b) or LevelDef.joined(a, c):
		return "LevelDef.joined changed: 2 m overlap must join, 1 m must not"
	if LevelDef._check_keys({"min": 1, "max": 2, "x": 3}, ["min", "max"]) != "unknown key \"x\"":
		return "LevelDef._check_keys changed"
	var parsed: LevelDef = LevelDef.parse_json(JSON.stringify({
		"boxes": [{"min": [0, 0, 0], "max": [10, 10, 10]}, {"min": [8, 0, 0], "max": [20, 10, 10]}],
		"start": {"position": [5, 5, 5], "facing": [0, 0, -1]}, "robots": []}))
	if parsed.error != "" or parsed.union.boxes.size() != 2 or parsed.neighbours(0) != [1]:
		return "a two-box level no longer reads: %s" % parsed.error
	return ""


func test_mine_generator_still_answers_for_its_boxes() -> String:
	var generator: MineGenerator = MineGenerator.new()
	if not (generator is MineGeneratorBoxes):
		return "MineGenerator no longer extends MineGeneratorBoxes"
	if MineGenerator.DOOR_DEPTH_MM != 3000:
		return "MineGenerator.DOOR_DEPTH_MM is not reached through MineGenerator"
	if not MineGenerator.overlaps(Vector3i.ZERO, Vector3i(10, 10, 10), Vector3i(5, 5, 5), Vector3i(20, 20, 20)) \
			or MineGenerator.overlaps(Vector3i.ZERO, Vector3i(10, 10, 10), Vector3i(10, 0, 0), Vector3i(20, 10, 10)):
		return "MineGenerator.overlaps changed: sharing volume overlaps, touching does not"
	generator.add_box(Vector3i(-1000, -2000, -3000), Vector3i(1000, 2000, 3000))
	if generator.min_mm != [Vector3i(-1000, -2000, -3000)] or generator.union.boxes.size() != 1 \
			or generator.union.boxes[0].max_corner != Vector3(1, 2, 3):
		return "MineGenerator.add_box no longer fills min_mm, max_mm and union"
	return ""
