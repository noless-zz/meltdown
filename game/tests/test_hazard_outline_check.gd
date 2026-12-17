extends RefCounted

## The `hazard_outline` acceptance check (#2442): it passes on burning fire and
## landed rock outlined in the hazard colour, and fails with no fire burning or
## with the outline gone. The m6 `reactor_and_fire` step lists it, so the
## step's screenshots of fire and fallen rock show the outline.

const CHECK_SCRIPT: String = "res://acceptance/checks/hazard_outline_check.gd"


func _judge(view: DebrisView) -> Array:
	var script: GDScript = load(CHECK_SCRIPT)
	return script.call("judge_view", view, HazardLook.load_or_fallback(), {})


func _burn(view: DebrisView, burning: bool) -> void:
	view.show_debris([Vector3.ZERO, Vector3(0, 0, -10), Vector3(0, 0, -20)] as Array[Vector3],
		[1.5, 2.0, 1.0] as Array[float], [false, true, true] as Array[bool], [false, false, false] as Array[bool],
		[0.0 if burning else 5.0, 0.0, 0.0] as Array[float], [Vector3.ZERO, Vector3.ZERO, Vector3(3, 2, 0.5)] as Array[Vector3],
		[MeltdownFire.KIND_FIRE, MeltdownFire.KIND_SOLID, MeltdownFire.KIND_SOLID] as Array[String], 60)


func test_registers_its_name_and_the_step_lists_it() -> String:
	var script: GDScript = load(CHECK_SCRIPT)
	var judges: Dictionary = script.call("judges")
	if not judges.has("hazard_outline"):
		return "the check is not registered under hazard_outline"
	for suite: AcceptanceSuite in AcceptanceSuite.load_named("m6"):
		for step: AcceptanceStep in suite.steps:
			if step.id == "reactor_and_fire":
				if not step.checks.has("hazard_outline"):
					return "reactor_and_fire does not list hazard_outline"
				return "" if not step.screenshot_ticks.is_empty() else "reactor_and_fire takes no screenshots"
	return "m6 has no reactor_and_fire step"


func test_passes_on_outlined_rock_and_slab_and_a_plain_fire() -> String:
	var view: DebrisView = DebrisView.new()
	_burn(view, true)
	var result: Array = _judge(view)
	view.free()
	return "" if result[0] == AcceptanceReport.RESULT_PASS else "outlined hazards failed: %s" % result[1]


func test_fails_when_no_fire_burns() -> String:
	var view: DebrisView = DebrisView.new()
	_burn(view, false)
	var result: Array = _judge(view)
	view.free()
	return "" if result[0] == AcceptanceReport.RESULT_FAIL else "no fire burning passed"


func test_fails_without_the_outline() -> String:
	var view: DebrisView = DebrisView.new()
	_burn(view, true)
	var plain: Dictionary = HazardLook.FALLBACK.duplicate()
	plain["outline_energy"] = 0.0
	view.material_for(DebrisView.EntryState.SOLID).outline_energy = 0.0
	var script: GDScript = load(CHECK_SCRIPT)
	var result: Array = script.call("judge_view", view, plain, {})
	view.free()
	return "" if result[0] == AcceptanceReport.RESULT_FAIL else "hazards without an outline passed"


## Outlined means it blocks you (#2564): a burning fire wearing the outline fails.
func test_fails_when_the_fire_is_outlined() -> String:
	var view: DebrisView = DebrisView.new()
	_burn(view, true)
	view.fire_material_for(DebrisView.EntryState.BURNING).outline_energy = 3.0
	var result: Array = _judge(view)
	view.free()
	return "" if result[0] == AcceptanceReport.RESULT_FAIL else "an outlined fire passed"
