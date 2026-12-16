extends RefCounted

## The m6 `pickup_look` step's `pickup_brackets_shown` check (#2448, SLV-1,
## CRF-1, DEV-6, decision record 0005): the step lists the check and keeps
## m4's hash, and the check's verdicts on the brackets' counts.

const CHECK_SCRIPT: String = "res://acceptance/checks/pickup_brackets_check.gd"
const PART_PATH: String = "res://acceptance/suites/m6/ship.json"


static func _judge(brackets: PickupBrackets) -> Array:
	return (load(CHECK_SCRIPT) as GDScript).call("judge", brackets)


func test_the_pickup_look_step_lists_the_check_and_pins_the_hash() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PART_PATH))
	for step: Dictionary in data["steps"]:
		if step["id"] == "pickup_look":
			if not (step["checks"] as Array).has("pickup_brackets_shown") or not (step["checks"] as Array).has("final_hash"):
				return "the step's checks are %s" % [step["checks"]]
			if not step.has("screenshot_at_ticks"):
				return "the step takes no screenshots"
			return ""
	return "no pickup_look step in %s" % PART_PATH


func test_it_passes_brackets_on_parts_and_heaps() -> String:
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.frames_shown = 10
	brackets.most_shown = 3
	brackets.frames_with_salvage = 6
	brackets.frames_with_heaps = 4
	var verdict: Array = _judge(brackets)
	brackets.free()
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "failed: %s" % verdict[1]
	return ""


func test_it_fails_without_parts_or_heaps_bracketed() -> String:
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.frames_shown = 10
	brackets.frames_with_salvage = 10
	var no_heaps: Array = _judge(brackets)
	brackets.frames_with_salvage = 0
	brackets.frames_with_heaps = 10
	var no_parts: Array = _judge(brackets)
	brackets.reset_counts()
	var none: Array = _judge(brackets)
	brackets.free()
	if no_heaps[0] != AcceptanceReport.RESULT_FAIL:
		return "passed with no heap bracketed"
	if no_parts[0] != AcceptanceReport.RESULT_FAIL:
		return "passed with no part bracketed"
	if none[0] != AcceptanceReport.RESULT_FAIL:
		return "passed with no bracket drawn"
	return ""
