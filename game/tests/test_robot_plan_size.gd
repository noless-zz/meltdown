extends RefCounted

## Keeps `gen/robot_plan.gd` under 260 lines (#2146), since each mine theme
## brings its own robot mix (GEN-4, DEV-1), and checks that the reading moved
## to `RobotPlanRead` is still reached through `RobotPlan`. A file of its own so
## `test_robot_plan_depth.gd` keeps its tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://gen/robot_plan.gd"


func test_robot_plan_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_robot_plan_still_answers_for_its_reading() -> String:
	var plan: RobotPlan = RobotPlan.new()
	if not plan is RobotPlanRead:
		return "RobotPlan no longer extends RobotPlanRead"
	if RobotPlan.FIRST_LEVEL_KEY != "first_level" or RobotPlan.KEYS.size() != 8:
		return "the plan's keys changed in the move"
	if not is_equal_approx(RobotPlan.MAX_DISTANCE_M, 10000.0):
		return "the furthest distance changed in the move"
	var counts: Array[int] = []
	if RobotPlan._read_count(3.0, "max_per_module", 1, counts) != "" or counts != [3]:
		return "RobotPlan._read_count no longer reads a whole number"
	if RobotPlan._read_count(0.5, "max_per_module", 1, counts) == "":
		return "RobotPlan._read_count accepted a fraction"
	var distances: Array[int] = []
	if RobotPlan._read_distance(2.5, "min_start_distance", distances) != "" \
			or distances != [roundi(2.5 * RobotSpawn.SCALE)]:
		return "RobotPlan._read_distance read 2.5 m as %s" % str(distances)
	if plan.max_per_module != 1 or plan.depth != 1 or plan.error != "":
		return "a new plan's defaults changed in the move"
	return ""
