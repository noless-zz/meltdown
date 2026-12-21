class_name RemarkStore
extends RefCounted

## Where remarks are kept on the headset (#2548, DEV-7): one folder
## (`RemarkRules.folder`, under the game's `user://`) holding every clip, every
## picture and `remarks.json`, the list of `RemarkRecord`s. The list is written
## whole through `SafeFileWrite` after every remark, so remarks survive closing
## the game and a kill mid-write leaves the old list. #2549 pulls the folder to
## the PC; nothing here uploads anything (DEV-10).
##
## The dev menu's Remarks page (#2831) deletes one remark or all of them. After
## either, the list and the folder agree: every file the list names is in the
## folder, and no clip or picture is left that the list does not name. A file
## that cannot be removed stays listed, on the remark it belongs to, and that
## remark names only what is still there; a delete never leaves the list naming
## a file that is gone.

const LIST_FILE: String = "remarks.json"
const VERSION: int = 1
const CLIP_EXTENSION: String = ".wav"
const PICTURE_EXTENSION: String = ".png"
## The note a clip or picture gets once deleted while its remark stays listed.
const DELETED_NOTE: String = "deleted"
## The note a clip or picture gets when its file was already gone.
const MISSING_NOTE: String = "file missing"

var folder: String = RemarkRules.FALLBACK["folder"]
## Every remark kept, oldest first.
var records: Array[RemarkRecord] = []
## Why the list could not be read or written last, or "".
var error: String = ""
## Removes one file by path and returns the error; tests give one that fails.
var remover: Callable = Callable()

## The name `next_name` gave last: the remark being made, whose clip and picture
## are not listed yet and must survive a delete made meanwhile.
var _making: String = ""


func _init(p_folder: String = "") -> void:
	if p_folder != "":
		folder = p_folder
	remover = func(path: String) -> Error: return DirAccess.remove_absolute(path)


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
	_making = "remark_%03d_%s" % [records.size() + 1, stamp]
	return _making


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
	_making = ""
	error = _write()
	return error


## Deletes remark `index` (in `records`, oldest first): its clip, its picture and
## its line in the list. Returns "" or what failed; see `settle`.
func delete_one(index: int) -> String:
	if index < 0 or index >= records.size():
		error = "there is no remark %d" % (index + 1)
		return error
	var stuck: PackedStringArray = _remove_files(records[index])
	if stuck.is_empty():
		records.remove_at(index)
	return settle(stuck)


## Deletes every remark and every clip and picture in the folder. Returns "" or
## what failed; a remark whose file could not be removed stays listed.
func delete_all() -> String:
	var stuck: PackedStringArray = PackedStringArray()
	var kept: Array[RemarkRecord] = []
	for record: RemarkRecord in records:
		var left: PackedStringArray = _remove_files(record)
		if not left.is_empty():
			stuck.append_array(left)
			kept.append(record)
	records = kept
	return settle(stuck)


## Makes the list and the folder agree and writes the list: a named file that is
## gone is no longer named, and a clip or picture no remark names is removed.
## `stuck` names files a delete could not remove. Returns "" or what failed.
func settle(stuck: PackedStringArray = PackedStringArray()) -> String:
	for record: RemarkRecord in records:
		if record.clip != "" and not _is_here(record.clip):
			record.clip = ""
			record.clip_note = MISSING_NOTE
		if record.picture != "" and not _is_here(record.picture):
			record.picture = ""
			record.picture_note = MISSING_NOTE
	var named: PackedStringArray = PackedStringArray()
	for record: RemarkRecord in records:
		named.append_array([record.clip, record.picture])
	for file: String in DirAccess.get_files_at(folder):
		var kept: bool = named.has(file) or file == LIST_FILE \
				or file == SafeFileWrite.temp_path(LIST_FILE) \
				or (_making != "" and file.begins_with(_making))
		if not kept and (file.ends_with(CLIP_EXTENSION) or file.ends_with(PICTURE_EXTENSION)) \
				and not _remove(file):
			stuck.append(file)
	var problems: PackedStringArray = PackedStringArray()
	if not stuck.is_empty():
		problems.append("could not remove %s" % ", ".join(stuck))
	var written: String = _write()
	if written != "":
		problems.append(written)
	error = "; ".join(problems)
	return error


## The folder's clips and pictures, sorted, for tests and the acceptance step.
func files_in_folder() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(CLIP_EXTENSION) or file.ends_with(PICTURE_EXTENSION):
			found.append(file)
	found.sort()
	return found


## Removes `record`'s clip and picture; each one removed is no longer named and
## its note says so. Returns the files that could not be removed.
func _remove_files(record: RemarkRecord) -> PackedStringArray:
	var stuck: PackedStringArray = PackedStringArray()
	if record.clip != "":
		if _remove(record.clip):
			record.clip = ""
			record.clip_note = DELETED_NOTE
		else:
			stuck.append(record.clip)
	if record.picture != "":
		if _remove(record.picture):
			record.picture = ""
			record.picture_note = DELETED_NOTE
		else:
			stuck.append(record.picture)
	return stuck


## Whether `file` is gone from the folder now. A name reaching outside the folder
## is never touched (a damaged list must not delete elsewhere); it is not here.
func _remove(file: String) -> bool:
	if not _is_inside(file):
		return true
	var path: String = folder.path_join(file)
	if not FileAccess.file_exists(path):
		return true
	remover.call(path)
	return not FileAccess.file_exists(path)


func _is_here(file: String) -> bool:
	return _is_inside(file) and FileAccess.file_exists(folder.path_join(file))


## Whether `file` names a file directly in the folder, as `RemarkPackage` reads them.
static func _is_inside(file: String) -> bool:
	return file != "" and not file.contains("/") and not file.contains("\\") and file != "." \
			and file != ".." and file != LIST_FILE


func _write() -> String:
	var saved: Array = []
	for each: RemarkRecord in records:
		saved.append(each.to_dict())
	DirAccess.make_dir_recursive_absolute(folder)
	return SafeFileWrite.write(list_path(), JSON.stringify({"version": VERSION, "remarks": saved}, "\t"),
			"remark list")
