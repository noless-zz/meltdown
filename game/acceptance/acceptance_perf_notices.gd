class_name AcceptancePerfNotices
extends RefCounted

## What a frame_budget step reports about the headset's performance levels
## (#2239, PRF-1, PRF-2, DEV-8): the CPU and GPU levels the game asked the
## runtime for (`XrPerfLevels`) and the runtime's level notices, thermal
## warnings among them, that came while the step ran. Two runs of one build
## missed by two to three times as much as each other; with these beside the
## frame times the next device run shows whether a step ran with the clocks
## held or throttled. Reported, never judged: no limit changes here.

const KEY_LEVELS: String = "perf_levels"
const KEY_NOTICES: String = "perf_notices"

## How many of `XrPerfLevels.notices` came before the step began.
var first: int = 0


## Starts counting the notices from now.
func _init() -> void:
	first = XrPerfLevels.notices.size()


## The notices that came since the step began, oldest first.
func since_start() -> Array[String]:
	var seen: Array[String] = []
	for at: int in range(mini(first, XrPerfLevels.notices.size()), XrPerfLevels.notices.size()):
		seen.append(XrPerfLevels.notices[at])
	return seen


## Adds the levels and the step's notices to `measurements`; returns the summary part.
func report(measurements: Dictionary) -> String:
	var levels: String = XrPerfLevels.requested if XrPerfLevels.requested != "" else "not asked: no OpenXR session"
	var seen: Array[String] = since_start()
	measurements[KEY_LEVELS] = levels
	measurements[KEY_NOTICES] = Array(seen)
	return "performance levels %s; level notices %s" % [levels,
		"none" if seen.is_empty() else "; ".join(PackedStringArray(seen))]
