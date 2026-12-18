extends RefCounted

## The `wall_lights` check (#2634, GFX-4, PRF-2, PRF-8, DEV-6), lane-b's file
## under `acceptance/checks/`. In `suites/m6/perf.json` it flies the stress
## scene's replay. It fails when a wall piece pays for more lights than GFX-4
## allows in view on any tick, or when the renderer still works out a budgeted
## light at zero energy. `AcceptanceWallLights` does the counting. Out of a
## scene tree (the unit tests' runner) the light budget never runs, so there is
## nothing to judge; a real run always has one.


static func judges() -> Dictionary[String, Callable]:
	return {AcceptanceWallLights.CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if runner == null or not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	measurements["wall_lights_sampled"] = runner.main != null and runner.main.is_inside_tree()
	if not measurements["wall_lights_sampled"]:
		return [AcceptanceReport.RESULT_PASS, "not sampled: the scene is in no tree, so no light budget runs"]
	return judge_sampler(runner.checks.wall_lights if runner.checks != null else null, measurements)


## [result, message] for what `sampler` saw, adding its numbers to `measurements`.
static func judge_sampler(sampler: AcceptanceWallLights, measurements: Dictionary) -> Array:
	if sampler == null:
		return [AcceptanceReport.RESULT_FAIL, "nothing sampled the walls' lights"]
	if sampler.problem != "":
		return [AcceptanceReport.RESULT_FAIL, sampler.problem]
	if sampler.counts.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no tick was sampled"]
	measurements["wall_lights_max"] = sampler.most()
	measurements["wall_lights_mean"] = snappedf(sampler.mean(), 0.01)
	measurements["wall_lights_limit"] = AcceptanceWallLights.MOST
	var numbers: String = "the dearest wall piece pays for at most %d lights (limit %d), mean %.1f over %d ticks" % [
		sampler.most(), AcceptanceWallLights.MOST, sampler.mean(), sampler.counts.size()]
	if not sampler.dark_lights.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "drawn at zero energy: %s; %s" % [
			", ".join(sampler.dark_lights), numbers]]
	if sampler.most() > AcceptanceWallLights.MOST:
		return [AcceptanceReport.RESULT_FAIL, "over the limit; %s" % numbers]
	return [AcceptanceReport.RESULT_PASS, numbers]
