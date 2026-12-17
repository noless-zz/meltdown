extends RefCounted

## The `hazard_outline` acceptance check (#2442; RUN-4, LGT-1, GFX-4): at the
## end of a step whose replay set the mine burning, every burning fire and
## landed rock or slab in the main scene is drawn with its state's shared hazard
## material, every landed rock or slab outlined in the warning colour of
## `hazard_look.json` and no fire outlined (#2564: outlined means it blocks
## you), and the debris adds no light. The m6 `reactor_and_fire` step lists it, so its
## screenshots show the fire and fallen rock outlined. It reads the view only;
## the step's hash checks hold the simulation to its pinned values (ARC-1, ARC-2).

const CHECK: String = "hazard_outline"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var wiring: MeltdownWiring = runner.main.get("meltdown") if runner.main != null else null
	if wiring == null or wiring.debris_view == null:
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no meltdown debris"]
	return judge_view(wiring.debris_view, HazardLook.load_or_fallback(), measurements)


## [result, message] for `view` against the hazard look `look`, adding the
## counts it found to `measurements`.
static func judge_view(view: DebrisView, look: Dictionary, measurements: Dictionary) -> Array:
	var outlined: int = 0
	var burning: int = 0
	var materials: Dictionary = {}
	for index: int in view.entry_count():
		var state: DebrisView.EntryState = view.entry_state(index)
		if state != DebrisView.EntryState.SOLID and state != DebrisView.EntryState.BURNING:
			continue
		if state == DebrisView.EntryState.BURNING:
			burning += 1
		var material: HazardSkin = view.entry(index).material_override as HazardSkin
		if material == null:
			return [AcceptanceReport.RESULT_FAIL, "debris %d is not drawn with a hazard material" % index]
		materials[material] = true
		if state == DebrisView.EntryState.BURNING:
			# Outlined means it blocks you; a fire, which you fly through, is not (#2564).
			if material.outline_energy != 0.0:
				return [AcceptanceReport.RESULT_FAIL, "burning fire %d is outlined; only what blocks is" % index]
			continue
		if material.outline_color != look["outline_color"] \
				or not is_equal_approx(material.outline_energy, float(look["outline_energy"])) \
				or material.outline_energy <= 0.0:
			return [AcceptanceReport.RESULT_FAIL, "debris %d is not outlined in the hazard colour" % index]
		outlined += 1
	var lights: int = view.find_children("*", "Light3D", true, false).size()
	measurements["hazards_outlined"] = outlined
	measurements["hazard_materials"] = materials.size()
	if burning == 0:
		return [AcceptanceReport.RESULT_FAIL, "no fire burns at the end of the step"]
	if materials.size() > 3:
		return [AcceptanceReport.RESULT_FAIL, "hazards use %d materials, one per state is 3" % materials.size()]
	if lights != 0:
		return [AcceptanceReport.RESULT_FAIL, "the debris adds %d lights (GFX-4)" % lights]
	return [AcceptanceReport.RESULT_PASS, "%d hazards outlined, %d burning without one, in %d materials, no added light" \
		% [outlined, burning, materials.size()]]
