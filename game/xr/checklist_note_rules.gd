class_name ChecklistNoteRules
extends RefCounted

## The limits of the checklist's spoken notes (#1541), as data
## (`res://xr/checklist_note.json`, ARC-4):
##
##     {"max_seconds": 60, "min_seconds": 0.5, "ask_line": "..."}
##
## A note stops by itself at `max_seconds`. One let go before `min_seconds`
## is a tap, not a note, and keeps nothing, so it never replaces a note.
## `ask_line` is the plain reason the panel shows when the microphone is
## first asked for. A rejected file names its field and the defaults are used.

const DEFAULT_FILE: String = "res://xr/checklist_note.json"
const FALLBACK: Dictionary = {
	"max_seconds": 60.0,
	"min_seconds": 0.5,
	"ask_line": "Spoken notes need the microphone: allow it, then hold again. Notes stay on the headset.",
}
## The longest a note may be set to, so a stuck button cannot fill the headset.
const LONGEST_S: float = 600.0

var max_seconds: float = FALLBACK["max_seconds"]
var min_seconds: float = FALLBACK["min_seconds"]
var ask_line: String = FALLBACK["ask_line"]
## Why the file was not used, or "".
var error: String = ""


func _init(path: String = DEFAULT_FILE) -> void:
	error = _read(path)
	if error != "":
		push_warning("Meltdown: checklist notes: %s; using the defaults" % error)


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
	var longest: Variant = data["max_seconds"]
	var shortest: Variant = data["min_seconds"]
	if not (longest is float or longest is int) or float(longest) <= 0.0 or float(longest) > LONGEST_S:
		return "%s.max_seconds: a number above 0, at most %d" % [path, int(LONGEST_S)]
	if not (shortest is float or shortest is int) or float(shortest) < 0.0 or float(shortest) >= float(longest):
		return "%s.min_seconds: a number from 0 to below max_seconds" % path
	if not data["ask_line"] is String or str(data["ask_line"]).strip_edges() == "":
		return "%s.ask_line: words" % path
	max_seconds = float(longest)
	min_seconds = float(shortest)
	ask_line = str(data["ask_line"])
	return ""
