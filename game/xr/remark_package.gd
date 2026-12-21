class_name RemarkPackage
extends RefCounted

## Packs every remark into one zip (#2832, part 3 of #2802, DEV-7) so the owner
## can take everything gathered off the headset in one file, without a cable:
## `remarks.json` exactly as saved, and every clip and picture it lists.
##
## The zip goes to its own folder, never into the remarks folder, so a package
## is never packed into the next one, and only the newest package is kept so
## the headset does not fill with copies. Packing only reads the remarks
## folder: the list is packed byte for byte from disk and `RemarkStore` is not
## asked to load or write anything. Nothing here sends the file anywhere (that
## is part 4) or touches the simulation (ARC-3).

const DEFAULT_FOLDER: String = "user://meltdown_remark_packages"
const PREFIX: String = "meltdown-remarks-"
const EXTENSION: String = ".zip"
## Written first and renamed when whole, so a kill mid-pack keeps the old package.
const PART_SUFFIX: String = ".part"
const BUILD_LENGTH: int = 7
const UNKNOWN_BUILD: String = "unknown"
const NO_REMARKS: String = "There are no remarks to package yet."

## Where packages are written.
var folder: String = DEFAULT_FOLDER
## The package made by the last `make`, or "".
var path: String = ""
## The files in that package, in the order packed: the list first.
var packed: PackedStringArray = PackedStringArray()
## Files the list names that were not in the remarks folder, left out.
var missing: PackedStringArray = PackedStringArray()
## Why no package was made, or "".
var reason: String = ""


func _init(p_folder: String = "") -> void:
	if p_folder != "":
		folder = p_folder


## The package's file name for the UTC date `time` (as from
## `Time.get_datetime_dict_from_system(true)`) and the build's commit.
static func file_name(time: Dictionary, build: String) -> String:
	var stamp: String = "%04d%02d%02d-%02d%02d" % [int(time.get("year", 0)), int(time.get("month", 0)),
			int(time.get("day", 0)), int(time.get("hour", 0)), int(time.get("minute", 0))]
	return PREFIX + stamp + "-" + short_build(build) + EXTENSION


## The first characters of the build's commit, safe in a file name; "unknown" when empty.
static func short_build(build: String) -> String:
	var short: String = ""
	for character: String in build.to_lower().left(BUILD_LENGTH):
		short += character if (character.is_valid_int() or (character >= "a" and character <= "z")) else "-"
	return short if short != "" else UNKNOWN_BUILD


## Packs the remarks kept by `store` into one zip named for `build` and `time`
## (now, UTC, when empty). Returns the package's path, or "" with `reason` set.
func make(store: RemarkStore, build: String, time: Dictionary = {}) -> String:
	path = ""
	packed = PackedStringArray()
	missing = PackedStringArray()
	reason = ""
	var list_path: String = store.list_path()
	if not FileAccess.file_exists(list_path):
		reason = NO_REMARKS
		return ""
	var list_bytes: PackedByteArray = FileAccess.get_file_as_bytes(list_path)
	var parsed: Variant = JSON.parse_string(list_bytes.get_string_from_utf8())
	if not parsed is Dictionary or not (parsed as Dictionary).get("remarks") is Array:
		reason = "%s is not a remark list" % list_path
		return ""
	var remarks: Array = parsed["remarks"]
	if remarks.is_empty():
		reason = NO_REMARKS
		return ""
	var files: PackedStringArray = _listed_files(remarks)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		reason = "cannot make %s" % folder
		return ""
	var target: String = folder.path_join(file_name(
			time if not time.is_empty() else Time.get_datetime_dict_from_system(true), build))
	var part: String = target + PART_SUFFIX
	reason = _write(part, store, list_bytes, files)
	if reason != "":
		DirAccess.remove_absolute(part)
		return ""
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
	if DirAccess.rename_absolute(part, target) != OK:
		DirAccess.remove_absolute(part)
		reason = "cannot rename %s to %s" % [part, target]
		packed = PackedStringArray()
		missing = PackedStringArray()
		return ""
	_remove_older(target.get_file())
	path = target
	return path


## Every clip and picture the list names, once each, in list order. A name that
## would reach outside the remarks folder is never read; it counts as missing.
func _listed_files(remarks: Array) -> PackedStringArray:
	var files: PackedStringArray = PackedStringArray()
	for entry: Variant in remarks:
		if not entry is Dictionary:
			continue
		for key: String in ["clip", "picture"]:
			var value: Variant = (entry as Dictionary).get(key, "")
			if not value is String or String(value) == "" or files.has(value) or missing.has(value):
				continue
			var name: String = value
			if name.contains("/") or name.contains("\\") or name == "." or name == ".." \
					or name == RemarkStore.LIST_FILE:
				missing.append(name)
				continue
			files.append(name)
	return files


func _write(part: String, store: RemarkStore, list_bytes: PackedByteArray,
		files: PackedStringArray) -> String:
	var zip: ZIPPacker = ZIPPacker.new()
	if zip.open(part) != OK:
		return "cannot write %s" % part
	var failure: String = _add(zip, RemarkStore.LIST_FILE, list_bytes)
	for file: String in files:
		if failure != "":
			break
		var source: String = store.folder.path_join(file)
		if not FileAccess.file_exists(source):
			missing.append(file)
			continue
		failure = _add(zip, file, FileAccess.get_file_as_bytes(source))
	if zip.close() != OK and failure == "":
		failure = "cannot finish %s" % part
	return failure


func _add(zip: ZIPPacker, name: String, bytes: PackedByteArray) -> String:
	if zip.start_file(name) != OK or zip.write_file(bytes) != OK or zip.close_file() != OK:
		return "cannot pack %s" % name
	packed.append(name)
	return ""


## Removes every other package and any half-written one, keeping `keep`.
func _remove_older(keep: String) -> void:
	for file: String in DirAccess.get_files_at(folder):
		if file == keep or not file.begins_with(PREFIX):
			continue
		if file.ends_with(EXTENSION) or file.ends_with(EXTENSION + PART_SUFFIX):
			DirAccess.remove_absolute(folder.path_join(file))
