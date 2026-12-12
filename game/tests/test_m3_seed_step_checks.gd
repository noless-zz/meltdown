extends RefCounted

## The suite-file and state checks the m3 generated-level step relies on
## (#460, #494, GEN-2, RUN-4, DEV-6): a step's `seed` and `expected_level_hash`
## are read and checked, a seed step refuses a replay with a level of its own,
## and the `debris_fallen` check counts only entries that have come down.
##
## Split out of `test_m3_seed_step.gd` (#2153) to keep that file under the
## 300-line limit. These tests fly nothing and need none of its helpers; the
## step itself is tested there.

const STEP_ID: String = "bot_generated_escape"
const SeedPick := preload("res://tests/m3_seed_pick.gd")


static func step() -> AcceptanceStep:
	return SeedPick.find_step(STEP_ID)


func test_seed_is_read_and_checked() -> String:
	var cases: Dictionary[String, String] = {
		"\"seed\": -1, \"replay\": \"r\"": "steps[0].seed: must be a whole number",
		"\"seed\": 1.5, \"replay\": \"r\"": "steps[0].seed: must be a whole number",
		"\"seed\": \"205\", \"replay\": \"r\"": "steps[0].seed: must be a whole number",
		"\"seed\": 5": "steps[0].seed: only used with a replay",
		"\"seed\": 5, \"replay\": \"r\", \"level\": \"g2\"": "steps[0].seed: a step flies a level file or a seed",
	}
	for fields: String in cases:
		var suite: AcceptanceSuite = AcceptanceSuite.parse_json(
			"{\"name\": \"t\", \"steps\": [{\"id\": \"a\", \"checks\": [\"no_script_errors\"], %s}]}" % fields)
		if not suite.error.contains(cases[fields]):
			return "%s gave '%s', expected it to say %s" % [fields, suite.error, cases[fields]]
	var read: AcceptanceSuite = AcceptanceSuite.parse_json(
		"{\"name\": \"t\", \"steps\": [{\"id\": \"a\", \"replay\": \"r\", \"seed\": 0, \"checks\": [\"debris_fallen\"]}]}")
	if read.error != "" or read.steps[0].level_seed != 0:
		return "seed 0 read as %s" % (read.error if read.error != "" else str(read.steps[0].level_seed))
	return ""


func test_expected_level_hash_is_read_and_checked() -> String:
	var cases: Dictionary[String, String] = {
		"\"checks\": [\"level_hash\"]": "steps[0].expected_level_hash: needed",
		"\"checks\": [\"outcome\"], \"expected_outcome\": \"LOST\", \"expected_level_hash\": 1":
			"steps[0].expected_level_hash: only used",
		"\"checks\": [\"level_hash\"], \"expected_level_hash\": -3": "must be a whole number",
	}
	for fields: String in cases:
		var suite: AcceptanceSuite = AcceptanceSuite.parse_json(
			"{\"name\": \"t\", \"steps\": [{\"id\": \"a\", \"replay\": \"r\", %s}]}" % fields)
		if not suite.error.contains(cases[fields]):
			return "%s gave '%s', expected it to say %s" % [fields, suite.error, cases[fields]]
	return ""


## A seed step whose replay brings its own level is refused, not flown.
func test_a_replay_with_a_level_is_refused_for_a_seed_step() -> String:
	var replay: Replay = Replay.new(0, 1)
	replay.add_box(Vector3i(-1000, -1000, -1000), Vector3i(1000, 1000, 1000))
	var problem: String = AcceptanceStepLevel.fly_seed(null, step().level_seed, replay, ReplayInputSource.new(replay))
	if not problem.contains("carries a level of its own"):
		return "gave '%s'" % problem
	return ""


## The debris check fails a run where nothing fell and passes one where a rock did.
func test_debris_fallen_check() -> String:
	var sim: Sim = Sim.new(0, 1)
	var measured: Dictionary = {}
	var none: Array = AcceptanceStateChecks.debris_fallen(sim, measured)
	if none[0] != AcceptanceReport.RESULT_FAIL or measured.get("debris") != 0:
		return "no debris gave %s, %s" % [none, measured]
	var debris: MeltdownDebris = MeltdownDebris.parse_json(
		"[{\"position\": [0, 0, -10], \"radius\": 1, \"after_seconds\": 1}]")
	sim.set_debris(debris)
	if AcceptanceStateChecks.debris_fallen(sim, measured)[0] != AcceptanceReport.RESULT_FAIL:
		return "debris before the meltdown counted as fallen"
	debris.elapsed_ticks = debris.after_ticks[0]
	var fell: Array = AcceptanceStateChecks.debris_fallen(sim, measured)
	if fell[0] != AcceptanceReport.RESULT_PASS or measured.get("debris_fallen") != 1:
		return "a solid entry gave %s, %s" % [fell, measured]
	return ""
