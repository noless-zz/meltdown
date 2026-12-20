extends RefCounted

## A frame_budget step samples its CPU and view-update parts on a headless display when the launch
## switch is given (#2720, `AcceptanceHeadlessParts`), and never judges them there.

const STEP_SECONDS: float = 0.05
const FRAMES: int = 10
const WORK_USEC: int = 1000
## Far over any frame's budget, so a verdict on frame times would show.
const LATE_FRAME_S: float = 0.5


class FakeMain:
	extends Node
	var session: LocalSession = LocalSession.new()


## What `parts` reports after FRAMES frames of `tree`, driven as the engine runs them: the frame's
## signal, the first and the last node, the tweens. Each frame has 1 ms of work in the part "map".
static func _fly(parts: AcceptanceCpuParts, tree: SceneTree) -> Dictionary:
	var main: FakeMain = FakeMain.new()
	var before: int = tree.root.get_child_count()
	parts.begin(main)
	parts.listen(tree)
	var edges: Array[Node] = tree.root.get_children().slice(before)
	for frame: int in FRAMES:
		tree.process_frame.emit()
		edges[0].call("_process", LATE_FRAME_S)
		parts.add_frame(LATE_FRAME_S)  # The runner's frame: records the one before.
		ViewPartTimes.begin()
		OS.delay_usec(WORK_USEC)
		ViewPartTimes.lap(&"map")
		edges[1].call("_process", LATE_FRAME_S)
		for tween: Tween in tree.get_processed_tweens():
			tween.custom_step(LATE_FRAME_S)
			tween.kill()
	var measurements: Dictionary = {}
	parts.report(measurements)
	parts.end()
	main.free()
	return measurements


static func _headless_parts(seconds: float = STEP_SECONDS) -> AcceptanceCpuParts:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new(0.0, seconds)
	parts.headless = AcceptanceHeadlessParts.new()
	return parts


func test_with_the_switch_the_parts_add_up_to_the_view_update() -> String:
	var tree: SceneTree = SceneTree.new()  # The runner has none of its own.
	var found: Dictionary = _fly(_headless_parts(1.0), tree)
	tree.free()
	# The first frame has no finished frame before it.
	if found.get("view_parts_frames", 0) != FRAMES - 1:
		return "%s frames were split, expected %d" % [found.get("view_parts_frames", 0), FRAMES - 1]
	var view: float = found["cpu_view_update_mean_ms"]
	if view < WORK_USEC / 1000.0 or float(found["cpu_view_part_map_mean_ms"]) < WORK_USEC / 1000.0:
		return "1 ms of work gave a view update of %.3f ms and a map of %.3f" % [view, found["cpu_view_part_map_mean_ms"]]
	var summed: float = 0.0
	var parts: int = 0
	for key: String in found:
		if key.begins_with("cpu_view_part_") and key.ends_with("_mean_ms"):
			summed += float(found[key])
			parts += 1
	# Each part is rounded to 0.001 ms and the view update to 0.01.
	if absf(summed - view) > 0.006 + 0.0005 * parts:
		return "the parts add up to %.3f ms, the view update is %.3f" % [summed, view]
	if not String(found["cpu_parts_summary"]).begins_with(AcceptanceHeadlessParts.NOTE) \
			or found.get(AcceptanceHeadlessParts.MEASUREMENT_KEY, "") != AcceptanceHeadlessParts.NOTE:
		return "the report does not say it is from a headless run: %s" % found
	return ""


func test_without_the_switch_nothing_is_sampled_as_before() -> String:
	var tree: SceneTree = SceneTree.new()
	var found: Dictionary = _fly(AcceptanceCpuParts.new(0.0, 1.0), tree)
	tree.free()
	var expected: Dictionary = {"cpu_parts_frames": 0, "cpu_parts_summary": "CPU parts: no frames sampled"}
	return "" if found == expected else "the report is %s, expected %s" % [found, expected]


