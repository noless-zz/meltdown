class_name CockpitReadout
extends RefCounted

## One read-out a cockpit file declares on its console (#1462, ARC-4): what it
## shows, where on the frame it sits and how it looks. The frame draws each as
## a dark plate with a small label and a value in text (`ConsoleReadouts`),
## part of the cockpit model and fixed to it, never to the head (CMF-8). These
## carry what the floating status panel showed besides hull, shield and energy,
## which are `CockpitInstrument`s. View only: a read-out reads a
## `ConsoleReadoutValues` snapshot and writes nothing (ARC-3, CMF-6).
##
## Each entry of a cockpit file's optional `readouts` list:
##   {"id": "primary_1", "shows": "primary", "slot": 1, "yaw_deg": -1.1,
##    "pitch_deg": -29, "distance_m": 0.34, "size_m": [0.048, 0.021],
##    "label": "PRI 1", "color": [0.85, 0.95, 1.0]}
## `yaw_deg` is degrees right of straight ahead and `pitch_deg` above it, from
## the eye point. `id`, `shows`, `yaw_deg` and `pitch_deg` are required, and
## `slot` (1-based) for the two weapon kinds; the rest have the defaults below.

## The file's key holding the list.
const LIST_KEY: String = "readouts"
const KEYS: Array[String] = ["id", "shows", "yaw_deg", "pitch_deg"]
const OPTIONAL_KEYS: Array[String] = ["slot", "distance_m", "size_m", "label", "color"]
## What a read-out can show (`ConsoleReadoutValues.text_for`).
const PRIMARY: String = "primary"
const SECONDARY: String = "secondary"
const HELD: String = "held"
const CARRIED: String = "carried"
const MINERS: String = "miners"
const COUNTDOWN: String = "countdown"
## The alarm's step, and its chime's meaning for a moment (#2540).
const ALARM: String = "alarm"
const SHOWS: Array[String] = [PRIMARY, SECONDARY, HELD, CARRIED, MINERS, COUNTDOWN, ALARM]
## The kinds whose plate is hidden while they read "" (no meltdown, no alarm).
const HIDE_EMPTY: Array[String] = [COUNTDOWN, ALARM]
## The kinds that read one weapon slot and need `slot`.
const SLOTTED: Array[String] = [PRIMARY, SECONDARY]
## A ship has at most this many slots of a kind.
const MAX_SLOT: int = 4
const MAX_ANGLE_DEG: float = 90.0
const DISTANCE_RANGE_M: Vector2 = Vector2(0.3, 0.8)
const SIZE_RANGE_M: Vector2 = Vector2(0.01, 0.2)
const MAX_LABEL_LENGTH: int = 12

var id: String = ""
## One of `SHOWS`.
var shows: String = ""
## 1-based weapon slot for `PRIMARY` and `SECONDARY`; 0 for the rest.
var slot: int = 0
var yaw_deg: float = 0.0
var pitch_deg: float = 0.0
var distance_m: float = 0.35
## Width along the yaw and height along the pitch of the plate, metres.
var size_m: Vector2 = Vector2(0.048, 0.021)
var label: String = ""
## The value's colour; an empty slot draws it dimmer (`ConsoleReadouts`).
var color: Color = Color(0.85, 0.95, 1.0)


## Parses the `readouts` value of a cockpit file whose shell is
## `frame_distance_m` from the eye: an `Array[CockpitReadout]`, or a message
## naming the field at fault ("readouts[1].shows ...").
static func parse_list(value: Variant, frame_distance_m: float = INF) -> Variant:
	if typeof(value) != TYPE_ARRAY:
		return "\"%s\" must be a list" % LIST_KEY
	var list: Array[CockpitReadout] = []
	var ids: Array[String] = []
	for index: int in (value as Array).size():
		var field: String = "%s[%d]" % [LIST_KEY, index]
		var parsed: Variant = parse_entry(value[index], field)
		if parsed is String:
			return parsed
		var readout: CockpitReadout = parsed
		if ids.has(readout.id):
			return "%s.id \"%s\" is used twice" % [field, readout.id]
		if readout.distance_m >= frame_distance_m:
			return "%s.distance_m is %s, not nearer than frame_distance_m %s" % [
				field, readout.distance_m, frame_distance_m]
		ids.append(readout.id)
		list.append(readout)
	return list


