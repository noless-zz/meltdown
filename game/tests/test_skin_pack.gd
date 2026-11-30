extends RefCounted

## The skin pack loader refuses a broken or over-budget pack whole, naming the
## reason (SKN-3, #1561, PRF-6): unknown slot, missing file, wrong size, a size
## that is not a power of two, texture memory over `max_pack_bytes`. Packs are
## written to `user://` per test; the shipped slot list sets the limits unless
## a test needs a smaller budget.

const ROOT: String = "user://skin_pack_tests"
const SLOT: String = "mine_wall_rock.albedo"


func _list(budget: int = -1) -> Dictionary:
	var list: Dictionary = SkinSlots.load_list().duplicate()
	if budget >= 0:
		list["max_pack_bytes"] = budget
	return list


## Writes pack `id` with `slots` and `images` ({file: Image}); returns its folder.
func _pack(id: String, slots: Dictionary, images: Dictionary = {}, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	var manifest: Dictionary = {"id": id, "name": "Test %s" % id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	for file: String in images:
		(images[file] as Image).save_png(dir.path_join(file))
	return dir


func _image(width: int, height: int = -1) -> Image:
	var image: Image = Image.create(width, height if height > 0 else width, false, Image.FORMAT_RGB8)
	image.fill(Color(0.4, 0.5, 0.6))
	return image


func _slot(file: String) -> Dictionary:
	return {"file": file, "source": "test", "generator": "Godot Image", "licence": "CC0-1.0"}


## "" when `result` is refused with a reason containing `words`.
func _refused_for(result: Dictionary, words: String) -> String:
	if not result.has("error"):
		return "pack was accepted, expected a refusal naming \"%s\"" % words
	if not String(result["error"]).contains(words):
		return "refusal \"%s\" does not name \"%s\"" % [result["error"], words]
	return ""


func test_a_good_pack_loads_with_its_images_and_memory() -> String:
	var dir: String = _pack("good", {SLOT: _slot("a.png")}, {"a.png": _image(8)})
	var pack: Dictionary = SkinPack.load_dir(dir, _list())
	if pack.has("error"):
		return "good pack refused: %s" % pack["error"]
	if not (pack["images"] as Dictionary).has(SLOT):
		return "the filled slot has no image"
	if int(pack["bytes"]) != SkinPack.texture_bytes(8):
		return "memory %d, expected %d" % [pack["bytes"], SkinPack.texture_bytes(8)]
	return ""


func test_an_unknown_slot_refuses_the_pack() -> String:
	var dir: String = _pack("unknown", {"mine_wall_rock.sparkle": _slot("a.png")}, {"a.png": _image(8)})
	return _refused_for(SkinPack.load_dir(dir, _list()), "unknown slot \"mine_wall_rock.sparkle\"")


func test_a_missing_file_refuses_the_pack() -> String:
	var dir: String = _pack("missing", {SLOT: _slot("gone.png")})
	return _refused_for(SkinPack.load_dir(dir, _list()), "\"gone.png\" is missing")


func test_a_texture_that_is_not_square_refuses_the_pack() -> String:
	var dir: String = _pack("oblong", {SLOT: _slot("a.png")}, {"a.png": _image(16, 8)})
	return _refused_for(SkinPack.load_dir(dir, _list()), "must be square")


func test_a_texture_over_the_size_limit_refuses_the_pack() -> String:
	var list: Dictionary = _list()
	list["max_texture_px"] = 8
	var dir: String = _pack("large", {SLOT: _slot("a.png")}, {"a.png": _image(16)})
	return _refused_for(SkinPack.load_dir(dir, list), "4 to 8 pixels")


func test_a_size_that_is_not_a_power_of_two_refuses_the_pack() -> String:
	var dir: String = _pack("odd", {SLOT: _slot("a.png")}, {"a.png": _image(12)})
	return _refused_for(SkinPack.load_dir(dir, _list()), "not a power of two")


func test_texture_memory_over_the_budget_refuses_the_pack() -> String:
	var slots: Dictionary = {SLOT: _slot("a.png"), "mine_wall_rock.normal": _slot("b.png")}
	var dir: String = _pack("heavy", slots, {"a.png": _image(8), "b.png": _image(8)})
	var budget: int = SkinPack.texture_bytes(8) * 2 - 1
	var problem: String = _refused_for(SkinPack.load_dir(dir, _list(budget)), "over the budget of %d" % budget)
	if problem != "":
		return problem
	if SkinPack.load_dir(dir, _list(budget + 1)).has("error"):
		return "a pack exactly at the budget was refused"
	return ""


func test_a_texture_without_its_licence_refuses_the_pack() -> String:
	var entry: Dictionary = _slot("a.png")
	entry.erase("licence")
	var dir: String = _pack("unlicensed", {SLOT: entry}, {"a.png": _image(8)})
	return _refused_for(SkinPack.load_dir(dir, _list()), "\"licence\" must be a non-empty string")


func test_an_id_that_is_not_the_folder_refuses_the_pack() -> String:
	var dir: String = _pack("folder", {}, {}, {"id": "other"})
	return _refused_for(SkinPack.load_dir(dir, _list()), "folder's name")


func test_wall_values_out_of_range_refuse_the_pack() -> String:
	var values: Dictionary = {"mine_wall_rock": {"metallic": 3.0}}
	var dir: String = _pack("bright", {}, {}, {"values": values})
	return _refused_for(SkinPack.load_dir(dir, _list()), "metallic")


func test_a_missing_manifest_refuses_the_pack() -> String:
	return _refused_for(SkinPack.load_dir(ROOT.path_join("nowhere"), _list()), "skin.json not found")


func test_an_empty_slot_keeps_the_shader_pattern() -> String:
	var dir: String = _pack("empty", {SLOT: ""})
	var pack: Dictionary = SkinPack.load_dir(dir, _list())
	if pack.has("error"):
		return "pack with an empty slot refused: %s" % pack["error"]
	if not (pack["images"] as Dictionary).is_empty() or int(pack["bytes"]) != 0:
		return "an empty slot loaded a texture"
	return ""
