class_name RemarkShareRules
extends RefCounted

## Which apps a remark package is offered to and what is said about it (#2902,
## part 2 of #2888, DEV-7), as data (`res://xr/remark_share.json`, ARC-4):
##
## - `mime_type`: the file's type, as the receiving app is told it.
## - `apps`: the apps asked by package name, in order, before the share sheet.
##   `name` is what the pilot reads. An empty list goes straight to the sheet.
## - `sheet_name`: what the pilot reads for the system share sheet;
##   `sheet_title_text` is the sheet's own title.
## - The texts: `{app}` is the app that took the file, `{reason}` why none did.
##
## A rejected file names its field and the defaults are used.

const DEFAULT_FILE: String = "res://xr/remark_share.json"
const FALLBACK: Dictionary = {
	"mime_type": "application/zip",
	"apps": [{"name": "WhatsApp", "package": "com.whatsapp"}],
	"sheet_name": "the share sheet",
	"sheet_title_text": "Share remarks",
	"opened_text": "Opened {app}",
	"failed_text": "Not shared: {reason}",
	"no_file_text": "Nothing to share: no file",
	"not_android_text": "Sharing works on the headset only",
}
const APP_KEYS: Array[String] = ["name", "package"]

## Every value in use, by the keys of `FALLBACK`.
var values: Dictionary = FALLBACK.duplicate(true)
## Why the file was not used, or "".
var error: String = ""


func _init(path: String = DEFAULT_FILE) -> void:
	error = _read(path)
	if error != "":
		push_warning("Meltdown: remark sharing: %s; using the defaults" % error)


## The text named `key`: any key of `FALLBACK` but `apps`.
func text(key: String) -> String:
	return str(values.get(key, ""))


## The apps to ask, in order, each with `name` and `package`.
func apps() -> Array:
	return values["apps"]


func _read(path: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return "%s: not a JSON object" % path
	var data: Dictionary = parsed
	var wrong: String = _check(data, FALLBACK.keys(), path)
	if wrong != "":
		return wrong
	if not data["apps"] is Array:
		return "%s.apps: a list" % path
	var listed: Array = data["apps"]
	for index: int in listed.size():
		var place: String = "%s.apps[%d]" % [path, index]
		if not listed[index] is Dictionary:
			return "%s: not a JSON object" % place
		wrong = _check(listed[index], APP_KEYS, place)
		if wrong != "":
			return wrong
	values = data
	return ""


## Why `data` does not hold exactly `keys`, each but `apps` a text, or "".
static func _check(data: Dictionary, keys: Array, place: String) -> String:
	for key: Variant in data:
		if not keys.has(key):
			return "%s.%s: not a known key" % [place, key]
	for key: String in keys:
		if not data.has(key):
			return "%s.%s: missing" % [place, key]
		if key != "apps" and (not data[key] is String or data[key] == ""):
			return "%s.%s: a text that is not empty" % [place, key]
	return ""
