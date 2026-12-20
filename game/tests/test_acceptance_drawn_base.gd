extends RefCounted

## The home base opened and drawn before a check photographs it (#2687, DEV-6,
## CRW-2), with a stand-in for the renderer's drawn frames: each step and the
## judge wait for `SETTLE_FRAMES` drawn frames, the first problem is the judge's
## message, and the base closes and its scratch files go when the step ends early.

const Boards: GDScript = preload("res://acceptance/checks/hub_boards_check.gd")
const CHECK: String = "a_base_check"
const FILES: Array[String] = ["user://test_drawn_base_profile.json", "user://test_drawn_base_fitting.json"]
const FRAME_LIMIT: int = 20000

var _ran: Array[String] = []


func _step(step_name: String, problem: String = "") -> String:
	_ran.append(step_name)
	return problem


## A hook on a machine that draws, but only when the test says a frame was drawn.
static func _hook() -> AcceptanceFrameHook:
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	frames.draws = true
	return frames


## A runner that flew nothing, whose judges read `frames`.
static func _runner(frames: AcceptanceFrameHook) -> AcceptanceRunner:
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.checks = AcceptanceChecks.new()
	runner.checks.drawn = frames
	return runner


## Draws `count` frames; false when the step stopped waiting before one of them.
static func _draw(frames: AcceptanceFrameHook, count: int) -> bool:
	for i: int in count:
		if not frames.still_waiting():
			return false
		frames.frame_drawn()
	frames.advance()
	return true


func test_each_step_and_the_judge_wait_for_the_drawn_frames() -> String:
	_ran.clear()
	var frames: AcceptanceFrameHook = _hook()
	var runner: AcceptanceRunner = _runner(frames)
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	frames.results[CHECK] = base
	base.run(frames, [_step.bind("first"), _step.bind("second")] as Array[Callable])
	var problem: String = ""
	for expected: Array in [[], ["first"], ["first", "second"]]:
		if problem == "" and (_ran != expected or base.done):
			problem = "ran %s, done %s, where %s was due" % [_ran, base.done, expected]
		if problem == "" and AcceptanceDrawnBase.problem_for(CHECK, runner) != "the base was not drawn before it was judged":
			problem = "a base still waiting may be judged after %s" % [_ran]
		if problem == "" and not _draw(frames, AcceptanceDrawnBase.SETTLE_FRAMES):
			problem = "the step stopped waiting before %d drawn frames" % AcceptanceDrawnBase.SETTLE_FRAMES
	if problem == "" and (frames.waiting() or AcceptanceDrawnBase.problem_for(CHECK, runner) != ""):
		problem = "drawn after every step it gave '%s'" % AcceptanceDrawnBase.problem_for(CHECK, runner)
	runner.free()
	return problem


func test_one_frame_too_few_runs_no_step() -> String:
	_ran.clear()
	var frames: AcceptanceFrameHook = _hook()
	AcceptanceDrawnBase.new().run(frames, [_step.bind("first")] as Array[Callable])
	if not _draw(frames, AcceptanceDrawnBase.SETTLE_FRAMES - 1):
		return "the step did not wait"
	return "" if _ran.is_empty() and frames.still_waiting() else "ran %s a frame early" % [_ran]


func test_a_step_s_problem_stops_the_rest_and_reaches_the_judge() -> String:
	_ran.clear()
	var frames: AcceptanceFrameHook = _hook()
	var runner: AcceptanceRunner = _runner(frames)
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	frames.results[CHECK] = base
	base.run(frames, [_step.bind("first", "the board is bare"), _step.bind("second")] as Array[Callable])
	_draw(frames, AcceptanceDrawnBase.SETTLE_FRAMES)
	var got: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	var waits: bool = frames.still_waiting()
	runner.free()
	return "" if got == "the board is bare" and _ran == ["first"] and not waits \
		else "the judge got '%s' after %s, waiting %s" % [got, _ran, waits]


func test_a_failed_opening_reaches_the_judge() -> String:
	var frames: AcceptanceFrameHook = _hook()
	var runner: AcceptanceRunner = _runner(frames)
	var unopened: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	_ran.clear()
	AcceptanceDrawnBase.open(CHECK, runner, frames, FILES[0], FILES[1]).run(frames, [_step.bind("first")] as Array[Callable])
	var got: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	var waits: bool = frames.still_waiting()
	runner.free()
	if not unopened.contains("the hub was not opened"):
		return "without frame work the judge got '%s'" % unopened
	return "" if got == "no replay was flown" and not waits and _ran.is_empty() \
		else "a failed opening gave '%s', waiting %s, ran %s" % [got, waits, _ran]


