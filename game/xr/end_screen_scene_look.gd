class_name EndScreenSceneLook
extends RefCounted

## Parses `res://xr/end_screen_scene.json`, the small lit room the end screens
## stand in (#2370, RUN-7, CMF-3, CMF-8, ARC-4): its colours and sizes, the
## board the screen's words and icon rows sit on, and the run-end banners:
##
##     {"wall_color": [r, g, b], "floor_color": [r, g, b], "lamp_color": [r, g, b],
##      "pool_color": [r, g, b], "board_color": [r, g, b], "board_frame_color": [r, g, b],
##      "won_color": [r, g, b], "lost_color": [r, g, b], "banner_text_color": [r, g, b],
##      "won_text": "...", "lost_text": "...",
##      "room_half_width_m": 1..6, "floor_y_m": -3..-0.5, "roof_y_m": 0.5..4,
##      "room_near_m": 2..8, "room_depth_m": 0.5..6,
##      "board_center_m": [x, y, z], "board_size_m": [width, height],
##      "banner_center_m": [x, y, z], "banner_size_m": [width, height],
##      "banner_font_size": 16..256, "pixel_size": 0.0001..0.002,
##      "skin_light": 0..1, "skin_pool_light": 0..1}
##
## Positions are from the eye point like the screens' words (`EscapeScreenLook`)
## and must lie in front of the eye. The board and banner stand a little behind
## the words (1.5 m) and the room behind them both, because every piece draws
## over the fade without the depth test and the farther pieces are drawn first.
## `skin_light` is how bright a white skin pack picture is on the walls and floor
## (#2659), `skin_pool_light` on the pool of light.

const DEFAULT_FILE: String = "res://xr/end_screen_scene.json"

const COLOR_KEYS: Array[String] = ["wall_color", "floor_color", "lamp_color", "pool_color", "board_color",
	"board_frame_color", "won_color", "lost_color", "banner_text_color"]
const TEXT_KEYS: Array[String] = ["won_text", "lost_text"]
const CENTER_KEYS: Array[String] = ["board_center_m", "banner_center_m"]
const SIZE_KEYS: Array[String] = ["board_size_m", "banner_size_m"]
const RANGES: Dictionary[String, Vector2] = {
	"room_half_width_m": Vector2(1.0, 6.0),
	"floor_y_m": Vector2(-3.0, -0.5),
	"roof_y_m": Vector2(0.5, 4.0),
	"room_near_m": Vector2(2.0, 8.0),
	"room_depth_m": Vector2(0.5, 6.0),
	"banner_font_size": Vector2(16.0, 256.0),
	"pixel_size": Vector2(0.0001, 0.002),
	"skin_light": Vector2(0.0, 1.0),
	"skin_pool_light": Vector2(0.0, 1.0),
}
## The board and banner lie between the words and the room.
const CENTER_NEAR_M: float = 1.51
const CENTER_FAR_M: float = 1.9
const SIDE_LIMIT_M: float = 0.8
const SIZE_RANGE: Vector2 = Vector2(0.05, 2.0)
## The room's nearest wall stands at least this far behind the board.
const ROOM_GAP_M: float = 0.5

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"wall_color": Color(0.11, 0.12, 0.14),
	"floor_color": Color(0.16, 0.15, 0.14),
	"lamp_color": Color(1.0, 0.86, 0.6),
	"pool_color": Color(0.36, 0.32, 0.26),
	"board_color": Color(0.06, 0.09, 0.13),
	"board_frame_color": Color(0.55, 0.42, 0.18),
	"won_color": Color(0.16, 0.5, 0.22),
	"lost_color": Color(0.6, 0.12, 0.1),
	"banner_text_color": Color(1.0, 0.97, 0.88),
	"won_text": "ALL LEVELS CLEARED",
	"lost_text": "RUN LOST",
	"room_half_width_m": 2.2,
	"floor_y_m": -1.3,
	"roof_y_m": 1.6,
	"room_near_m": 2.6,
	"room_depth_m": 2.0,
	"board_center_m": Vector3(0.0, -0.15, -1.62),
	"board_size_m": Vector2(1.3, 0.8),
	"banner_center_m": Vector3(0.0, 0.34, -1.56),
	"banner_size_m": Vector2(1.0, 0.14),
	"banner_font_size": 80.0,
	"pixel_size": 0.001,
	"skin_light": 0.15,
	"skin_pool_light": 0.3,
}


## The look in `path`, or `FALLBACK` when it is missing or rejected, with the
## reason pushed as a warning naming the field.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("The end screens' room uses its built-in look; %s: file not found" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("The end screens' room uses its built-in look; %s: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The look with colours as `Color`, centres as `Vector3`, sizes as `Vector2`
## and numbers as floats, or a dictionary holding only `"error"`, naming the field.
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
	for key: String in COLOR_KEYS:
		var parts: Array = _numbers(data[key], 3)
		if parts.is_empty() or parts.min() < 0.0 or parts.max() > 1.0:
			return {"error": "\"%s\" must be [red, green, blue], each within 0..1" % key}
		look[key] = Color(parts[0], parts[1], parts[2])
	for key: String in TEXT_KEYS:
		if typeof(data[key]) != TYPE_STRING or (data[key] as String).strip_edges() == "":
			return {"error": "\"%s\" must be a text that is not empty" % key}
		look[key] = data[key]
	for key: String in RANGES:
		var value: Variant = data[key]
		var bounds: Vector2 = RANGES[key]
		# A bool must not pass as 0 or 1.
		if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or float(value) < bounds.x \
				or float(value) > bounds.y:
			return {"error": "\"%s\" must be a number within %s..%s" % [key, bounds.x, bounds.y]}
		look[key] = float(value)
	for key: String in CENTER_KEYS:
		var at: Array = _numbers(data[key], 3)
		if at.is_empty() or absf(at[0]) > SIDE_LIMIT_M or absf(at[1]) > SIDE_LIMIT_M \
				or -at[2] < CENTER_NEAR_M or -at[2] > CENTER_FAR_M:
			return {"error": "\"%s\" must be [x, y, z] within %s m to the side and %s..%s m in front" % [
				key, SIDE_LIMIT_M, CENTER_NEAR_M, CENTER_FAR_M]}
		look[key] = Vector3(at[0], at[1], at[2])
	for key: String in SIZE_KEYS:
		var size: Array = _numbers(data[key], 2)
		if size.is_empty() or size.min() < SIZE_RANGE.x or size.max() > SIZE_RANGE.y:
			return {"error": "\"%s\" must be [width, height], each within %s..%s m" % [key, SIZE_RANGE.x, SIZE_RANGE.y]}
		look[key] = Vector2(size[0], size[1])
	var deepest: float = maxf(-(look["board_center_m"] as Vector3).z, -(look["banner_center_m"] as Vector3).z)
	if float(look["room_near_m"]) < deepest + ROOM_GAP_M:
		return {"error": "\"room_near_m\" must be at least %s m behind the board and banner" % ROOM_GAP_M}
	if float(look["room_half_width_m"]) * 2.0 <= (look["board_size_m"] as Vector2).x:
		return {"error": "\"room_half_width_m\" leaves the room narrower than the board"}
	return look


## `value` as `count` floats, or empty when it is not an array of that many numbers.
static func _numbers(value: Variant, count: int) -> Array:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != count:
		return []
	var result: Array = []
	for part: Variant in value:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return []
		result.append(float(part))
	return result
