class_name XrPerfLevels
extends RefCounted

## The CPU and GPU performance levels asked of the headset's runtime when the
## OpenXR session begins (#2239, PRF-1, PRF-2), through
## XR_EXT_performance_settings. Without a request the Quest runs its own
## dynamic clocks: they idle low while the view is cheap and rise only after
## frames start to miss. In the m1 frame flight the dark tunnel turns into a
## wall that fills the view at replay tick ~433; the GPU then took 13.6 to 21 ms
## for about ten frames and fell back to 9 to 10 ms with the same view and the
## same 57 to 78 draws: most likely a clock catching up, not a heavier scene.
## Where the clocks sat when the step began also depends on what ran before it,
## the likely reason one build measured 1.3% and then 4.0% over budget. A
## sustained level sets a floor the runtime keeps while it can without
## throttling, so each run starts from the same place.
##
## The levels are a data file (ARC-4). The runtime's level notices (thermal
## warnings and the like) are kept here so a frame step can report the ones
## that came while it measured. View side only: nothing here touches the
## simulation (ARC-3, MP-2).

const LEVELS_PATH: String = "res://xr/perf_levels.json"
const KEYS: Array[String] = ["cpu", "gpu"]
## The file's names for OpenXRInterface.PerfSettingsLevel, in its order.
const LEVEL_NAMES: Array[String] = ["power_savings", "sustained_low", "sustained_high", "boost"]
## OpenXRInterface.PerfSettingsSubDomain and PerfSettingsNotificationLevel, in order.
const DOMAIN_NAMES: Array[String] = ["compositing", "rendering", "thermal"]
const NOTICE_NAMES: Array[String] = ["normal", "warning", "impaired"]
## Kept per process; more than this means the runtime is flapping, and the
## first ones say enough.
const MOST_NOTICES: int = 64

## What was asked of the runtime, for the reports; "" until a session asked.
static var requested: String = ""
## The runtime's notices, oldest first, at most MOST_NOTICES.
static var notices: Array[String] = []

var cpu: int = -1
var gpu: int = -1
var error: String = ""


## The levels at `path`; a bad file sets `error` and nothing is asked.
static func load_file(path: String = LEVELS_PATH) -> XrPerfLevels:
	var made: XrPerfLevels = XrPerfLevels.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(data) != TYPE_DICTIONARY or (data as Dictionary).size() != KEYS.size():
		made.error = "%s: must be an object with only %s" % [path, KEYS]
		return made
	for key: String in KEYS:
		var value: Variant = (data as Dictionary).get(key)
		if typeof(value) != TYPE_STRING or not LEVEL_NAMES.has(value):
			made.error = "%s: %s must be one of %s" % [path, key, LEVEL_NAMES]
			return made
	made.cpu = LEVEL_NAMES.find(data["cpu"])
	made.gpu = LEVEL_NAMES.find(data["gpu"])
	return made


## Joins `openxr` so the levels in the file are asked for as its session begins.
static func watch(openxr: OpenXRInterface) -> void:
	openxr.session_begun.connect(XrPerfLevels.begin_session.bind(openxr))


## Asks `openxr` for the file's levels and starts keeping its notices.
static func begin_session(openxr: Object) -> void:
	var levels: XrPerfLevels = load_file()
	print("Meltdown: performance levels %s" % levels.apply(openxr))


## Asks `target` (an OpenXRInterface, or a test double with the same methods
## and signals) for these levels. Returns what was asked, or why not.
func apply(target: Object) -> String:
	if error != "":
		requested = "not asked: %s" % error
		return requested
	if target == null or not target.has_method("set_cpu_level") or not target.has_method("set_gpu_level"):
		requested = "not asked: no OpenXR performance settings"
		return requested
	target.call("set_cpu_level", cpu)
	target.call("set_gpu_level", gpu)
	for side: String in ["cpu", "gpu"]:
		var name: String = "%s_level_changed" % side
		var heard: Callable = XrPerfLevels.record.bind(side)
		if target.has_signal(name) and not target.is_connected(name, heard):
			target.connect(name, heard)
	requested = "cpu %s, gpu %s" % [LEVEL_NAMES[cpu], LEVEL_NAMES[gpu]]
	return requested


## Keeps one runtime notice. Bound as the last argument, so `side` comes after
## the signal's own three.
static func record(sub_domain: int, from_level: int, to_level: int, side: String) -> void:
	if notices.size() >= MOST_NOTICES:
		return
	notices.append("%s %s %s to %s at frame %d" % [side, _name(DOMAIN_NAMES, sub_domain),
		_name(NOTICE_NAMES, from_level), _name(NOTICE_NAMES, to_level), Engine.get_frames_drawn()])


static func _name(names: Array[String], index: int) -> String:
	return names[index] if index >= 0 and index < names.size() else str(index)
