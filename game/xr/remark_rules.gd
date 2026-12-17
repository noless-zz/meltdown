class_name RemarkRules
extends RefCounted

## The control and limits of a remark during a run (#2548, DEV-7), as data
## (`res://xr/remark_rules.json`, ARC-4):
##
## - `chord`: the two buttons held together to record. Both stick clicks: every
##   face button, trigger and grip already flies something, the grips talk in
##   co-op (`VoiceTalkHold`) and the left menu button resets, so the remark
##   borrows a pair that is never pressed together in flight (`RemarkHold`).
## - `chord_window_seconds`: how long one click of the pair waits for the other
##   before it flies as itself.
## - `keyboard_key`: the flat build's stand-in, a key nothing else reads.
## - `min_seconds`: a hold let go sooner is a slip and keeps nothing.
## - `max_seconds`: a remark stops by itself, so a stuck button cannot fill the headset.
## - `picture_wait_frames`: frames the picture may wait for a drawn image.
## - `folder`: where the records, clips and pictures go (`RemarkStore`).
##
## A rejected file names its field and the defaults are used.

const DEFAULT_FILE: String = "res://xr/remark_rules.json"
const FALLBACK: Dictionary = {
	"chord": ["left_stick_click", "right_stick_click"],
	"chord_window_seconds": 0.2,
	"keyboard_key": "N",
	"min_seconds": 0.5,
	"max_seconds": 60.0,
	"picture_wait_frames": 30,
	"folder": "user://meltdown_remarks",
}
const LONGEST_S: float = 600.0
## A wait longer than this would hold a single click back noticeably.
const LONGEST_WINDOW_S: float = 0.5

var chord: Array[String] = ["left_stick_click", "right_stick_click"]
var chord_window_seconds: float = FALLBACK["chord_window_seconds"]
var keyboard_key: Key = KEY_N
var min_seconds: float = FALLBACK["min_seconds"]
var max_seconds: float = FALLBACK["max_seconds"]
var picture_wait_frames: int = FALLBACK["picture_wait_frames"]
var folder: String = FALLBACK["folder"]
## Why the file was not used, or "".
var error: String = ""


func _init(path: String = DEFAULT_FILE) -> void:
	error = _read(path)
	if error != "":
		push_warning("Meltdown: remarks: %s; using the defaults" % error)


func _read(path: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return "%s: not a JSON object" % path
	var data: Dictionary = parsed
	for key: String in data:
		if not FALLBACK.has(key):
			return "%s.%s: not a known key" % [path, key]
	for key: String in FALLBACK:
		if not data.has(key):
			return "%s.%s: missing" % [path, key]
	var pair: Variant = data["chord"]
	if not pair is Array or (pair as Array).size() != 2:
		return "%s.chord: two button names" % path
	for button: Variant in pair:
		if not ThumbstickMapping.BUTTONS.has(str(button)):
			return "%s.chord: '%s' is not a button of ThumbstickMapping.BUTTONS" % [path, button]
	if str(pair[0]) == str(pair[1]):
		return "%s.chord: two different buttons" % path
	var window: float = _number(data["chord_window_seconds"])
	if window < 0.0 or window > LONGEST_WINDOW_S:
		return "%s.chord_window_seconds: a number from 0 to %.1f" % [path, LONGEST_WINDOW_S]
	var key: Key = OS.find_keycode_from_string(str(data["keyboard_key"]))
	if key == KEY_NONE:
		return "%s.keyboard_key: a key name" % path
	var longest: float = _number(data["max_seconds"])
	var shortest: float = _number(data["min_seconds"])
	if longest <= 0.0 or longest > LONGEST_S:
		return "%s.max_seconds: a number above 0, at most %d" % [path, int(LONGEST_S)]
	if shortest < 0.0 or shortest >= longest:
		return "%s.min_seconds: a number from 0 to below max_seconds" % path
	var frames: float = _number(data["picture_wait_frames"])
	if frames < 1.0 or frames != floorf(frames):
		return "%s.picture_wait_frames: a whole number of at least 1" % path
	if not data["folder"] is String or not str(data["folder"]).begins_with(str(FALLBACK["folder"]).get_base_dir()):
		return "%s.folder: a user:// folder" % path
	chord = [str(pair[0]), str(pair[1])]
	chord_window_seconds = window
	keyboard_key = key
	max_seconds = longest
	min_seconds = shortest
	picture_wait_frames = int(frames)
	folder = str(data["folder"])
	return ""


## The value as a number, or -1 for anything else (a bool is not a number here).
static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else -1.0
