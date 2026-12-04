extends RefCounted

## One failed step must not sink the rest (#1846, DEV-6, DEV-8): the scene is put back after
## every step, a level step that never reaches tick 1 fails within the start limit, and a run of
## such steps stops the run with the rest skipped. The main scene is instantiated outside the
## tree, as in `test_acceptance_runner.gd`; the hub opens on its plain panel there.

const REPLAY: String = "res://acceptance/replays/basic_flight.replay"
const M1_HASH: int = 861662111
const FRAME_LIMIT: int = 6000
## The fake clock's step while a test holds the scene stuck: one second a frame.
const STUCK_FRAME_MSEC: int = 1000

var _now_msec: int = 0


func _clock() -> int:
	return _now_msec


func _runner(suites: Array[AcceptanceSuite]) -> AcceptanceRunner:
	_now_msec = 0
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.clock_msec = _clock
	var scene: PackedScene = load("res://main.tscn") as PackedScene
	runner.setup(scene.instantiate(), suites, null)
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(runner.exit_path)
	var hub: HubWiring = runner.main.get("hub") as HubWiring
	if hub != null and hub.panel != null:
		hub.panel.free()
	runner.main.free()
	runner.free()


func _suite(suite_name: String, steps_json: String) -> AcceptanceSuite:
	return AcceptanceSuite.parse_json("{\"name\": \"%s\", \"steps\": [%s]}" % [suite_name, steps_json])


func _fly(id: String, expected_hash: int) -> String:
	return "{\"id\": \"%s\", \"replay\": \"%s\", \"checks\": [\"final_hash\"], \"expected_hash\": %d}" % [
		id, REPLAY, expected_hash]


## Opens the home base on the scene, as a base-visiting step's check does.
func _open_hub(runner: AcceptanceRunner) -> bool:
	var hub: HubWiring = runner.main.get("hub") as HubWiring
	return hub.open_for(RunWiring.new(7, null, Callable(), "", false))


func _hub_open(runner: AcceptanceRunner) -> bool:
	return (runner.main.get("hub") as HubWiring).is_open()


func _step(runner: AcceptanceRunner, suite_index: int, id: String) -> Dictionary:
	if runner.reports.size() <= suite_index:
		return {"result": "missing", "message": ""}
	for entry: Dictionary in runner.reports[suite_index].steps:
		if entry["id"] == id:
			return entry
	return {"result": "missing", "message": ""}


func test_shipped_numbers_are_read_from_the_data_file() -> String:
	var recovery: AcceptanceRecovery = AcceptanceRecovery.load_shipped()
	if recovery.error != "":
		return recovery.error
	if recovery.start_limit_seconds != 10.0 or recovery.stop_after != 5:
		return "start limit %s s, stop after %d" % [recovery.start_limit_seconds, recovery.stop_after]
	return ""


func test_bad_numbers_are_named() -> String:
	var cases: Dictionary = {
		"{\"start_limit_seconds\": 0, \"stop_after_unstarted_steps\": 5}": "start_limit_seconds",
		"{\"start_limit_seconds\": 10, \"stop_after_unstarted_steps\": 2.5}": "stop_after_unstarted_steps",
		"{\"start_limit_seconds\": 10}": "stop_after_unstarted_steps",
		"[]": "not a JSON object",
	}
	for text: String in cases:
		var error: String = AcceptanceRecovery.parse(text, "x.json").error
		if not error.contains(cases[text]):
			return "%s gave '%s'" % [text, error]
	return ""


## Criterion 4: the base step fails with the hub still open; the flight after it reaches tick 1
## and passes instead of waiting out its limit at tick 0.
func test_flight_after_a_step_that_failed_in_the_base_still_flies() -> String:
	var suites: Array[AcceptanceSuite] = [_suite("t1846", "%s, %s" % [_fly("base", 12345), _fly("fly", M1_HASH)])]
	var runner: AcceptanceRunner = _runner(suites)
	var opened: bool = false
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		var source: ReplayInputSource = runner.replay_source
		if not opened and runner.reports.size() == 1 and runner.reports[0].steps.is_empty() and source != null \
				and AcceptanceRecovery.tick_of(runner.main) >= source.tick_count():
			opened = _open_hub(runner)  # The step's checks run next frame, with the hub open.
		runner.process_frame()
		frames += 1
	var problem: String = ""
	var base: Dictionary = _step(runner, 0, "base")
	var fly: Dictionary = _step(runner, 0, "fly")
	if not opened:
		problem = "the hub could not be opened on the base step"
	elif not runner.finished:
		problem = "the runner did not finish within %d frames" % FRAME_LIMIT
	elif base["result"] != AcceptanceReport.RESULT_FAIL:
		problem = "the base step is %s, expected the forced fail" % base["result"]
	elif fly["result"] != AcceptanceReport.RESULT_PASS:
		problem = "the flight after it is %s: %s" % [fly["result"], fly["message"]]
	elif not "\n".join(runner.messages).contains("after step base: closed the hub"):
		problem = "no log line says the hub was closed:\n%s" % "\n".join(runner.messages)
	elif _hub_open(runner) or runner.recovery.unstarted_in_a_row != 0:
		problem = "hub open %s, %d unstarted at the end" % [_hub_open(runner), runner.recovery.unstarted_in_a_row]
	_done(runner)
	return problem


