class_name ProcessMemory
extends RefCounted

## The memory the game process uses, in MiB, for PRF-6's limit (#1617).
##
## Godot's static memory monitor is only tracked in debug builds, so a release
## build (the one the owner plays) read nothing and the limit was never judged.
## The kernel's resident set size (`VmRSS` in /proc/self/status) is there in
## every build on Android and Linux, and it is what the system's low-memory
## killer looks at, so it is read first. Debug builds on a platform without
## /proc fall back to Godot's static memory plus video memory. A value of
## RenderStats.NOT_READ with source SOURCE_NONE means neither worked: the metric
## is then skipped, never passed.
##
## View layer only (ARC-1): nothing here is simulation state.

const STATUS_PATH: String = "/proc/self/status"
## Which reading gave the value, as reported beside the memory numbers.
const SOURCE_PROC: String = "proc_vmrss"
const SOURCE_STATIC: String = "godot_static_debug"
const SOURCE_NONE: String = "none"

const _RSS_KEY: String = "VmRSS:"
const _KIB_PER_MIB: float = 1024.0
const _BYTES_PER_MIB: float = 1048576.0


## [memory in MiB, source]: the process's resident set when /proc has it,
## else the debug build's static plus video memory, else NOT_READ and
## SOURCE_NONE.
static func read(status_path: String = STATUS_PATH) -> Array:
	var resident: float = read_status_mb(status_path)
	if resident >= 0.0:
		return [resident, SOURCE_PROC]
	var static_bytes: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	if static_bytes > 0.0:
		var video_bytes: float = float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		return [(static_bytes + video_bytes) / _BYTES_PER_MIB, SOURCE_STATIC]
	return [RenderStats.NOT_READ, SOURCE_NONE]


## The VmRSS of a status file in MiB, or NOT_READ when the file is missing or
## has no well-formed VmRSS line. /proc files report a length of 0, so the
## file is read line by line rather than as a whole.
static func read_status_mb(path: String) -> float:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return RenderStats.NOT_READ
	var lines: PackedStringArray = PackedStringArray()
	while not file.eof_reached():
		var line: String = file.get_line()
		lines.append(line)
		if line.begins_with(_RSS_KEY):
			break
	return parse_status_mb("\n".join(lines))


## The VmRSS line of a /proc status text ("VmRSS:\t  123456 kB") in MiB, or
## NOT_READ when there is none or it is not a positive whole number of kB.
static func parse_status_mb(text: String) -> float:
	for line: String in text.split("\n"):
		if not line.begins_with(_RSS_KEY):
			continue
		var parts: PackedStringArray = line.substr(_RSS_KEY.length()).replace("\t", " ").strip_edges().split(" ", false)
		if parts.size() != 2 or parts[1] != "kB" or not parts[0].is_valid_int():
			return RenderStats.NOT_READ
		var kib: int = parts[0].to_int()
		return float(kib) / _KIB_PER_MIB if kib > 0 else RenderStats.NOT_READ
	return RenderStats.NOT_READ
