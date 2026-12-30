class_name VoiceSignLook
extends RefCounted

## The words, place, sizes, colours and thresholds of the talk sign (#3271,
## MP-9) as data (`res://data/coop/voice_sign.json`, ARC-4). `VoiceSign` draws
## with them and `VoiceSignState` decides with them:
##
## - `position_m`: the microphone's middle from the eye; the level and the words
##   stand to its right, further from the line of sight, the words in the level's
##   place when there is none.
## - `quiet_db` and `loud_db`: the voice that leaves the level at `level_least`
##   and the one that fills it.
## - `sending_seconds`: how long after its last frame a voice still counts as sent.
## - `silence_peak`, `silence_seconds`: sound that stays under this peak for this
##   long is silence.
## - `voice_peak`, `voice_hold_seconds`: with an open microphone, how loud a voice
##   shows the sign, and how long it stays between words.
##
## A rejected file names its field and the built-in values are used whole.

const DEFAULT_FILE: String = "res://data/coop/voice_sign.json"
const COLORS: Dictionary = {"waiting": [0.75, 0.78, 0.8], "sending": [0.35, 0.95, 0.6],
	"no_sound": [1.0, 0.8, 0.3], "not_sending": [1.0, 0.55, 0.2]}
const WORDS: Dictionary = {"no_sound": "No sound", "no_frames": "Not sending", "no_voice": "No voice in\nthis build",
	"asked": "Asking for\nthe microphone", "refused": "Microphone\nnot allowed",
	"closed": "Allow the microphone\nin the Quest's\napp settings"}
## Every number, with its least and most.
const RANGES: Dictionary = {
	"microphone_height_m": [0.005, 0.05], "level_offset_m": [0.005, 0.05], "words_offset_m": [0.01, 0.1],
	"font_size": [8.0, 128.0], "pixel_size": [0.00005, 0.002], "level_least": [0.01, 1.0],
	"quiet_db": [-90.0, -10.0], "loud_db": [-40.0, 0.0], "level_fall_per_second": [0.1, 60.0],
	"sending_seconds": [0.05, 2.0], "silence_peak": [0.0, 0.1], "silence_seconds": [0.1, 5.0],
	"voice_peak": [0.001, 0.9], "voice_hold_seconds": [0.05, 5.0],
}
const NUMBERS: Dictionary = {
	"microphone_height_m": 0.022, "level_offset_m": 0.016, "words_offset_m": 0.032, "font_size": 32.0,
	"pixel_size": 0.0004, "level_least": 0.12, "quiet_db": -45.0, "loud_db": -8.0, "level_fall_per_second": 4.0,
	"sending_seconds": 0.25, "silence_peak": 0.003, "silence_seconds": 1.0, "voice_peak": 0.04, "voice_hold_seconds": 0.6,
}
const POSITION: Array = [0.17, -0.12, -0.6]
## Inside the ship's 1 m collision sphere, so no wall comes between.
const MAX_DISTANCE_M: float = 0.9
const MOST_LINES: int = 3
const MOST_LETTERS: int = 22

var numbers: Dictionary = NUMBERS
var position: Vector3 = _vector(POSITION)
var colors: Dictionary = COLORS
var words: Dictionary = WORDS
## Why the file was not used, or "".
var error: String = ""


func _init(path: String = DEFAULT_FILE) -> void:
	error = read(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if error != "":
		push_warning("Meltdown: %s: %s; using the built-in talk sign" % [path, error])


func number(key: String) -> float:
	return float(numbers[key])


func color(key: String) -> Color:
	var parts: Vector3 = _vector(colors[key])
	return Color(parts.x, parts.y, parts.z)


## Takes the look in `parsed`; what is wrong with it, taking nothing, or "".
func read(parsed: Variant) -> String:
	if not parsed is Dictionary:
		return "not a JSON object"
	var data: Dictionary = parsed
	var known: Array = NUMBERS.keys() + ["position_m", "colors", "words"]
	if data.size() != known.size() or not data.has_all(known):
		return "its keys must be %s" % [known]
	for key: String in RANGES:
		var value: Variant = data[key]
		if not value is float or value < RANGES[key][0] or value > RANGES[key][1]:
			return "%s: a number from %s to %s" % [key, RANGES[key][0], RANGES[key][1]]
	if data["quiet_db"] >= data["loud_db"]:
		return "quiet_db: below loud_db"
	if not _three_numbers(data["position_m"]):
		return "position_m: three numbers"
	var at: Vector3 = _vector(data["position_m"])
	if at.z >= 0.0 or at.length() > MAX_DISTANCE_M:
		return "position_m: ahead of the eye and at most %.1f m away" % MAX_DISTANCE_M
	if not _has_keys_of(data["colors"], COLORS) or not (data["colors"] as Dictionary).values().all(_three_numbers):
		return "colors: three numbers for each of %s" % [COLORS.keys()]
	if not _has_keys_of(data["words"], WORDS) or not (data["words"] as Dictionary).values().all(_short):
		return "words: at most %d lines of %d letters for each of %s" % [MOST_LINES, MOST_LETTERS, WORDS.keys()]
	numbers = data
	position = at
	colors = data["colors"]
	words = data["words"]
	return ""


static func _has_keys_of(value: Variant, wanted: Dictionary) -> bool:
	return value is Dictionary and (value as Dictionary).size() == wanted.size() \
		and (value as Dictionary).has_all(wanted.keys())


static func _short(text: Variant) -> bool:
	if not text is String:
		return false
	var lines: PackedStringArray = (text as String).split("\n")
	for line: String in lines:
		if line.strip_edges() == "" or line.length() > MOST_LETTERS:
			return false
	return lines.size() <= MOST_LINES


static func _three_numbers(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 3 \
		and (value as Array).all(func(part: Variant) -> bool: return part is float)


static func _vector(parts: Array) -> Vector3:
	return Vector3(parts[0], parts[1], parts[2])