## The end screens' fades fly the ended replay on: those ticks are the step's own.
## Ticks flown before it, or while it waits, are faults and still count.
func test_only_the_ticks_a_step_flies_itself_are_not_counted_past_the_replay() -> String:
	var frames: AcceptanceFrameHook = _hook()
	var runner: AcceptanceRunner = _runner(frames)
	var source: ReplayInputSource = ReplayInputSource.new(Replay.new())
	runner.replay_source = source
	source.next_input(0)
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var flies_on: Callable = func() -> String:
		for tick: int in 3:
			source.next_input(tick)
		return ""
	base.run(frames, [flies_on] as Array[Callable])
	_draw(frames, AcceptanceDrawnBase.SETTLE_FRAMES)
	source.next_input(0)
	_draw(frames, AcceptanceDrawnBase.SETTLE_FRAMES)
	var counted: int = source.overrun_ticks
	var done: bool = base.done
	runner.free()
	return "" if done and counted == 2 else "done %s with %d ticks counted, 2 expected" % [done, counted]


func test_without_a_flight_no_step_runs() -> String:
	_ran.clear()
	var frames: AcceptanceFrameHook = _hook()
	var runner: AcceptanceRunner = _runner(frames)
	AcceptanceDrawnBase.begin(CHECK, runner, frames).run(frames, [_step.bind("first")] as Array[Callable])
	var got: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	var waits: bool = frames.still_waiting()
	runner.free()
	return "" if got == "no replay was flown" and not waits and _ran.is_empty() else "it gave '%s' and ran %s" % [got, _ran]


func test_the_judge_gives_what_the_steps_measured_and_said() -> String:
	var frames: AcceptanceFrameHook = _hook()
	var runner: AcceptanceRunner = _runner(frames)
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	frames.results[CHECK] = base
	base.measured["tiles"] = 2
	base.summary = "2 tiles"
	base.unjudged = "; not judged"
	var early: Array = AcceptanceDrawnBase.judge(CHECK, runner, {})
	base.done = true
	var measurements: Dictionary = {}
	var passed: Array = AcceptanceDrawnBase.judge(CHECK, runner, measurements)
	base.problem = "the board is bare"
	var failed: Array = AcceptanceDrawnBase.judge(CHECK, runner, {})
	runner.free()
	if early[0] != AcceptanceReport.RESULT_FAIL or failed != [AcceptanceReport.RESULT_FAIL, "the board is bare"]:
		return "not drawn it gave %s, with a problem %s" % [early, failed]
	return "" if passed == [AcceptanceReport.RESULT_PASS, "2 tiles; not judged"] and measurements.get("tiles") == 2 \
		else "drawn it gave %s and %s" % [passed, measurements]


func test_a_picture_not_taken_is_said_and_a_flat_one_is_a_problem() -> String:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	if base.note_shot("seat", {"shot": "skipped: no display"}) != "" or not base.unjudged.contains("not judged (skipped: no display)"):
		return "a picture not taken gave '%s'" % base.unjudged
	var flat: Dictionary = {"seen": 1.0, "stddev": 0.0, "colours": 1, "flat": true}
	var got: String = base.note_shot("spot", {"shot": "a.png", "parts": {"board": flat, "title": flat}})
	return "" if got.contains("the board is one flat") and base.measured["screenshot_spot"] == "a.png" \
		else "a flat picture gave '%s' and %s" % [got, base.measured]


## The real base, opened by `hub_boards`, on a machine whose frames never come:
## the step times out with the base open, and nothing of it is left.
func test_a_step_that_ends_early_leaves_no_base_and_no_scratch_files() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file("res://acceptance/suites/m6.json")
	suite.steps = suite.steps.filter(func(found: AcceptanceStep) -> bool: return found.id == Boards.CHECK)
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var late: Array[int] = [0]
	runner.clock_msec = func() -> int: return late[0]
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var hub: HubWiring = main.get("hub") as HubWiring
	var opened: bool = false
	for i: int in FRAME_LIMIT:
		if runner.finished:
			break
		runner.process_frame()
		if runner.checks != null and runner.checks.drawn == null:
			runner.checks.drawn = _hook()
		elif hub.is_open() and not opened:
			opened = true
			for path: String in [Boards.PROFILE_FILE, Boards.FITTING_FILE]:  # As a save at the base would.
				FileAccess.open(path, FileAccess.WRITE).store_string("{}")
			late[0] = 100000000  # Past any time limit.
	var problem: String = ""
	if not opened:
		problem = "the base never opened: %s" % "\n".join(runner.messages)
	elif runner.exit_code != AcceptanceRunner.EXIT_FAIL or not "\n".join(runner.messages).contains("timed out"):
		problem = "a base never drawn gave exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif hub.is_open():
		problem = "the base stayed open"
	for path: String in [Boards.PROFILE_FILE, Boards.FITTING_FILE]:
		if problem == "" and FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
