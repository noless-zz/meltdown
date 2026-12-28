class_name WatchRoomLook
extends RefCounted

## Parses `res://xr/watch_room.json`, the control room a pilot who is out watches
## a teammate from (#3197, MP-1, CMF-8, ARC-4): its colours, sizes, places and
## words. The file has exactly the keys of `FALLBACK`, each written as its value
## there is: a colour as [r, g, b] within 0..1, a place or size as [x, y] or
## [x, y, z] in metres, a number within its range in `RANGES`, a text that is not
## empty.
##
## Places are from the eye point, which looks along -Z; the `*_at_m` of words and
## bars are from the panel's middle. A bar's place is its left end, so are those
## of the pilot, the hull and the shield; the ships and the time end at theirs,
## the view and the stick are centred on it.
##
## The screen stands at least `SCREEN_NEAR_M` off and fills at least
## `SCREEN_DEGREES` of the view from side to side, and it and the panel stand
## inside the room: the file is refused otherwise.

const DEFAULT_FILE: String = "res://xr/watch_room.json"
## The views by the names the owner hands (`WatchRoomState.view`); the words of
## each are the text `view_<name>`.
const VIEWS: Array[String] = ["behind", "seat", "ahead"]
const NUMBER: String = "{number}"
const COUNT: String = "{count}"
const TIME: String = "{time}"
## The texts that must hold a value's place, and which.
const HOLDERS: Dictionary[String, String] = {"pilot_text": NUMBER, "ships_many_text": COUNT, "time_text": TIME}
const SCREEN_NEAR_M: float = 2.0
const SCREEN_DEGREES: float = 50.0
const LARGEST_M: float = 8.0
const RANGES: Dictionary[String, Vector2] = {
	"room_half_width_m": Vector2(1.5, 6.0),
	"room_ahead_m": Vector2(2.2, 8.0),
	"room_behind_m": Vector2(0.8, 6.0),
	"floor_y_m": Vector2(-3.0, -0.8),
	"roof_y_m": Vector2(0.8, 4.0),
	"bezel_m": Vector2(0.0, 0.3),
	"pilot_font_size": Vector2(16.0, 256.0),
	"font_size": Vector2(16.0, 256.0),
	"no_picture_font_size": Vector2(16.0, 256.0),
	"pixel_size": Vector2(0.0005, 0.005),
	"skin_light": Vector2(0.0, 1.0),
}

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"wall_color": Color(0.05, 0.06, 0.075),
	"end_wall_color": Color(0.08, 0.095, 0.115),
	"roof_color": Color(0.03, 0.035, 0.045),
	"floor_color": Color(0.035, 0.04, 0.05),
	"lamp_color": Color(0.16, 0.3, 0.38),
	"desk_color": Color(0.09, 0.1, 0.12),
	"rack_color": Color(0.075, 0.085, 0.1),
	"rack_light_color": Color(0.2, 0.42, 0.3),
	"bezel_color": Color(0.14, 0.16, 0.19),
	"screen_off_color": Color(0.02, 0.035, 0.045),
	"panel_color": Color(0.03, 0.045, 0.06),
	"track_color": Color(0.14, 0.18, 0.22),
	"hull_color": Color(1.0, 0.72, 0.3),
	"shield_color": Color(0.4, 0.5, 1.0),
	"text_color": Color(0.85, 0.95, 1.0),
	"time_color": Color(1.0, 0.55, 0.3),
	"no_picture_color": Color(0.35, 0.45, 0.5),
	"room_half_width_m": 2.6,
	"room_ahead_m": 3.4,
	"room_behind_m": 1.6,
	"floor_y_m": -1.6,
	"roof_y_m": 1.9,
	"screen_center_m": Vector3(0.0, 0.22, -2.6),
	"screen_size_m": Vector2(2.72, 1.53),
	"bezel_m": 0.05,
	"panel_center_m": Vector3(0.0, -0.93, -2.55),
	"panel_size_m": Vector2(2.72, 0.6),
	"desk_center_m": Vector3(0.0, -1.45, -2.4),
	"desk_size_m": Vector3(2.9, 0.3, 0.5),
	"rack_center_m": Vector3(2.25, -0.6, -3.0),
	"rack_size_m": Vector3(0.5, 2.0, 0.5),
	"bar_size_m": Vector2(0.52, 0.06),
	"pilot_at_m": Vector2(-1.28, 0.19),
	"view_at_m": Vector2(0.0, 0.19),
	"ships_at_m": Vector2(1.28, 0.19),
	"hull_at_m": Vector2(-1.28, 0.0),
	"hull_bar_at_m": Vector2(-1.04, 0.0),
	"shield_at_m": Vector2(-0.4, 0.0),
	"shield_bar_at_m": Vector2(-0.06, 0.0),
	"time_at_m": Vector2(1.28, 0.0),
	"stick_at_m": Vector2(0.0, -0.19),
	"pilot_font_size": 64.0,
	"font_size": 48.0,
	"no_picture_font_size": 64.0,
	"pixel_size": 0.0018,
	"skin_light": 0.08,
	"pilot_text": "Pilot {number}",
	"view_behind_text": "From behind",
	"view_seat_text": "From the seat",
	"view_ahead_text": "From ahead",
	"ships_one_text": "1 ship in the mine",
	"ships_many_text": "{count} ships in the mine",
	"hull_text": "Hull",
	"shield_text": "Shield",
	"time_text": "Meltdown {time}",
	"stick_view_text": "Stick left or right: next view",
	"stick_both_text": "Stick left or right: next view, up or down: next pilot",
	"no_picture_text": "No picture",
}


