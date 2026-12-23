class_name RemarkSendRules
extends RefCounted

## How the Remarks page sends the package to the owner's phone (#2833, part 4
## of #2802, DEV-7), as data (`res://xr/remark_send.json`, ARC-4):
##
## - `port`: where the headset answers. Not one a co-op game listens on
##   (`test_remark_send` holds this, as `xr/` may not read `net/`), so sending
##   never blocks a game and a game never blocks it.
## - `max_seconds`: the longest the headset takes connections after "Send to phone".
## - `grace_seconds`: how much longer a download already under way at that limit
##   may take to finish (#2870), from 0 to `max_seconds`.
## - `gap_seconds`: a longer time between two frames of sending means the headset
##   was asleep (#2903), from 1 to `LONGEST_GAP_S`.
## - The texts the page shows: `{address}` is the address to open, `{size}` the
##   package's size, `{left}` the time left, `{reason}` why nothing was sent.
##
## A rejected file names its field and the defaults are used.

const DEFAULT_FILE: String = "res://xr/remark_send.json"
const FALLBACK: Dictionary = {
	"port": 8765,
	"max_seconds": 600,
	"grace_seconds": 120,
	"gap_seconds": 2,
	"send_text": "Send to phone",
	"address_text": "On the phone open {address}",
	"size_text": "{size}, stops in {left}",
	"waiting_text": "Phone on the same Wi-Fi",
	"keep_on_text": "Keep the headset on until it says Downloaded",
	"asleep_text": "Headset was asleep: phone got no answer",
	"broken_text": "Download broke off part way",
	"downloaded_text": "Downloaded",
	"stopped_text": "Stopped: time is up",
	"no_network_text": "No Wi-Fi: nothing sent",
	"failed_text": "Not sent: {reason}",
}
## Ports below this need privileges Android does not give an app.
const LOWEST_PORT: int = 1024
const HIGHEST_PORT: int = 65535
## Ten minutes, as the issue asks: long enough to find the phone, short enough to forget.
const LONGEST_S: int = 600
## A phone's browser gives up on an unanswered address after about this long.
const LONGEST_GAP_S: int = 30

var port: int = FALLBACK["port"]
var max_seconds: int = FALLBACK["max_seconds"]
var grace_seconds: int = FALLBACK["grace_seconds"]
var gap_seconds: int = FALLBACK["gap_seconds"]
var texts: Dictionary = FALLBACK.duplicate()
## Why the file was not used, or "".
var error: String = ""


func _init(path: String = DEFAULT_FILE) -> void:
	error = _read(path)
	if error != "":
		push_warning("Meltdown: remark sending: %s; using the defaults" % error)


## The text named `key` (a key of `FALLBACK` ending in `_text`).
func text(key: String) -> String:
	return str(texts.get(key, FALLBACK.get(key, "")))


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
		if key.ends_with("_text") and not data[key] is String:
			return "%s.%s: text" % [path, key]
	var wanted_port: int = _whole(data["port"])
	if wanted_port < LOWEST_PORT or wanted_port > HIGHEST_PORT:
		return "%s.port: a whole number from %d to %d" % [path, LOWEST_PORT, HIGHEST_PORT]
	var longest: int = _whole(data["max_seconds"])
	if longest < 1 or longest > LONGEST_S:
		return "%s.max_seconds: a whole number from 1 to %d" % [path, LONGEST_S]
	# A grace past the limit itself would more than double the promised time.
	var grace: int = _whole(data["grace_seconds"])
	if grace < 0 or grace > longest:
		return "%s.grace_seconds: a whole number from 0 to max_seconds (%d)" % [path, longest]
	var gap: int = _whole(data["gap_seconds"])
	if gap < 1 or gap > LONGEST_GAP_S:
		return "%s.gap_seconds: a whole number from 1 to %d" % [path, LONGEST_GAP_S]
	port = wanted_port
	max_seconds = longest
	grace_seconds = grace
	gap_seconds = gap
	for key: String in FALLBACK:
		if key.ends_with("_text"):
			texts[key] = data[key]
	return ""


## A whole number from JSON, or -1.
static func _whole(value: Variant) -> int:
	if (value is float and float(value) == floorf(float(value))) or value is int:
		return int(value)
	return -1
