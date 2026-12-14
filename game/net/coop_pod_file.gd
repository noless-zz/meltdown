class_name CoopPodFile
extends RefCounted

## Turns co-op escape pods and the repair point on for a co-op level (#2392,
## COOP-3, GEN-1): reads `POD_FILE`, places the level's repair point
## (`RepairPoint`) and writes both into the level's replay, so the co-op
## header carries them and every peer's `header.run()` installs the same pods
## (`ReplayPodsLine`, ARC-2). Core opens no files, so the file is read here.
##
## A rejected file logs one line naming the key and leaves pods off; the level
## still flies, as it did before pods were wired in.

const POD_FILE: String = "res://data/coop/pod.json"
const LOG_PREFIX: String = "Meltdown: co-op pods"
## The co-op header is built for one ship and widened afterwards
## (`CoopStart.header`), so the repair point is placed as for two ships: a
## co-op level always has one, and `EscapePods` leaves it unused for a crew of one.
const PLACED_FOR: int = 2


## Writes the pod rules from `pod_file` and `level`'s repair point into
## `replay`. Returns "" or why pods stay off.
static func add_to(replay: Replay, level: LevelDef, pod_file: String = POD_FILE) -> String:
	var text: String = FileAccess.get_file_as_string(pod_file)
	var rules: EscapePodRules = EscapePodRules.parse_json(text) if text != "" else null
	var problem: String = ""
	if rules == null:
		problem = "%s: file not found or empty" % pod_file
	elif rules.error != "":
		problem = "%s: %s" % [pod_file, rules.error]
	var point: Vector3 = RepairPoint.of(level, PLACED_FOR)
	if problem == "" and point == Vector3.INF:
		problem = "the level has no repair point"
	if problem != "":
		print("%s off: %s" % [LOG_PREFIX, problem])
		return problem
	replay.pod_rules = rules
	replay.repair_point_mm = ReplayPodsLine.to_mm(point)
	return ""
