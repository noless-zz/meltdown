extends RefCounted

## The m6 `robot_brackets` step and its `robot_brackets_shown` check (#2446,
## CMB-3, CMB-6, DEV-6, decision record 0005): the step is listed with the check,
## and the check's verdicts on the brackets' counts.

const CHECK_SCRIPT: String = "res://acceptance/checks/robot_brackets_check.gd"
const PART_PATH: String = "res://acceptance/suites/m6/ship.json"


static func _judge(brackets: RobotBrackets, robots: int) -> Array:
	return (load(CHECK_SCRIPT) as GDScript).call("judge", brackets, robots)


func test_the_step_lists_the_check_and_pins_the_hash() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PART_PATH))
	for step: Dictionary in data["steps"]:
		if step["id"] == "robot_brackets":
			if not (step["checks"] as Array).has("robot_brackets_shown") or not (step["checks"] as Array).has("final_hash"):
				return "the step's checks are %s" % [step["checks"]]
			if not step.has("screenshot_at_ticks"):
				return "the step takes no screenshots"
			return ""
	return "no robot_brackets step in %s" % PART_PATH


func test_it_passes_brackets_with_the_target_beside_others() -> String:
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.frames_shown = 10
	brackets.most_shown = 3
	brackets.frames_target_with_others = 4
	var verdict: Array = _judge(brackets, 6)
	brackets.free()
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "failed: %s" % verdict[1]
	return ""


func test_it_fails_without_a_target_beside_another() -> String:
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.frames_shown = 10
	brackets.most_shown = 3
	var verdict: Array = _judge(brackets, 6)
	brackets.most_shown = 7
	brackets.frames_target_with_others = 1
	var too_many: Array = _judge(brackets, 6)
	brackets.reset_counts()
	var none: Array = _judge(brackets, 6)
	brackets.free()
	if verdict[0] != AcceptanceReport.RESULT_FAIL:
		return "passed with no frame showing the target beside another"
	if too_many[0] != AcceptanceReport.RESULT_FAIL:
		return "passed with more brackets than robots"
	if none[0] != AcceptanceReport.RESULT_FAIL:
		return "passed with no bracket drawn"
	return ""
