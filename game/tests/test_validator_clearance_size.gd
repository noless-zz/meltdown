extends RefCounted

## Keeps `gen/level_validator.gd` and `core/opening_clearance.gd` under 260 lines
## (#2128), since each generator or meltdown change adds a check, and checks that
## what moved to `LevelValidatorOpenings` and `OpeningClearancePoints` is still
## reached through `LevelValidator` and `OpeningClearance`. A file of its own so
## the existing validator and clearance tests keep their tests as they were.

const MAX_LINES: int = 260
const PATHS: Array[String] = ["res://gen/level_validator.gd", "res://core/opening_clearance.gd"]


func test_validator_and_clearance_stay_under_260_lines() -> String:
	for path: String in PATHS:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_level_validator_still_answers_for_its_helpers() -> String:
	if not (LevelValidator.new() is LevelValidatorOpenings):
		return "LevelValidator no longer extends LevelValidatorOpenings"
	var a: BoxBounds = BoxBounds.new(Vector3(0, 0, 0), Vector3(10, 4, 6))
	var b: BoxBounds = BoxBounds.new(Vector3(8, 1, 1), Vector3(20, 3, 5))
	var shared: Vector3 = LevelValidator.shared_size(a, b)
	if shared != Vector3(2, 2, 4):
		return "shared_size gives %s" % shared
	var widths: Vector2 = LevelValidator.opening_widths(a, b, shared)
	if widths != Vector2(2, 4):
		return "opening_widths gives %s" % widths
	var links: Array[Array] = [[1], [0], []]
	if LevelValidator._unreached(0, links) != [2]:
		return "_unreached no longer finds the lone box"
	if LevelValidator.lips_close(a, b, null, 0.5):
		return "lips_close closes an opening with no lips"
	return ""


func test_opening_clearance_still_answers_for_its_points() -> String:
	if not (OpeningClearance.new() is OpeningClearancePoints):
		return "OpeningClearance no longer extends OpeningClearancePoints"
	if OpeningClearance.SLACK_MM2 != 0.001 or OpeningClearance.EDGE_SLACK_MM != 0.000001:
		return "the slack constants are not reached through OpeningClearance"
	var debris: MeltdownDebris = MeltdownDebris.parse_json(
			"[{\"position\": [10, 2, 3], \"radius\": 1.5, \"after_seconds\": 1}]")
	if debris.error != "":
		return "debris does not parse: %s" % debris.error
	debris.elapsed_ticks = 60
	var low: Vector3i = Vector3i(0, 0, 0)
	var high: Vector3i = Vector3i(10000, 4000, 6000)
	var far_low: Vector3i = Vector3i(8000, 0, 0)
	var far_high: Vector3i = Vector3i(20000, 4000, 6000)
	# A sphere of 1.5 m in the middle of a 4 x 6 m opening leaves room beside it
	# for a 0.5 m ship, and none for a 1.5 m one.
	if OpeningClearance.blocked(low, high, far_low, far_high, debris, 500):
		return "a small ship is blocked beside the sphere"
	if not OpeningClearance.blocked(low, high, far_low, far_high, debris, 1500):
		return "a large ship gets past the sphere"
	return ""
