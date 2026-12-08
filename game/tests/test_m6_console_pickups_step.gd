extends RefCounted

## The m6 `console_pickups` step (#1597, CRF-1, CRF-2, SLV-3, DEV-6, decision
## record 0005): a run flight that picks up components and rescues a miner,
## after which every cue the scene's frames started must sit on its own line:
## miners on Miners with the count going up, components on Carried, and only
## the hold's own moments on Held.

const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const STEP_ID: String = "console_pickups"
const CHECK_SCRIPT: String = "res://acceptance/checks/console_pickups_check.gd"
const REPLAY: String = "res://acceptance/replays/crew_joins.replay"


static func _step() -> AcceptanceStep:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return null
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_step_is_in_the_look_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
	# crew_joins last turns the run's drops and rescue on and moves on after (#1084).
	var want: Array[String] = ["final_hash", "outcome", "no_script_errors", STEP_ID, "crew_joins"]
	if found.checks != want:
		return "the step checks %s" % [found.checks]
	if found.replay_path != REPLAY:
		return "the step flies %s, expected %s" % [found.replay_path, REPLAY]
	return ""


func test_the_check_passes_cues_each_on_its_own_line() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var started: Array[String] = ["carried: +1 Cell Salts: 1", "miners: Miner aboard: 1",
		"held: Picked up Needle Gun", "carried: +2 Scrap Alloy: 2", "held: Slotted Needle Gun",
		"miners: Miner aboard: 2"]
	var verdict: Array = check.judge(started, ConsoleCueLook.new(), 2, 2)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "cues on their own lines gave %s" % [verdict]
	return ""


func test_the_check_fails_a_miner_on_the_hold_line() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var look: ConsoleCueLook = ConsoleCueLook.new()
	var cases: Dictionary = {
		"held: Miner aboard: 1": "a miner's or a component's cue",
		"held: +1 Cell Salts: 1": "a miner's or a component's cue",
		"held: Miner aboard": "not a reason of the hold",
	}
	for wrong: String in cases:
		var started: Array[String] = ["carried: +1 Cell Salts: 1", "miners: Miner aboard: 1", wrong]
		var verdict: Array = check.judge(started, look, 1, 1)
		if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains(cases[wrong]):
			return "\"%s\" gave %s" % [wrong, verdict]
	return ""


func test_the_check_fails_missing_or_wrong_counts() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var look: ConsoleCueLook = ConsoleCueLook.new()
	var cases: Array = [
		[["carried: +1 Cell Salts: 1"] as Array[String], 1, "0 Miners cues for 1 rescues"],
		[["miners: Miner aboard: 1"] as Array[String], 1, "no component pickup was cued"],
		[["carried: +1 Cell Salts: 1", "miners: Miner aboard: 2"] as Array[String], 1, "not \"Miner aboard: 1\""],
		[["carried: Cell Salts", "miners: Miner aboard: 1"] as Array[String], 1, "not in the look's words"],
		[[] as Array[String], 0, "must pick up a component and rescue a miner"],
	]
	for case: Array in cases:
		var started: Array[String] = case[0]
		var verdict: Array = check.judge(started, look, case[1], 1)
		if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains(case[2]):
			return "%s gave %s, expected \"%s\"" % [started, verdict, case[2]]
	return ""


func test_a_template_matches_its_filled_words_only() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var pairs: Array = [
		["{part} replaced {old}", "Needle Gun replaced Pulse Cannon", true],
		["{part} replaced {old}", "Slotted Needle Gun", false],
		["+{rise} {name}: {count}", "+2 Core Glass: 5", true],
		["+{rise} {name}: {count}", "2 Core Glass", false],
		["Miner aboard: {count}", "Miner aboard: 3", true],
	]
	for pair: Array in pairs:
		if bool(check.matches(pair[0], pair[1])) != pair[2]:
			return "\"%s\" against \"%s\" was not %s" % [pair[1], pair[0], pair[2]]
	return ""


## A step that starts more cues than the log keeps is told so rather than
## judged on a part of them (#1994).
func test_a_step_past_the_log_is_told_so() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var look: ConsoleCueLook = ConsoleCueLook.new()
	look.max_logged = 16
	var cues: ConsoleCues = ConsoleCues.new(look)
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.FALLBACK, {})
	tally.update({}, 0, {}, true)
	for rescued: int in range(1, 6):
		tally.update({}, rescued, {}, true)
		cues.take(null, tally, 1.0 / 60.0)
	cues.step_mark = cues.started_count
	for rescued: int in range(6, 22):
		tally.update({}, rescued, {}, true)
		cues.take(null, tally, 1.0 / 60.0)
	var within: String = check.overflow(cues)
	tally.update({}, 22, {}, true)
	cues.take(null, tally, 1.0 / 60.0)
	var past: String = check.overflow(cues)
	if within != "":
		return "16 cues in a log of 16 gave \"%s\"" % within
	if not past.contains("started 17 cues") or not past.contains("16"):
		return "17 cues in a log of 16 gave \"%s\"" % past
	return ""
