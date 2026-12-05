extends RefCounted

## A step whose check waits for drawn frames after its replay has ended (#1864, DEV-6, DEV-8, ARC-2).
## On the headset the scene's `_process` runs every frame the runner lets it; before #1864 it kept
## flying the finished replay while the check waited, and every tick counted as past the replay's
## end (`skin_preview` 85 ticks, `eyes_same_frame_base` 600). Here the scene is out of the tree, so
## this test plays the engine's part: before each runner frame it advances the scene by one frame of
## the rate when the scene is processing, as `main._process` would. At 72, 90 and 120 frames per
## second the step must end on the replay's own final hash, with no tick past its end.

const SCRATCH_DIR: String = "user://test_acceptance_replay_end_hold"
const REPLAY: String = "res://acceptance/replays/basic_flight.replay"
const REPLAY_HASH: int = 861662111  # `test_acceptance_runner.gd`'s M1_HASH: the replay's own final hash.
const RATES: Array[int] = [72, 90, 120]
const WAIT_FRAMES: int = 45  # About half a second of drawn frames: many ticks at any rate.
const FRAME_LIMIT: int = 20000
const CHECK: String = "held_probe"
const SUITE: String = "m6"  # Its `look` part holds the step.
const SKIN_STEP: String = "skin_preview"

## A check file whose frame work asks for WAIT_FRAMES drawn frames one after another, as
## `skin_preview` and `eyes_same_frame` do, and whose judge reports how many came.
const PROBE_SCRIPT: String = """extends RefCounted

static func judges() -> Dictionary[String, Callable]:
	return {"%s": _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {"%s": _start}


static func _start(_step: AcceptanceStep, _runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	frames.draws = false
	frames.results["count"] = 0
	var ask: Array[Callable] = []
	ask.append(func(_drawn: bool, _usec: int) -> void:
		frames.results["count"] = int(frames.results["count"]) + 1
		if int(frames.results["count"]) < %d:
			frames.next_drawn_frame(ask[0]))
	frames.next_drawn_frame(ask[0])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var count: int = int(runner.frame_hook().results.get("count", 0)) if runner.frame_hook() != null else 0
	measurements["probe_frames"] = count
	return [AcceptanceReport.RESULT_PASS if count >= %d else AcceptanceReport.RESULT_FAIL, "%%d frames" %% count]
"""


func test_a_step_waiting_for_drawn_frames_ends_on_the_replays_hash_at_every_rate() -> String:
	_use("rates", {"probe.gd": PROBE_SCRIPT % [CHECK, CHECK, WAIT_FRAMES, WAIT_FRAMES]})
	var step_json: String = "{\"id\": \"held\", \"replay\": \"%s\", \"checks\": [\"final_hash\", \"%s\"], \"expected_hash\": %d}" \
		% [REPLAY, CHECK, REPLAY_HASH]
	var problem: String = ""
	for rate: int in RATES:
		var suite: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"t1864\", \"steps\": [%s]}" % step_json)
		var flown: Dictionary = _fly(suite, rate)
		var step: Dictionary = flown.get("step", {})
		problem = str(flown.get("problem", ""))
		if problem == "" and step["result"] != AcceptanceReport.RESULT_PASS:
			problem = "the step gave %s: %s" % [step["result"], step["message"]]
		elif problem == "" and step["measurements"].get("probe_frames") != WAIT_FRAMES:
			problem = "the check saw %s drawn frames, expected %d" % [step["measurements"].get("probe_frames"), WAIT_FRAMES]
		elif problem == "" and int(flown["held"]) < WAIT_FRAMES - 1:
			problem = "the session was held for %d frames of the wait" % int(flown["held"])
		if problem != "":
			problem = "%d frames per second: %s" % [rate, problem]
			break
	_restore()
	return problem


## The shipped `skin_preview` step (`suites/m6/look.json`), which flew 85 ticks past its replay on
## the headset: here its shots are built, not drawn, so the check is skipped, but each callback still
## waits a runner frame, and the flight must end on the step's expected hash at every rate.
func test_the_skin_preview_step_ends_on_its_replays_hash_at_every_rate() -> String:
	for rate: int in RATES:
		var suite: AcceptanceSuite = AcceptanceSuite.load_named(SUITE)[0]
		if suite.error != "":
			return suite.error
		var kept: Array[AcceptanceStep] = []
		for step: AcceptanceStep in suite.steps:
			if step.id == SKIN_STEP:
				kept.append(step)
		if kept.size() != 1:
			return "%s has %d %s steps" % [SUITE, kept.size(), SKIN_STEP]
		suite.steps = kept
		var flown: Dictionary = _fly(suite, rate)
		var step: Dictionary = flown.get("step", {})
		var problem: String = str(flown.get("problem", ""))
		if problem == "" and step["result"] == AcceptanceReport.RESULT_FAIL:
			problem = "the step failed: %s" % step["message"]
		if problem != "":
			return "%d frames per second: %s" % [rate, problem]
	return ""


## Flies `suite`'s one step at `rate` frames per second, the scene advanced as `main._process`
## would whenever it is processing. {"step": the reported step, "held": frames the session was held
## while the checks waited, "problem": "" or what went wrong with the flight}.
func _fly(suite: AcceptanceSuite, rate: int) -> Dictionary:
	var suites: Array[AcceptanceSuite] = [suite]
	var scene: PackedScene = load("res://main.tscn") as PackedScene
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.setup(scene.instantiate(), suites, null)
	var expected: int = suite.steps[0].expected_hash if not suite.steps.is_empty() else 0
	var frame_seconds: float = 1.0 / float(rate)
	var held: int = 0
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		if runner.main.is_processing():
			runner.main.call("advance_frame", frame_seconds)  # The engine runs the scene before its child.
		elif runner.checks != null and runner.checks.drawn != null and runner.checks.drawn.waiting():
			held += 1
		runner.process_frame(frame_seconds)
		frames += 1
	var problem: String = ""
	var steps: Array[Dictionary] = runner.reports[0].steps if not runner.reports.is_empty() else []
	if not runner.finished:
		problem = "the runner did not finish within %d frames" % FRAME_LIMIT
	elif steps.size() != 1:
		problem = "%d steps reported: %s" % [steps.size(), "\n".join(runner.messages)]
	elif str(steps[0]["message"]).contains("past its end"):
		problem = "the session flew on after the replay: %s" % steps[0]["message"]
	elif steps[0]["measurements"].get("final_hash") != expected:
		problem = "final hash %s, expected the replay's %d" % [steps[0]["measurements"].get("final_hash"), expected]
	elif not runner.main.is_processing():
		problem = "the scene's processing stayed off after the step"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.exit_path != "":
		DirAccess.remove_absolute(runner.exit_path)
	runner.main.free()
	runner.free()
	return {"step": steps[0] if steps.size() == 1 else {}, "held": held, "problem": problem}


## A fresh scratch folder `name` holding `files`, read as the check files.
static func _use(name: String, files: Dictionary[String, String]) -> void:
	var dir: String = SCRATCH_DIR.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	for old: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(old))
	for file_name: String in files:
		var file: FileAccess = FileAccess.open(dir.path_join(file_name), FileAccess.WRITE)
		file.store_string(files[file_name])
		file.close()
	AcceptanceCheckFiles.use_dir(dir)


static func _restore() -> void:
	AcceptanceCheckFiles.use_dir(AcceptanceCheckFiles.CHECKS_DIR)
