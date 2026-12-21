extends RefCounted

## The m6 frame step with a shipped skin pack on (#2788, PRF-1, PRF-2, PRF-6,
## SKN-2, SKN-3, DEV-8): `stress_scene_skin_frames` in `suites/m6/skins.json`
## flies the stress scene with the pack of the most picture memory, judged by
## the same frame limits as under `default`. The step's `skin`
## (`AcceptanceStepSkin`) puts the pack on before the first sampled frame and
## the pack in use before back when the step ends: passed, failed or timed out.
## The pilot's saved choice is never written. An unknown or refused pack fails
## the step with its reason and nothing is measured in its place.

const CHECK: GDScript = preload("res://acceptance/checks/skin_frames_check.gd")
const PART_PATH: String = "res://acceptance/suites/m6/skins.json"
const STEP_ID: String = "stress_scene_skin_frames"
## The m6 step that flies the same stress flight under `default`.
const DEFAULT_STEP_ID: String = "stress_scene"
const SHORT_REPLAY: String = "res://acceptance/replays/basic_flight.replay"
const SHORT_HASH: int = 861662111
## The pack in use before each test's step, so "put back" is not just `default`.
const BEFORE_ID: String = "retro"
const SCRATCH: String = "user://meltdown_test_skin_frames"
const REFUSED_ID: String = "refused_for_2788"
## The stress replay is 5,600 ticks, one per frame off the headset.
const FRAME_LIMIT: int = 8000

var _now_msec: int = 0
var _step_msec: int = 0


func _clock() -> int:
	_now_msec += _step_msec
	return _now_msec


static func _m6_step(id: String) -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == id:
			return step
	return null


## The saved choice's file as it is now: its text, or null when there is none.
static func _saved_choice() -> Variant:
	return FileAccess.get_file_as_string(SkinChoice.DEFAULT_PATH) if FileAccess.file_exists(SkinChoice.DEFAULT_PATH) else null


static func _step_json(id: String, skin: String, expected_hash: int, extra: String = "") -> String:
	return "{\"id\": \"%s\", \"replay\": \"%s\", \"skin\": \"%s\", \"checks\": [\"final_hash\", \"skin_frames\"], \"expected_hash\": %d%s}" \
		% [id, SHORT_REPLAY, skin, expected_hash, extra]


## Flies `steps_json` in the main scene, with `BEFORE_ID` on; returns the runner, finished.
func _fly(steps_json: String) -> AcceptanceRunner:
	Skins.apply(BEFORE_ID)
	_now_msec = 0
	var suite: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"t2788\", \"steps\": [%s]}" % steps_json)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.clock_msec = _clock
	runner.setup((load("res://main.tscn") as PackedScene).instantiate(), suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


static func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.exit_path != "":
		DirAccess.remove_absolute(runner.exit_path)
	runner.main.free()
	runner.free()
	Skins.apply(Skins.DEFAULT_ID)


func test_the_step_flies_the_stress_scene_with_the_pack_of_most_picture_memory() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % STEP_ID):
		return "%s has no step %s" % [PART_PATH, STEP_ID]
	var step: AcceptanceStep = _m6_step(STEP_ID)
	var plain: AcceptanceStep = _m6_step(DEFAULT_STEP_ID)
	if step == null or plain == null:
		return "m6 steps found: %s %s, %s %s" % [STEP_ID, step, DEFAULT_STEP_ID, plain]
	if step.level != plain.level or step.replay_path != plain.replay_path:
		return "the step flies %s on %s, not %s's flight" % [step.replay_path, step.level, DEFAULT_STEP_ID]
	# SKN-2: the same flight under the pack ends on the hash it ends on under `default`.
	if step.expected_hash != plain.expected_hash or plain.skin != "":
		return "the step pins %d, the flight under default %d" % [step.expected_hash, plain.expected_hash]
	for needed: String in ["final_hash", "stress_scene", "frame_budget", CHECK.CHECK, "no_script_errors"]:
		if not step.has_check(needed):
			return "the step does not check %s: %s" % [needed, step.checks]
	var measured: AcceptanceStep = _m6_step("stress_scene_frames")
	if step.max_over_budget_share != measured.max_over_budget_share or step.budget_slack_ms != measured.budget_slack_ms:
		return "the step is judged by other limits than stress_scene_frames"
	var chosen: Dictionary = Skins.check(step.skin)
	if step.skin == "" or step.skin == Skins.DEFAULT_ID or chosen.has("error"):
		return "the step flies '%s': %s" % [step.skin, chosen.get("error", "")]
	for entry: Dictionary in Skins.available():
		if entry["source"] != SkinRoots.SOURCE_BUILD or entry["id"] == Skins.DEFAULT_ID:
			continue
		var other: Dictionary = Skins.check(entry["id"])
		if int(other.get("bytes", 0)) > int(chosen["bytes"]):
			return "%s holds %d picture bytes, more than %s's %d" % [entry["id"], other["bytes"], step.skin, chosen["bytes"]]
	return ""


