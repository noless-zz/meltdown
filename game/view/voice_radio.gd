class_name VoiceRadio
extends RefCounted

## Parses `res://data/coop/voice_radio.json`: how loud a voice on the radio is (#3240,
## MP-9, ARC-4), which is how a co-op pilot who is out of the mine is heard.
##
##     {"loudness_db": -20..3}
##
## 0 is as loud as a teammate `VoiceSpeakers.UNIT_SIZE` metres away in the mine. Godot
## plays no positional sound more than 3 dB louder than it is, so more would change nothing.

const DEFAULT_FILE: String = "res://data/coop/voice_radio.json"
const KEY: String = "loudness_db"
const LEAST_DB: float = -20.0
const MOST_DB: float = 3.0
## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK_DB: float = 0.0


static func load_file(path: String = DEFAULT_FILE) -> float:
	var read: Dictionary = parse(FileAccess.get_file_as_string(path))
	if read.has("error"):
		push_warning("%s rejected, using the built-in radio loudness: %s" % [path, read["error"]])
		return FALLBACK_DB
	return read[KEY]


## `KEY` with the loudness as a float, or a dictionary holding only `"error"`, which says why.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if key != KEY:
			return {"error": "unknown key \"%s\"" % str(key)}
	if not data.has(KEY):
		return {"error": "missing key \"%s\"" % KEY}
	var value: Variant = data[KEY]
	# A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return {"error": "\"%s\" must be a number" % KEY}
	if float(value) < LEAST_DB or float(value) > MOST_DB:
		return {"error": "\"%s\" is %s, must be within %s..%s" % [KEY, value, LEAST_DB, MOST_DB]}
	return {KEY: float(value)}
