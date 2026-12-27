class_name ShaftPanelLook
extends RefCounted

## Parses `res://xr/shaft_panel.json`, the words, thresholds, colours and
## placement of the shaft panel shown between a run's levels (#990, RUN-1,
## CRF-7, ARC-4):
##
##     {"title_text": "...", "prompt_xr": "...", "prompt_flat": "...",
##      "mark_text": "...", "lines": {...},
##      "title_color": [r, g, b], "text_color": [r, g, b], "highlight_color": [r, g, b],
##      "title_position_m": [x, y, z], "entry_step_m": 0.05..0.3,
##      "title_font_size": 16..256, "label_font_size": 16..256,
##      "detail_font_size": 16..256, "pixel_size": 0.0001..0.002,
##      "progress": {...}, "picks": {...}}
##
## A shaft's risk and reward read as `lines` words them (#2566,
## `ShaftPanelLines`): what it changes on the next level, robots, alarm and
## finds, one line each, coloured worse, better or usual. They replaced the
## line "robots x1.2, alarm x0.8: rare finds", which the owner could not read.
## `mark_text` goes before the highlighted shaft.
## The title sits at `title_position_m` (from the eye point, forward as -z);
## each shaft and then the prompt sit `entry_step_m` lower than the line above.
## `progress` places and words the run's level marks over the title (#2371,
## `ShaftPanelProgress.parse`), and `picks` words and places the votes of a co-op
## team (#2921, #3155, `ShaftPanelPicks.parse`).

const DEFAULT_FILE: String = "res://xr/shaft_panel.json"
const TEXT_KEYS: Array[String] = ["title_text", "prompt_xr", "prompt_flat", "mark_text"]
const COLOR_KEYS: Array[String] = ["title_color", "text_color", "highlight_color"]
const RANGES: Dictionary[String, Array] = {
	"entry_step_m": [0.05, 0.3],
	"title_font_size": [16.0, 256.0],
	"label_font_size": [16.0, 256.0],
	"detail_font_size": [16.0, 256.0],
	"pixel_size": [0.0001, 0.002],
}
const SIDE_LIMIT_M: float = 0.5
const NEAR_M: float = 0.5
const FAR_M: float = 3.0

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"title_text": "CHOOSE A SHAFT",
	"prompt_xr": "Stick: choose    {confirm}: fly",
	"prompt_flat": "Up / Down: choose    Enter: fly",
	"mark_text": "> ",
	"lines": ShaftPanelLines.FALLBACK,
	"title_color": Color(0.85, 0.95, 1.0),
	"text_color": Color(0.6, 0.7, 0.8),
	"highlight_color": Color(0.35, 1.0, 0.45),
	"title_position_m": Vector3(0.0, 0.3, -1.5),
	"entry_step_m": 0.14,
	"title_font_size": 72.0,
	"label_font_size": 48.0,
	"detail_font_size": 36.0,
	"pixel_size": 0.001,
	"progress": {
		"text": "LEVEL {level} OF {count}   DEPTH {depth}",
		"position_m": Vector3(0.0, 0.2, -1.5),
		"pip_size_m": 0.05,
		"pip_step_m": 0.09,
		"row_width_m": 0.6,
		"next_scale": 1.5,
		"text_drop_m": 0.065,
		"font_size": 32.0,
		"pixel_size": 0.001,
		"done_color": Color(0.35, 1.0, 0.45),
		"next_color": Color(1.0, 0.85, 0.3),
		"ahead_color": Color(0.3, 0.35, 0.42),
		"rail_color": Color(0.2, 0.24, 0.3),
		"text_color": Color(0.6, 0.7, 0.8),
	},
	"picks": ShaftPanelPicks.FALLBACK,
}


## The look in `path`, or `FALLBACK` with a warning naming the field.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("The shaft panel uses built-in words; %s: file not found" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("The shaft panel uses built-in words; %s: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The detail of a shaft with `risk` ({"robot_count", "alarm"}) and tier
## `weights`: its `lines`, one per line (`ShaftPanelLines.text_of`).
static func detail_line(look: Dictionary, risk: Dictionary, weights: Array) -> String:
	return ShaftPanelLines.text_of(look["lines"], risk, weights)


## The look with colours as `Color`, the title place as `Vector3` and numbers
## as floats, or a dictionary holding only `"error"`, naming the field.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not FALLBACK.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in FALLBACK:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
	var look: Dictionary = {}
	for key: String in TEXT_KEYS:
		if typeof(data[key]) != TYPE_STRING or (key != "mark_text" and (data[key] as String).strip_edges() == ""):
			return {"error": "\"%s\" must be a text%s" % [key, "" if key == "mark_text" else " that is not empty"]}
		look[key] = data[key]
	# The headset prompt names the hand mode's confirm button (#1573).
	if not (look["prompt_xr"] as String).contains(ConfirmPrompt.TAG):
		return {"error": "\"prompt_xr\" must contain %s" % ConfirmPrompt.TAG}
	for key: String in COLOR_KEYS:
		var parts: Array = _three_numbers(data[key])
		if parts.is_empty() or parts.min() < 0.0 or parts.max() > 1.0:
			return {"error": "\"%s\" must be [red, green, blue], each within 0..1" % key}
		look[key] = Color(parts[0], parts[1], parts[2])
	var at: Array = _three_numbers(data["title_position_m"])
	if at.is_empty() or absf(at[0]) > SIDE_LIMIT_M or absf(at[1]) > SIDE_LIMIT_M or -at[2] < NEAR_M \
			or -at[2] > FAR_M:
		return {"error": "\"title_position_m\" must be [x, y, z] within %s m to the side and %s..%s m in front" % [
			SIDE_LIMIT_M, NEAR_M, FAR_M]}
	look["title_position_m"] = Vector3(at[0], at[1], at[2])
	for key: String in RANGES:
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		look[key] = float(value)
	var lines: Dictionary = ShaftPanelLines.parse(data["lines"])
	if lines.has("error"):
		return lines
	look["lines"] = lines
	var progress: Dictionary = ShaftPanelProgress.parse(data["progress"])
	if progress.has("error"):
		return progress
	look["progress"] = progress
	var picks: Dictionary = ShaftPanelPicks.parse(data["picks"])
	if picks.has("error"):
		return picks
	look["picks"] = picks
	return look


static func _three_numbers(value: Variant) -> Array:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return []
	var result: Array = []
	for part: Variant in value:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return []
		result.append(float(part))
	return result
