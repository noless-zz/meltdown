extends RefCounted

## The checks that photograph the base they opened get the left-eye mirror by
## opening it, without a list to keep (#2791, DEV-6, DEV-8, CRW-2), and no step
## that times frames is ever given one.

const DRAWN_BASE_PATTERN: String = "AcceptanceDrawnBase\\.(open|begin)\\("
## Checks that measure what they opened by other means, with no picture: none may get the mirror.
const UNPICTURED: Array[String] = ["base_station_frames", "level_load", "final_hash", "no_script_errors"]


static func _step(checks: Array[String]) -> AcceptanceStep:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = "mirror_test"
	step.checks = checks
	return step


## A runner that flew nothing in a bare scene, with no XR session: its frame work
## stops at the opening.
static func _runner(frames: AcceptanceFrameHook) -> AcceptanceRunner:
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.checks = AcceptanceChecks.new()
	runner.checks.drawn = frames
	runner.main = Node.new()
	return runner


## {check name: its file} for every check with frame work in a file that opens the
## base through the helper; a file may also hold checks that do not (`remark`).
static func drawn_base_checks() -> Dictionary[String, String]:
	var pattern: RegEx = RegEx.create_from_string(DRAWN_BASE_PATTERN)
	var found: Dictionary[String, String] = {}
	var work: Dictionary[String, Callable] = AcceptanceCheckFiles.frame_work()
	for file: String in ResourceLoader.list_directory(AcceptanceCheckFiles.CHECKS_DIR):
		if not file.ends_with(".gd"):
			continue
		var path: String = AcceptanceCheckFiles.CHECKS_DIR.path_join(file)
		if pattern.search(FileAccess.get_file_as_string(path)) == null:
			continue
		var script: GDScript = load(path) as GDScript
		var own: Dictionary = script.call(AcceptanceCheckFiles.JUDGES_METHOD)
		for check: Variant in own:
			if work.has(str(check)):
				found[str(check)] = path
	return found


## Runs `check`'s frame work in `step` and returns the drawn base it opened, or null.
static func _opened(check: String, step: AcceptanceStep) -> AcceptanceDrawnBase:
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var runner: AcceptanceRunner = _runner(frames)
	AcceptanceCheckFiles.frame_work()[check].call(step, runner, frames)
	var base: Variant = frames.results.get(check)
	frames.end()
	runner.main.free()
	runner.free()
	return base as AcceptanceDrawnBase if base is AcceptanceDrawnBase else null


func test_every_check_that_opens_the_drawn_base_gets_the_mirror() -> String:
	var checks: Dictionary[String, String] = drawn_base_checks()
	var files_opening: Dictionary[String, bool] = {}
	for check: String in checks:
		var base: AcceptanceDrawnBase = _opened(check, _step([check] as Array[String]))
		if base == null:
			continue
		files_opening[checks[check]] = true
		if not base.mirrored:
			return "%s (%s) photographs the base without the mirror" % [check, checks[check]]
	for file: String in checks.values():
		if not files_opening.has(file):
			return "no check of %s left a drawn base for its judge" % file
	return "" if files_opening.size() >= 20 else "only %d check files open the drawn base" % files_opening.size()


func test_a_check_that_takes_no_picture_gets_no_mirror() -> String:
	var drawn: Dictionary[String, String] = drawn_base_checks()
	for check: String in UNPICTURED:
		if not AcceptanceCheckFiles.known_checks().has(check):
			return "%s is not a check any more" % check
		if drawn.has(check) or AcceptanceEyeMirror.PICTURE_CHECKS.has(check):
			return "%s takes pictures now; pick another check for this test" % check
		if AcceptanceEyeMirror.wanted(_step([check] as Array[String])):
			return "%s gets the mirror for the whole step" % check
	return ""


## In an XR session the mirror a step started for its screenshots becomes the
## checks' one, so the pictures are posed and only one mirror is drawn.
func test_the_step_s_own_mirror_is_handed_to_the_pictures() -> String:
	AcceptanceEyeImage.end_step()
	var shots: AcceptanceScreenshots = AcceptanceScreenshots.new()
	shots.reads_live_view = true
	shots.xr_session = func() -> bool: return true
	var own: AcceptanceEyeMirror = AcceptanceEyeMirror.new()
	shots.set("_mirror", own)
	var asked: bool = shots.mirror_for_pictures()
	var handed: bool = AcceptanceEyeImage.mirror == own and shots.get("_mirror") == null
	AcceptanceEyeImage.mirror = null
	own.free()
	return "" if asked and handed else "asked %s, handed %s" % [asked, handed]


func test_no_frame_timed_step_gets_a_mirror() -> String:
	for check: String in AcceptanceEyeMirror.FRAME_TIME_CHECKS:
		if not AcceptanceCheckFiles.known_checks().has(check):
			return "%s times frames but is no check" % check
	var mixed: AcceptanceStep = _step(["view_not_flat", "hub_boards", "frame_budget"] as Array[String])
	if AcceptanceEyeMirror.wanted(mixed):
		return "a picture check beside frame_budget gets the mirror for the step"
	var drawn: Dictionary[String, String] = drawn_base_checks()
	var mixed_problem: String = _pictures_refused(mixed, drawn)
	if mixed_problem != "":
		return "beside frame_budget, %s" % mixed_problem
	for suite: AcceptanceSuite in AcceptanceSuite.load_named(AcceptanceSuite.ALL):
		for step: AcceptanceStep in suite.steps:
			if not AcceptanceEyeMirror.measures_frame_times(step):
				continue
			if AcceptanceEyeMirror.wanted(step):
				return "%s/%s times frames and gets the mirror" % [suite.name, step.id]
			var problem: String = _pictures_refused(step, drawn)
			if problem != "":
				return "%s/%s: %s" % [suite.name, step.id, problem]
	return ""


## Why a check opening the base in frame-timed `step` could still get a mirror, or "".
static func _pictures_refused(step: AcceptanceStep, drawn: Dictionary[String, String]) -> String:
	AcceptanceEyeImage.begin_step(step)
	var shots: AcceptanceScreenshots = AcceptanceScreenshots.new()
	shots.reads_live_view = true
	shots.xr_session = func() -> bool: return true
	var problem: String = "" if not shots.mirror_for_pictures() else "a check may ask for the mirror"
	for check: String in drawn:
		var base: AcceptanceDrawnBase = _opened(check, step) if problem == "" else null
		if base != null and base.mirrored:
			problem = "%s would open the base with the mirror here" % check
	AcceptanceEyeImage.end_step()
	return problem
