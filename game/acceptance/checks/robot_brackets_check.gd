extends RefCounted

## The `robot_brackets_shown` acceptance check (#2446, CMB-3, CMB-6, PRF-4,
## MP-2), lane-b's file. In `suites/m6/ship.json` the `robot_brackets` step
## flies `robot_look`'s replay (robots in a dark test tunnel) and screenshots
## it. After the flight it reads the main scene's `RobotBrackets` and passes
## when:
##
## - the brackets are drawn by one geometry node (one draw call);
## - some frame drew brackets, never more than the robots the flight started with;
## - on some frame the aim target's bracket showed beside a bracket off the aim.
##
## The step pins `robot_look`'s hash, so drawing brackets changes no
## simulation state. The counts start over with every step
## (`AcceptancePickupCounts.begin`).

const CHECK: String = "robot_brackets_shown"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var combat: CombatWiring = runner.main.get("combat") as CombatWiring
	if combat == null or combat.robot_brackets == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no robot brackets"]
	var brackets: RobotBrackets = combat.robot_brackets
	var robots: int = Replay.load_file(step.replay_path).robots.size()
	measurements["robot_brackets_frames"] = brackets.frames_shown
	measurements["robot_brackets_most"] = brackets.most_shown
	measurements["robot_brackets_target_with_others"] = brackets.frames_target_with_others
	return judge(brackets, robots)


## [result, why] for `brackets` after a flight that started with `robots` robots.
static func judge(brackets: RobotBrackets, robots: int) -> Array:
	var drawn: int = 0
	for child: Node in brackets.get_children():
		if child is GeometryInstance3D:
			drawn += 1
	if drawn != 1:
		return [AcceptanceReport.RESULT_FAIL, "the brackets are %d drawn nodes, not one" % drawn]
	if brackets.frames_shown < 1:
		return [AcceptanceReport.RESULT_FAIL, "no frame drew a bracket"]
	if brackets.most_shown > robots:
		return [AcceptanceReport.RESULT_FAIL, "%d brackets on one frame for %d robots" % [brackets.most_shown, robots]]
	if brackets.frames_target_with_others < 1:
		return [AcceptanceReport.RESULT_FAIL, "no frame showed the aim target's bracket beside one off the aim"]
	return [AcceptanceReport.RESULT_PASS, "brackets on %d frames, at most %d of %d robots; the target beside others on %d"
		% [brackets.frames_shown, brackets.most_shown, robots, brackets.frames_target_with_others]]
