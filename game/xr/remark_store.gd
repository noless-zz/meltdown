class_name RemarkStore
extends RefCounted

## Where remarks are kept on the headset (#2548, DEV-7): one folder
## (`RemarkRules.folder`, under the game's `user://`) holding every clip, every
## picture and `remarks.json`, the list of `RemarkRecord`s. The list is written
## whole through `SafeFileWrite` after every remark, so remarks survive closing
## the game and a kill mid-write leaves the old list. #2549 pulls the folder to
## the PC; nothing here uploads anything (DEV-10).

const LIST_FILE: String = "remarks.json"
const VERSION: int = 1
const CLIP_EXTENSION: String = ".wav"
const PICTURE_EXTENSION: String = ".png"

var folder: String = RemarkRules.FALLBACK["folder"]
## Every remark kept, oldest first.
var records: Array[RemarkRecord] = []
## Why the list could not be read or written last, or "".
var error: String = ""


func _init(p_folder: String = "") -> void:
	if p_folder != "":
		folder = p_folder


func list_path() -> String:
	return folder.path_join(LIST_FILE)


## Where `file` (a clip or picture name) is kept; makes the folder first.
func path_of(file: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	return folder.path_join(file)


## The base name for the next remark, made at the ISO `time`: its number and
## the time's digits, so two remarks in one second still get their own files.
func next_name(time: String) -> String:
	var stamp: String = ""
	for character: String in time:
		if character.is_valid_int() or character == "T" or character == "Z":
			stamp += character
	return "remark_%03d_%s" % [records.size() + 1, stamp]


## Reads the saved list; a missing file is an empty list. Returns "" or what was wrong.
func load_list() -> String:
	records.clear()
	error = ""
	if not FileAccess.file_exists(list_path()):
		return ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(list_path()))
	if not parsed is Dictionary or not (parsed as Dictionary).get("remarks") is Array:
		error = "%s: not a remark list" % list_path()
		return error
	for index: int in (parsed["remarks"] as Array).size():
		var entry: Variant = parsed["remarks"][index]
		var record: RemarkRecord = RemarkRecord.from_dict(entry) if entry is Dictionary else null
		if record == null:
			error = "%s: remark %d is not readable; it is skipped" % [list_path(), index + 1]
			continue
		records.append(record)
	return error


## Adds `record` and writes the whole list. Returns "" or what failed.
func add(record: RemarkRecord) -> String:
	records.append(record)
	var saved: Array = []
	for each: RemarkRecord in records:
		saved.append(each.to_dict())
	DirAccess.make_dir_recursive_absolute(folder)
	error = SafeFileWrite.write(list_path(), JSON.stringify({"version": VERSION, "remarks": saved}, "\t"),
			"remark list")
	return error
