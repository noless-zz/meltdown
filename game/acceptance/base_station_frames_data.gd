class_name BaseStationFramesData
extends RefCounted

## The files of the `base_station_frames` work (#1537, PRF-1, CRW-2, DEV-6):
## the check's numbers, the scratch profile and fitting it flies on, and the
## worst frame of each moment it reports. Split from `BaseStationFrames` to
## keep that file short (#2031); `BaseStationFrames` still answers by the
## same names.

const DATA_PATH: String = "res://acceptance/checks/base_station_frames.json"
const DATA_KEYS: Array[String] = ["cycles", "budget_slack_ms", "frames_over_allowed", "max_rows", "max_moment_frames",
	"opening_slack_ms"]
const PROFILE_FILE: String = "user://meltdown_acceptance_base_frames_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_frames_fitting.json"


## The check's numbers, or {"error"} naming the file's fault.
static func load_data(path: String = DATA_PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"error": "%s: not a JSON object" % path}
	var read: Dictionary = parsed
	for key: String in DATA_KEYS:
		var value: Variant = read.get(key)
		if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or float(value) < 0.0:
			return {"error": "%s: \"%s\" must be a number, 0 or more" % [path, key]}
	if read.size() != DATA_KEYS.size() or int(read["cycles"]) < 1:
		return {"error": "%s: needs exactly %s, with cycles 1 or more" % [path, DATA_KEYS]}
	return read


## The longest of `frames` (`BaseStationFrames.frames`) for each station and
## moment, in milliseconds: {"craft/open": 7.9}.
static func worst_ms(frames: Array[Dictionary]) -> Dictionary[String, float]:
	var worst: Dictionary[String, float] = {}
	for frame: Dictionary in frames:
		var where: String = "%s/%s" % [frame["station"], frame["moment"]]
		worst[where] = maxf(worst.get(where, 0.0), float(frame["seconds"]) * 1000.0)
	return worst


## Removes the scratch profile and fitting, so the pilot's own are never read.
static func remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
