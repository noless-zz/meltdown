extends RefCounted

## The `mine_props` skin target's pack checks (#2451; SKN-2, SKN-3, PRF-6): a
## pack giving the props colour values, a broken or oversized props image and
## a pack over the budget are refused with the reason, and `default` stays in
## use; a full pack with the props fits the budget. The rest is
## `test_skin_mine_props.gd`.

const MinePropsTest := preload("res://tests/test_skin_mine_props.gd")

var _props: MinePropsTest = MinePropsTest.new()


func test_a_pack_giving_the_props_colours_is_refused() -> String:
	_props._write_pack("painted", Color.GRAY, {"values": {"mine_props": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", MinePropsTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"mine_props\" must be {}"):
		return "the pack was not refused for its prop colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_props._write_pack("unpainted", Color.GRAY, {"values": {"mine_props": {}}})
	var taken: Dictionary = Skins.check("unpainted", MinePropsTest.ROOT)
	return "an empty mine_props value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the props' slot or the budget, and the
## props keep `default`'s look.
func test_a_broken_or_oversized_props_texture_is_refused() -> String:
	var dir: String = _props._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("mine_props.normal.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", MinePropsTest.ROOT).get("error", ""))
	if not reason.contains("slot \"mine_props.normal\": file \"mine_props.normal.png\" is not a readable PNG"):
		return "a broken props image: \"%s\"" % reason
	var made: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(RoomProps.load_file(), LevelView.FALLBACK_LOOK)
	if Skins.apply("broken", MinePropsTest.ROOT) == "" or Skins.active_id() != Skins.DEFAULT_ID:
		Skins.apply(Skins.DEFAULT_ID)
		return "a broken props pack was put in use"
	for name: String in made:
		if made[name].get_shader_parameter("skin_use_albedo") != false:
			return "a refused pack left an image on the props' %s" % name
	_props._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = MinePropsTest.PX / 2
	reason = String(SkinPack.load_dir(MinePropsTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"mine_props.albedo\": \"mine_props.albedo.png\" is %dx%d" % [MinePropsTest.PX, MinePropsTest.PX]):
		return "an oversized props image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(MinePropsTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(MinePropsTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four props images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the props' four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_props_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var props: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 58.7 MiB of the 64 MiB budget with the mine props (#2451); their four 256 px images are 1.3 MiB.
	return "" if total == 61516440 and props == 1398100 \
			else "a full pack needs %d bytes (mine props %d); update the pinned figures and docs/skins.md" % [total, props]
