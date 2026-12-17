class_name DropCompareLook
extends RefCounted

## When and how the cockpit's drop comparison shows (#1919, part of #1886,
## SLV-1, CMB-1, ARC-4, CMF-4): its open and close distances, where it sits on
## the console, the numbers it compares and their words, read from
## `res://xr/drop_compare.json`:
##
##     {"open_distance_m": 14, "close_distance_m": 17, "taken_hold_s": 3, "yaw_deg": -30, "pitch_deg": -31,
##      "width_m": 0.16, "lift_m": 0.03, "text_limit": 14,
##      "mark_radius_m": 0.9, "mark_width_m": 0.08, "line_width_m": 0.0015, "frame_width_m": 0.002,
##      "rows": [{"key": "damage", "label": "Damage", "better": "higher"},
##               {"key": "fire_interval_ticks", "label": "Shots/s", "per_second": true, "better": "higher"}, ...],
##      "slot_text": "vs PRI {slot}", "none_text": "none", "same_text": "Same numbers",
##      "text_color": [r, g, b], "better_color": [r, g, b], "worse_color": [r, g, b], "frame_color": [r, g, b],
##      "better_mark": <icon>, "worse_mark": <icon>}
##
## The close distance is at least the open one, so a drop at the edge does not
## flicker. The open distance lies past where a ship with room in its hold
## starts pulling a part in (`data/salvage.json`), or the first guns of a run
## are taken before the pop-up shows (#2547); `taken_hold_s` keeps the pop-up
## up that long after its gun went into the hold, so it can still be read.
## The gun the pop-up describes wears a ring of `mark_radius_m` in
## `frame_color`, the colour of the plate's frame, with a line of
## `line_width_m` from the plate's edge towards it (#2547). A row's `key` is a weapon number a roll can change
## (`PrimaryRolls.FACTOR_KEYS`, `ADD_KEYS`); `per_second` shows a tick
## interval as shots a second; `better` says which way the shown number is
## better. `lift_m` brings the plate that much nearer than the console's
## read-outs, so it shows in front of the console's fittings. The marks are `HubIconParts` icons, so better and worse differ in
## shape as well as colour. A rejected file keeps the defaults and names the
## problem in `error`. View only (ARC-3).

const DEFAULT_FILE: String = "res://xr/drop_compare.json"
const RANGES: Dictionary[String, Vector2] = {
	"open_distance_m": Vector2(3.0, 50.0),
	"close_distance_m": Vector2(3.0, 60.0),
	"taken_hold_s": Vector2(0.0, 10.0),
	"yaw_deg": Vector2(-90.0, 90.0),
	"pitch_deg": Vector2(-80.0, 0.0),
	"width_m": Vector2(0.04, 0.3),
	"lift_m": Vector2(0.0, 0.1),
	"text_limit": Vector2(6.0, 20.0),
	"mark_radius_m": Vector2(0.2, 3.0),
	"mark_width_m": Vector2(0.01, 0.5),
	"line_width_m": Vector2(0.0005, 0.01),
	"frame_width_m": Vector2(0.0005, 0.01),
}
const TEXT_KEYS: Array[String] = ["slot_text", "none_text", "same_text"]
const COLOR_KEYS: Array[String] = ["text_color", "better_color", "worse_color", "frame_color"]
const ICON_KEYS: Array[String] = ["better_mark", "worse_mark"]
const ROW_KEYS: Array[String] = ["key", "label", "better", "per_second"]
const HIGHER: String = "higher"
const LOWER: String = "lower"

var numbers: Dictionary[String, float] = {"open_distance_m": 14.0, "close_distance_m": 17.0, "taken_hold_s": 3.0,
	"yaw_deg": -30.0, "pitch_deg": -31.0, "width_m": 0.16, "lift_m": 0.03, "text_limit": 14.0,
	"mark_radius_m": 0.9, "mark_width_m": 0.08, "line_width_m": 0.0015, "frame_width_m": 0.002}
## Each {"key", "label", "higher": bool, "per_second": bool}, in display order.
var rows: Array[Dictionary] = [{"key": "damage", "label": "Damage", "higher": true, "per_second": false}]
var texts: Dictionary[String, String] = {"slot_text": "vs PRI {slot}", "none_text": "none", "same_text": "Same numbers"}
var colors: Dictionary[String, Color] = {"text_color": Color(0.85, 0.95, 1.0),
	"better_color": Color(0.45, 1.0, 0.55), "worse_color": Color(1.0, 0.45, 0.3),
	"frame_color": Color(1.0, 0.8, 0.25)}