func test_the_shipped_step_passes_in_the_main_scene_and_puts_the_pack_back() -> String:
	var step: AcceptanceStep = _m6_step(STEP_ID)
	if step == null:
		return "m6 has no %s" % STEP_ID
	var choice: Variant = _saved_choice()
	Skins.apply(BEFORE_ID)
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.append(step)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var text: String = "\n".join(runner.messages)
	var message: String = str(runner.reports[0].steps[0]["message"]) if not runner.reports.is_empty() \
		and not runner.reports[0].steps.is_empty() else ""
	var after: String = Skins.active_id()
	var code: int = runner.exit_code if runner.finished else -1
	_done(runner)
	if code != AcceptanceRunner.EXIT_PASS:
		return "the step did not pass (exit %d): %s" % [code, text]
	if not message.contains("skin_frames: %s on from the first counted frame" % step.skin) \
			or not message.contains("frame_budget: not on the headset"):
		return "the report lacks the pack or the skipped frame budget: %s" % message
	if after != BEFORE_ID:
		return "%s is on after the step, not %s" % [after, BEFORE_ID]
	return "" if _saved_choice() == choice else "the saved choice's file changed"


## The pack is on before a sampler counts a frame, and the pack before is back when the step ends.
func test_the_pack_is_on_before_the_first_sampled_frame() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.parse_json(("{\"name\": \"t\", \"steps\": [{\"id\": \"f\", \"replay\": \"%s\", "
		+ "\"skin\": \"winter_holiday\", \"checks\": [\"frame_budget\", \"skin_frames\"], \"settle_seconds\": 0.0, "
		+ "\"measure_seconds\": 1.0, \"max_over_budget_share\": 0.01, \"budget_slack_ms\": 1.0}]}") % SHORT_REPLAY)
	if suite.error != "":
		return suite.error
	var step: AcceptanceStep = suite.steps[0]
	Skins.apply(BEFORE_ID)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var checks: AcceptanceChecks = AcceptanceChecks.begin(step, true, true, Callable())
	checks.begin_scene(step, main)
	var on_at_start: String = Skins.active_id()
	var counted_before: int = checks.frames.frames.size() if checks.frames != null else -1
	checks.add_frame(1.0 / 90.0, false)  # The frame the step starts on is never sampled.
	checks.add_frame(1.0 / 90.0, true)
	var counted: int = checks.frames.frames.size() if checks.frames != null else -1
	var verdict: Array = CHECK.judge(checks.step_skin, {})
	checks.end_step(main)
	var after: String = Skins.active_id()
	main.free()
	Skins.apply(Skins.DEFAULT_ID)
	if on_at_start != step.skin or counted_before != 0:
		return "%s was on with %d frames counted when the scene was set" % [on_at_start, counted_before]
	if counted != 1 or checks.step_skin.first_frame_id != step.skin:
		return "%d frames counted, the first under %s" % [counted, checks.step_skin.first_frame_id]
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "the check judged %s" % [verdict]
	return "" if after == BEFORE_ID else "%s is on after the step, not %s" % [after, BEFORE_ID]


func test_the_pack_before_comes_back_on_a_pass_a_failure_and_a_time_out() -> String:
	var choice: Variant = _saved_choice()
	var cases: Dictionary = {
		"pass": _step_json("pass", "winter_holiday", SHORT_HASH),
		"fail": _step_json("fail", "winter_holiday", SHORT_HASH + 1),
		"timed out": _step_json("slow", "winter_holiday", SHORT_HASH, ", \"time_limit_seconds\": 2"),
	}
	for name: String in cases:
		_step_msec = 1000 if name == "timed out" else 0
		var runner: AcceptanceRunner = _fly(cases[name])
		var after: String = Skins.active_id()
		var steps: Array[Dictionary] = runner.reports[0].steps if not runner.reports.is_empty() else []
		var text: String = "\n".join(runner.messages)
		_done(runner)
		if steps.size() != 1:
			return "%s: %d steps reported: %s" % [name, steps.size(), text]
		var result: String = steps[0]["result"]
		if result != (AcceptanceReport.RESULT_PASS if name == "pass" else AcceptanceReport.RESULT_FAIL):
			return "%s: the step was %s: %s" % [name, result, steps[0]["message"]]
		if name == "timed out" and not str(steps[0]["message"]).begins_with("timed out"):
			return "the slow step did not time out: %s" % steps[0]["message"]
		if name != "timed out" and (steps[0]["measurements"] as Dictionary).get("skin_on_first_frame") != "winter_holiday":
			return "%s: the first counted frame was not the pack's: %s" % [name, steps[0]["measurements"]]
		if after != BEFORE_ID:
			return "%s: %s is on after the step, not %s" % [name, after, BEFORE_ID]
	_step_msec = 0
	return "" if _saved_choice() == choice else "the saved choice's file changed"


