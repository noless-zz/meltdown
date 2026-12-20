class_name SkinRoots
extends RefCounted

## Where skin packs are found (SKN-4, #1725): the build's `res://data/skins`
## and the game's own storage, `user://meltdown_skins`, where `tools/push_skin.ps1`
## copies a pack over adb so it can be tried on the headset without a new
## build. A pack id found in both is taken from the build and the storage copy
## is refused with the reason, so nothing pushed can silently stand in for
## `default` or another built-in pack. Developer feature only (decision record
## 0014): no player menu reads this; only the dev menu's list (#1726) does.
##
## The list reads each pack's manifest and no picture (#2783). A pack whose
## pictures are at fault is therefore listed as usable until it is first
## chosen; `remember` then keeps the reason, and the list gives it for as long
## as the pack's files stay as they were.

const STORAGE_ROOT: String = "user://meltdown_skins"
const SOURCE_BUILD: String = "build"
const SOURCE_STORAGE: String = "storage"

## The storage folder read; tests point it at a folder of their own.
static var storage: String = STORAGE_ROOT
## Pack folder to {"stamp", "reason"} of its last full check, refused ones only.
static var _refused: Dictionary = {}


## The pack folder names under `root`, sorted; none when `root` is missing.
static func ids_in(root: String) -> Array[String]:
	var ids: Array[String] = []
	if not DirAccess.dir_exists_absolute(root):
		return ids
	for folder: String in DirAccess.get_directories_at(root):
		ids.append(folder)
	ids.sort()
	return ids


## The folder of pack `id`: {"dir", "source"}, from the build when it has the
## id, else from storage; or {"error": reason} when neither has it.
static func find(id: String, build_root: String) -> Dictionary:
	if ids_in(build_root).has(id):
		return {"dir": build_root.path_join(id), "source": SOURCE_BUILD}
	if ids_in(storage).has(id):
		return {"dir": storage.path_join(id), "source": SOURCE_STORAGE}
	return {"error": "skin pack %s refused: not found in %s or %s" % [id, build_root, storage]}


## The reason a storage copy of a built-in pack `id` is refused.
static func shadow_reason(id: String, build_root: String) -> String:
	return "skin pack %s refused: %s has a pack with this id, so the copy in %s is not used" % [
		id, build_root, storage]


## Keeps the outcome of a full check (`SkinPack.load_dir`) of the pack in
## `dir`: `reason`, or "" when it was taken.
static func remember(dir: String, reason: String) -> void:
	if reason == "":
		_refused.erase(dir)
	else:
		_refused[dir] = {"stamp": _stamp(dir), "reason": reason}


## The reason the last full check refused the pack in `dir`, or "" when it was
## taken, never made, or made before the pack's files changed.
static func remembered(dir: String) -> String:
	if not _refused.has(dir):
		return ""
	if _refused[dir]["stamp"] != _stamp(dir):
		_refused.erase(dir)
		return ""
	return String(_refused[dir]["reason"])


## The names, sizes and times of the files in `dir`, without reading them.
static func _stamp(dir: String) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(dir):
		var path: String = dir.path_join(file)
		parts.append("%s %d %d" % [file, FileAccess.get_size(path), FileAccess.get_modified_time(path)])
	return "\n".join(parts)


## Every pack in both roots, its manifest checked and no picture read:
## [{"id", "name", "source", "reason"}], `reason` "" for a pack nothing is
## known against. `default_id` first, then by id, the build's before storage's
## for the same id. A refused pack's name is its id.
static func available(build_root: String, slots_list: Dictionary, default_id: String) -> Array[Dictionary]:
	var built: Array[String] = ids_in(build_root)
	var entries: Array[Dictionary] = []
	for id: String in built:
		entries.append(_entry(id, build_root, SOURCE_BUILD, slots_list, ""))
	for id: String in ids_in(storage):
		var shadow: String = shadow_reason(id, build_root) if built.has(id) else ""
		entries.append(_entry(id, storage, SOURCE_STORAGE, slots_list, shadow))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _before(a, b, default_id))
	return entries


static func _entry(id: String, root: String, source: String, slots_list: Dictionary, refused: String) -> Dictionary:
	var entry: Dictionary = {"id": id, "name": id, "source": source, "reason": refused}
	if refused != "":
		return entry
	var dir: String = root.path_join(id)
	var manifest: Dictionary = SkinPack.read_manifest(dir, slots_list)
	entry["reason"] = String(manifest["error"]) if manifest.has("error") else remembered(dir)
	if entry["reason"] == "":
		entry["name"] = String(manifest["name"])
	return entry


## Whether `a` lists before `b`: `default_id` first, then by id, then the
## build's before storage's.
static func _before(a: Dictionary, b: Dictionary, default_id: String) -> bool:
	if (a["id"] == default_id) != (b["id"] == default_id):
		return a["id"] == default_id
	if a["id"] != b["id"]:
		return String(a["id"]) < String(b["id"])
	return a["source"] == SOURCE_BUILD and b["source"] != SOURCE_BUILD
