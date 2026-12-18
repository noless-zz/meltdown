extends RefCounted

## The `render_scale` check (#1417, GFX-7, PRF-2, PRF-3, ARC-4), lane-a's
## file under `acceptance/checks/`. In `suites/m6/perf.json`:
##
##     {"id": "render_scale", "checks": ["no_script_errors", "render_scale"]}
##
## Drives a `RenderScaleController` on the shipped `xr/render_scale.json`
## with a scripted run at 90 Hz: `SLOW_FRAMES` frames whose GPU time is
## `SLOW_SHARE` of the budget, then frames at `FAST_SHARE` until the scale is
## back. It passes when the scale went below 1.0, never below the table's
## floor, changed at most once per `interval_frames`, and came back to
## its top within `MAX_FAST_FRAMES`: exactly 1.0, or the ceiling of the row the
## headset picked (#2655, PLT-3), above which it may never go. A refused row
## fails too. The report names the headset model and its row. The
## controller is pure, so this runs the same on every machine; whether a lowered
## scale is visible stays a headset check.
##
## With scaling off in the file the same script must leave the scale at
## exactly 1.0 on every frame.
##
## The step also fails when the zoom of #1503 could come back (#1614): the
## OpenXR Vendors plugin's own dynamic resolution is on, or the headset's
## viewport has a 3D scale other than 1.0 (`RenderRegion` says why).

const CHECK: String = "render_scale"
const HZ: float = 90.0
const SLOW_FRAMES: int = 600
## Well past any `high_water` the table allows (2.0), and well under any `low_water` (0.1).
const SLOW_SHARE: float = 2.5
const FAST_SHARE: float = 0.05
const MAX_FAST_FRAMES: int = 3600


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var in_tree: bool = runner != null and runner.main != null and runner.main.is_inside_tree()
	var zoom: String = zoom_risk(bool(ProjectSettings.get_setting(RenderRegion.PLUGIN_SETTING, true)),
		runner.main.get_viewport() if in_tree else null)
	if zoom != "":
		return [AcceptanceReport.RESULT_FAIL, zoom]
	var scripted: Array = judge_table(RenderScaleTable.DEFAULT_FILE, measurements)
	var live: Array = judge_samples(RenderScaler.recent, RenderScaleTable.load_file(), measurements)
	var failed: bool = scripted[0] == AcceptanceReport.RESULT_FAIL or live[0] == AcceptanceReport.RESULT_FAIL
	return [AcceptanceReport.RESULT_FAIL if failed else scripted[0], "%s; %s" % [scripted[1], live[1]]]


## Why a lowered scale could magnify the headset's picture, or "".
static func zoom_risk(plugin_scales: bool, viewport: Viewport) -> String:
	if plugin_scales:
		return "%s is on: the plugin moves the render region under the scaler" % RenderRegion.PLUGIN_SETTING
	if viewport != null and viewport.use_xr and viewport.scaling_3d_scale != 1.0:
		return "the headset viewport's scaling_3d_scale is %.3f, which magnifies the picture" % viewport.scaling_3d_scale
	return ""


## [result, message] for the headset frames the scaler was fed before the
## step (#1509): in m6 the stress scene's last `RenderScaleSamples.CAPACITY`.
## Reports their mean CPU and GPU time and the scale's min and mean. Fails
## when every frame sat at the floor while both mean times were under
## `high_water` of the budget, the controller's own mark for a frame that is
## not long: the scale should then have climbed (the device's 27 Nov run).
## Off the headset no frame is sampled and this part passes, saying so.
static func judge_samples(samples: RenderScaleSamples, table: RenderScaleTable, measurements: Dictionary) -> Array:
	measurements["headset_frames_sampled"] = samples.count()
	if samples.count() == 0:
		return [AcceptanceReport.RESULT_PASS, "no headset frames sampled"]
	var budget_ms: float = samples.mean_budget_ms()
	measurements["frame_budget_ms"] = snappedf(budget_ms, 0.01)
	measurements["render_cpu_ms_mean"] = snappedf(samples.mean_cpu_ms(), 0.01)
	measurements["render_gpu_ms_mean"] = snappedf(samples.mean_gpu_ms(), 0.01)
	measurements["render_scale_min"] = snappedf(samples.min_scale(), 0.001)
	measurements["render_scale_mean"] = snappedf(samples.mean_scale(), 0.001)
	var summary: String = "%d headset frames: CPU %.2f ms, GPU %.2f ms (budget %.2f), scale min %.2f, mean %.2f" % [
		samples.count(), samples.mean_cpu_ms(), samples.mean_gpu_ms(), budget_ms, samples.min_scale(),
		samples.mean_scale()]
	var limit_ms: float = budget_ms * table.high_water
	if table.enabled and table.floor_scale < table.ceiling and samples.all_at(table.floor_scale) \
			and samples.mean_cpu_ms() < limit_ms and samples.mean_gpu_ms() < limit_ms:
		return [AcceptanceReport.RESULT_FAIL, "the scale sat at its floor %.2f on every frame while CPU and GPU were under %.2f ms; %s" % [
			table.floor_scale, limit_ms, summary]]
	return [AcceptanceReport.RESULT_PASS, summary]


