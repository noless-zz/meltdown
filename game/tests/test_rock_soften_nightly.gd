extends RefCounted

## The m6 `rock_soften` step as the headset's `nightly` run starts it (#2587,
## GFX-1, CMF-6, DEV-7, DEV-8). `nightly` flies every suite but the soak in
## name order, m0 to m6, and m6 begins with its `ship` part, where the last
## step before `rock_soften` that draws a level is `launch_fade`: a seed level
## (1200724404) drawn in place of the test tunnel, which the plain replay steps
## after it (`slot_popup_sides`, `reactor_solid`, `accel_vignette`) leave drawn.
## On the Quest 3 the check then failed with "the main scene shows no test
## tunnel" before it measured anything; run alone, as in CI, the tunnel was
## still there. These fly `launch_fade` to `rock_soften` in that order on the
## real scene and pin that the check finds its wall, and that a check that
## still cannot find one says where it looked and what the scene showed.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const CHECK: GDScript = preload("res://acceptance/checks/rock_soften_check.gd")
const BEFORE_ID: String = "launch_fade"


static func _m6_steps() -> Array[AcceptanceStep]:
	var found: Array[AcceptanceStep] = []
	for suite: AcceptanceSuite in AcceptanceSuite.load_named(AcceptanceSuite.NIGHTLY):
		if suite.name == "m6":
			found = suite.steps
	return found


static func _main() -> Node3D:
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate() as Node3D
	main.get_node("XRRig").call("build")
	main.call("_ready")
	return main


## Nightly's m6 steps from `launch_fade` to `rock_soften`, or [] when the
## order this test copies has changed.
static func _nightly_run_up() -> Array[AcceptanceStep]:
	var steps: Array[AcceptanceStep] = _m6_steps()
	var last_level: int = -1
	for index: int in steps.size():
		if steps[index].id == CHECK.CHECK:
			var got: Array[AcceptanceStep] = []
			if last_level >= 0 and steps[last_level].id == BEFORE_ID:
				got = steps.slice(last_level, index + 1)
			return got
		if steps[index].level_seed != AcceptanceStep.NO_SEED or steps[index].level != "":
			last_level = index
	return []


## The nightly order this test copies: `launch_fade` is the last step before
## `rock_soften` that draws a level.
func test_nightly_draws_a_seed_level_last_before_the_step() -> String:
	var steps: Array[AcceptanceStep] = _nightly_run_up()
	if steps.is_empty():
		return "nightly's m6 no longer draws %s's level last before rock_soften; update this test's start state" % BEFORE_ID
	if steps[0].level_seed == AcceptanceStep.NO_SEED:
		return "%s flies no seed level" % BEFORE_ID
	return ""


## AC1 and AC3: after `launch_fade`, the check finds the tunnel's wall and,
## headless, judges it skipped, neither passed nor failed. (The step's own
## result is `AcceptanceReport.combine` of all its checks, so with its hash
## and error checks passing it reads `pass`, with the check's skip in its message.)
func test_after_a_seed_level_the_check_finds_the_tunnel() -> String:
	var steps: Array[AcceptanceStep] = _nightly_run_up()
	if steps.size() < 2:
		return "nightly's m6 has no run-up to rock_soften from %s" % BEFORE_ID
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps = steps
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node3D = _main()
	runner.setup(main, suites, null)
	var frames: int = 0
	var tunnel_after_first: bool = true
	while not runner.finished and frames < TreeStep.FRAME_LIMIT:
		runner.process_frame()
		frames += 1
		if runner.get("_step_index") == steps.size() - 1 and not runner.get("_step_started"):
			tunnel_after_first = main.get_node_or_null(LevelSwitch.TUNNEL_NODE) != null
	var problem: String = ""
	if not runner.finished or runner.reports.is_empty():
		problem = "the run did not finish in %d frames: %s" % [frames, "\n".join(runner.messages)]
	elif tunnel_after_first:
		problem = "launch_fade left the test tunnel drawn, so this is not the headset's start state"
	else:
		var recorded: Array = runner.reports[0].steps
		var result: Dictionary = recorded[-1] if recorded.size() == steps.size() else {}
		if str(result.get("id", "")) != CHECK.CHECK:
			problem = "the report holds %s" % [recorded]
		elif str(result["result"]) == AcceptanceReport.RESULT_FAIL \
				or not str(result["message"]).contains("%s: headless display" % CHECK.CHECK):
			problem = "rock_soften gave %s: %s" % [result["result"], result["message"]]
		elif main.get_node_or_null(LevelSwitch.TUNNEL_NODE) == null:
			problem = "the step ended without the test tunnel drawn"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


## The step's start draws the tunnel only when it is missing, and says what it replaced.
func test_the_step_start_draws_the_tunnel_over_a_level() -> String:
	var world: Node3D = Node3D.new()
	world.add_child(LevelView.new())
	var said: String = AcceptanceRockSoften.draw_tunnel(world)
	var problem: String = ""
	if world.get_node_or_null(LevelSwitch.TUNNEL_NODE) == null or world.get_node_or_null(LevelView.NODE_NAME) != null:
		problem = "the scene shows %s" % LevelSwitch.shown(world)
	elif not said.contains(LevelView.NODE_NAME):
		problem = "it replaced \"%s\"" % said
	elif AcceptanceRockSoften.draw_tunnel(world) != "":
		problem = "a tunnel already drawn was drawn again"
	world.free()
	return problem


## AC2: no wall found names the node looked for, where, and what the scene showed.
func test_no_tunnel_names_the_node_and_the_level_shown() -> String:
	var world: Node3D = Node3D.new()
	world.name = "Main"
	world.add_child(LevelView.new())
	var message: String = CHECK.no_tunnel_message(world)
	world.free()
	for part: String in ["\"%s\"" % LevelSwitch.TUNNEL_NODE, "under Main", LevelView.NODE_NAME, "level source"]:
		if not message.contains(part):
			return "\"%s\" does not say %s" % [message, part]
	if not CHECK.no_tunnel_message(null).contains(LevelSwitch.TUNNEL_NODE):
		return "with no scene the message does not name the node"
	return ""


func test_shown_names_what_is_drawn() -> String:
	var world: Node3D = Node3D.new()
	var empty: String = LevelSwitch.shown(world)
	var tunnel: Node3D = Node3D.new()
	tunnel.name = LevelSwitch.TUNNEL_NODE
	world.add_child(tunnel)
	var only_tunnel: String = LevelSwitch.shown(world)
	world.free()
	if not empty.begins_with("neither") or only_tunnel != "the test tunnel":
		return "shown gave \"%s\" and \"%s\"" % [empty, only_tunnel]
	return ""
