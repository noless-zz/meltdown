class_name HubLogBillboardLook
extends RefCounted

## How the Logbook fills its billboard on the base's wall (#1773, part 6 of
## #1757; CRW-2, ARC-4), from `xr/hub_log_billboard.json`. Presentation only
## (ARC-3): nothing here reaches the simulation or the profile.
##
## - `margin_m`: the board's edge kept clear all round.
## - `lift_m`: how far in front of the board's face the drawing stands, so
##   the board's own surface never shows through it.
## - `pixel_size`: metres per font pixel on the board. The board is read from
##   a step or two away, not at arm's length like a station screen, so its
##   letters are larger than the screens' (`hub_screen.json`).
## - `columns`: gauges to a line; a short last line's gauges share its width.
## - `gap_m`: the room between two gauges and inside a gauge's edge.
## - `icon_share`: a counter's icon as a part of its plate's height.
## - `title_font_size`, `figure_font_size`, `caption_font_size`,
##   `part_font_size` ("2 of 8 runs", on the caption's line), `note_font_size`
##   (the empty logbook's words, under the gauges): letters in `pixel_size`.
##   A number or caption may not be taller than its icon (`HubLogFigure`).
## - `bar_height_m`: a part-of-a-whole's bar beside its number.
## - `face_width_m`, `face_height_m`: the board's own face when it is larger
##   than the prop's (#2589: its letters read from the seat and every place
##   preset 1 reaches, which the prop's 1.8 by 1.4 m face cannot hold); 0 keeps
##   the prop's. `face_along_m`, `face_up_m`: how far the face's centre stands
##   from the prop's along the wall and up, so a larger face keeps clear of the
##   tavern doorway and the rack beside it. `face_out_m`: how far further out
##   from the wall the larger face stands, on its backing, so the wall's rib,
##   rail and cable pass behind it instead of through its letters.

const DEFAULT_FILE: String = "res://xr/hub_log_billboard.json"
const RANGES: Dictionary[String, Array] = {
	"margin_m": [0.0, 0.3],
	"lift_m": [0.001, 0.05],
	"pixel_size": [0.0005, 0.01],
	"columns": [1.0, 6.0],
	"gap_m": [0.0, 0.1],
	"icon_share": [0.2, 1.0],
	"title_font_size": [16.0, 128.0],
	"figure_font_size": [16.0, 128.0],
	"caption_font_size": [16.0, 128.0],
	"part_font_size": [16.0, 128.0],
	"note_font_size": [16.0, 128.0],
	"bar_height_m": [0.002, 0.08],
	"face_width_m": [0.0, 4.0],
	"face_height_m": [0.0, 3.0],
	"face_along_m": [-2.0, 2.0],
	"face_up_m": [-2.0, 2.0],
	"face_out_m": [0.0, 0.3],
}
const WHOLE_KEYS: Array[String] = ["columns", "title_font_size", "figure_font_size", "caption_font_size",
	"part_font_size", "note_font_size"]
const FALLBACK: Dictionary = {
	"margin_m": 0.04,
	"lift_m": 0.006,
	"pixel_size": 0.0025,
	"columns": 2.0,
	"gap_m": 0.02,
	"icon_share": 0.75,
	"title_font_size": 36.0,
	"figure_font_size": 36.0,
	"caption_font_size": 24.0,
	"part_font_size": 20.0,
	"note_font_size": 22.0,
	"bar_height_m": 0.024,
	"face_width_m": 0.0,
	"face_height_m": 0.0,
	"face_along_m": 0.0,
	"face_up_m": 0.0,
	"face_out_m": 0.0,
}


## The look in `path`, or `FALLBACK` with a warning naming the key.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var look: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if look.has("error"):
		push_warning("The Logbook billboard uses its built-in look; %s: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The look with numbers as floats, or a dictionary holding only `"error"`,
## naming the key.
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
	var look: Dictionary = {}
	for key: String in RANGES:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		if WHOLE_KEYS.has(key) and float(value) != floorf(float(value)):
			return {"error": "\"%s\" must be a whole number" % key}
		look[key] = float(value)
	return look
