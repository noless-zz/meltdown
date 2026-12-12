extends RefCounted

## Shared by the bot escape sweep test files: the sweep script and the check that a
## summary line is its tag and a JSON object with the given keys. They live in a
## base script rather than in one test file so the sweep tests could be split by
## subject under the 300-line limit (issue #2129) while both files use one copy.

const Sweep := preload("res://tests/bot_escape_sweep.gd")


## "" when `line` is the tag and a JSON object holding every key in `keys`.
static func _parses_with(line: String, keys: Array[String]) -> String:
	if not line.begins_with(Sweep.SUMMARY_TAG + " "):
		return "\"%s\" does not start with the tag" % line
	var parsed: Variant = JSON.parse_string(line.trim_prefix(Sweep.SUMMARY_TAG + " "))
	if not parsed is Dictionary:
		return "the summary's JSON does not parse: %s" % line
	for key: String in keys:
		if not (parsed as Dictionary).has(key):
			return "the summary has no %s: %s" % [key, line]
	return ""