func test_every_run_samples_the_same_ticks_however_long_the_frames_are() -> String:
	var tree: SceneTree = SceneTree.new()
	var found: Dictionary = _fly(_headless_parts(), tree)
	tree.free()
	# 0.05 s is three ticks, of which the first has no finished frame; each frame here took 0.5 s.
	return "" if found.get("view_parts_frames", 0) == 2 else "%s frames sampled, expected 2" % found.get("view_parts_frames", 0)


func test_the_sleep_is_off_while_the_step_runs_and_back_after() -> String:
	var before: int = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = 5000
	var tree: SceneTree = SceneTree.new()
	var ended: Array[int] = [0]
	var headless: AcceptanceHeadlessParts = AcceptanceHeadlessParts.new()
	headless.start(func() -> void: ended[0] += 1)
	var during: int = OS.low_processor_usage_mode_sleep_usec
	headless.scripts_done(tree)
	headless.stop()
	var after: int = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = before
	headless.scripts_done(tree)  # The last node may run once more before it is freed.
	for tween: Tween in tree.get_processed_tweens():
		if tween.is_valid():
			tween.custom_step(1.0)
	tree.free()
	if during != 0 or after != 5000:
		return "the sleep was %d usec during the step and %d after, expected 0 and 5000" % [during, after]
	return "" if ended[0] == 0 else "a frame ended after the step did"


func test_only_the_switch_on_a_headless_display_asks_for_it() -> String:
	var given: PackedStringArray = PackedStringArray(["--acceptance=m6", AcceptanceHeadlessParts.ARG])
	var plain: PackedStringArray = PackedStringArray(["--acceptance=m6"])
	if not AcceptanceHeadlessParts.wanted(given, "headless"):
		return "the switch is not read on a headless display"
	for display: String in ["X11", "Windows", "Android"]:
		if AcceptanceHeadlessParts.wanted(given, display):
			return "the switch changes a step on %s, which draws its frames" % display
	return "on without the switch" if AcceptanceHeadlessParts.wanted(plain, "headless") else ""


func test_the_switch_never_makes_a_step_pass_or_fail() -> String:
	var kept: PackedStringArray = AcceptanceHeadlessParts.user_args
	var problem: String = ""
	for required: bool in [false, true]:
		var results: Array[String] = []
		for args: PackedStringArray in [PackedStringArray(), PackedStringArray([AcceptanceHeadlessParts.ARG])]:
			AcceptanceHeadlessParts.user_args = args
			results.append(_verdict(required, not args.is_empty()))
		var expected: String = AcceptanceReport.RESULT_FAIL if required else AcceptanceReport.RESULT_SKIPPED
		if results != [expected, expected]:
			problem = "required %s: %s without and with the switch, expected %s" % [required, results, expected]
			break
	AcceptanceHeadlessParts.user_args = kept
	return problem


## The frame_budget result of a step whose frames are all far over budget, or what went wrong.
static func _verdict(required: bool, switched: bool) -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.checks = [AcceptanceStep.CHECK_FRAME_BUDGET]
	step.measure_seconds = 1.0
	step.required = required
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.main = FakeMain.new()
	runner.on_headset = false
	var checks: AcceptanceChecks = AcceptanceChecks.begin(step, false, false, Callable())
	var tree: SceneTree = SceneTree.new()
	var sampled: int = _fly(checks.cpu_parts, tree).get("view_parts_frames", 0)
	var measurements: Dictionary = {}
	var outcome: Array = checks.run(AcceptanceStep.CHECK_FRAME_BUDGET, step, runner, measurements)
	tree.free()
	runner.main.free()
	runner.free()
	if (sampled > 0) != switched:
		return "%d frames sampled" % sampled
	if not (measurements["over_budget_frames"] as Array).is_empty():
		return "frames held against a limit: %s" % str(measurements["over_budget_frames"])
	return outcome[0]
