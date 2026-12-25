class_name HubStoryLook
extends RefCounted

## How a miner's story is asked for and how its sign looks (#2939; CRW-5,
## ARC-4): `res://view/hub_story_sign.json`. A rejected file names its key and
## leaves the built-in values, so the stories still show.

const DEFAULT_FILE: String = "res://view/hub_story_sign.json"
## Number keys and their allowed range, inclusive.
const RANGES: Dictionary[String, Array] = {
	"point_reach_m": [1.0, 30.0],
	"point_after_s": [0.0, 2.0],
	"near_m": [0.3, 5.0],
	"near_cone_deg": [5.0, 180.0],
	"near_after_s": [0.0, 5.0],
	"height_m": [-0.8, 1.0],
	"gap_m": [0.0, 1.0],
	"text_deg": [0.9, 3.0],
	"cap_height_ratio": [0.4, 1.0],
	"font_size": [16.0, 128.0],
	"wrap_em": [8.0, 40.0],
	"margin_em": [0.0, 3.0],
}
const COLOR_KEYS: Array[String] = ["text_color", "plate_color"]

## How far off a miner can be pointed at, and how long the aim rests on him first.
var point_reach_m: float = 8.0
var point_after_s: float = 0.2
## How close the pilot stands to a miner, within `near_cone_deg` of where he
## looks, and for how long, so that walking past a crowd shows nothing.
var near_m: float = 1.1
var near_cone_deg: float = 50.0
var near_after_s: float = 0.4
## The sign's middle above the seated eye's height, and the gap between miner and sign.
var height_m: float = 0.1
var gap_m: float = 0.35
## The angle a capital letter covers, at any distance.
var text_deg: float = 0.95
var cap_height_ratio: float = 0.7
## The stations' row size, so the sign draws from the letters the font already holds.
var font_size: float = 32.0
## The widest line and the plate's margin, in font sizes.
var wrap_em: float = 14.0
var margin_em: float = 0.6
var text_color: Color = Color(0.93, 0.97, 1.0)
var plate_color: Color = Color(0.02, 0.035, 0.05)
## Set when the file was rejected; empty otherwise.
var error: String = ""


static func load_file(path: String = DEFAULT_FILE) -> HubStoryLook:
	var look: HubStoryLook = parse_json(FileAccess.get_file_as_string(path))
	if look.error != "":
		push_warning("%s: %s; the built-in look is used" % [path, look.error])
	return look


## Parses one JSON object holding every key once and nothing else.
static func parse_json(text: String) -> HubStoryLook:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not RANGES.has(str(key)) and not COLOR_KEYS.has(str(key)):
			return _rejected("unknown key \"%s\"" % str(key))
	var look: HubStoryLook = HubStoryLook.new()
	for key: String in RANGES:
		if not HubRoomValues.is_number(data.get(key), RANGES[key][0], RANGES[key][1]):
			return _rejected("key \"%s\" must be a number within %s..%s" % [key, RANGES[key][0], RANGES[key][1]])
		look.set(key, float(data[key]))
	for key: String in COLOR_KEYS:
		if not HubRoomValues.is_vector(data.get(key), 3, 0.0, 1.0):
			return _rejected("key \"%s\" must be [r, g, b], each 0..1" % key)
		var parts: Vector3 = HubRoomValues.vector3(data[key])
		look.set(key, Color(parts.x, parts.y, parts.z))
	return look


static func _rejected(message: String) -> HubStoryLook:
	var look: HubStoryLook = HubStoryLook.new()
	look.error = message
	return look
