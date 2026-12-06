extends RefCounted

## A step's own comfort preset is put back once the step ends (#1890, criterion 1 of #1854;
## DEV-6, DEV-8, CMF-1): passed, failed or timed out, the next step that names no preset flies
## the preset the scene had before. The scene is instantiated outside the tree, as in
## `test_acceptance_time_limit.gd`; a fake clock stands in for wall time.

const REPLAY: String = "res://acceptance/replays/basic_flight.replay"
const CUSTOM_FILE: String = "res://acceptance/comfort/m1_custom.json"
const FRAME_LIMIT: int = 4000
## The preset the scene is on before the suite starts; not the start preset, so a reset to the
## start would not pass for a restore.
const SCENE_PRESET: int = 3
const FakeXr: GDScript = preload("res://tests/fake_initialized_xr.gd")

var _now_msec: int = 0
var _step_msec: int = 0


func _clock() -> int:
	_now_msec += _step_msec
	return _now_msec


func _on_quit(_code: int) -> void:
	pass


func _suite(steps_json: String) -> Array[AcceptanceSuite]:
	var suite: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"t1890\", \"steps\": [%s]}" % steps_json)
	var found: Array[AcceptanceSuite] = [suite]
	return found


## A flown step; `extra` adds its preset or other keys.
func _fly(id: String, extra: String = "", checks: String = "\"no_script_errors\"") -> String:
	return "{\"id\": \"%s\", \"replay\": \"%s\", \"checks\": [%s]%s}" % [id, REPLAY, checks, extra]


## Runs `suites` from preset SCENE_PRESET. Returns the runner and, by step index, the preset the
## scene was on while that step's replay flew.
func _run(suites: Array[AcceptanceSuite], xr: XRInterface = null) -> Array:
	_now_msec = 0
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	runner.clock_msec = _clock
	var scene: PackedScene = load("res://main.tscn") as PackedScene
	runner.setup(scene.instantiate(), suites, xr)
	runner.main.call("set_comfort_preset", SCENE_PRESET)
	var flown: Dictionary = {}
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
		var recorded: int = runner.reports[0].steps.size() if not runner.reports.is_empty() else 0
		if recorded > 0:
			_step_msec = 0  # The clock stops once a timed-out step is failed, so the next has time.
		if not runner.main.is_processing():  # The runner switches it off while a replay flies.
			flown[recorded] = (runner.main.get("comfort") as ComfortWiring).number
	return [runner, flown]


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.exit_path != "":
		DirAccess.remove_absolute(runner.exit_path)
	runner.main.free()
	runner.free()


## What is wrong with the run, or "": flown presets by step, the scene's preset at the end, and
## the log line naming the restore after `restored_after` (none when "").
func _expect(runner: AcceptanceRunner, flown: Dictionary, presets: Dictionary, restored_after: String) -> String:
	if not runner.finished:
		return "the runner never finished: %s" % "\n".join(runner.messages)
	if flown != presets:
		return "flown presets by step %s, expected %s" % [flown, presets]
	var number: int = (runner.main.get("comfort") as ComfortWiring).number
	if number != SCENE_PRESET:
		return "the scene ended on preset %d, not %d" % [number, SCENE_PRESET]
	var line: String = "%s: after step %s: put back comfort preset %d" % [AcceptanceRunner.LOG_PREFIX,
		restored_after, SCENE_PRESET]
	var logged: bool = false
	for message: String in runner.messages:
		logged = logged or message.contains("put back comfort preset")
	if restored_after != "" and not runner.messages.has(line):
		return "no line '%s' in: %s" % [line, "\n".join(runner.messages)]
	if restored_after == "" and logged:
		return "a restore was logged with no step naming a preset: %s" % "\n".join(runner.messages)
	return ""


## Criterion 2 of #1890: `preset: 4`, then a step with no preset that flies the one from before.
func test_a_step_with_no_preset_flies_the_preset_from_before_the_last() -> String:
	var result: Array = _run(_suite(_fly("chosen", ", \"preset\": 4") + ", " + _fly("plain")))
	var runner: AcceptanceRunner = result[0]
	var problem: String = _expect(runner, result[1], {0: 4, 1: SCENE_PRESET}, "chosen")
	if problem == "" and runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	_done(runner)
	return problem


## Criterion 3: a step that fails its checks puts its preset back too.
func test_a_failed_step_puts_its_preset_back() -> String:
	var result: Array = _run(_suite(_fly("wrong", ", \"preset\": 1, \"expected_hash\": 1", "\"final_hash\"")
		+ ", " + _fly("plain")))
	var runner: AcceptanceRunner = result[0]
	var problem: String = _expect(runner, result[1], {0: 1, 1: SCENE_PRESET}, "wrong")
	if problem == "" and runner.reports[0].steps[0]["result"] != AcceptanceReport.RESULT_FAIL:
		problem = "the wrong-hash step is %s" % runner.reports[0].steps[0]["result"]
	_done(runner)
	return problem


## Criterion 3: a step failed at its time limit puts its preset back too. With an initialized
## runtime whose session never begins, an xr_session step waits until its limit.
func test_a_timed_out_step_puts_its_preset_back() -> String:
	_step_msec = 1000
	var result: Array = _run(_suite("{\"id\": \"stuck\", \"preset\": 1, \"checks\": [\"xr_session\"], "
		+ "\"time_limit_seconds\": 5}, " + _fly("plain")), FakeXr.new())
	var runner: AcceptanceRunner = result[0]
	var problem: String = _expect(runner, result[1], {0: 1, 1: SCENE_PRESET}, "stuck")
	if problem == "" and not str(runner.reports[0].steps[0]["message"]).begins_with("timed out"):
		problem = "the stuck step was not timed out: %s" % runner.reports[0].steps[0]["message"]
	_done(runner)
	return problem


## Criterion 4: a first step that names no preset flies the scene's current one, and nothing is
## put back after it.
func test_a_first_step_with_no_preset_flies_the_current_preset() -> String:
	var result: Array = _run(_suite(_fly("plain")))
	var runner: AcceptanceRunner = result[0]
	var problem: String = _expect(runner, result[1], {0: SCENE_PRESET}, "")
	_done(runner)
	return problem


## A custom comfort file (#836) chooses the custom preset; it is put back the same way.
func test_a_custom_file_step_puts_the_preset_back() -> String:
	var result: Array = _run(_suite(_fly("custom", ", \"custom_file\": \"%s\"" % CUSTOM_FILE) + ", " + _fly("plain")))
	var runner: AcceptanceRunner = result[0]
	var problem: String = _expect(runner, result[1],
		{0: ComfortPresetFiles.CUSTOM_NUMBER, 1: SCENE_PRESET}, "custom")
	_done(runner)
	return problem


func test_nothing_to_put_back_without_a_preset_or_a_scene() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	if AcceptancePresetRestore.before(null, step) != AcceptanceStep.NO_PRESET:
		return "a step with no preset has one to put back"
	step.preset = 4
	if AcceptancePresetRestore.before(null, step) != AcceptanceStep.NO_PRESET:
		return "a scene with no comfort wiring has a preset to put back"
	if AcceptancePresetRestore.restore(null, 2) != "":
		return "a restore with no scene did something"
	return ""
