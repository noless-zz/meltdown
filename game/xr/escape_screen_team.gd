class_name EscapeScreenTeam
extends RefCounted

## The words of the escape screen's prompt while a co-op team gets ready to go on
## (#3156, MP-1, RUN-3, CMF-8; the rule is `CoopEscapeReady`'s, decision record 0024).
## They are two lines, who and then what:
##
## - this pilot has pressed: who is still missing, and the seconds left;
## - another pilot has: who is ready with the seconds left, and where a press leads;
## - nobody has: the prompt as it is without a team.
##
## `res://xr/escape_screen_team.json` holds the words (ARC-4) and the letters' size,
## which lets two lines stand where the one-line prompt does. It words what it is
## handed and reads no game.

const DEFAULT_FILE: String = "res://xr/escape_screen_team.json"
const PILOTS_TAG: String = "{pilots}"
const SECONDS_TAG: String = "{seconds}"
const NUMBER_TAG: String = "{number}"
const FONT_SIZE: String = "font_size"
## The tags each text must carry, so a typo cannot drop a name or the time.
const TAGS: Dictionary[String, Array] = {
	"waiting_text": [PILOTS_TAG],
	"waiting_team_text": [],
	"all_ready_text": [],
	"seconds_text": [SECONDS_TAG],
	"others_text": [PILOTS_TAG, SECONDS_TAG],
	"pilot_text": [NUMBER_TAG],
	"between_pilots_text": [],
}

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"waiting_text": "Ready. Waiting for {pilots}",
	"waiting_team_text": "Ready. Waiting for the team",
	"all_ready_text": "Everyone is ready",
	"seconds_text": "Going on in {seconds} s",
	"others_text": "Ready: {pilots}. Going on in {seconds} s",
	"pilot_text": "Pilot {number}",
	"between_pilots_text": ", ",
	"font_size": 40.0,
}

var look: Dictionary


func _init(p_look: Dictionary = FALLBACK) -> void:
	look = p_look


## The words in `path`, or the built-in ones with a warning that names the field.
static func load_file(path: String = DEFAULT_FILE) -> EscapeScreenTeam:
	var read: Dictionary = {"error": "file not found"}
	if FileAccess.file_exists(path):
		read = parse(FileAccess.get_file_as_string(path))
	if read.has("error"):
		push_warning("The escape screen's team prompt uses built-in words; %s: %s" % [path, read["error"]])
		return EscapeScreenTeam.new()
	return EscapeScreenTeam.new(read)


## The look in `text`, or a dictionary holding only `"error"`, which names the field.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if not FALLBACK.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in FALLBACK:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
	var read: Dictionary = {}
	for key: String in TAGS:
		if typeof(data[key]) != TYPE_STRING or (data[key] as String) == "":
			return {"error": "\"%s\" must be a text that is not empty" % key}
		for tag: String in TAGS[key]:
			if not (data[key] as String).contains(tag):
				return {"error": "\"%s\" must contain %s" % [key, tag]}
		read[key] = data[key]
	var size: Variant = data[FONT_SIZE]
	var bounds: Array = EscapeScreenLook.RANGES["prompt_font_size"]
	# A bool must not pass as 0 or 1.
	if (typeof(size) != TYPE_FLOAT and typeof(size) != TYPE_INT) or float(size) < bounds[0] or float(size) > bounds[1]:
		return {"error": "\"%s\" must be a number within %s..%s" % [FONT_SIZE, bounds[0], bounds[1]]}
	read[FONT_SIZE] = float(size)
	return read


## The prompt for the pilot of ship `own`. `pilots` are the ships in the game, empty
## while the host has yet to say; of them the ships in `ready` have pressed, and
## `pressed` is whether this pilot has. `press` says where a press leads; it comes
## back alone while nobody has pressed.
func prompt(pilots: Array[int], ready: Array[int], own: int, pressed: bool, seconds: int, press: String) -> String:
	if pressed:
		var missing: Array[int] = pilots.filter(func(ship: int) -> bool: return ship != own and not ready.has(ship))
		var who: String = look["all_ready_text"]
		if pilots.is_empty():
			who = look["waiting_team_text"]
		elif not missing.is_empty():
			who = (look["waiting_text"] as String).replace(PILOTS_TAG, names(missing))
		return "%s\n%s" % [who, _timed(look["seconds_text"], seconds)]
	var others: Array[int] = ready.filter(func(ship: int) -> bool: return ship != own)
	if others.is_empty():
		return press
	return "%s\n%s" % [_timed(look["others_text"], seconds).replace(PILOTS_TAG, names(others)), press]


## The pilots of `ships` by the numbers the screen's rows give them, lowest first.
func names(ships: Array[int]) -> String:
	var sorted: Array[int] = ships.duplicate()
	sorted.sort()
	var words: PackedStringArray = PackedStringArray()
	for ship: int in sorted:
		words.append((look["pilot_text"] as String).replace(NUMBER_TAG, str(ship + 1)))
	return (look["between_pilots_text"] as String).join(words)


static func _timed(text: String, seconds: int) -> String:
	return text.replace(SECONDS_TAG, str(seconds))
