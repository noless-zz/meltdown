extends RefCounted

## The `hazards` skin target's pack checks (#1988, part 3e of #1945; SKN-2,
## SKN-3, PRF-6): a pack giving the hazards colours (a warning tint or a
## fire's colour), a broken or oversized hazards image and a pack over the
## budget are refused with the reason; a full pack with the hazards fits the
## budget. The rest is `test_skin_hazards.gd`.

const HazardsTest := preload("res://tests/test_skin_hazards.gd")

var _hazards: HazardsTest = HazardsTest.new()


func test_a_pack_giving_the_hazards_colours_is_refused() -> String:
	_hazards._write_pack("painted", Color.GRAY, {"values": {"hazards": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", HazardsTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"hazards\" must be {}"):
		return "the pack was not refused for its hazard colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_hazards._write_pack("unpainted", Color.GRAY, {"values": {"hazards": {}}})
	var taken: Dictionary = Skins.check("unpainted", HazardsTest.ROOT)
	return "an empty hazards value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the hazards slot or the budget.
func test_a_broken_or_oversized_hazards_texture_is_refused() -> String:
	var dir: String = _hazards._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("hazards.roughness.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", HazardsTest.ROOT).get("error", ""))
	if not reason.contains("slot \"hazards.roughness\": file \"hazards.roughness.png\" is not a readable PNG"):
		return "a broken hazards image: \"%s\"" % reason
	if Skins.apply("broken", HazardsTest.ROOT) == "" or Skins.active_id() != Skins.DEFAULT_ID:
		Skins.apply(Skins.DEFAULT_ID)
		return "a broken hazards pack was put in use"
	_hazards._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = HazardsTest.PX / 2
	reason = String(SkinPack.load_dir(HazardsTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"hazards.albedo\": \"hazards.albedo.png\" is %dx%d, must be square" % [HazardsTest.PX, HazardsTest.PX]):
		return "an oversized hazards image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(HazardsTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(HazardsTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four hazards images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the hazards' four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_hazards_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var hazards: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 54.7 MiB of the 64 MiB budget with the exit (#1989); the hazards' four
	# 256 px images are 1.3 MiB.
	return "" if total == 57322140 and hazards == 1398100 \
			else "a full pack needs %d bytes (hazards %d); update the pinned figures and docs/skins.md" % [total, hazards]
