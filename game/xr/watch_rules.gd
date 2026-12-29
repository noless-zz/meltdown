class_name WatchRules
extends RefCounted

## Parses `res://data/coop/watch.json`: when a co-op pilot who is out comes to the
## control room, how the stick is read there (#3198, MP-1, ARC-4) and how loud the
## mine is (#3200).
##
##     {"after_seconds": 1..30, "fade_seconds": 0..3, "stick_on": 0.3..1, "stick_off": 0..0.9,
##      "mine_quieter_db": 1..40}
##
## `after_seconds` is how long "You are out", or the pod's words, stand before the
## room comes by itself; `fade_seconds` how long the view takes to go dark and as
## long again for the room to come up. The stick chooses once it is pushed past
## `stick_on` and again only after it came back inside `stick_off`, which is less.
## The mine is heard from the watched ship by `mine_quieter_db` less than in the
## pilot's own flight, so voices come first.

const DEFAULT_FILE: String = "res://data/coop/watch.json"
## Inclusive.
const RANGES: Dictionary[String, Vector2] = {
	"after_seconds": Vector2(1.0, 30.0),
	"fade_seconds": Vector2(0.0, 3.0),
	"stick_on": Vector2(0.3, 1.0),
	"stick_off": Vector2(0.0, 0.9),
	"mine_quieter_db": Vector2(1.0, 40.0),
}
## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {"after_seconds": 5.0, "fade_seconds": 0.5, "stick_on": 0.7, "stick_off": 0.3,
	"mine_quieter_db": 8.0}


static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var rules: Dictionary = parse(FileAccess.get_file_as_string(path))
	if rules.has("error"):
		push_warning("%s rejected, using the built-in watching rules: %s" % [path, rules["error"]])
		return FALLBACK
	return rules


## The rules as floats, or a dictionary holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if not RANGES.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	var rules: Dictionary = {}
	for key: String in RANGES:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
		var value: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		if float(value) < RANGES[key].x or float(value) > RANGES[key].y:
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, RANGES[key].x, RANGES[key].y]}
		rules[key] = float(value)
	if rules["stick_off"] >= rules["stick_on"]:
		return {"error": "\"stick_off\" must be below \"stick_on\""}
	return rules
