class_name HostSilence
extends RefCounted

## How long a co-op joiner in flight bears a host that says nothing (#2930,
## MP-8): from `sign_msec` on a small sign tells the pilot what is missing, and
## at `lost_msec` the host counts as lost (`CoopHostWatch`). In between, the
## host may still be flying on without this player (`QuietPlayers`), who then
## comes back in step, so a short Wi-Fi gap need not cost the level. `lost_msec`
## leaves a five-second gap time to end (`NetCatchUp`) and stays under ENet's own
## timeouts (`ConnectionRules`, #3005).

const FILE: String = "res://data/coop/host_silence.json"
const KEYS: Array[String] = ["sign_msec", "lost_msec", "sign_text"]
## Used when the file is rejected, so a bad file never stops a game.
const DEFAULTS: Dictionary = {"sign_msec": 500, "lost_msec": 8000, "sign_text": "Waiting for the host"}
const LIMIT_MSEC: int = 60000
## The sign is one short line.
const MOST_LETTERS: int = 40

## The silence after which the sign shows.
var sign_msec: int = 0
## The silence after which the host is lost.
var lost_msec: int = 0
var sign_text: String = ""


func _init(file: String = FILE) -> void:
	var values: Dictionary = parse(FileAccess.get_file_as_string(file))
	if values.is_empty():
		push_warning("%s needs exactly %s: whole numbers with 0 < sign_msec < lost_msec <= %d, and 1 to %d letters; using %s" % [
				file, ", ".join(KEYS), LIMIT_MSEC, MOST_LETTERS, DEFAULTS])
		values = DEFAULTS
	sign_msec = values["sign_msec"]
	lost_msec = values["lost_msec"]
	sign_text = values["sign_text"]


## The values in `text`, or an empty dictionary when any is missing, wrong or
## not known.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = json.data
	if data.size() != KEYS.size() or not data.has_all(KEYS):
		return {}
	var shows: int = _msec(data["sign_msec"])
	var loses: int = _msec(data["lost_msec"])
	if shows < 1 or loses <= shows or typeof(data["sign_text"]) != TYPE_STRING:
		return {}
	var words: String = data["sign_text"]
	if words.strip_edges().is_empty() or words.length() > MOST_LETTERS:
		return {}
	return {"sign_msec": shows, "lost_msec": loses, "sign_text": words}


## `value` as whole milliseconds within the limit, or -1. A bool must not pass as 1.
static func _msec(value: Variant) -> int:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return -1
	var msec: float = value
	return int(msec) if msec >= 1.0 and msec <= LIMIT_MSEC and msec == floorf(msec) else -1
