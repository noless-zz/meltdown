class_name ConsoleAlarmWords
extends RefCounted

## What the console's Alarm read-out says (#2540, RUN-6, AUD-3, ARC-4). The
## owner heard the alarm chime (the `ALARM_RAISED` cue, `alarm_raised.wav`)
## and could not tell what it meant, so the read-out names the alarm's step
## and, for `seconds` after each chime, a line saying what it means. The
## `alarm` object of `res://xr/console_cues.json` (`ConsoleCueLook`):
##
##     {"seconds": 5.0, "text_limit": 20, "calm_text": "Calm",
##      "step_text": "Step {step}/{steps}",
##      "lines": [{"from": 0.0, "text": "Alarm rising"}, ...]}
##
## Each chime shows the line of the highest `from` at or below the level the
## alarm just reached, so a step added to `data/alarm/alarm.json` still finds
## a line. Every word line is at most `text_limit` characters, the room the
## read-out's plate gives it.

const KEYS: Array[String] = ["seconds", "text_limit", "calm_text", "step_text", "lines"]
const LIMIT_RANGE: Vector2i = Vector2i(8, 32)

var seconds: float = 5.0
var text_limit: int = 20
var calm_text: String = "Calm"
var step_text: String = "Step {step}/{steps}"
## Each {"from": level, "text": words}, `from` rising, the first at 0.
var lines: Array[Dictionary] = [
	{"from": 0.0, "text": "Alarm rising"},
	{"from": 0.35, "text": "Noise woke the mine"},
	{"from": 0.7, "text": "Mine on full alert"},
]


## The words of `data`, or a message naming the key at fault.
static func parse(data: Variant) -> Variant:
	if typeof(data) != TYPE_DICTIONARY:
		return "\"alarm\" must be an object"
	var source: Dictionary = data
	for key: Variant in source:
		if not KEYS.has(str(key)):
			return "\"alarm\" has unknown key \"%s\"" % str(key)
	for key: String in KEYS:
		if not source.has(key):
			return "\"alarm\" is missing \"%s\"" % key
	var words: ConsoleAlarmWords = ConsoleAlarmWords.new()
	if not _is_number(source["seconds"]) or float(source["seconds"]) < ConsoleCueLook.MIN_SECONDS \
			or float(source["seconds"]) > ConsoleCueLook.MAX_SECONDS:
		return "\"alarm.seconds\" must be a number within %s..%s" % [ConsoleCueLook.MIN_SECONDS, ConsoleCueLook.MAX_SECONDS]
	words.seconds = float(source["seconds"])
	var limit: Variant = source["text_limit"]
	if not _is_number(limit) or float(limit) != floorf(float(limit)) \
			or int(limit) < LIMIT_RANGE.x or int(limit) > LIMIT_RANGE.y:
		return "\"alarm.text_limit\" must be a whole number within %d..%d" % [LIMIT_RANGE.x, LIMIT_RANGE.y]
	words.text_limit = int(limit)
	for key: String in ["calm_text", "step_text"]:
		var problem: String = words._text_problem(source[key], "alarm." + key)
		if problem != "":
			return problem
		words.set(key, source[key])
	if not (words.step_text.contains("{step}") and words.step_text.contains("{steps}")):
		return "\"alarm.step_text\" must hold {step} and {steps}"
	var problem: String = words._parse_lines(source["lines"])
	return problem if problem != "" else words


## The meaning line for a chime at alarm `level`.
func line_for(level: float) -> String:
	var found: String = lines[0]["text"]
	for line: Dictionary in lines:
		if float(line["from"]) <= level:
			found = line["text"]
	return found


## The read-out's value for an alarm of `steps` steps with `step` passed:
## the calm words before the first step.
func step_words(step: int, steps: int) -> String:
	if step <= 0:
		return calm_text
	return step_text.replace("{step}", str(step)).replace("{steps}", str(steps))


## Every line this can draw on the read-out, for the room checks.
func every_line(steps: int) -> Array[String]:
	var found: Array[String] = [calm_text]
	for step: int in range(1, steps + 1):
		found.append(step_words(step, steps))
	for line: Dictionary in lines:
		found.append(line["text"])
	return found


func _parse_lines(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		return "\"alarm.lines\" must be a non-empty list"
	var parsed: Array[Dictionary] = []
	for index: int in (value as Array).size():
		var where: String = "alarm.lines[%d]" % index
		var entry: Variant = value[index]
		if typeof(entry) != TYPE_DICTIONARY or (entry as Dictionary).size() != 2 \
				or not (entry as Dictionary).has("from") or not (entry as Dictionary).has("text"):
			return "\"%s\" must be {\"from\": level, \"text\": words}" % where
		var from: Variant = entry["from"]
		var floor_level: float = 0.0 if parsed.is_empty() else float(parsed[-1]["from"])
		if not _is_number(from) or float(from) < 0.0 or float(from) > 1.0 \
				or (parsed.is_empty() and float(from) != 0.0) or (not parsed.is_empty() and float(from) <= floor_level):
			return "\"%s.from\" must rise from 0 within 0..1" % where
		var problem: String = _text_problem(entry["text"], where + ".text")
		if problem != "":
			return problem
		parsed.append({"from": float(from), "text": entry["text"]})
	lines = parsed
	return ""


func _text_problem(value: Variant, where: String) -> String:
	if typeof(value) != TYPE_STRING or (value as String).strip_edges().is_empty() \
			or (value as String).length() > text_limit:
		return "\"%s\" must be words of at most %d characters" % [where, text_limit]
	return ""


## A bool must not pass as 0 or 1.
static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
