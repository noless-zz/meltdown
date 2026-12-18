extends RefCounted

## The m6 `wall_centres` and `wall_calm` steps as the headset's `nightly` run
## starts them (#2651, LGT-1, GFX-1, DEV-6, DEV-8). Both fly the test tunnel and
## name no level, but in nightly's order a step that draws G2 comes just before
## each: `guide_lights_g2` before `wall_centres`, `wall_centres_g2` before
## `wall_calm`. They judged G2's room, so `wall_centres` and `wall_centres_g2`
## reported the same numbers. These fly each pair in that order on the real
## scene and pin that the test tunnel is drawn, and named in the step's message.
##
## These runs are headless, so the checks end skipped: the wall is chosen and
## named before they look for a display.

## Frames for both flights of a pair, with room to spare.
const FRAME_LIMIT: int = 20000
## Each tunnel step, and the step that draws a level last before it.
const CENTRES: String = "wall_centres"
const BEFORE_CENTRES: String = "guide_lights_g2"
const CALM: String = "wall_calm"
const BEFORE_CALM: String = "wall_centres_g2"


## Nightly's m6 steps from the last one before `id` that draws a level, to `id`.
static func _run_up(id: String) -> Array[AcceptanceStep]:
	for suite: AcceptanceSuite in AcceptanceSuite.load_named(AcceptanceSuite.NIGHTLY):
		if suite.name != "m6":
			continue
		var last_level: int = 0
		for index: int in suite.steps.size():
			if suite.steps[index].id == id:
				return suite.steps.slice(last_level, index + 1)
			if suite.steps[index].level_seed != AcceptanceStep.NO_SEED or suite.steps[index].level != "":
				last_level = index
	return []


## Flies nightly's run-up to `id` on the real scene: "" or what was wrong.
static func _fly(id: String, before: String) -> String:
	var steps: Array[AcceptanceStep] = _run_up(id)
	if steps.size() < 2 or steps[0].id != before:
		return "nightly's m6 no longer draws %s's level last before %s; update this test's start state" % [before, id]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps = steps
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate() as Node3D
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	var shown_before: String = ""
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
		if runner.get("_step_index") == steps.size() - 1 and not runner.get("_step_started"):
			shown_before = LevelSwitch.shown(main)
	var problem: String = ""
	var recorded: Array = runner.reports[0].steps if not runner.reports.is_empty() else []
	if not runner.finished or recorded.size() != steps.size():
		problem = "the run did not finish in %d frames: %s" % [frames, "\n".join(runner.messages)]
	elif not shown_before.contains(LevelView.NODE_NAME):
		problem = "%s left %s drawn, so this is not the headset's start state" % [before, shown_before]
	else:
		problem = _judge(recorded[-1], id, LevelSwitch.shown(main))
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


static func _judge(result: Dictionary, id: String, shown: String) -> String:
	var message: String = str(result["message"])
	if str(result["id"]) != id or str(result["result"]) == AcceptanceReport.RESULT_FAIL:
		return "%s gave %s: %s" % [result["id"], result["result"], message]
	if shown != "the test tunnel":
		return "%s ended with %s drawn" % [id, shown]
	if not message.contains("test tunnel box 0 (tunnel)"):
		return "%s's message does not name the test tunnel: %s" % [id, message]
	return ""


func test_wall_centres_judges_the_tunnel_after_the_g2_room() -> String:
	return _fly(CENTRES, BEFORE_CENTRES)


func test_wall_calm_judges_the_tunnel_after_the_g2_room() -> String:
	return _fly(CALM, BEFORE_CALM)


## A step that names a level, seed or run keeps it, and so does a step that judges no wall.
func test_only_a_wall_step_without_a_level_draws_the_tunnel() -> String:
	for step: AcceptanceStep in AcceptanceSuite.load_named("m6")[0].steps:
		var wants: bool = step.id in [CENTRES, CALM]
		if AcceptanceWallViewTunnel.wanted(step) != wants:
			return "%s: draws the tunnel %s, expected %s" % [step.id, not wants, wants]
	return ""


func test_the_tunnel_is_drawn_over_a_level_once() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.replay_path = "res://acceptance/replays/frame_budget_flight.replay"
	step.checks = [CENTRES]
	var world: Node3D = Node3D.new()
	world.add_child(LevelView.new())
	var replaced: String = AcceptanceWallViewTunnel.draw_for(step, world)
	var shown: String = LevelSwitch.shown(world)
	var again: String = AcceptanceWallViewTunnel.draw_for(step, world)
	world.free()
	if not replaced.contains(LevelView.NODE_NAME) or shown != "the test tunnel":
		return "replaced \"%s\" and shows %s" % [replaced, shown]
	if again != "":
		return "a tunnel already drawn was drawn again over %s" % again
	return ""
