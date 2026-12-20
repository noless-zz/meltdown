extends RefCounted

## Skin packs from the game's storage as well as from the build (SKN-4, SKN-3,
## SKN-2, ARC-3, #1725): a pack pushed to `user://meltdown_skins` is listed and applied
## through the same `SkinPack` checks as a built-in one; a broken or
## over-budget one is refused with the reason and `default` stays; a storage
## copy of a built-in id is refused, never used in its place; the list is in a
## fixed order with `default` first; and no player menu reaches any of it.
## Each test points `SkinRoots.storage` at its own `user://` folder, and puts
## it and `default` back before it returns.

const STORAGE: String = "user://skin_roots_tests/skins"
const SLOT: String = "mine_wall_rock.albedo"


func _use_storage() -> void:
	_clear(STORAGE.get_base_dir())
	DirAccess.make_dir_recursive_absolute(STORAGE)
	SkinRoots.storage = STORAGE


func _restore() -> void:
	Skins.apply(Skins.DEFAULT_ID)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	_clear(STORAGE.get_base_dir())


func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


## Writes `manifest` (a String written as is, or a Dictionary) and `images`
## ({file: px}) as storage pack `id`.
func _pack(id: String, manifest: Variant, images: Dictionary = {}) -> void:
	var dir: String = STORAGE.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var text: String = manifest if manifest is String else JSON.stringify(manifest)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(text)
	out.close()
	for file: String in images:
		var image: Image = Image.create(int(images[file]), int(images[file]), false, Image.FORMAT_RGB8)
		image.fill(Color(0.8, 0.3, 0.2))
		image.save_png(dir.path_join(file))


func _slot(file: String) -> Dictionary:
	return {"file": file, "source": "flat colour written by test_skin_roots.gd (#1725)",
		"generator": "Godot Image.save_png, no image model", "licence": "CC0-1.0"}


func _good(id: String) -> void:
	_pack(id, {"id": id, "name": "Pushed %s" % id, "slots": {SLOT: _slot("a.png")}}, {"a.png": 8})


## Four slots on one 2048-pixel texture: about 89 MB counted, over the
## shipped budget of 64 MiB (three would land exactly on it), with only one
## file written.
func _heavy(id: String) -> void:
	var slots: Dictionary = {}
	for target: String in ["mine_wall_rock", "cockpit", "ship_hull", "base_walls"]:
		slots["%s.albedo" % target] = _slot("big.png")
	_pack(id, {"id": id, "name": "Heavy", "slots": slots}, {"big.png": 2048})


func _entry(list: Array[Dictionary], id: String, source: String) -> Dictionary:
	for entry: Dictionary in list:
		if entry["id"] == id and entry["source"] == source:
			return entry
	return {}


func test_a_pack_in_storage_is_applied_by_id_alone() -> String:
	_use_storage()
	_good("pushed")
	var reason: String = Skins.apply("pushed")
	var active: String = Skins.active_id()
	var texture: Texture2D = Skins.texture(SLOT)
	_restore()
	if reason != "":
		return "storage pack refused: %s" % reason
	if active != "pushed":
		return "active pack is %s" % active
	if texture == null:
		return "the storage pack's albedo did not load"
	return "" if Skins.active_id() == Skins.DEFAULT_ID else "default did not come back"


func test_a_broken_manifest_in_storage_is_refused_and_default_stays() -> String:
	_use_storage()
	_pack("broken", "{\"id\": \"broken\", \"name\": ")
	var reason: String = Skins.apply("broken")
	var active: String = Skins.active_id()
	var listed: Dictionary = _entry(Skins.available(), "broken", SkinRoots.SOURCE_STORAGE)
	_restore()
	if not reason.contains("broken refused: skin.json: invalid JSON"):
		return "refusal was \"%s\"" % reason
	if active != Skins.DEFAULT_ID:
		return "active pack is %s after a refusal" % active
	return "" if String(listed.get("reason", "")) == reason else "the list gives \"%s\"" % listed.get("reason", "")


func test_an_over_budget_pack_in_storage_is_refused_and_default_stays() -> String:
	_use_storage()
	_heavy("heavy")
	var reason: String = Skins.apply("heavy")
	var active: String = Skins.active_id()
	_restore()
	if not reason.contains("over the budget of %d" % int(Skins.slot_list()["max_pack_bytes"])):
		return "refusal was \"%s\"" % reason
	return "" if active == Skins.DEFAULT_ID else "active pack is %s after a refusal" % active


