extends RefCounted

## The `run_advances` recorder and the acceptance runner work out the next
## level's hash the same way (#2030, RUN-1, GEN-2, ARC-2, DEV-1). The runner's
## side here is the scene: the run `AcceptanceRunStep.begin` hands it, moved on
## by an escape and flown again through `main.restart_level`, as the hub's
## launch does (no level 1 flight, which `test_m4_run_step.gd` already flies).

const RunStepTest := preload("res://tests/test_m4_run_step.gd")
const ShaftStepTest := preload("res://tests/test_m4_shaft_step.gd")


## Levels 2 and 3 of run 12345: the recorder's hash is the hash of the session
## the scene builds, its source carries the depth, and level 2's is the value
## pinned in `m4.json`.
func test_recorder_and_runner_agree_on_levels_2_and_3() -> String:
	var found: AcceptanceStep = RunStepTest.step()
	if found == null:
		return "m4 has no step %s" % RunStepTest.STEP_ID
	var plan: RunPlan = AcceptanceRunStep.plan_for(found.run_seed)
	if plan.level_count() < 3:
		return "run %d has %d levels; the test needs 3" % [found.run_seed, plan.level_count()]
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	AcceptanceRunStep.begin(main, found)
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var problem: String = ""
	for index: int in [1, 2]:
		var recorded: int = RunStepTest.next_level_hash(found, index)
		level_start.source = level_start.run.after_level(ExitRule.Outcome.ESCAPED, 1.0, {})
		main.call("restart_level", true)
		var flown: int = AcceptanceRunLevel.of_session(main.get("session") as LocalSession)
		var want: String = AcceptanceRunLevel.source(plan, index)
		if level_start.source != want or not want.contains("depth=%d" % (index + 1)):
			problem = "level %d flies %s, expected %s with its depth" % [index + 1, level_start.source, want]
		elif recorded != flown:
			problem = "level %d: the recorder works out %d, the runner %d" % [index + 1, recorded, flown]
		elif index == 1 and recorded != found.expected_next_level_hash:
			problem = "level 2's hash %d is not the %d pinned in m4.json" % [recorded, found.expected_next_level_hash]
		if problem != "":
			break
	main.free()
	return problem


## The shaft_choice recorder builds on the same run setup and still writes the
## value pinned in `m4.json`; a different shaft gives a different level.
func test_shaft_choice_recorder_keeps_its_pinned_value() -> String:
	var found: AcceptanceStep = ShaftStepTest.step()
	if found == null:
		return "m4 has no step %s" % ShaftStepTest.STEP_ID
	var recorded: int = ShaftStepTest.next_level_hash(found)
	if recorded != found.expected_next_level_hash:
		return "the recorder writes %d, m4.json pins %d" % [recorded, found.expected_next_level_hash]
	var advances: AcceptanceStep = RunStepTest.step()
	if advances != null and recorded == RunStepTest.next_level_hash(advances, 1):
		return "the picked shaft's level hashes as the plain level 2: the shaft's robots are lost"
	return ""


## A run that flies nothing has no next-level hash.
func test_no_run_has_no_hash() -> String:
	if AcceptanceRunLevel.of_run(null) != AcceptanceStep.NO_HASH:
		return "a missing run gave a hash"
	var step: AcceptanceStep = AcceptanceStep.new()
	if AcceptanceRunStep.run_for(step) != null:
		return "a step without a run seed got a run"
	return ""
