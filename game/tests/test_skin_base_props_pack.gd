extends RefCounted

## The `base_props` skin target's pack checks (#1991, part 3h of #1945; SKN-2,
## SKN-3, PRF-6): a pack giving the base props colours (a value would reach
## every unmarked piece sharing a prop's material), a broken or oversized
## base_props image and a pack over the budget are refused with the reason; a
## full pack with the base props fits the budget. The rest is
## `test_skin_base_props.gd`.

const BasePropsTest := preload("res://tests/test_skin_base_props.gd")

var _base_props: BasePropsTest = BasePropsTest.new()


func test_a_pack_giving_the_base_props_colours_is_refused() -> String:
	_base_props._write_pack("painted", Color.GRAY, {"values": {"base_props": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", BasePropsTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"base_props\" must be {}"):
		return "the pack was not refused for its base_props colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_base_props._write_pack("unpainted", Color.GRAY, {"values": {"base_props": {}}})
	var taken: Dictionary = Skins.check("unpainted", BasePropsTest.ROOT)
	return "an empty base_props value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the base props slot or the budget.
func test_a_broken_or_oversized_base_props_texture_is_refused() -> String:
	var dir: String = _base_props._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("base_props.normal.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", BasePropsTest.ROOT).get("error", ""))
	if not reason.contains("slot \"base_props.normal\": file \"base_props.normal.png\" is not a readable PNG"):
		return "a broken base_props image: \"%s\"" % reason
	if Skins.apply("broken", BasePropsTest.ROOT) == "" or Skins.active_id() != Skins.DEFAULT_ID:
		Skins.apply(Skins.DEFAULT_ID)
		return "a broken base_props pack was put in use"
	_base_props._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = BasePropsTest.PX / 2
	reason = String(SkinPack.load_dir(BasePropsTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"base_props.albedo\": \"base_props.albedo.png\" is %dx%d" % [BasePropsTest.PX, BasePropsTest.PX]):
		return "an oversized base_props image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(BasePropsTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(BasePropsTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four base_props images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the base props' four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_base_props_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var base_props: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 57.3 MiB of the 64 MiB budget with the base props (#1991); the base props' four 256 px images are 1.3 MiB.
	return "" if total == 60118340 and base_props == 1398100 \
			else "a full pack needs %d bytes (base_props %d); update the pinned figures and docs/skins.md" % [total, base_props]
