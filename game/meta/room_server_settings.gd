class_name RoomServerSettings
extends RefCounted

## Where the room-code server answers (MP-4, #2294, #2297): data, not code
## (ARC-4), so the owner names his server without a new build of the game's
## logic. The shipped file names the owner's VM (`docs/server-hosting.md`). An
## empty `address` means no server, and only players on the same network can
## join. A missing or rejected file means the same.

const DEFAULT_FILE: String = "res://data/coop/room_server.json"
const KEY_ADDRESS: String = "address"
const KEY_PORT: String = "port"
const KEYS: Array[String] = [KEY_ADDRESS, KEY_PORT]
## The room server's own default (`ServerOptions.DEFAULT_ROOMS_PORT`).
const DEFAULT_PORT: int = 24760

var address: String = ""
var port: int = DEFAULT_PORT
## Set when the text was rejected; empty otherwise.
var error: String = ""


## Parses one JSON object with exactly `KEYS`.
static func parse_json(text: String) -> RoomServerSettings:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not KEYS.has(str(key)):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in KEYS:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	if typeof(data[KEY_ADDRESS]) != TYPE_STRING or String(data[KEY_ADDRESS]).contains(":") \
			or String(data[KEY_ADDRESS]).contains(" "):
		return _rejected("key \"%s\" must be a host name or address with no port" % KEY_ADDRESS)
	var number: Variant = data[KEY_PORT]
	if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
		return _rejected("key \"%s\" must be a number" % KEY_PORT)
	if float(number) != floorf(float(number)) or int(number) < 1 or int(number) > 65535:
		return _rejected("key \"%s\" is %s, must be a whole number within 1..65535" % [KEY_PORT, number])
	var settings: RoomServerSettings = RoomServerSettings.new()
	settings.address = String(data[KEY_ADDRESS]).strip_edges()
	settings.port = int(number)
	return settings


## Reads and parses the file at `path`; a missing file is rejected like bad text.
static func load_file(path: String = DEFAULT_FILE) -> RoomServerSettings:
	if not FileAccess.file_exists(path):
		return _rejected("file %s not found" % path)
	return parse_json(FileAccess.get_file_as_string(path))


static func _rejected(reason: String) -> RoomServerSettings:
	var settings: RoomServerSettings = RoomServerSettings.new()
	settings.error = reason
	return settings