## The look in `path`, or `FALLBACK` when it is missing or rejected, with the
## reason pushed as a warning naming the field.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("The control room uses its built-in look; %s: file not found" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("The control room uses its built-in look; %s: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The look with every value of the type it has in `FALLBACK`, or a dictionary
## holding only `"error"`, naming the field.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if not FALLBACK.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	var look: Dictionary = {}
	for key: String in FALLBACK:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
		var value: Variant = _value(key, data[key])
		if value == null:
			return {"error": "\"%s\" must be %s" % [key, _wanted(key)]}
		look[key] = value
	var problem: String = _place_problem(look)
	return look if problem == "" else {"error": problem}


## How many degrees of the view `look`'s screen fills from side to side.
static func screen_degrees(look: Dictionary) -> float:
	var at: Vector3 = look["screen_center_m"]
	var half: float = (look["screen_size_m"] as Vector2).x * 0.5
	return rad_to_deg(atan2(at.x + half, -at.z) - atan2(at.x - half, -at.z))


## `raw` as the type `FALLBACK` has for `key`, or null when it is not one.
static func _value(key: String, raw: Variant) -> Variant:
	match typeof(FALLBACK[key]):
		TYPE_STRING:
			if typeof(raw) != TYPE_STRING or (raw as String).strip_edges() == "" \
					or (HOLDERS.has(key) and not (raw as String).contains(HOLDERS[key])):
				return null
			return raw
		TYPE_FLOAT:
			var bounds: Vector2 = RANGES[key]
			return float(raw) if _is_number(raw) and float(raw) >= bounds.x and float(raw) <= bounds.y else null
		TYPE_COLOR:
			var parts: Array = _numbers(raw, 3)
			return null if parts.is_empty() or parts.min() < 0.0 or parts.max() > 1.0 else Color(parts[0], parts[1], parts[2])
		TYPE_VECTOR2:
			var pair: Array = _numbers(raw, 2)
			return null if not _fits(key, pair) else Vector2(pair[0], pair[1])
		_:
			var three: Array = _numbers(raw, 3)
			return null if not _fits(key, three) else Vector3(three[0], three[1], three[2])


static func _wanted(key: String) -> String:
	match typeof(FALLBACK[key]):
		TYPE_STRING:
			return "a text that is not empty" + (" with %s in it" % HOLDERS[key] if HOLDERS.has(key) else "")
		TYPE_FLOAT:
			return "a number within %s..%s" % [RANGES[key].x, RANGES[key].y]
		TYPE_COLOR:
			return "[red, green, blue], each within 0..1"
		_:
			return "%d numbers in metres, up to %s%s" % [2 if FALLBACK[key] is Vector2 else 3, LARGEST_M,
				" and above 0" if key.ends_with("size_m") else ""]


## Whether `parts` are metres `key` may have: none too large, and a size above 0.
static func _fits(key: String, parts: Array) -> bool:
	return not parts.is_empty() and parts.max() <= LARGEST_M and parts.min() >= -LARGEST_M \
		and (parts.min() > 0.0 or not key.ends_with("size_m"))


## What is wrong with where the screen and the panel stand, naming the field; "" for nothing.
static func _place_problem(look: Dictionary) -> String:
	for piece: String in ["screen", "panel"]:
		var at: Vector3 = look["%s_center_m" % piece]
		var half: Vector2 = (look["%s_size_m" % piece] as Vector2) * 0.5
		if piece == "screen":
			half += Vector2.ONE * float(look["bezel_m"])
		if -at.z < SCREEN_NEAR_M or -at.z >= float(look["room_ahead_m"]):
			return "\"%s_center_m\" must be at least %s m ahead and before the wall" % [piece, SCREEN_NEAR_M]
		if absf(at.x) + half.x > float(look["room_half_width_m"]) or at.y + half.y > float(look["roof_y_m"]) \
				or at.y - half.y < float(look["floor_y_m"]):
			return "\"%s_size_m\" does not fit in the room" % piece
	if screen_degrees(look) < SCREEN_DEGREES:
		return "\"screen_size_m\" fills %.1f degrees of the view, under %s" % [screen_degrees(look), SCREEN_DEGREES]
	return ""


static func _is_number(value: Variant) -> bool:
	# A bool must not pass as 0 or 1.
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


## `value` as `count` floats, or empty when it is not an array of that many numbers.
static func _numbers(value: Variant, count: int) -> Array:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != count or not (value as Array).all(_is_number):
		return []
	return (value as Array).map(func(part: Variant) -> float: return float(part))
