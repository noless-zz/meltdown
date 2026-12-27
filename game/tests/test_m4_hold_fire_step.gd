extends RefCounted

## The m4 suite's `components_bank` step carries the `hold_fire` check (#3098,
## CMB-3, DEV-6, decision record 0005): run 12345's first level flies with the
## shipped rule. `test_m4_components_bank_step.gd` flies the whole step through the
## runner; here the check judges that level with the rule, without it and with
## another time.

const Check := preload("res://acceptance/checks/hold_fire_check.gd")
const BankStep := preload("res://tests/test_m4_components_bank_step.gd")
const TICKS: int = 300


## Run 12345's first level flown for `TICKS` on the step's inputs, with `rule`
## in place of the shipped one.
func _flown(rule: HoldFire) -> LocalSession:
	var step: AcceptanceStep = BankStep.step()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = AcceptanceRunStep.run_for(step)
	var path: String = level_start.run.level_source()
	var rules: RunLevelRules = level_start.run_rules(path)
	rules.hold_fire = rule
	var world: Node3D = Node3D.new()
	var session: LocalSession = LevelStart.level_session(world, path,
		ReplayInputSource.new(Replay.load_file(step.replay_path)), rules, level_start.run_tuning(path),
		level_start.run_drop_seed(path))
	world.free()
	while session.sim.tick < TICKS:
		session.advance(ShipState.TICK_DT)
	return session


func test_the_step_lists_the_check() -> String:
	return "" if BankStep.step().has_check(Check.CHECK) else "components_bank does not list hold_fire"


func test_the_check_passes_with_the_shipped_rule_only() -> String:
	var measured: Dictionary = {}
	var shipped: Array = Check.judge(_flown(RunLevelRules.read_hold_fire(RunLevelRules.HOLD_FIRE_FILE)), measured)
	if shipped[0] != AcceptanceReport.RESULT_PASS or measured.get("hold_fire_seconds") != 3.0:
		return "with the shipped rule: %s, measured %s" % [shipped, measured]
	var without: Array = Check.judge(_flown(null), {})
	if without[0] != AcceptanceReport.RESULT_FAIL or not String(without[1]).contains("without the hold fire rule"):
		return "without the rule: %s" % [without]
	var short: Array = Check.judge(_flown(HoldFire.parse_json("{\"seconds\": 1}")), {})
	return "" if short[0] == AcceptanceReport.RESULT_FAIL else "with one second: %s" % [short]
