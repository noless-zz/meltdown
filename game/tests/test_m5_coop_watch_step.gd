extends RefCounted

## The m5 `coop_watch` step (#3198, MP-1, MP-10, COOP-4, decision records 0005 and 0029): it is in the m5
## suite, the runner flies it headless and it passes, with the bot watched in every view
## and the scene's own level put back. One of its frames takes longer than a player's game
## waits for a host and than ENet does (#3376); a host who is really quiet or gone fails it.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_watch_check.gd")
const STEP_ID: String = "coop_watch"


## A host's game that stands still, as on a frozen headset.
class Silent extends HostedCoop:
	var game: HostedCoop

	func tick() -> bool:
		return false

	func stop() -> void:
		game.stop()


static func _suite() -> AcceptanceSuite:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			var suite: AcceptanceSuite = AcceptanceSuite.new()
			suite.name = "m5"
			suite.steps.append(found)
			return suite
	return null


func test_the_runner_passes_the_step_over_a_long_frame_and_puts_the_scene_back() -> String:
	var frame_msec: int = maxi(HostSilence.new().lost_msec, ConnectionRules.new().timeout_max_msec) + 500
	return _fly(func(_check: RefCounted) -> void: OS.delay_msec(frame_msec), _passed.bind(frame_msec))


func test_a_host_who_falls_silent_fails_the_step() -> String:
	return _fly(func(check: RefCounted) -> void:
		var pair: AcceptanceCoopRunPair = check._pair
		var silent: Silent = Silent.new()
		silent.game = pair.host.coop
		silent.host = pair.host.coop.host
		silent.client = pair.host.coop.client
		pair.host.coop = silent
		# As many frames as it takes the pilot to read that the host is waited for.
		var now: int = Time.get_ticks_msec()
		for frame: int in ceili(float(HostSilence.new().sign_msec) / AcceptancePatientWatch.MOST_MSEC) + 1:
			pair.bot.ended_early(now + frame * AcceptancePatientWatch.MOST_MSEC), _not_back)


func test_a_host_who_is_gone_fails_the_step() -> String:
	return _fly(func(check: RefCounted) -> void: check._pair.host.stop(), _not_back)


static func _passed(runner: AcceptanceRunner, frame_msec: int) -> String:
	if runner.exit_code != AcceptanceRunner.EXIT_PASS:
		return "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
	if not str(measured.get("behind_screenshot", "")).contains("no frame was drawn"):
		return "a headless run saved a screenshot: %s" % measured
	if float(measured.get("longest_frame_seconds", 0.0)) < frame_msec / 1000.0:
		return "the step never saw the long frame: %s" % measured
	if (runner.main.get("level_start") as LevelStart).coop_flown != null \
			or (runner.main.get("destroyed") as DestroyedWiring).end_screen_up():
		return "the step left the scene in the co-op game"
	return "the step left its scratch profile" if FileAccess.file_exists(Check.PROFILE_FILE) else ""


static func _not_back(runner: AcceptanceRunner) -> String:
	var said: String = str(runner.reports[0].steps[0].get("message", ""))
	if runner.exit_code == AcceptanceRunner.EXIT_PASS or not said.contains("the room did not come back"):
		return "without a host the step says: %s" % said
	return ""


## Flies the step headless; `meddle` is called once with its check, between two of its
## frames, as soon as the room is up. What `judge` says of the runner.
static func _fly(meddle: Callable, judge: Callable) -> String:
	var suite: AcceptanceSuite = _suite()
	if suite == null or suite.steps[0].checks[-1] != Check.CHECK:
		return "m5 has no %s step that ends in its check" % STEP_ID
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var watch: CoopWatchWiring = (main.get("destroyed") as DestroyedWiring).watch
	var meddled: bool = false
	var frames: int = 0
	while not runner.finished and frames < TreeStep.FRAME_LIMIT * 4:
		runner.process_frame()
		frames += 1
		if not meddled and watch.fade.room >= 1.0:
			meddled = true
			meddle.call(runner.frame_hook().results[Check.CHECK + "_work"])
	var problem: String = "the step never ended" if not runner.finished else str(judge.call(runner))
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem if meddled or problem != "" else "the room never came"