var icons: Dictionary[String, Dictionary] = {
	"better_mark": {"color": Color(0.45, 1.0, 0.55), "parts": [{"shape": "tri", "size": Vector2(0.8, 0.8),
		"at": Vector2.ZERO, "turn_deg": 0.0, "color": Color(0.45, 1.0, 0.55)}]},
	"worse_mark": {"color": Color(1.0, 0.45, 0.3), "parts": [{"shape": "tri", "size": Vector2(0.8, 0.8),
		"at": Vector2.ZERO, "turn_deg": 180.0, "color": Color(1.0, 0.45, 0.3)}]},
}
var error: String = ""


static func load_file(path: String = DEFAULT_FILE) -> DropCompareLook:
	if not FileAccess.file_exists(path):
		return _rejected("file %s not found" % path)
	var look: DropCompareLook = parse_json(FileAccess.get_file_as_string(path))
	if look.error != "":
		look.error = "%s: %s" % [path, look.error]
	return look


static func parse_json(text: String) -> DropCompareLook:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var look: DropCompareLook = DropCompareLook.new()
	var problem: String = look._read(json.data)
	return _rejected(problem) if problem != "" else look


func text_limit() -> int:
	return int(numbers["text_limit"])


## Sim ticks the pop-up stays up after its gun was taken.
func taken_hold_ticks() -> int:
	return roundi(numbers["taken_hold_s"] / ShipState.TICK_DT)


func _read(data: Dictionary) -> String:
	var known: Array[String] = ["rows"]
	known.append_array(RANGES.keys())
	known.append_array(TEXT_KEYS + COLOR_KEYS + ICON_KEYS)
	for key: Variant in data:
		if not known.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	for key: String in known:
		if not data.has(key):
			return "missing key \"%s\"" % key
	for key: String in RANGES:
		if not HubIconParts.is_number(data[key]):
			return "\"%s\" must be a number" % key
		var value: float = float(data[key])
		if value < RANGES[key].x or value > RANGES[key].y:
			return "\"%s\" is %s, must be within %s..%s" % [key, value, RANGES[key].x, RANGES[key].y]
		numbers[key] = value
	if numbers["close_distance_m"] < numbers["open_distance_m"]:
		return "\"close_distance_m\" must be at least \"open_distance_m\""
	for key: String in TEXT_KEYS:
		if typeof(data[key]) != TYPE_STRING or (data[key] as String).length() > text_limit():
			return "\"%s\" must be text of at most %d characters" % [key, text_limit()]
		texts[key] = data[key]
	for key: String in COLOR_KEYS:
		var color: Variant = HubIconParts.color_of(data[key])
		if color == null:
			return "\"%s\" must be [red, green, blue], each within 0..1" % key
		colors[key] = color
	for key: String in ICON_KEYS:
		var icon: Dictionary = HubIconParts.parse(key, data[key])
		if icon.has("error"):
			return icon["error"]
		icons[key] = icon
	return _read_rows(data["rows"])


func _read_rows(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		return "\"rows\" must be a non-empty list"
	var allowed: Array[String] = PrimaryRolls.FACTOR_KEYS.duplicate()
	allowed.append_array(PrimaryRolls.ADD_KEYS)
	var found: Array[Dictionary] = []
	for index: int in (value as Array).size():
		var row: Variant = value[index]
		var where: String = "rows[%d]" % index
		if typeof(row) != TYPE_DICTIONARY:
			return "%s must be an object" % where
		for key: Variant in row:
			if not ROW_KEYS.has(str(key)):
				return "%s has an unknown key \"%s\"" % [where, str(key)]
		if not allowed.has(str(row.get("key", ""))):
			return "%s.key must be one of %s" % [where, ", ".join(PackedStringArray(allowed))]
		var label: Variant = row.get("label")
		if typeof(label) != TYPE_STRING or (label as String).is_empty() or (label as String).length() > text_limit():
			return "%s.label must be text of 1..%d characters" % [where, text_limit()]
		if not [HIGHER, LOWER].has(row.get("better")):
			return "%s.better must be \"higher\" or \"lower\"" % where
		if typeof(row.get("per_second", false)) != TYPE_BOOL:
			return "%s.per_second must be true or false" % where
		for other: Dictionary in found:
			if other["key"] == row["key"]:
				return "%s.key \"%s\" is listed twice" % [where, row["key"]]
		found.append({"key": str(row["key"]), "label": str(label), "higher": row["better"] == HIGHER,
			"per_second": bool(row.get("per_second", false))})
	rows = found
	return ""


static func _rejected(message: String) -> DropCompareLook:
	var look: DropCompareLook = DropCompareLook.new()
	look.error = message
	return look