## [result, message] for the scripted run on the table at `path`.
static func judge_table(path: String, measurements: Dictionary,
		names: PackedStringArray = RenderScaleHeadset.reported_names()) -> Array:
	var table: RenderScaleTable = RenderScaleTable.load_file(path, names)
	measurements["headset_model"] = table.model
	measurements["render_scale_row"] = table.row_name if table.row_name != "" else "none"
	if table.error != "":
		return [AcceptanceReport.RESULT_FAIL, "%s rejected: %s" % [path, table.error]]
	if table.row_error != "":
		return [AcceptanceReport.RESULT_FAIL, "%s has a refused row: %s" % [path, table.row_error]]
	# Only a headset's own row may keep the scale under the full resolution.
	var top: float = table.ceiling if table.enabled and table.row_name != "" else 1.0
	var controller: RenderScaleController = RenderScaleController.new(table)
	var budget_ms: float = 1000.0 / HZ
	var seen: Dictionary = {"lowest": controller.scale, "highest": controller.scale, "changes": 0,
		"closest": SLOW_FRAMES + MAX_FAST_FRAMES, "since": 0, "last": controller.scale}
	for i: int in SLOW_FRAMES:
		_frame(controller, budget_ms * SLOW_SHARE, seen)
	var back_after: int = -1
	for i: int in MAX_FAST_FRAMES:
		_frame(controller, budget_ms * FAST_SHARE, seen)
		if controller.scale == top:
			back_after = i + 1
			break
	measurements["render_scale_lowest"] = snappedf(seen["lowest"], 0.001)
	measurements["render_scale_changes"] = seen["changes"]
	measurements["frames_back_to_full"] = back_after
	measurements["render_scale_enabled"] = table.enabled
	if not table.enabled:
		if seen["lowest"] != 1.0 or seen["changes"] != 0:
			return [AcceptanceReport.RESULT_FAIL, "scaling is off in %s, yet the scale went to %.3f (%d changes)" % [
				path, seen["lowest"], seen["changes"]]]
		return [AcceptanceReport.RESULT_PASS, "scaling off in %s: the scale stayed 1.0 through %d slow frames" % [
			path, SLOW_FRAMES]]
	if seen["highest"] > top:
		return [AcceptanceReport.RESULT_FAIL, "the scale went to %.3f, above the ceiling %.3f" % [seen["highest"], top]]
	if seen["lowest"] >= top and table.floor_scale < top:
		return [AcceptanceReport.RESULT_FAIL, "the scale never went below %.2f in %d slow frames" % [top, SLOW_FRAMES]]
	if seen["lowest"] < table.floor_scale:
		return [AcceptanceReport.RESULT_FAIL, "the scale went to %.3f, below the floor %.3f" % [seen["lowest"], table.floor_scale]]
	if seen["closest"] < table.interval_frames:
		return [AcceptanceReport.RESULT_FAIL, "two changes %d frames apart, the interval is %d" % [
			seen["closest"], table.interval_frames]]
	if back_after < 0:
		return [AcceptanceReport.RESULT_FAIL, "the scale stayed at %.3f after %d fast frames" % [controller.scale, MAX_FAST_FRAMES]]
	return [AcceptanceReport.RESULT_PASS, "%s: down to %.2f (floor %.2f) in %d slow frames, back to %.2f after %d fast frames, %d changes" % [
		table.headset_text(), seen["lowest"], table.floor_scale, SLOW_FRAMES, top, back_after, seen["changes"]]]


static func _frame(controller: RenderScaleController, gpu_ms: float, seen: Dictionary) -> void:
	controller.advance(gpu_ms * 0.5, gpu_ms, HZ)
	seen["since"] += 1
	if controller.scale != seen["last"]:
		seen["changes"] += 1
		if seen["changes"] > 1:
			seen["closest"] = mini(seen["closest"], seen["since"])
		seen["since"] = 0
		seen["last"] = controller.scale
	seen["lowest"] = minf(seen["lowest"], controller.scale)
	seen["highest"] = maxf(seen["highest"], controller.scale)
