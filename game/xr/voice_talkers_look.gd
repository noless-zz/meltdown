class_name VoiceTalkersLook
extends RefCounted

## The words, place, sizes, colours and times of the list of pilots who talk (#3272,
## MP-9) as data (`res://data/coop/voice_talkers.json`, ARC-4):
##
## - `position_m`: the lowest name's loudspeaker from the eye. More names stand over it,
##   `row_step_m` apart, and each name `name_offset_m` to the right of its loudspeaker.
## - `voice_peak`: how loud a frame must be to be a voice, as in `voice_sign.json`.
## - `hold_seconds`: how long a name stays after the last voice.
## - `heard_text` and `far_text`: the pilot's name while they are heard, and while they
##   are too far away for that. `{number}` counts from the host's 1.
##
## A rejected file names its field and the built-in values are used whole.

const DEFAULT_FILE: String = "res://data/coop/voice_talkers.json"
const NUMBER: String = "{number}"
## Every number, with its least and most.
const RANGES: Dictionary = {
	"icon_height_m": [0.005, 0.05], "row_step_m": [0.01, 0.06], "name_offset_m": [0.005, 0.06],
	"font_size": [8.0, 128.0], "pixel_size": [0.00005, 0.002], "voice_peak": [0.0, 0.9], "hold_seconds": [0.05, 5.0],
}
const COLORS: Array[String] = ["heard_color", "far_color"]
const TEXTS: Array[String] = ["heard_text", "far_text"]
const DEFAULTS: Dictionary = {
	"position_m": [0.17, -0.078, -0.6], "icon_height_m": 0.018, "row_step_m": 0.021, "name_offset_m": 0.014,
	"font_size": 32.0, "pixel_size": 0.0004, "voice_peak": 0.04, "hold_seconds": 0.5,
	"heard_color": [0.55, 0.85, 1.0], "far_color": [0.62, 0.65, 0.7],
	"heard_text": "Pilot {number}", "far_text": "Pilot {number}, too far",
}
const MOST_LETTERS: int = 24

## The file's values, or the built-in ones.
var values: Dictionary = DEFAULTS
var position: Vector3 = _vector(DEFAULTS["position_m"])
## Why the file was not used, or "".
var error: String = ""


func _init(path: String = DEFAULT_FILE) -> void:
	error = read(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if error != "":
		push_warning("Meltdown: %s: %s; using the built-in list of who talks" % [path, error])


func number(key: String) -> float:
	return float(values[key])


func color(heard: bool) -> Color:
	var parts: Vector3 = _vector(values["heard_color" if heard else "far_color"])
	return Color(parts.x, parts.y, parts.z)


## What stands beside the loudspeaker for the pilot of `ship`.
func text(ship: int, heard: bool) -> String:
	return str(values["heard_text" if heard else "far_text"]).replace(NUMBER, str(ship + 1))


## Takes the look in `parsed`; what is wrong with it, taking nothing, or "".
func read(parsed: Variant) -> String:
	if not parsed is Dictionary:
		return "not a JSON object"
	var data: Dictionary = parsed
	if data.size() != DEFAULTS.size() or not data.has_all(DEFAULTS.keys()):
		return "its keys must be %s" % [DEFAULTS.keys()]
	for key: String in RANGES:
		var value: Variant = data[key]
		if not value is float or value < RANGES[key][0] or value > RANGES[key][1]:
			return "%s: a number from %s to %s" % [key, RANGES[key][0], RANGES[key][1]]
	for key: String in ["position_m"] + COLORS:
		if not _three_numbers(data[key]):
			return "%s: three numbers" % key
	var at: Vector3 = _vector(data["position_m"])
	if at.z >= 0.0 or at.length() > VoiceSignLook.MAX_DISTANCE_M:
		return "position_m: ahead of the eye and at most %.1f m away" % VoiceSignLook.MAX_DISTANCE_M
	for key: String in TEXTS:
		if not data[key] is String or not (data[key] as String).contains(NUMBER) \
				or (data[key] as String).length() > MOST_LETTERS:
			return "%s: at most %d letters with %s" % [key, MOST_LETTERS, NUMBER]
	if data["heard_text"] == data["far_text"]:
		return "far_text: not the same as heard_text"
	values = data
	position = at
	return ""


static func _three_numbers(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 3 \
		and (value as Array).all(func(part: Variant) -> bool: return part is float)


static func _vector(parts: Array) -> Vector3:
	return Vector3(parts[0], parts[1], parts[2])
