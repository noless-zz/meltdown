extends RefCounted

## The `secondary_effects` acceptance check (#1683, CMB-1, AUD-1, GFX-2, ARC-3):
## it is registered from its own file, the m6 effects suite has its step on the
## m2 `secondary_fire` replay and hash, the shipped step passes with both
## secondaries drawn and sounded as themselves, a wrong hash fails, and the
## step screenshots each secondary's first shot in flight.

const CHECK_SCRIPT: GDScript = preload("res://acceptance/checks/secondary_effects_check.gd")
const SUITE_PART: String = "res://acceptance/suites/m6/effects.json"
const M2_SUITE: String = "res://acceptance/suites/m2.json"
## A screenshot this soon after a shot still has the shot in view, clear of the muzzle.
const SHOT_IN_VIEW_TICKS: int = 15


static func _row(path: String, id: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for row: Dictionary in data["steps"]:
		if row["id"] == id:
			return row
	return {}


static func _shipped_step() -> AcceptanceStep:
	var row: Dictionary = _row(SUITE_PART, CHECK_SCRIPT.CHECK)
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = row["id"]
	step.replay_path = row["replay"]
	step.expected_hash = int(row["expected_hash"])
	return step


func test_check_is_known_and_the_step_is_in_the_m6_suite() -> String:
	if not AcceptanceCheckFiles.known_checks().has(CHECK_SCRIPT.CHECK):
		return "not registered"
	var row: Dictionary = _row(SUITE_PART, CHECK_SCRIPT.CHECK)
	var m2: Dictionary = _row(M2_SUITE, "secondary_fire")
	if row.is_empty() or m2.is_empty():
		return "a step is missing"
	if row["replay"] != m2["replay"] or int(row["expected_hash"]) != int(m2["expected_hash"]):
		return "the step does not fly the m2 secondary_fire replay on its pinned hash"
	return ""


func test_shipped_step_passes_with_both_secondaries_as_themselves() -> String:
	var measurements: Dictionary = {}
	var outcome: Array = AcceptanceCheckFiles.judges()[CHECK_SCRIPT.CHECK].call(_shipped_step(), null, measurements)
	if outcome[0] != AcceptanceReport.RESULT_PASS:
		return "the shipped step gave %s" % [outcome]
	var fired: Dictionary = measurements.get("first_fired_tick", {})
	if not (fired.has("breaker_charge") and fired.has("wisp_seeker")):
		return "both secondaries did not fire: %s" % [measurements]
	var ticks: Array = _row(SUITE_PART, CHECK_SCRIPT.CHECK).get("screenshot_at_ticks", [])
	for id: String in fired:
		var pictured: bool = false
		for at: Variant in ticks:
			pictured = pictured or (int(at) > int(fired[id]) and int(at) <= int(fired[id]) + SHOT_IN_VIEW_TICKS)
		if not pictured:
			return "no screenshot within %d ticks of %s's first shot at tick %d (step has %s)" \
				% [SHOT_IN_VIEW_TICKS, id, fired[id], ticks]
	return ""


func test_wrong_hash_fails() -> String:
	var step: AcceptanceStep = _shipped_step()
	step.expected_hash += 1
	var outcome: Array = AcceptanceCheckFiles.judges()[CHECK_SCRIPT.CHECK].call(step, null, {})
	return "" if outcome[0] == AcceptanceReport.RESULT_FAIL else "passed on a wrong hash"
