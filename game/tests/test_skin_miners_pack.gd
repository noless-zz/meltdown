extends RefCounted

## The `miners` skin target's pack checks (#1990, part 3g of #1945; SKN-2,
## SKN-3, PRF-6): a pack giving the miners colours (a role's or the pods'), a
## broken or oversized miners image and a pack over the budget are refused
## with the reason; a full pack with the miners fits the budget. The rest is
## `test_skin_miners.gd`.

const MinersTest := preload("res://tests/test_skin_miners.gd")

var _miners: MinersTest = MinersTest.new()


func test_a_pack_giving_the_miners_colours_is_refused() -> String:
	_miners._write_pack("painted", Color.GRAY, {"values": {"miners": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", MinersTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"miners\" must be {}"):
		return "the pack was not refused for its miners colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_miners._write_pack("unpainted", Color.GRAY, {"values": {"miners": {}}})
	var taken: Dictionary = Skins.check("unpainted", MinersTest.ROOT)
	return "an empty miners value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the miners slot or the budget.
func test_a_broken_or_oversized_miners_texture_is_refused() -> String:
	var dir: String = _miners._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("miners.normal.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", MinersTest.ROOT).get("error", ""))
	if not reason.contains("slot \"miners.normal\": file \"miners.normal.png\" is not a readable PNG"):
		return "a broken miners image: \"%s\"" % reason
	if Skins.apply("broken", MinersTest.ROOT) == "" or Skins.active_id() != Skins.DEFAULT_ID:
		Skins.apply(Skins.DEFAULT_ID)
		return "a broken miners pack was put in use"
	_miners._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = MinersTest.PX / 2
	reason = String(SkinPack.load_dir(MinersTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"miners.albedo\": \"miners.albedo.png\" is %dx%d" % [MinersTest.PX, MinersTest.PX]):
		return "an oversized miners image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(MinersTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(MinersTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four miners images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the miners' four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_miners_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var miners: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 57.3 MiB of the 64 MiB budget with the base props (#1991); the miners' four 256 px images are 1.3 MiB.
	return "" if total == 60118340 and miners == 1398100 \
			else "a full pack needs %d bytes (miners %d); update the pinned figures and docs/skins.md" % [total, miners]
