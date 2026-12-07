class_name AcceptanceOverBudgetLog
extends RefCounted

## One short line per over-budget frame of a frame_budget step (#1953, PRF-1,
## PRF-2, DEV-8). The owner's unrecorded m1 run still missed both frame steps
## with a 109 ms CPU frame and GPU spikes near 20 ms, and the step's p95 and
## max could not say what those frames did. Each line names the frame, when in
## the step it came, its CPU parts (`AcceptanceCpuParts`), its GPU time, its
## draw calls, and what Godot's rendering counters say it compiled or made,
## so the next device run names the cause instead of guessing.
##
## Every measured frame is kept as a row while the step runs; the limit is
## only known once the step is judged (the rate read back, plus the step's
## slack), so the over-budget frames are picked then. At most `max_lines`
## lines are written (a data file, ARC-4): the longest frames, shown in the
## order they came, and one closing line counting the rest. Reported, never
## judged: no limit or allowance changes here (#1865).

const LOG_PATH: String = "res://acceptance/over_budget_log.json"
const KEY_MAX_LINES: String = "max_lines"
## More than this is a mistyped file: the lines go into the report and the log.
const MOST_LINES: int = 200
const MEASUREMENT_KEY: String = "over_budget_frames"
const NOT_READ: float = -1.0
## The rate a limit is taken from when the scene has not read one back
## (off the headset, PRF-1's floor).
const FALLBACK_HZ: float = 90.0

## Godot's cumulative pipeline counters, by the short name a line uses.
const PIPELINE_SOURCES: Dictionary[String, int] = {
	"draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	"surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	"mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	"canvas": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	"specialization": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
}

var max_lines: int = 20
var error: String = ""
## One Dictionary per measured frame: index, at_s, frame_ms, parts (part name
## to ms, `AcceptanceCpuParts.PARTS`), gpu_ms, draw_calls, compiled (source
## name to count), resources (resources made since the frame before).
var rows: Array[Dictionary] = []

var _last_counts: Dictionary[String, int] = {}
var _last_resources: int = -1


func _init(p_max_lines: int = 20) -> void:
	max_lines = p_max_lines


## The log with the line cap read from `path`; a bad file sets `error`, and the
## lines then say so rather than quietly using another cap.
static func load_file(path: String = LOG_PATH) -> AcceptanceOverBudgetLog:
	var made: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(data) != TYPE_DICTIONARY or (data as Dictionary).keys() != [KEY_MAX_LINES]:
		made.error = "%s: must be an object with only \"%s\"" % [path, KEY_MAX_LINES]
		return made
	var value: Variant = data[KEY_MAX_LINES]
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT or float(value) != floorf(float(value)) \
			or int(value) < 1 or int(value) > MOST_LINES:
		made.error = "%s: %s must be a whole number from 1 to %d" % [path, KEY_MAX_LINES, MOST_LINES]
		return made
	made.max_lines = int(value)
	return made


## Records one measured frame. `parts` maps a CPU part to its ms (a part not
## read is left out), `gpu_ms` and `draw_calls` are NOT_READ when not read.
func add(index: int, at_s: float, frame_ms: float, parts: Dictionary, gpu_ms: float, draw_calls: float,
		compiled: Dictionary = {}, resources: int = 0) -> void:
	rows.append({"index": index, "at_s": at_s, "frame_ms": frame_ms, "parts": parts, "gpu_ms": gpu_ms,
		"draw_calls": draw_calls, "compiled": compiled, "resources": resources})


## What the engine's counters say happened since the last call: pipelines
## compiled by source (only those above 0) and resources made. The first call
## only takes the starting counts.
func read_counters() -> Array:
	var compiled: Dictionary = {}
	for source: String in PIPELINE_SOURCES:
		var count: int = RenderingServer.get_rendering_info(PIPELINE_SOURCES[source])
		if _last_counts.has(source) and count > _last_counts[source]:
			compiled[source] = count - _last_counts[source]
		_last_counts[source] = count
	var resources_now: int = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var made: int = maxi(resources_now - _last_resources, 0) if _last_resources >= 0 else 0
	_last_resources = resources_now
	return [compiled, made]


## The lines for the frames longer than `limit`, at most `max_lines` of
## them plus one counting the rest; also added to `measurements`.
func report(limit: float, measurements: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = lines_over(limit)
	if error != "":
		lines = PackedStringArray([error])
	measurements[MEASUREMENT_KEY] = Array(lines)
	return lines


## Writes `step`'s lines to the run log, one per over-budget frame, and to `measurements`.
func log_step(step: AcceptanceStep, main: Node, measurements: Dictionary) -> void:
	for written: String in report(limit_ms(measurements, step, main), measurements):
		print("%s: %s %s" % [AcceptanceRunner.LOG_PREFIX, step.id, written])


func lines_over(limit: float) -> PackedStringArray:
	var over: Array[Dictionary] = []
	for row: Dictionary in rows:
		if float(row["frame_ms"]) > limit:
			over.append(row)
	var kept: Array[Dictionary] = over.duplicate()
	kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["frame_ms"]) > float(b["frame_ms"]))
	kept.resize(mini(kept.size(), max_lines))
	kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["index"]) < int(b["index"]))
	var lines: PackedStringArray = PackedStringArray()
	for row: Dictionary in kept:
		lines.append(line(row, limit))
	if over.size() > kept.size():
		lines.append("over budget: %d more frames over %.2f ms not listed (cap %d)" % [over.size() - kept.size(),
			limit, max_lines])
	return lines


## One frame's line.
static func line(row: Dictionary, limit: float) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var read: Dictionary = row["parts"]
	for part: String in AcceptanceCpuParts.PARTS:
		parts.append("%s %s" % [part, "%.2f" % float(read[part]) if read.has(part) else "n/a"])
	var gpu: float = row["gpu_ms"]
	var draws: float = row["draw_calls"]
	var compiled: Dictionary = row["compiled"]
	var made: PackedStringArray = PackedStringArray()
	for source: String in compiled:
		made.append("%s %d" % [source, int(compiled[source])])
	return "over budget frame %d at %.2f s: %.2f ms (limit %.2f); CPU %s; GPU %s; draws %s; compiled %s; resources +%d" % [
		int(row["index"]), float(row["at_s"]), float(row["frame_ms"]), limit, ", ".join(parts),
		"%.2f ms" % gpu if gpu >= 0.0 else "n/a", str(int(draws)) if draws >= 0.0 else "n/a",
		", ".join(made) if not made.is_empty() else "none", int(row["resources"])]


## The limit a frame is over: the judged budget plus the step's slack when the
## frame_budget check read the rate, else the scene's rate, else 90 Hz.
static func limit_ms(measurements: Dictionary, step: AcceptanceStep, main: Node) -> float:
	if measurements.has("budget_ms"):
		return float(measurements["budget_ms"]) + step.budget_slack_ms
	var rate: RefreshRate = main.get("refresh_rate") as RefreshRate if main != null else null
	var hz: float = rate.in_use_hz if rate != null and rate.in_use_hz > 0.0 else FALLBACK_HZ
	return 1000.0 / hz + step.budget_slack_ms
