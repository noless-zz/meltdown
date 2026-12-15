extends RefCounted

## The m6 `canopy_weapons` check (#2450, CMB-1, CMF-8, DEV-6, decision record
## 0005), joined to the `console_readouts` step (a weapon switch) and the
## `console_rounds` step (secondaries fired empty). Those steps' own tests run
## them through the acceptance runner; these check the verdicts it can give.

const CHECK_SCRIPT: String = "res://acceptance/checks/canopy_weapons_check.gd"
const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const STEPS: Array[String] = ["console_readouts", "console_rounds"]


static func _weapon(id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/%s.json" % id))


static func _ship() -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.primary_slots[1] = _weapon("pulse_cannon")
	ship.primary_ids[1] = "pulse_cannon"
	ship.secondary_slots[0] = _weapon("wisp_seeker")
	ship.secondary.ids[0] = "wisp_seeker"
	ship.secondary.fill(ship.secondary_slots)
	return ship


static func _frame(number: int) -> CockpitFrame:
	return CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)))


func test_both_steps_run_the_check() -> String:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return "m6 did not load"
	var found: Array[String] = []
	for step: AcceptanceStep in suites[0].steps:
		if step.checks.has("canopy_weapons"):
			found.append(step.id)
	return "" if found == STEPS else "the check runs in %s" % [found]


func test_the_check_passes_panels_fed_the_core_ship_and_photographs_them() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = _frame(1)
	var ship: ShipState = _ship()
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	var shots: Array[String] = []
	var measured: Dictionary = {}
	var verdict: Array = check.judge(frame, ship, measured, func(file: String) -> String:
		shots.append(file)
		return file)
	frame.free()
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "a fed frame gave %s" % [verdict]
	if shots != ["weapons"]:
		return "photographed %s" % [shots]
	for number: int in range(0, 5):
		if measured.get("preset%d_primary" % number, [""])[0] != "pulse_cannon":
			return "measured %s" % measured
	return ""


func test_the_check_fails_unfed_panels_and_a_stale_weapon() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = _frame(2)
	var ship: ShipState = _ship()
	var unfed: Array = check.judge(frame, ship, {}, func(_file: String) -> String: return "")
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	ship.primary_slots[0] = _weapon("needle_gun")
	ship.primary_ids[0] = "needle_gun"
	var stale: Array = check.judge(frame, ship, {}, func(_file: String) -> String: return "")
	frame.free()
	if unfed[0] != AcceptanceReport.RESULT_FAIL or not str(unfed[1]).contains("never fed"):
		return "unfed panels gave %s" % [unfed]
	if stale[0] != AcceptanceReport.RESULT_FAIL or not str(stale[1]).begins_with("in flight: primary shows pulse_cannon"):
		return "a panel behind the core's switch gave %s" % [stale]
	return ""
