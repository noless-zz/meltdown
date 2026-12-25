class_name EscapedSign
extends HostWaitSign

## What a co-op pilot reads who is out of the mine while teammates are still in
## it (#3000, COOP-4): that they are out, and how many ships are left, since
## their ship no longer answers the stick. Like the sign of the host's silence it
## is fixed in the cockpit, never touches the camera and reads the same on every
## preset (CMF-3, CMF-8). It hangs a little higher, clear of the meltdown's
## large countdown (`MeltdownCue`), which may be up at the same time. The look
## is `res://xr/escaped_sign.json`, the words `WORDS_FILE` (ARC-4).

const SIGN_NAME: String = "EscapedSign"
const SIGN_LOOK: String = "res://xr/escaped_sign.json"
const WORDS_FILE: String = "res://data/coop/escaped_sign.json"
const COUNT: String = "{count}"
## Used whole when the file is rejected, so the sign still says it.
const DEFAULT_WORDS: Dictionary = {"one": "You are out\n1 ship still in the mine",
	"many": "You are out\n{count} ships still in the mine"}
## The sign is two short lines.
const MOST_LINES: int = 2
const MOST_LETTERS: int = 40

var _words: Dictionary = {}


func _init(look_file: String = SIGN_LOOK, words_file: String = WORDS_FILE) -> void:
	super(look_file)
	name = SIGN_NAME
	_words = parse_words(FileAccess.get_file_as_string(words_file))
	if _words.is_empty():
		push_warning("%s is not a sign's words; using the built-in ones" % words_file)
		_words = DEFAULT_WORDS


## Says at `cockpit`, the eye point in the rig's space, that `ships` are still
## in the mine; 0 hides the sign.
func show_left(ships: int, cockpit: Transform3D) -> void:
	show_words(words_for(ships), cockpit)


func words_for(ships: int) -> String:
	if ships <= 0:
		return ""
	var line: String = _words["one"] if ships == 1 else _words["many"]
	return line.replace(COUNT, str(ships))


## The words in `json_text`, or an empty dictionary when they are not two short
## texts of which "many" gives the count.
static func parse_words(json_text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(json_text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var words: Dictionary = json.data
	if words.size() != DEFAULT_WORDS.size() or not words.has_all(DEFAULT_WORDS.keys()):
		return {}
	for key: String in words:
		if typeof(words[key]) != TYPE_STRING:
			return {}
		var lines: PackedStringArray = (words[key] as String).split("\n")
		if lines.size() > MOST_LINES:
			return {}
		for line: String in lines:
			if line.strip_edges().is_empty() or line.length() > MOST_LETTERS:
				return {}
	return words if (words["many"] as String).contains(COUNT) else {}
