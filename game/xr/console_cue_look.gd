class_name ConsoleCueLook
extends RefCounted

## How the console's read-outs say what just happened (#1597, CRF-1, CRF-2,
## SLV-1, SLV-3, ARC-4): for how long, in which colour, and in which words.
## Read from `res://xr/console_cues.json`, one JSON object holding every key:
##
##     {"cue_seconds": 2.5, "cue_color": [r, g, b], "max_logged": 256,
##      "carried_text": "+{rise} {name}: {count}", "miners_text": "Miner aboard: {count}",
##      "picked_up_text": "Picked up {part}", "slotted_text": "Slotted {part}",
##      "replaced_text": "{part} replaced {old}", "dumped_text": "Dumped {part}",
##      "alarm": {...}}
##
## `alarm` is the Alarm read-out's words and its chime line (`ConsoleAlarmWords`, #2540).
## Each text must hold the tags listed for it in `TAGS`. A rejected file keeps
## the defaults below and names the problem in `error`.

const DEFAULT_FILE: String = "res://xr/console_cues.json"
const MIN_SECONDS: float = 0.5
const MAX_SECONDS: float = 10.0
## Bounds of `max_logged`: enough for any acceptance step's flight, small
## enough that a long session's log stays a few kilobytes (#1994, PRF-6).
const MIN_LOGGED: int = 16
const MAX_LOGGED: int = 65536
## Every text key and the tags it must hold.
const TAGS: Dictionary[String, Array] = {
	"carried_text": ["{rise}", "{name}", "{count}"],
	"miners_text": ["{count}"],
	"picked_up_text": ["{part}"],
	"slotted_text": ["{part}"],
	"replaced_text": ["{part}", "{old}"],
	"dumped_text": ["{part}"],
}

## Seconds a cue stays on its read-out.
var cue_seconds: float = 2.5
## The colour a cued read-out's value is drawn in. It never blinks (CMF-3).
var cue_color: Color = Color(0.35, 1.0, 0.45)
## How many started cues `ConsoleCues.started` keeps; older ones drop off.
var max_logged: int = 256
## The words by text key, as in the file.
var texts: Dictionary[String, String] = {
	"carried_text": "+{rise} {name}: {count}",
	"miners_text": "Miner aboard: {count}",
	"picked_up_text": "Picked up {part}",
	"slotted_text": "Slotted {part}",
	"replaced_text": "{part} replaced {old}",
	"dumped_text": "Dumped {part}",
}
## The Alarm read-out's words (#2540).
var alarm: ConsoleAlarmWords = ConsoleAlarmWords.new()
## Set when the text was rejected; empty otherwise.
var error: String = ""


## Parses the text of a cue look file. On failure the result keeps the
## defaults and has `error` set.
static func parse_json(text: String) -> ConsoleCueLook:
	var look: ConsoleCueLook = ConsoleCueLook.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	var known: Array[String] = ["cue_seconds", "cue_color", "max_logged", "alarm"]
	known.append_array(TAGS.keys())
	for key: Variant in data:
		if not known.has(str(key)):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in known:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var seconds: Variant = data["cue_seconds"]
	# A bool must not pass as 0 or 1.
	if typeof(seconds) != TYPE_FLOAT and typeof(seconds) != TYPE_INT \
			or float(seconds) < MIN_SECONDS or float(seconds) > MAX_SECONDS:
		return _rejected("\"cue_seconds\" must be a number within %s..%s" % [MIN_SECONDS, MAX_SECONDS])
	look.cue_seconds = float(seconds)
	var parts: Variant = data["cue_color"]
	if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 3:
		return _rejected("\"cue_color\" must be [r, g, b]")
	for part: Variant in parts:
		if (typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT) or float(part) < 0.0 or float(part) > 1.0:
			return _rejected("\"cue_color\" parts must be numbers within 0..1")
	look.cue_color = Color(float(parts[0]), float(parts[1]), float(parts[2]))
	var logged: Variant = data["max_logged"]
	# JSON numbers arrive as floats; a whole number within the bounds is taken.
	if (typeof(logged) != TYPE_FLOAT and typeof(logged) != TYPE_INT) or float(logged) != floorf(float(logged)) \
			or float(logged) < MIN_LOGGED or float(logged) > MAX_LOGGED:
		return _rejected("\"max_logged\" must be a whole number within %d..%d" % [MIN_LOGGED, MAX_LOGGED])
	look.max_logged = int(logged)
	for key: String in TAGS:
		var words: Variant = data[key]
		if typeof(words) != TYPE_STRING or (words as String).strip_edges().is_empty():
			return _rejected("\"%s\" must be words" % key)
		for tag: Variant in TAGS[key]:
			if not (words as String).contains(str(tag)):
				return _rejected("\"%s\" must hold %s" % [key, tag])
		look.texts[key] = words
	var alarm_words: Variant = ConsoleAlarmWords.parse(data["alarm"])
	if alarm_words is String:
		return _rejected(alarm_words)
	look.alarm = alarm_words
	return look


## Reads and parses the file at `path`. A missing file is rejected like bad text.
static func load_file(path: String = DEFAULT_FILE) -> ConsoleCueLook:
	if not FileAccess.file_exists(path):
		return _rejected("file %s not found" % path)
	var look: ConsoleCueLook = parse_json(FileAccess.get_file_as_string(path))
	if look.error != "":
		look.error = "%s: %s" % [path, look.error]
	return look


static func _rejected(message: String) -> ConsoleCueLook:
	var look: ConsoleCueLook = ConsoleCueLook.new()
	look.error = message
	return look
