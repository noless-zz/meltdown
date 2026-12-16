extends RefCounted

## The `pickup_brackets_shown` acceptance check (#2448, SLV-1, CRF-1, PRF-4,
## MP-2), lane-b's file. In `suites/m6/ship.json` the `pickup_look` step flies
## m4's `crew_joins` flight (dropped guns and a cell salts heap) with
## screenshots. After the flight it reads the main scene's `PickupBrackets`
## and passes when:
##
## - the brackets are drawn by one geometry node (one draw call);
## - some frame bracketed a dropped part and some frame a component heap.
##
## The step pins m4's hash, so drawing brackets changes no simulation state.
## The counts start over with every step (`AcceptancePickupCounts.begin`).

const CHECK: String = "pickup_brackets_shown"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var combat: CombatWiring = runner.main.get("combat") as CombatWiring
	if combat == null or combat.pickup_brackets == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no pickup brackets"]
	var brackets: PickupBrackets = combat.pickup_brackets
	measurements["pickup_brackets_frames"] = brackets.frames_shown
	measurements["pickup_brackets_most"] = brackets.most_shown
	measurements["pickup_brackets_salvage_frames"] = brackets.frames_with_salvage
	measurements["pickup_brackets_heap_frames"] = brackets.frames_with_heaps
	return judge(brackets)


## [result, why] for `brackets` after a flight.
static func judge(brackets: PickupBrackets) -> Array:
	var drawn: int = 0
	for child: Node in brackets.get_children():
		if child is GeometryInstance3D:
			drawn += 1
	if drawn != 1:
		return [AcceptanceReport.RESULT_FAIL, "the brackets are %d drawn nodes, not one" % drawn]
	if brackets.frames_with_salvage < 1:
		return [AcceptanceReport.RESULT_FAIL, "no frame bracketed a dropped part"]
	if brackets.frames_with_heaps < 1:
		return [AcceptanceReport.RESULT_FAIL, "no frame bracketed a component heap"]
	return [AcceptanceReport.RESULT_PASS, "brackets on %d frames, at most %d; parts on %d, heaps on %d"
		% [brackets.frames_shown, brackets.most_shown, brackets.frames_with_salvage, brackets.frames_with_heaps]]
