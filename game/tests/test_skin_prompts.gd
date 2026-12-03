extends RefCounted

## The prompt process for skin packs (#1727, SKN-5, SKN-3, NAM-3, decision
## record 0014): one prompt file per target of the slot list, each naming its
## size, its tiling and what keeps it readable; the sizes the PC pack script
## resizes to fit the budget when every slot is filled; and a pack written by
## `tools/make_skin.py` loads with `SkinPack.load_dir` as it is. That pack sits
## in `tests/fixtures/skins/made`; `tools/test_make_skin.sh` checks the script
## still writes it byte for byte, so this test loads exactly the script's output.

const NameCheck := preload("res://tests/name_check.gd")
const PROMPTS: String = "res://data/skin_prompts"
const MADE: String = "res://tests/fixtures/skins/made"


func _targets() -> Dictionary:
	return SkinSlots.load_list()["targets"]


func _prompt(target: String) -> String:
	return FileAccess.get_file_as_string(PROMPTS.path_join("%s.md" % target))


## The text of the fenced block under heading `heading`, or "".
func _block(text: String, heading: String) -> String:
	var start: int = text.find("## %s\n\n```text\n" % heading)
	if start < 0:
		return ""
	start = text.find("\n", text.find("```text", start)) + 1
	var end: int = text.find("```", start)
	return text.substr(start, end - start).strip_edges() if end > start else ""


func test_every_target_has_a_prompt_file_and_no_other() -> String:
	var targets: Dictionary = _targets()
	if targets.is_empty():
		return "the slot list has no targets"
	for target: String in targets:
		if not FileAccess.file_exists(PROMPTS.path_join("%s.md" % target)):
			return "no prompt file for target %s" % target
	for file: String in DirAccess.get_files_at(PROMPTS):
		if file.get_extension() == "md" and not targets.has(file.get_basename()):
			return "prompt file %s names no target in slots.json" % file
	return ""


func test_each_prompt_names_its_size_tiling_and_readability() -> String:
	var targets: Dictionary = _targets()
	for target: String in targets:
		var text: String = _prompt(target)
		var px: int = int(targets[target]["texture_px"])
		for needed: String in ["%d x %d pixels" % [px, px], "seamless in both directions", "## Readability", "`%s`" % target]:
			if not text.contains(needed):
				return "%s.md does not say \"%s\"" % [target, needed]
		if _block(text, "Prompt") == "" or _block(text, "Negative prompt") == "":
			return "%s.md has no prompt or negative prompt block" % target
		for kind: String in targets[target]["textures"]:
			if not text.contains("`%s.%s.png`" % [target, kind]):
				return "%s.md does not name the image %s.%s.png" % [target, target, kind]
	return ""


func test_the_prompts_name_nothing_from_the_original_games() -> String:
	for target: String in _targets():
		for heading: String in ["Prompt", "Negative prompt"]:
			var word: String = NameCheck.banned_word(_block(_prompt(target), heading))
			if word != "":
				return "%s.md %s holds \"%s\" (NAM-3)" % [target, heading, word]
	return ""


func test_pack_script_sizes_are_valid_and_a_full_pack_fits_the_budget() -> String:
	var list: Dictionary = SkinSlots.load_list()
	var total: int = 0
	for target: String in list["targets"]:
		var px: Variant = list["targets"][target].get("texture_px")
		if typeof(px) != TYPE_FLOAT and typeof(px) != TYPE_INT:
			return "%s has no texture_px" % target
		var size: int = int(px)
		if size < int(list["min_texture_px"]) or size > int(list["max_texture_px"]) or (size & (size - 1)) != 0:
			return "%s texture_px %d is not a power of two within the limits" % [target, size]
		total += SkinPack.texture_bytes(size) * (list["targets"][target]["textures"] as Array).size()
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over the budget of %d" % [total, list["max_pack_bytes"]]
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SkinSlots.DEFAULT_FILE))
	var seam: Variant = (raw as Dictionary).get("max_tile_seam_excess")
	if typeof(seam) != TYPE_FLOAT or float(seam) <= 0.0 or float(seam) >= 1.0:
		return "max_tile_seam_excess must be a number between 0 and 1, got %s" % str(seam)
	return ""


func test_a_pack_made_by_the_script_loads_unchanged() -> String:
	var pack: Dictionary = SkinPack.load_dir(MADE, SkinSlots.load_list())
	if pack.has("error"):
		return "made pack refused: %s" % pack["error"]
	var images: Dictionary = pack["images"]
	var expected: Dictionary = {"mine_wall_rock.albedo": 16, "mine_wall_rock.roughness": 16, "cockpit.albedo": 8}
	if images.size() != expected.size():
		return "made pack fills %s, expected %s" % [images.keys(), expected.keys()]
	for slot: String in expected:
		if not images.has(slot) or (images[slot] as Image).get_width() != expected[slot]:
			return "slot %s missing or not %d pixels" % [slot, expected[slot]]
	return ""