func test_an_unknown_or_refused_pack_fails_with_its_reason_and_measures_nothing() -> String:
	SkinRoots.storage = SCRATCH
	var dir: String = SCRATCH.path_join(REFUSED_ID)
	DirAccess.make_dir_recursive_absolute(dir)
	var manifest: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	manifest.store_string("{\"id\": \"%s\", \"name\": \"Refused\", \"slots\": {\"no_such_surface.albedo\": \"\"}}" % REFUSED_ID)
	manifest.close()
	var problem: String = ""
	for id: String in ["no_such_pack_2788", REFUSED_ID]:
		var reason: String = String(Skins.check(id).get("error", ""))
		problem = _refused_case(id, reason)
		if problem != "":
			break
	DirAccess.remove_absolute(dir.path_join(SkinPack.MANIFEST))
	DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(SCRATCH)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func _refused_case(id: String, reason: String) -> String:
	if reason == "":
		return "%s was not refused by Skins.check" % id
	var suite: AcceptanceSuite = AcceptanceSuite.parse_json(("{\"name\": \"t\", \"steps\": [{\"id\": \"r\", \"replay\": \"%s\", "
		+ "\"skin\": \"%s\", \"checks\": [\"frame_budget\", \"skin_frames\"], \"settle_seconds\": 0.0, "
		+ "\"measure_seconds\": 1.0, \"max_over_budget_share\": 0.01, \"budget_slack_ms\": 1.0}]}") % [SHORT_REPLAY, id])
	if suite.error != "":
		return suite.error
	var step: AcceptanceStep = suite.steps[0]
	Skins.apply(BEFORE_ID)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var checks: AcceptanceChecks = AcceptanceChecks.begin(step, true, true, Callable())
	checks.begin_scene(step, main)
	var sampling: bool = checks.frames != null or checks.cpu_parts != null
	var judged: Array = CHECK.judge(checks.step_skin, {})
	var budget: Array = checks.run("frame_budget", step, null, {})
	checks.end_step(main)
	var after: String = Skins.active_id()
	main.free()
	if sampling:
		return "%s: frames are still sampled under %s" % [id, Skins.DEFAULT_ID]
	for verdict: Array in [judged, budget]:
		if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains(reason):
			return "%s: judged %s, not failed with '%s'" % [id, verdict, reason]
	if after != BEFORE_ID:
		return "%s: %s is on after the step, not %s" % [id, after, BEFORE_ID]
	# Through the runner too: the step fails with the pack's reason.
	var runner: AcceptanceRunner = _fly(_step_json("r", id, SHORT_HASH))
	var steps: Array[Dictionary] = runner.reports[0].steps if not runner.reports.is_empty() else []
	_done(runner)
	if steps.size() != 1 or steps[0]["result"] != AcceptanceReport.RESULT_FAIL or not str(steps[0]["message"]).contains(reason):
		return "%s: the flown step was %s" % [id, steps]
	return ""


func test_a_bad_skin_field_is_named() -> String:
	var cases: Dictionary = {
		"{\"id\": \"a\", \"replay\": \"%s\", \"skin\": \"default\", \"checks\": [\"final_hash\"], \"expected_hash\": 1}" % SHORT_REPLAY: "skin: every step flies default",
		"{\"id\": \"b\", \"skin\": \"retro\", \"checks\": [\"no_script_errors\"]}": "skin: only used with a replay",
		"{\"id\": \"c\", \"replay\": \"%s\", \"skin\": 3, \"checks\": [\"final_hash\"], \"expected_hash\": 1}" % SHORT_REPLAY: "skin: must be a pack id",
		"{\"id\": \"d\", \"replay\": \"%s\", \"skin\": \"Calm Pack\", \"checks\": [\"final_hash\"], \"expected_hash\": 1}" % SHORT_REPLAY: "skin: must be a pack id",
	}
	for json: String in cases:
		var suite: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"t\", \"steps\": [%s]}" % json)
		if not suite.error.contains(cases[json]):
			return "%s was read with '%s', expected '%s'" % [json, suite.error, cases[json]]
	return ""
