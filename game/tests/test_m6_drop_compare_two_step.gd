extends RefCounted

## The m6 `drop_compare_two` step (#2608, SLV-1, LOT-4, DEV-6, decision record
## 0005): `two_guns.replay` (`two_guns_flight.gd`) has two primaries floating
## within the drop pop-up's reach at once, its picture is taken then, and the
## ring must be on the gun the pop-up names.
##
## Re-recording this step only, from the repository root (see `record_switch.gd`):
##
##     MELTDOWN_RECORD_M6=drop_compare_two godot --headless --path game -s res://tests/run_tests.gd
##
## It overwrites the replay and prints the new hash and its length; paste the
## hash into `expected_hash`, and a tick PICTURE_BEFORE_END before the end into
## `screenshot_at_ticks`, of the step in `acceptance/suites/m6/ship.json`.

const STEP_ID: String = "drop_compare_two"
const REPLAY_PATH: String = "res://acceptance/replays/two_guns.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M6"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Flight := preload("res://tests/two_guns_flight.gd")
const CheckFile := preload("res://acceptance/checks/drop_compare_check.gd")
const PICTURE_BEFORE_END: int = 10
const REPLAY_HEADER: String = """# Two robots' rolled primaries floating near the ship at once, with the hold full (#2608).
# Re-record from the repository root, then copy the printed hash into m6/ship.json:
#     MELTDOWN_RECORD_M6=drop_compare_two godot --headless --path game -s res://tests/run_tests.gd
"""


static func _step() -> AcceptanceStep:
	for suite: AcceptanceSuite in AcceptanceSuite.load_named("m6"):
		for found: AcceptanceStep in suite.steps:
			if found.id == STEP_ID:
				return found
	return null


## The pop-up and its ring as the flight leaves them, both updated after every
## tick as the scene's frames do, from an eye at the ship.
static func _flown() -> DropCompare:
	var compare: DropCompare = DropCompare.new()
	var view: DropCompareView = DropCompareView.new(compare.look)
	var replay: Replay = Replay.load_file(REPLAY_PATH)
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		var ship: ShipState = sim.ships[0]
		compare.update(ship, SessionSnapshots.salvage(sim.salvage), sim.part, sim.tick, sim.get_instance_id())
		view.show_compare(compare)
		view.show_mark(compare, Transform3D(ship.orientation, ship.position).affine_inverse())
	view.free()
	return compare


## Off unless RECORD_SWITCH is `1` or lists STEP_ID; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var session: LocalSession = Flight.record()
	session.replay.expected_hash = session.sim.state_hash()
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(REPLAY_PATH), FileAccess.WRITE)
	if file == null:
		return "could not write %s: %s" % [REPLAY_PATH, error_string(FileAccess.get_open_error())]
	file.store_string(REPLAY_HEADER + session.replay.to_text())
	file.close()
	print("Meltdown: recorded %s: seed %d, %d ticks, picture at %d, hash %d" % [REPLAY_PATH, session.sim.run_seed,
		session.sim.tick, session.sim.tick - PICTURE_BEFORE_END, session.replay.expected_hash])
	return ""


static func _guns_at(replay: Replay, tick: int) -> Array[SalvageItem]:
	var flown: Array = CheckFile.flown_to(replay, tick)
	var none: Array[SalvageItem] = []
	return CheckFile.primaries_near(flown[0], DropCompareLook.load_file().numbers["open_distance_m"]) \
		if flown[0] != null else none


func test_the_step_is_in_the_ship_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "the m6 suite has no %s step" % STEP_ID
	var want: Array[String] = ["final_hash", "no_script_errors", "drop_compare", "drop_compare_ring"]
	if found.checks != want or found.replay_path != REPLAY_PATH or found.screenshot_ticks.size() != 1:
		return "the step checks %s flying %s, pictures at %s" % [found.checks, found.replay_path, found.screenshot_ticks]
	return ""


func test_the_replay_ends_on_its_hash_every_time() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "the m6 suite has no %s step" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		var sim: Sim = replay.run() if replay.error == "" else null
		if sim == null:
			return "the replay does not fly: %s%s" % [replay.error, replay.run_error]
		if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
			return "run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
				% [attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
	return ""


func test_two_guns_are_in_range_at_the_picture() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "the m6 suite has no %s step" % STEP_ID
	var guns: Array[SalvageItem] = _guns_at(Replay.load_file(REPLAY_PATH), found.screenshot_ticks[0])
	if guns.size() != 2 or guns[0].part_id == guns[1].part_id:
		return "at tick %d the guns in range are %s" % [found.screenshot_ticks[0],
			guns.map(func(gun: SalvageItem) -> String: return gun.part_id)]
	return ""


func test_both_checks_pass_on_the_flight() -> String:
	var found: AcceptanceStep = _step()
	var compare: DropCompare = _flown()
	var verdict: Array = CheckFile.judge(Replay.load_file(REPLAY_PATH), compare.openings, compare.closings, compare.look)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "drop_compare gave %s" % [verdict]
	verdict = CheckFile.judge_ring(Replay.load_file(REPLAY_PATH), found.screenshot_ticks, compare)
	return "" if verdict[0] == AcceptanceReport.RESULT_PASS else "drop_compare_ring gave %s" % [verdict]


func test_the_ring_check_fails_the_other_gun_no_ring_and_one_gun() -> String:
	var tick: int = _step().screenshot_ticks[0]
	var ticks: Array[int] = [tick]
	var compare: DropCompare = _flown()
	compare.rings[tick] = _guns_at(Replay.load_file(REPLAY_PATH), tick)[1].position
	var verdict: Array = CheckFile.judge_ring(Replay.load_file(REPLAY_PATH), ticks, compare)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not "the ring is" in str(verdict[1]):
		return "a ring on the other gun gave %s" % [verdict]
	compare.rings.erase(tick)
	verdict = CheckFile.judge_ring(Replay.load_file(REPLAY_PATH), ticks, compare)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not "no gun wore" in str(verdict[1]):
		return "no ring gave %s" % [verdict]
	var early: Array[int] = [int(compare.openings[0]["tick"])]
	verdict = CheckFile.judge_ring(Replay.load_file(REPLAY_PATH), early, compare)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not "wanted two" in str(verdict[1]):
		return "one gun in range gave %s" % [verdict]
	return ""


## The replay pins one flight; this checks the source still flies one that ends
## with the ship alive and two guns in range.
func test_the_flight_can_still_be_recorded() -> String:
	var session: LocalSession = Flight.record()
	var ship: ShipState = session.sim.ships[0]
	var guns: Array[SalvageItem] = CheckFile.primaries_near(session.sim,
		DropCompareLook.load_file().numbers["open_distance_m"])
	if ship.is_destroyed() or guns.size() != 2:
		return "after %d ticks: hull %.1f, %d guns in range" % [session.sim.tick, ship.hull, guns.size()]
	return ""