## Parses one entry; `field` names it in messages.
static func parse_entry(entry: Variant, field: String) -> Variant:
	if typeof(entry) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	var data: Dictionary = entry
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (KEYS.has(key) or OPTIONAL_KEYS.has(key)):
			return "%s has unknown key \"%s\"" % [field, str(key)]
	for key: String in KEYS:
		if not data.has(key):
			return "%s.%s is missing" % [field, key]
	var readout: CockpitReadout = CockpitReadout.new()
	if typeof(data["id"]) != TYPE_STRING or String(data["id"]).strip_edges().is_empty():
		return "%s.id must be a non-empty text" % field
	readout.id = String(data["id"])
	if typeof(data["shows"]) != TYPE_STRING or not SHOWS.has(data["shows"]):
		return "%s.shows \"%s\" is not one of %s" % [field, str(data["shows"]), ", ".join(SHOWS)]
	readout.shows = String(data["shows"])
	var slot_problem: String = _parse_slot(data, readout)
	if slot_problem != "":
		return "%s.%s" % [field, slot_problem]
	for key: String in ["yaw_deg", "pitch_deg"]:
		if not CockpitSpec._is_number(data[key]):
			return "%s.%s must be a number" % [field, key]
		if absf(float(data[key])) > MAX_ANGLE_DEG:
			return "%s.%s is %s, must be within -%s..%s" % [field, key, data[key], MAX_ANGLE_DEG, MAX_ANGLE_DEG]
		readout.set(key, float(data[key]))
	var problem: String = _parse_look(data, readout)
	return "%s.%s" % [field, problem] if problem != "" else readout


static func _parse_slot(data: Dictionary, readout: CockpitReadout) -> String:
	if not SLOTTED.has(readout.shows):
		return "slot is given, but %s reads no slot" % readout.shows if data.has("slot") else ""
	if not data.has("slot"):
		return "slot is missing; a %s read-out names its slot" % readout.shows
	var value: Variant = data["slot"]
	if not CockpitSpec._is_number(value) or float(value) != floorf(float(value)) \
			or int(value) < 1 or int(value) > MAX_SLOT:
		return "slot is %s, must be a whole number within 1..%d" % [str(value), MAX_SLOT]
	readout.slot = int(value)
	return ""


static func _parse_look(data: Dictionary, readout: CockpitReadout) -> String:
	if data.has("distance_m"):
		if not CockpitSpec._is_number(data["distance_m"]) or float(data["distance_m"]) < DISTANCE_RANGE_M.x \
				or float(data["distance_m"]) > DISTANCE_RANGE_M.y:
			return "distance_m is %s, must be a number within %s..%s" % [
				str(data["distance_m"]), DISTANCE_RANGE_M.x, DISTANCE_RANGE_M.y]
		readout.distance_m = float(data["distance_m"])
	if data.has("size_m"):
		var size: Variant = data["size_m"]
		if typeof(size) != TYPE_ARRAY or (size as Array).size() != 2:
			return "size_m must be an array of two numbers"
		for part: Variant in size:
			if not CockpitSpec._is_number(part) or float(part) < SIZE_RANGE_M.x or float(part) > SIZE_RANGE_M.y:
				return "size_m has %s, each part must be a number within %s..%s" % [
					part, SIZE_RANGE_M.x, SIZE_RANGE_M.y]
		readout.size_m = Vector2(float(size[0]), float(size[1]))
	if data.has("label"):
		if typeof(data["label"]) != TYPE_STRING or String(data["label"]).length() > MAX_LABEL_LENGTH:
			return "label must be a text of at most %d characters" % MAX_LABEL_LENGTH
		readout.label = String(data["label"])
	if data.has("color"):
		var color_error: String = CockpitSpec._color_error(data["color"])
		if color_error != "":
			return "color %s" % color_error
		var parts: Array = data["color"]
		readout.color = Color(float(parts[0]), float(parts[1]), float(parts[2]))
	return ""


## The yaw/pitch box the plate covers seen from the eye, degrees, as drawn
## (`ConsoleBoxes.plate_rect`).
func seen_rect() -> Rect2:
	return ConsoleBoxes.plate_rect(yaw_deg, pitch_deg, distance_m, size_m)
