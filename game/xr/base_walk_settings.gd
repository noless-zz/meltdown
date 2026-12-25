class_name BaseWalkSettings
extends RefCounted

## The numbers of free movement at the home base (#1774, part 7 of #1757;
## CMF-8, ARC-4), read from `DEFAULT_FILE` so the owner can tune them:
##
##     {"walk_speed_m_per_s": full stick's speed across the floor,
##      "smooth_turn_deg_per_s": a smooth turn's rate when the preset sets no cap,
##      "snap_press", "snap_release": stick deflection a snap turn fires at and
##        re-arms below,
##      "body_radius_m": how close the pilot comes to a wall or prop,
##      "body_band_m": [low, high] above the floor; a piece of the room
##        reaching into this band stops the pilot, one wholly under or over it
##        (a floor marking, a ceiling beam) does not,
##      "console_half_m": half the width of a station's console, which stops
##        the pilot like a prop,
##      "near_station_m": how close to a station's spot makes it the chosen one,
##      "use_reach_m": how far from a station's spot the pilot may stand while
##        he uses it: he steps in and out within it, and taking the station
##        into use from within it needs no hop (#2232),
##      "walk_through": ids of room pieces the pilot passes through (none
##        since the chair went, #3037)}
##
## The turn itself (snap or smooth, its angle and cap) and the vignette are
## the active preset's, not this file's (CMF-8).

const DEFAULT_FILE: String = "res://xr/base_walk.json"
## Each number with the range it must lie in, inclusive.
const RANGES: Dictionary[String, Vector2] = {
	"walk_speed_m_per_s": Vector2(0.2, 3.0),
	"smooth_turn_deg_per_s": Vector2(10.0, 360.0),
	"snap_press": Vector2(0.2, 1.0),
	"snap_release": Vector2(0.05, 0.95),
	"body_radius_m": Vector2(0.05, 0.5),
	"console_half_m": Vector2(0.0, 0.5),
	"near_station_m": Vector2(0.05, 1.5),
	"use_reach_m": Vector2(0.1, 1.5),
}
const KEYS: Array[String] = ["walk_speed_m_per_s", "smooth_turn_deg_per_s", "snap_press", "snap_release",
	"body_radius_m", "body_band_m", "console_half_m", "near_station_m", "use_reach_m", "walk_through"]

var walk_speed: float = 1.4
var smooth_turn_deg_per_s: float = 90.0
var snap_press: float = 0.6
var snap_release: float = 0.45
var body_radius: float = 0.15
## Heights above the floor, metres: x low, y high.
var body_band: Vector2 = Vector2(0.1, 1.9)
var console_half: float = 0.18
var near_station: float = 0.45
var use_reach: float = 0.6
var walk_through: Array[String] = []
## "" when the file was read; otherwise the first fault, naming the field.
var error: String = ""


static func load_file(path: String = DEFAULT_FILE) -> BaseWalkSettings:
	if not FileAccess.file_exists(path):
		return _failed("%s not found" % path)
	return parse(FileAccess.get_file_as_string(path))


static func parse(text: String) -> BaseWalkSettings:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return _failed("the file is not a JSON object")
	for key: Variant in data:
		if not KEYS.has(key):
			return _failed("unknown key \"%s\"" % str(key))
	for key: String in KEYS:
		if not (data as Dictionary).has(key):
			return _failed("missing key \"%s\"" % key)
	for key: String in RANGES:
		var range_: Vector2 = RANGES[key]
		if not HubRoomValues.is_number(data[key], range_.x, range_.y):
			return _failed("\"%s\" must be a number within %s..%s" % [key, range_.x, range_.y])
	if float(data["snap_release"]) >= float(data["snap_press"]):
		return _failed("\"snap_release\" must be below \"snap_press\"")
	if float(data["use_reach_m"]) < float(data["near_station_m"]):
		return _failed("\"use_reach_m\" must not be under \"near_station_m\"")
	var band: Variant = data["body_band_m"]
	if not HubRoomValues.is_vector(band, 2, 0.0, 3.0) or float(band[1]) <= float(band[0]):
		return _failed("\"body_band_m\" must be [low, high] metres above the floor")
	if typeof(data["walk_through"]) != TYPE_ARRAY:
		return _failed("\"walk_through\" must be a list of room piece ids")
	var read: BaseWalkSettings = BaseWalkSettings.new()
	read.walk_speed = float(data["walk_speed_m_per_s"])
	read.smooth_turn_deg_per_s = float(data["smooth_turn_deg_per_s"])
	read.snap_press = float(data["snap_press"])
	read.snap_release = float(data["snap_release"])
	read.body_radius = float(data["body_radius_m"])
	read.body_band = Vector2(float(band[0]), float(band[1]))
	read.console_half = float(data["console_half_m"])
	read.near_station = float(data["near_station_m"])
	read.use_reach = float(data["use_reach_m"])
	for id: Variant in data["walk_through"]:
		read.walk_through.append(str(id))
	return read


static func _failed(problem: String) -> BaseWalkSettings:
	var failed: BaseWalkSettings = BaseWalkSettings.new()
	failed.error = problem
	return failed
