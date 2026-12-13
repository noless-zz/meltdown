extends RefCounted

## The m6 `drop_compare` step (#1919, SLV-1, CMB-1, DEV-6, decision record
## 0005): lane-a's rolled-drop flight, after which the cockpit pop-up must
## have opened on the rolled Needle Gun with its tag, compared it with the
## empty slot it went to, and closed when the bot took it. The pop-up is fed
## here tick by tick, as the scene's frames feed it.

const PART_PATH: String = "res://acceptance/suites/m6/ship.json"
const STEP_ID: String = "drop_compare"
const CHECK_SCRIPT: String = "res://acceptance/checks/drop_compare_check.gd"
const REPLAY: String = "res://acceptance/replays/rolled_drop.replay"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


## A flight the m6 ship part flies before this step, in which the bot
## passes primary drops of its own (#2234).
const EARLIER_REPLAY: String = "res://acceptance/replays/slot_choice_replace.replay"


## The pop-up as the flight leaves it, updated after every tick.
static func _flown() -> DropCompare:
	return _fly(REPLAY, DropCompare.new())


## Flies `path` and updates `compare` after every tick, as the scene's frames
## do, with the sim's instance id as the session's number, as the scene passes.
static func _fly(path: String, compare: DropCompare) -> DropCompare:
	var replay: Replay = Replay.load_file(path)
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		compare.update(sim.ships[0], SessionSnapshots.salvage(sim.salvage), sim.part, sim.tick, sim.get_instance_id())
	return compare


func test_the_step_is_in_the_ship_part() -> String:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return "m6 ship has no %s step" % STEP_ID
	var found: AcceptanceStep = _step()
	if found == null:
		return "the m6 suite does not load with the %s step" % STEP_ID
	var want: Array[String] = ["final_hash", "no_script_errors", STEP_ID]
	if found.checks != want:
		return "the step checks %s" % [found.checks]
	if found.replay_path != REPLAY or found.screenshot_ticks.is_empty():
		return "the step flies %s with screenshots at %s" % [found.replay_path, found.screenshot_ticks]
	return ""


func test_the_flight_opens_the_pop_up_and_the_check_passes() -> String:
	var compare: DropCompare = _flown()
	var check: GDScript = load(CHECK_SCRIPT)
	var verdict: Array = check.judge(Replay.load_file(REPLAY), compare.openings, compare.closings, compare.look)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "the check gave %s" % [verdict]
	var step: AcceptanceStep = _step()
	var shot: int = step.screenshot_ticks[0] if step != null else -1
	var opened: int = int(compare.openings[0]["tick"])
	if shot < opened or shot > opened + 30:
		return "the screenshot at tick %d is not while the pop-up is open (from tick %d)" % [shot, opened]
	return ""


func test_the_check_fails_a_wrong_row_and_a_drop_never_taken() -> String:
	var compare: DropCompare = _flown()
	var check: GDScript = load(CHECK_SCRIPT)
	var openings: Array[Dictionary] = []
	for opening: Dictionary in compare.openings:
		openings.append(opening.duplicate(true))
	openings[0]["rows"][0]["after"] = "999"
	var verdict: Array = check.judge(Replay.load_file(REPLAY), openings, compare.closings, compare.look)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not "lists" in str(verdict[1]):
		return "a wrong row gave %s" % [verdict]
	var away: Array[String] = ["away"]
	verdict = check.judge(Replay.load_file(REPLAY), compare.openings, away, compare.look)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not "taken" in str(verdict[1]):
		return "a drop never taken gave %s" % [verdict]
	var none: Array[Dictionary] = []
	verdict = check.judge(Replay.load_file(REPLAY), none, compare.closings, compare.look)
	if verdict[0] != AcceptanceReport.RESULT_FAIL:
		return "no opening gave %s" % [verdict]
	return ""


## The device's failure (#2234): the scene keeps one pop-up for every step, so
## before the fix the openings of earlier flights were judged against this
## step's replay ("at tick 186 no primary floats near the ship").
func test_the_check_passes_after_an_earlier_flight_in_the_same_scene() -> String:
	var compare: DropCompare = _fly(EARLIER_REPLAY, DropCompare.new())
	if compare.openings.is_empty():
		return "the earlier flight never opened the pop-up, so it shows nothing"
	_fly(REPLAY, compare)
	var check: GDScript = load(CHECK_SCRIPT)
	var verdict: Array = check.judge(Replay.load_file(REPLAY), compare.openings, compare.closings, compare.look)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "after an earlier flight the check gave %s" % [verdict]
	return ""
