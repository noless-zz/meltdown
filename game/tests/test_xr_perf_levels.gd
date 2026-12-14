extends RefCounted

## The performance levels asked of the headset's runtime (#2239, PRF-1, PRF-2):
## the shipped file holds both clocks at the sustained high level, so a frame
## step measures from the same clocks whatever ran before it; a bad file asks
## for nothing and says why; the runtime's notices are kept and a frame_budget
## step reports only the ones that came while it ran.

const Double: GDScript = preload("res://tests/perf_levels_double.gd")
const SCRATCH: String = "user://test_xr_perf_levels.json"


func _reset() -> void:
	XrPerfLevels.requested = ""
	XrPerfLevels.notices.clear()


func _write(text: String) -> String:
	var file: FileAccess = FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return SCRATCH


func test_the_shipped_file_holds_both_clocks_at_sustained_high() -> String:
	var levels: XrPerfLevels = XrPerfLevels.load_file()
	if levels.error != "":
		return levels.error
	var high: int = OpenXRInterface.PERF_SETTINGS_LEVEL_SUSTAINED_HIGH
	if levels.cpu != high or levels.gpu != high:
		return "cpu %d, gpu %d; want both %d (sustained high)" % [levels.cpu, levels.gpu, high]
	return ""


func test_level_names_follow_the_engine_enum() -> String:
	var wanted: Dictionary[String, int] = {
		"power_savings": OpenXRInterface.PERF_SETTINGS_LEVEL_POWER_SAVINGS,
		"sustained_low": OpenXRInterface.PERF_SETTINGS_LEVEL_SUSTAINED_LOW,
		"sustained_high": OpenXRInterface.PERF_SETTINGS_LEVEL_SUSTAINED_HIGH,
		"boost": OpenXRInterface.PERF_SETTINGS_LEVEL_BOOST,
	}
	for name: String in wanted:
		if XrPerfLevels.LEVEL_NAMES.find(name) != wanted[name]:
			return "%s is at %d, the engine has it at %d" % [name, XrPerfLevels.LEVEL_NAMES.find(name), wanted[name]]
	return ""


func test_bad_files_set_an_error() -> String:
	for text: String in ["[]", "{\"cpu\": \"sustained_high\"}", "{\"cpu\": \"high\", \"gpu\": \"boost\"}",
			"{\"cpu\": 2, \"gpu\": 2}", "{\"cpu\": \"boost\", \"gpu\": \"boost\", \"fps\": 90}"]:
		if XrPerfLevels.load_file(_write(text)).error == "":
			return "no error for %s" % text
	if XrPerfLevels.load_file("res://no_such_perf_levels.json").error == "":
		return "no error for a missing file"
	return ""


func test_apply_asks_for_both_levels_and_keeps_the_notices() -> String:
	_reset()
	var target: RefCounted = Double.new()
	var said: String = XrPerfLevels.load_file().apply(target)
	if target.get("cpu_level") != 2 or target.get("gpu_level") != 2:
		return "asked cpu %s, gpu %s" % [target.get("cpu_level"), target.get("gpu_level")]
	if said != "cpu sustained_high, gpu sustained_high" or XrPerfLevels.requested != said:
		return "reported \"%s\", kept \"%s\"" % [said, XrPerfLevels.requested]
	target.emit_signal("gpu_level_changed", OpenXRInterface.PERF_SETTINGS_SUB_DOMAIN_THERMAL,
		OpenXRInterface.PERF_SETTINGS_NOTIF_LEVEL_NORMAL, OpenXRInterface.PERF_SETTINGS_NOTIF_LEVEL_WARNING)
	if XrPerfLevels.notices.size() != 1 or not XrPerfLevels.notices[0].begins_with("gpu thermal normal to warning at frame "):
		return "notices %s" % [XrPerfLevels.notices]
	_reset()
	return ""


func test_a_bad_file_or_no_target_asks_for_nothing() -> String:
	_reset()
	var target: RefCounted = Double.new()
	var said: String = XrPerfLevels.load_file(_write("{}")).apply(target)
	if target.get("cpu_level") != -1 or target.get("gpu_level") != -1 or not said.begins_with("not asked: "):
		return "a bad file asked cpu %s, gpu %s (%s)" % [target.get("cpu_level"), target.get("gpu_level"), said]
	said = XrPerfLevels.load_file().apply(null)
	if not said.begins_with("not asked: ") or XrPerfLevels.requested != said:
		return "no target said \"%s\"" % said
	_reset()
	return ""


func test_notices_stop_at_the_cap() -> String:
	_reset()
	for at: int in range(XrPerfLevels.MOST_NOTICES + 5):
		XrPerfLevels.record(0, 0, 1, "cpu")
	var kept: int = XrPerfLevels.notices.size()
	_reset()
	return "" if kept == XrPerfLevels.MOST_NOTICES else "kept %d notices" % kept


func test_a_step_reports_only_the_notices_since_it_began() -> String:
	_reset()
	XrPerfLevels.record(2, 0, 1, "cpu")
	var perf: AcceptancePerfNotices = AcceptancePerfNotices.new()
	XrPerfLevels.record(2, 1, 2, "gpu")
	var measurements: Dictionary = {}
	var summary: String = perf.report(measurements)
	var seen: Array = measurements.get(AcceptancePerfNotices.KEY_NOTICES, [])
	var problem: String = ""
	if seen.size() != 1 or not str(seen[0]).begins_with("gpu thermal warning to impaired"):
		problem = "step notices %s" % [seen]
	elif not str(measurements.get(AcceptancePerfNotices.KEY_LEVELS, "")).begins_with("not asked"):
		problem = "levels %s with no session" % measurements.get(AcceptancePerfNotices.KEY_LEVELS)
	elif not summary.contains("level notices gpu thermal"):
		problem = "summary \"%s\"" % summary
	_reset()
	return problem


func test_only_a_frame_budget_step_reports_levels() -> String:
	var frames: AcceptanceStep = AcceptanceSuite.load_named("m1")[0].steps.filter(
		func(step: AcceptanceStep) -> bool: return step.id == "frame_budget")[0]
	var plain: AcceptanceStep = AcceptanceSuite.load_named("m1")[0].steps.filter(
		func(step: AcceptanceStep) -> bool: return step.id == "basic_flight")[0]
	if AcceptanceChecks.begin(frames, false, false, Callable()).perf == null:
		return "the m1 frame_budget step reports no performance levels"
	if AcceptanceChecks.begin(plain, false, false, Callable()).perf != null:
		return "basic_flight reports performance levels"
	return ""
