class_name WatchPictureLook
extends RefCounted

## Parses `res://view/watch_picture_look.json`: the picture of a watched
## teammate, how large it is and how often it is drawn (#3196, ARC-4, PRF-2).
##
##     {"size_px": [160..2048, 90..2048], "every_frames": 1..3,
##      "fov_deg": 30..90, "near_m": 0.01..0.2, "far_m": 50..1000,
##      "hide_ship_within_m": 0..5}
##
## `every_frames` is 1 for a new picture every frame, 2 for every second, 3 for
## every third; between two the last one stays. The shipped rate and size are a guess
## until the headset has timed them (the m5 step `coop_watch_frames`, #3199). `fov_deg` is from top to bottom.
## The picture may be no wider or higher than the window the rooms are chosen
## for (`LevelVisibility`), or rooms at its edge would be missing. `near_m` stays
## under the camera's distance from rock. A ship nearer to the camera than
## `hide_ship_within_m` is not drawn: a wall has pushed the camera into its hull.

const DEFAULT_FILE: String = "res://view/watch_picture_look.json"
const SIZE_KEY: String = "size_px"
const EVERY_KEY: String = "every_frames"
const MIN_SIZE: Vector2i = Vector2i(160, 90)
const MAX_SIDE_PX: int = 2048

## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"every_frames": [1.0, 3.0],
	"fov_deg": [30.0, 90.0],
	"near_m": [0.01, 0.2],
	"far_m": [50.0, 1000.0],
	"hide_ship_within_m": [0.0, 5.0],
}

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"size_px": Vector2i(1024, 576),
	"every_frames": 2,
	"fov_deg": 60.0,
	"near_m": 0.05,
	"far_m": 300.0,
	"hide_ship_within_m": 1.5,
}


## The look in `path`, or `FALLBACK` when it is missing or rejected.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("%s missing, using the built-in watching picture" % path)
		return FALLBACK
	var look: Dictionary = parse(file.get_as_text())
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## Returns the look with the size as `Vector2i`, or a dictionary holding only
## `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not FALLBACK.has(key):
			return _rejected("unknown key \"%s\"" % key)
	for key: String in FALLBACK:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var look: Dictionary = {}
	for key: String in RANGES:
		var low: float = RANGES[key][0]
		var high: float = RANGES[key][1]
		if not _is_number(data[key]) or float(data[key]) < low or float(data[key]) > high:
			return _rejected("\"%s\" is %s, must be a number within %s..%s" % [key, data[key], low, high])
		look[key] = float(data[key])
	if look[EVERY_KEY] != floorf(look[EVERY_KEY]):
		return _rejected("\"every_frames\" must be a whole number")
	look[EVERY_KEY] = int(look[EVERY_KEY])
	var size: Variant = data[SIZE_KEY]
	if typeof(size) != TYPE_ARRAY or (size as Array).size() != 2 or not _is_whole(size[0]) or not _is_whole(size[1]):
		return _rejected("\"size_px\" must be [width, height] in whole pixels")
	var pixels: Vector2i = Vector2i(int(size[0]), int(size[1]))
	if pixels.x < MIN_SIZE.x or pixels.y < MIN_SIZE.y or maxi(pixels.x, pixels.y) > MAX_SIDE_PX:
		return _rejected("\"size_px\" is %s, must be within %s..%d" % [pixels, MIN_SIZE, MAX_SIDE_PX])
	look[SIZE_KEY] = pixels
	var half: Vector2 = half_tangents(look)
	if half.x > float(LevelVisibility.DEFAULTS["tan_half_width"]) or half.y > float(LevelVisibility.DEFAULTS["tan_half_height"]):
		return _rejected("\"fov_deg\" is wider at this \"size_px\" than the rooms are chosen for")
	return look


## The tangents of half the picture's width and height.
static func half_tangents(look: Dictionary) -> Vector2:
	var size: Vector2 = Vector2(look[SIZE_KEY] as Vector2i)
	var high: float = tan(deg_to_rad(float(look["fov_deg"])) * 0.5)
	return Vector2(high * size.x / size.y, high)


## A bool must not pass as 0 or 1.
static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


static func _is_whole(value: Variant) -> bool:
	return _is_number(value) and float(value) == floorf(float(value))


static func _rejected(reason: String) -> Dictionary:
	return {"error": reason}
