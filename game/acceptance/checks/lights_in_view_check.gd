extends RefCounted

## The `lights_in_view` check (#1525, GFX-4, PRF-2, PRF-8, DEV-6), lane-a's
## file under `acceptance/checks/`. In `suites/m6/effects.json` it flies the
## stress scene's replay, looped on the headset for 60 s of frames
## (`AcceptanceLightsSampler`, which does the counting after every tick).
##
## It fails when any sampled frame has more than `max_dynamic_lights` lights in
## view, or when a light not of `shadow_classes` (the headlight) casts shadows;
## both come from `lights_in_view.json` beside this file (ARC-4), with the
## issue that will cap the count while it is open (`cap_issue`). The report
## gives the most lights on one frame, the p95, and the groups that made up the
## worst frame. It only reads the scene; the step's hashes stand.


static func judges() -> Dictionary[String, Callable]:
	return {AcceptanceLightsSampler.CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if runner == null or not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	return judge_sampler(runner.checks.lights if runner.checks != null else null, measurements)


## [result, message] for what `sampler` saw, adding its numbers to `measurements`.
static func judge_sampler(sampler: AcceptanceLightsSampler, measurements: Dictionary) -> Array:
	if sampler == null:
		return [AcceptanceReport.RESULT_FAIL, "nothing sampled the lights"]
	if sampler.problem != "":
		return [AcceptanceReport.RESULT_FAIL, sampler.problem]
	if sampler.counts.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no frame was sampled"]
	var worst: String = groups_text(sampler.worst_groups)
	measurements["lights_frames"] = sampler.counts.size()
	measurements["lights_max"] = sampler.most()
	measurements["lights_p95"] = sampler.p95()
	measurements["lights_limit"] = sampler.max_lights
	measurements["lights_worst_frame"] = worst
	measurements["lights_shadows"] = ", ".join(sampler.shadow_lights)
	var numbers: String = "most %d in view (limit %d), p95 %d over %d frames; worst frame: %s" % [
		sampler.most(), sampler.max_lights, sampler.p95(), sampler.counts.size(), worst]
	var problems: Array[String] = []
	if sampler.most() > sampler.max_lights:
		var over: int = 0
		for count: int in sampler.counts:
			over += 1 if count > sampler.max_lights else 0
		problems.append("%d of %d frames over the limit%s" % [over, sampler.counts.size(),
			" (the cap is #%d)" % sampler.cap_issue if sampler.cap_issue > 0 else ""])
	if not sampler.bad_shadow_lights.is_empty():
		problems.append("shadows from %s, only %s may cast them" % [
			", ".join(sampler.bad_shadow_lights), "/".join(sampler.shadow_classes)])
	if not problems.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%s; %s" % ["; ".join(problems), numbers]]
	return [AcceptanceReport.RESULT_PASS, "%s; shadows: %s" % [numbers,
		", ".join(sampler.shadow_lights) if not sampler.shadow_lights.is_empty() else "none"]]


## "SceneLights 6, ProjectileView 2" for a frame's groups, most first, then by name.
static func groups_text(groups: Dictionary) -> String:
	var names: Array = groups.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int(groups[a]) > int(groups[b]) or (int(groups[a]) == int(groups[b]) and str(a) < str(b)))
	var parts: Array[String] = []
	for name: Variant in names:
		parts.append("%s %d" % [name, int(groups[name])])
	return ", ".join(parts) if not parts.is_empty() else "none"
