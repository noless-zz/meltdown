extends RefCounted

## The `leave_story` check (#2543, RUN-1, RUN-3, CRW-2, CMF-8, DEV-7), lane-c's
## file under `acceptance/checks/`. In `suites/m6/story.json`:
##
##     {"id": "leave_story", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "leave_story"]}
##
## Both ways of leaving a level must tell one story. The replay escapes the
## run's first level and A on the escape screen starts the carrier's dig, as
## in `dig_ends`: going deeper. The panel is closed again without choosing and
## the base is opened on the same run, as a lost, abandoned or suspended run
## opens it: going home. The first frame of each must show the same hangar
## pieces (`DigSceneHangar.describe`); going deeper must end on the depth dug
## down to with the rock stopped, and going home on the clamps shut under the
## "Returning to base" sign with the rock never moving. A picture sequence of
## each is saved for the reviewer (decision record 0005):
## `<step id>_deeper_1_start.png`, `_deeper_2_mid.png`, `_deeper_3_end.png` and
## the same three for `_home_`. A screenshot that cannot be taken is noted and
## never fails the step. It opens the base, so it is the step's last check.
## Whether the two read as one story stays the owner's headset check
## (`carrier_dig`, gate #1304).

const CHECK: String = "leave_story"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
const DIG_CHECK: GDScript = preload("res://acceptance/checks/dig_scene_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_leave_story_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_leave_story_fitting.json"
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
	var hub: HubWiring = main.get("hub") as HubWiring
	if destroyed == null or hub == null or level_start == null or level_start.run == null \
			or not level_start.run.active():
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
	if not choice.is_open() or choice.dig == null or not choice.dig.playing():
		return [AcceptanceReport.RESULT_FAIL, "A on the escape screen did not start the dig"]
	var deeper: Array[String] = DigSceneHangar.describe(choice.dig.hangar_pieces())
	var verdict: Array = _judge_deeper(runner, step.id, choice, measurements)
	choice.close()
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	verdict = _judge_home(runner, step.id, hub, level_start.run, deeper, measurements)
	hub.close()
	_remove_scratch()
	return verdict


## Watches the dig from its first frame to the shaft panel.
static func _judge_deeper(runner: AcceptanceRunner, step_id: String, choice: ShaftChoiceWiring,
		measurements: Dictionary) -> Array:
	var dig: DigScene = choice.dig
	var first_rock: PackedFloat32Array = dig.strip_heights()
	measurements["screenshot_deeper_1"] = DIG_CHECK._screenshot(runner, "%s_deeper_1_start" % step_id)
	var frames: int = 0
	while dig.motion.elapsed < dig.motion.min_seconds * 0.5 and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		frames += 1
	measurements["screenshot_deeper_2"] = DIG_CHECK._screenshot(runner, "%s_deeper_2_mid" % step_id)
	while not choice.choosing() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		frames += 1
	LOOK_CHECK._frame(runner.main, {})
	if not choice.choosing():
		return [AcceptanceReport.RESULT_FAIL, "the dig never ended in the shaft panel"]
	if dig.strip_heights() == first_rock or dig.motion.speed() != 0.0:
		return [AcceptanceReport.RESULT_FAIL, "going deeper, the rock did not stream and then stop"]
	if dig.readout_text() != str(dig.look["readout_format"]) % dig.motion.to_depth:
		return [AcceptanceReport.RESULT_FAIL, "going deeper ends on %s" % dig.readout_text()]
	measurements["deeper_end"] = dig.readout_text()
	measurements["screenshot_deeper_3"] = DIG_CHECK._screenshot(runner, "%s_deeper_3_end" % step_id)
	return [AcceptanceReport.RESULT_PASS, ""]


## Opens the base on `run` and watches the docking scene until its clamps are shut.
static func _judge_home(runner: AcceptanceRunner, step_id: String, hub: HubWiring, run: RunWiring,
		deeper: Array[String], measurements: Dictionary) -> Array:
	if not hub.open_for(run):
		return [AcceptanceReport.RESULT_FAIL, "the base did not open on the run"]
	var launch: HubLaunch = hub.launching
	if launch.dock == null or not launch.docking():
		return [AcceptanceReport.RESULT_FAIL, "the base opened without the docking scene"]
	var dock: DockScene = launch.dock
	var home: Array[String] = DigSceneHangar.describe(dock.hangar_pieces())
	if home != deeper:
		return [AcceptanceReport.RESULT_FAIL, "going home opens on another hangar: %s" % _first_difference(deeper, home)]
	measurements["hangar_pieces"] = home.size()
	measurements["screenshot_home_1"] = DIG_CHECK._screenshot(runner, "%s_home_1_start" % step_id)
	var frames: int = 0
	while dock.motion.elapsed < dock.motion.min_seconds * 0.5 and launch.docking() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		frames += 1
	measurements["screenshot_home_2"] = DIG_CHECK._screenshot(runner, "%s_home_2_mid" % step_id)
	while dock.motion.clamps() < 1.0 and launch.docking() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(runner.main, {})
		frames += 1
	if dock.motion.clamps() < 1.0:
		return [AcceptanceReport.RESULT_FAIL, "the docking scene ended %.2f s in with the clamps %.2f shut" % [
			dock.motion.elapsed, dock.motion.clamps()]]
	if DigSceneHangar.describe(dock.hangar_pieces()) != home:
		return [AcceptanceReport.RESULT_FAIL, "going home, the hangar or its rock moved"]
	measurements["home_end"] = dock.sign_text()
	measurements["screenshot_home_3"] = DIG_CHECK._screenshot(runner, "%s_home_3_end" % step_id)
	if dock.sign_text() == measurements.get("deeper_end", ""):
		return [AcceptanceReport.RESULT_FAIL, "both paths end on %s" % dock.sign_text()]
	return [AcceptanceReport.RESULT_PASS, "both paths open on the same %d hangar pieces; deeper ends on %s, home on %s" % [
		home.size(), measurements.get("deeper_end", ""), dock.sign_text()]]


static func _first_difference(one: Array[String], other: Array[String]) -> String:
	for i: int in mini(one.size(), other.size()):
		if one[i] != other[i]:
			return "%s against %s" % [one[i], other[i]]
	return "%d pieces against %d" % [one.size(), other.size()]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