## The same, when the base step is stuck in the base mid-flight and times out.
func test_flight_after_a_step_that_timed_out_in_the_base_still_flies() -> String:
	var suites: Array[AcceptanceSuite] = [_suite("t1846", "%s, %s" % [_fly("base", M1_HASH), _fly("fly", M1_HASH)])]
	var runner: AcceptanceRunner = _runner(suites)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		var in_base_step: bool = runner.reports.size() == 1 and runner.reports[0].steps.is_empty()
		if in_base_step and AcceptanceRecovery.tick_of(runner.main) >= 10:
			if not _hub_open(runner):
				_open_hub(runner)
			_now_msec += STUCK_FRAME_MSEC * 10  # Past the step's whole limit within a few frames.
		runner.process_frame()
		frames += 1
	var problem: String = ""
	var base: Dictionary = _step(runner, 0, "base")
	var fly: Dictionary = _step(runner, 0, "fly")
	if not runner.finished:
		problem = "the runner did not finish within %d frames" % FRAME_LIMIT
	elif base["result"] != AcceptanceReport.RESULT_FAIL or not str(base["message"]).begins_with("timed out"):
		problem = "the base step is %s: %s" % [base["result"], base["message"]]
	elif fly["result"] != AcceptanceReport.RESULT_PASS:
		problem = "the flight after it is %s: %s" % [fly["result"], fly["message"]]
	_done(runner)
	return problem


## Criteria 2, 3 and 5: with the scene held in the base before every step, each level step fails
## within the start limit naming why, a step with no level neither counts nor breaks the streak,
## and after the configured count the run stops: every step not run, in this suite and the next,
## is skipped, and the run does not pass.
func test_steps_that_cannot_start_fail_fast_and_stop_the_run() -> String:
	var first: String = ", ".join([_fly("a", M1_HASH), _fly("b", M1_HASH),
		"{\"id\": \"no_level\", \"checks\": [\"no_script_errors\"]}", _fly("c", M1_HASH), _fly("d", M1_HASH)])
	var suites: Array[AcceptanceSuite] = [_suite("t1846", first), _suite("t1846_next", _fly("e", M1_HASH))]
	var runner: AcceptanceRunner = _runner(suites)
	runner.recovery.stop_after = 3
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		if not _hub_open(runner):
			_open_hub(runner)
		_now_msec += STUCK_FRAME_MSEC
		runner.process_frame()
		frames += 1
	var problem: String = ""
	var log_text: String = "\n".join(runner.messages)
	if not runner.finished:
		problem = "the runner did not finish within %d frames" % FRAME_LIMIT
	elif runner.exit_code != AcceptanceRunner.EXIT_FAIL:
		problem = "exit %d after steps that could not start" % runner.exit_code
	if problem == "":
		for id: String in ["a", "b", "c"]:
			var entry: Dictionary = _step(runner, 0, id)
			if entry["result"] != AcceptanceReport.RESULT_FAIL \
					or entry["message"] != "could not start: still at the home base":
				problem = "step %s is %s: '%s'" % [id, entry["result"], entry["message"]]
				break
	if problem == "":
		var no_level: Dictionary = _step(runner, 0, "no_level")
		var d: Dictionary = _step(runner, 0, "d")
		var e: Dictionary = _step(runner, 1, "e")
		if no_level["result"] != AcceptanceReport.RESULT_PASS:
			problem = "the step with no level is %s: %s" % [no_level["result"], no_level["message"]]
		elif d["result"] != AcceptanceReport.RESULT_SKIPPED or e["result"] != AcceptanceReport.RESULT_SKIPPED:
			problem = "after the stop d is %s and e is %s, expected skipped" % [d["result"], e["result"]]
		elif not str(d["message"]).contains("3 level steps in a row never left tick 0"):
			problem = "the skipped step's message: '%s'" % d["message"]
		elif runner.reports[1].passed() or AcceptanceReport.all_passed(runner.reports):
			problem = "a run of skipped steps counts as passed"
		elif log_text.count("stopping early") != 1:
			problem = "expected one stop line:\n%s" % log_text
		elif frames > 200:
			problem = "took %d frames: the steps waited out more than the start limit" % frames
	_done(runner)
	return problem


func test_reset_puts_the_scene_back() -> String:
	var scene: PackedScene = load("res://main.tscn") as PackedScene
	var main: Node = scene.instantiate()
	var hub: HubWiring = main.get("hub") as HubWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var run: RunWiring = RunWiring.new(7, null, Callable(), "", false)
	level_start.run = run
	hub.open_for(run)
	main.set_process(false)
	var session: LocalSession = main.get("session") as LocalSession
	session.set_paused(LocalSession.PAUSE_MENU, true)
	var why: String = AcceptanceRecovery.why_stuck(main)
	var done: PackedStringArray = AcceptanceRecovery.reset(main)
	var problem: String = ""
	if why != AcceptanceRecovery.AT_BASE:
		problem = "stuck reason '%s' with the hub open" % why
	elif hub.is_open() or not main.is_processing() or session.paused:
		problem = "after the reset: hub %s, processing %s, paused %s" % [hub.is_open(),
			main.is_processing(), session.paused]
	elif level_start.run != run:
		problem = "the reset changed the run; each step's start sets its own"
	elif done.size() != 3:
		problem = "the reset reported %s" % [done]
	elif not AcceptanceRecovery.reset(main).is_empty():
		problem = "a second reset still changed something"
	if hub.panel != null:
		hub.panel.free()
	main.free()
	return problem
