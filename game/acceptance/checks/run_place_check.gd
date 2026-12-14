extends RefCounted

## The `run_place` check (#2371, RUN-1, CRW-2, CMF-3, CMF-8), lane-c's file
## under `acceptance/checks/`. In `suites/m6/menu.json`:
##
##     {"id": "run_place", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "run_place"]}
##
## The replay escapes the first of the run's three levels. Frames go through
## the scene's own `apply_controls` and `advance_frame` until the escape
## screen's prompt shows, then A opens the shaft choice. While the carrier
## digs, its level marks must show level 2 of 3, the first one flown; once the
## panel shows, its marks must show the same, with depth 2 in its words.
## Pictures are saved for the reviewer (decision record 0005):
## `<step id>_dig.png` during the dig and `<step id>_panel.png` with the panel
## up. A screenshot that cannot be taken is noted and never fails the step.
## The panel is closed again without choosing. Whether it is clear which level
## comes next and how many are left stays the owner's headset check.

const CHECK: String = "run_place"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
const DIG_CHECK: GDScript = preload("res://acceptance/checks/dig_scene_check.gd")
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if destroyed == null or level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var waited: int = 0
	while not destroyed.escape.sequence.prompt_shown() and waited < WAIT_FRAMES:
		LOOK_CHECK._frame(main, {})
		waited += 1
	if not destroyed.escape.sequence.prompt_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen's prompt never showed"]
	LOOK_CHECK._frame(main, {})
	LOOK_CHECK._frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	if not choice.is_open() or choice.dig == null or choice.panel == null:
		return [AcceptanceReport.RESULT_FAIL, "A on the escape screen did not open the shaft choice"]
	var verdict: Array = judge_place(runner, step.id, choice, level_start.run, measurements)
	choice.close()
	return verdict


## Checks the dig's marks and then the panel's, for the run's next level.
static func judge_place(runner: AcceptanceRunner, step_id: String, choice: ShaftChoiceWiring, run: RunWiring,
		measurements: Dictionary) -> Array:
	var place: Vector3i = ShaftPanelProgress.place_of(run.state)
	measurements["place"] = "%d,%d,%d" % [place.x, place.y, place.z]
	if place.x != 2 or place.y < 2:
		return [AcceptanceReport.RESULT_FAIL, "after the first escape the run is at level %d of %d" % [place.x, place.y]]
	LOOK_CHECK._frame(runner.main, {})
	var dig_marks: ShaftPanelProgress = choice.dig.progress()
	measurements["dig_words"] = dig_marks.text()
	var problem: String = _marks_problem(dig_marks, place)
	if problem != "" or not choice.dig.visible:
		return [AcceptanceReport.RESULT_FAIL, "the dig's level marks: %s" % (problem if problem != "" else "the dig is hidden")]
	measurements["screenshot_dig"] = DIG_CHECK._screenshot(runner, "%s_dig" % step_id)
	var frames: int = ceili(maxf(choice.dig.motion.min_seconds, choice.dig.motion.arrive_seconds) / ShipState.TICK_DT) + 2
	for frame: int in frames:
		if choice.choosing() and choice.panel.visible:
			break
		LOOK_CHECK._frame(runner.main, {})
	if not choice.choosing() or not choice.panel.visible:
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel did not show once the dig had played"]
	var panel_marks: ShaftPanelProgress = choice.panel.progress()
	if panel_marks == null:
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel has no level marks"]
	measurements["panel_words"] = panel_marks.text()
	problem = _marks_problem(panel_marks, place)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "the panel's level marks: %s" % problem]
	measurements["screenshot_panel"] = DIG_CHECK._screenshot(runner, "%s_panel" % step_id)
	return [AcceptanceReport.RESULT_PASS, "between levels 1 and 2 the dig and the panel show \"%s\"" % panel_marks.text()]


static func _marks_problem(marks: ShaftPanelProgress, place: Vector3i) -> String:
	if marks == null or not marks.is_visible_in_tree():
		return "not shown"
	if marks.text() != ShaftPanelProgress.words_for(marks.look, place):
		return "the words read \"%s\"" % marks.text()
	var kinds: PackedStringArray = marks.pip_kinds()
	if kinds.size() != place.y or kinds.find(ShaftPanelProgress.NEXT) != place.x - 1:
		return "the marks are %s for level %d of %d" % [kinds, place.x, place.y]
	return ""