## No silent shadowing: a storage `default` is listed as refused and never used.
func test_a_storage_copy_of_a_built_in_id_is_refused() -> String:
	_use_storage()
	_pack(Skins.DEFAULT_ID, {"id": Skins.DEFAULT_ID, "name": "Impostor", "values": {
		Skins.WALL_TARGET: {"metallic": 0.0}}})
	_good("pushed")
	var list: Array[Dictionary] = Skins.available()
	Skins.apply("pushed")
	Skins.apply(Skins.DEFAULT_ID)
	var metallic: float = float(Skins.wall_values()["metallic"])
	var direct: String = Skins.apply(Skins.DEFAULT_ID, STORAGE)
	var forced: Dictionary = SkinPack.load_dir(Skins.ROOT.path_join(Skins.DEFAULT_ID), Skins.slot_list())
	_restore()
	var built: Dictionary = _entry(list, Skins.DEFAULT_ID, SkinRoots.SOURCE_BUILD)
	var copy: Dictionary = _entry(list, Skins.DEFAULT_ID, SkinRoots.SOURCE_STORAGE)
	if built.is_empty() or built["reason"] != "":
		return "the build's default is not listed as usable: %s" % [built]
	if copy.is_empty() or not String(copy["reason"]).contains("copy in %s is not used" % STORAGE):
		return "the storage default is not refused with the reason: %s" % [copy]
	if not is_equal_approx(metallic, float(forced["values"][Skins.WALL_TARGET]["metallic"])):
		return "default's wall metallic is %s, the build's is %s" % [metallic, forced["values"][Skins.WALL_TARGET]["metallic"]]
	return "" if direct == "" else "default from an explicit root was refused: %s" % direct


func test_a_storage_copy_named_after_a_built_in_pack_is_refused_from_storage() -> String:
	_use_storage()
	var reason: String = ""
	var built: Array[String] = SkinRoots.ids_in(Skins.ROOT)
	for id: String in built:
		if id == Skins.DEFAULT_ID:
			continue
		_good(id)
		reason = Skins.apply(id, STORAGE)
		break
	_restore()
	if built.size() < 2:
		return ""  # Only `default` is built in; the test above covers it.
	return "" if reason.contains("is not used") else "refusal was \"%s\"" % reason


func test_the_list_is_in_a_fixed_order_with_names_and_reasons() -> String:
	_use_storage()
	_good("zeta")
	_heavy("beta")
	_good("alpha")
	_pack("gamma", "{}")
	Skins.apply("beta")  # Its pictures are at fault, which only a full check finds (#2783).
	var first: Array[Dictionary] = _without_shipped(Skins.available())
	var second: Array[Dictionary] = _without_shipped(Skins.available())
	_restore()
	var ids: Array[String] = []
	for entry: Dictionary in first:
		ids.append("%s/%s" % [entry["id"], entry["source"]])
	var expected: Array[String] = ["default/build", "alpha/storage", "beta/storage", "gamma/storage", "zeta/storage"]
	if ids != expected:
		return "order is %s, expected %s" % [ids, expected]
	if first != second:
		return "two calls gave different lists"
	if first[1]["name"] != "Pushed alpha" or first[1]["reason"] != "":
		return "alpha listed as %s" % [first[1]]
	if first[0]["name"] != "Default" or first[0]["reason"] != "":
		return "default listed as %s" % [first[0]]
	if not String(first[2]["reason"]).contains("over the budget") or first[2]["name"] != "beta":
		return "beta listed as %s" % [first[2]]
	return "" if String(first[3]["reason"]).contains("\"id\" must be") else "gamma listed as %s" % [first[3]]


## The list without the packs the build ships beside `default` (#2771), so the
## order of `default` and the storage packs is checked whatever the build holds.
func _without_shipped(list: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for entry: Dictionary in list:
		if entry["source"] != SkinRoots.SOURCE_BUILD or entry["id"] == Skins.DEFAULT_ID:
			kept.append(entry)
	return kept


func test_without_a_storage_folder_only_the_build_is_listed() -> String:
	_use_storage()
	_clear(STORAGE)
	var list: Array[Dictionary] = Skins.available()
	var missing: String = Skins.apply("nowhere")
	_restore()
	for entry: Dictionary in list:
		if entry["source"] != SkinRoots.SOURCE_BUILD:
			return "a storage pack is listed without the folder: %s" % [entry]
	if list.is_empty() or list[0]["id"] != Skins.DEFAULT_ID:
		return "default is not first: %s" % [list]
	return "" if missing.contains("not found in") else "a missing pack's refusal was \"%s\"" % missing


## Decision record 0014: developer feature only. Outside the skin files, the
## dev menu's Skin entry (#1726), the tests and the acceptance runner, no
## script reads the pack list or storage.
func test_no_player_menu_reaches_the_storage_packs() -> String:
	var allowed: Array[String] = ["res://view/skins.gd", "res://view/skin_roots.gd", "res://view/skin_loader.gd",
			"res://dev_menu_skin.gd"]
	var folders: Array[String] = ["res://"]
	var scanned: int = 0
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			if sub in ["tests", "acceptance", ".godot", "addons"]:
				continue
			folders.append(folder.path_join(sub))
		for file: String in DirAccess.get_files_at(folder):
			var path: String = folder.path_join(file)
			if not file.ends_with(".gd") or allowed.has(path):
				continue
			scanned += 1
			var text: String = FileAccess.get_file_as_string(path)
			for name: String in ["SkinRoots", "Skins.available", "user://meltdown_skins"]:
				if text.contains(name):
					return "%s uses %s" % [path, name]
	return "" if scanned > 0 else "no script scanned"
