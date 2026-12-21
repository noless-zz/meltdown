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
## up, each after the frames that changed the scene have been drawn
## (`AcceptanceDrawnBase`, #2804): photographed inside the changing frame, the
## panel's words were one blank card. A screenshot that cannot be taken is
## noted and never fails the step.
## The panel is closed again without choosing. Whether it is clear which level
## comes next and how many are left stays the owner's headset check.

const CHECK: String = "run_place"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	base.run(frames, [LOOK_CHECK.open_choice.bind(runner.main, frames), _dig_marks.bind(base),
		_to_panel.bind(base, step.id), _panel_marks.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The run's place after the first escape, and the dig's marks for it.
static func _dig_marks(base: AcceptanceDrawnBase) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	if choice.dig == null or choice.panel == null:
		return "A on the escape screen did not open the shaft choice"
	var place: Vector3i = _place(base)
	base.measured["place"] = "%d,%d,%d" % [place.x, place.y, place.z]
	if place.x != 2 or place.y < 2:
		return "after the first escape the run is at level %d of %d" % [place.x, place.y]
	LOOK_CHECK._frame(base.runner.main, {})
	var dig_marks: ShaftPanelProgress = choice.dig.progress()
	base.measured["dig_words"] = dig_marks.text() if dig_marks != null else ""
	var problem: String = _marks_problem(dig_marks, place)
	if problem != "" or not choice.dig.visible:
		return "the dig's level marks: %s" % (problem if problem != "" else "the dig is hidden")
	return ""


## The dig's picture, then the dig plays until the shaft panel shows.
static func _to_panel(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_dig"] = LOOK_CHECK.photograph(base.runner, "%s_dig" % step_id)["shot"]
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var frames: int = ceili(maxf(choice.dig.motion.min_seconds, choice.dig.motion.arrive_seconds) / ShipState.TICK_DT) + 2
	for frame: int in frames:
		if choice.choosing() and choice.panel.visible:
			break
		LOOK_CHECK._frame(base.runner.main, {})
	if not choice.choosing() or not choice.panel.visible:
		return "the shaft panel did not show once the dig had played"
	return ""


## The panel's marks for the same place, and its picture.
static func _panel_marks(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_panel"] = LOOK_CHECK.photograph(base.runner, "%s_panel" % step_id)["shot"]
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var panel_marks: ShaftPanelProgress = choice.panel.progress()
	if panel_marks == null:
		return "the shaft panel has no level marks"
	base.measured["panel_words"] = panel_marks.text()
	var problem: String = _marks_problem(panel_marks, _place(base))
	if problem != "":
		return "the panel's level marks: %s" % problem
	base.summary = "between levels 1 and 2 the dig and the panel show \"%s\"" % panel_marks.text()
	return ""


static func _place(base: AcceptanceDrawnBase) -> Vector3i:
	return ShaftPanelProgress.place_of((base.runner.main.get("level_start") as LevelStart).run.state)


static func _marks_problem(marks: ShaftPanelProgress, place: Vector3i) -> String:
	if marks == null or not marks.is_visible_in_tree():
		return "not shown"
	if marks.text() != ShaftPanelProgress.words_for(marks.look, place):
		return "the words read \"%s\"" % marks.text()
	var kinds: PackedStringArray = marks.pip_kinds()
	if kinds.size() != place.y or kinds.find(ShaftPanelProgress.NEXT) != place.x - 1:
		return "the marks are %s for level %d of %d" % [kinds, place.x, place.y]
	return ""
