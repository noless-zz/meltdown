class_name SkinRoots
extends RefCounted

## Where skin packs are found (SKN-4, #1725): the build's `res://data/skins`
## and the game's own storage, `user://meltdown_skins`, where `tools/push_skin.ps1`
## copies a pack over adb so it can be tried on the headset without a new
## build. A pack id found in both is taken from the build and the storage copy
## is refused with the reason, so nothing pushed can silently stand in for
## `default` or another built-in pack. Developer feature only (decision record
## 0014): no player menu reads this; the dev menu's list (#1726) will.

const STORAGE_ROOT: String = "user://meltdown_skins"
const SOURCE_BUILD: String = "build"
const SOURCE_STORAGE: String = "storage"

## The storage folder read; tests point it at a folder of their own.
static var storage: String = STORAGE_ROOT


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


## Every pack in both roots, checked: [{"id", "name", "source", "reason"}],
## `reason` "" for a usable pack. `default_id` first, then by id, the build's
## before storage's for the same id. A refused pack's name is its id.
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
	var pack: Dictionary = SkinPack.load_dir(root.path_join(id), slots_list)
	if pack.has("error"):
		entry["reason"] = String(pack["error"])
	else:
		entry["name"] = String(pack["name"])
	return entry


## Whether `a` lists before `b`: `default_id` first, then by id, then the
## build's before storage's.
static func _before(a: Dictionary, b: Dictionary, default_id: String) -> bool:
	if (a["id"] == default_id) != (b["id"] == default_id):
		return a["id"] == default_id
	if a["id"] != b["id"]:
		return String(a["id"]) < String(b["id"])
	return a["source"] == SOURCE_BUILD and b["source"] != SOURCE_BUILD
