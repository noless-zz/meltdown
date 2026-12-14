class_name ReplayPodsLine
extends RefCounted

## Writes and reads a replay's pods line (version 30, #2392): the co-op escape
## pod rules and the level's repair point (COOP-3), so every peer that builds
## its sim from the co-op header installs the same pods, and a replay of the
## level tows and restores exactly as the live run did (ARC-2). Called through
## `ReplayRulesLine`, which writes and applies the other run-level lines;
## `Replay` is at its size limit.
##
##     pods {"radius":0.6,...,"restore_hull":0.5,"repair_point":[0,0,-12000]}
##
## The keys are `EscapePodRules.KEYS` plus "repair_point", in whole
## millimetres. A replay without the line has no pods, as every replay before
## version 30 had, and is written as an older version, so the text of every
## other replay, and every hash taken from it, stays as it was.

## First format version that may carry the line.
const VERSION: int = 30
const POINT_KEY: String = "repair_point"


## The version a replay with pod rules needs at least, or 0 without.
static func format_version(replay: Replay) -> int:
	return VERSION if replay.pod_rules != null else 0


static func lines(replay: Replay) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var rules: EscapePodRules = replay.pod_rules
	if rules != null:
		var point: Vector3i = replay.repair_point_mm
		var data: Dictionary = {"radius": rules.radius, "tow_reach": rules.tow_reach,
			"tow_speed": rules.tow_speed, "trail": rules.trail, "repair_reach": rules.repair_reach,
			"restore_hull": rules.restore_hull, POINT_KEY: [point.x, point.y, point.z]}
		out.append("pods " + JSON.stringify(data, "", true, true))
	return out


## Installs the replay's pods into `sim`, if it has any. Before the first tick.
static func apply(replay: Replay, sim: Sim) -> void:
	if replay.pod_rules != null:
		EscapePods.install(sim, replay.pod_rules, repair_point(replay))


## The replay's repair point in metres.
static func repair_point(replay: Replay) -> Vector3:
	return Vector3(replay.repair_point_mm) / 1000.0


## The repair point `point`, in metres, as the line stores it.
static func to_mm(point: Vector3) -> Vector3i:
	return Vector3i((point * 1000.0).round())


## `json_text` is everything after "pods ". Returns "" with the rules and the
## repair point stored on `replay`, or a problem without the line number.
static func parse(replay: Replay, json_text: String,
		seen: Dictionary[String, bool], version: int) -> String:
	if seen.is_empty():
		return "the first line must be '%s <version>'" % Replay.FORMAT_NAME
	if version < VERSION:
		return "a pods line needs format version %d or later" % VERSION
	if seen.has("pods"):
		return "'pods' appears twice"
	seen["pods"] = true
	var json: JSON = JSON.new()
	if json.parse(json_text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return "pods: must be one JSON object"
	var data: Dictionary = json.data
	var point: Variant = data.get(POINT_KEY, null)
	if not _is_mm_point(point):
		return "pods: key \"%s\" must be [x, y, z] in whole millimetres" % POINT_KEY
	data.erase(POINT_KEY)
	var rules: EscapePodRules = EscapePodRules.parse_json(JSON.stringify(data, "", true, true))
	if rules.error != "":
		return "pods: " + rules.error
	replay.pod_rules = rules
	var numbers: Array = point
	replay.repair_point_mm = Vector3i(int(numbers[0]), int(numbers[1]), int(numbers[2]))
	return ""


static func _is_mm_point(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return false
	for number: Variant in value:
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT \
				or float(number) != floorf(float(number)):
			return false
	return true
