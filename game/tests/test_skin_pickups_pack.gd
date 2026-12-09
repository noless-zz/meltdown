extends RefCounted

## The `pickups` skin target's pack checks (#1987, part 3d of #1945; SKN-2,
## SKN-3, PRF-6): a pack giving the pickups colours, a broken or oversized
## pickups image and a pack over the budget are refused with the reason; a
## full pack with the pickups fits the budget. The rest is
## `test_skin_pickups.gd`.

const PickupsTest := preload("res://tests/test_skin_pickups.gd")

var _pickups: PickupsTest = PickupsTest.new()


func test_a_pack_giving_the_pickups_colours_is_refused() -> String:
	_pickups._write_pack("painted", Color.GRAY, {"values": {"pickups": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", PickupsTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"pickups\" must be {}"):
		return "the pack was not refused for its pickup colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_pickups._write_pack("unpainted", Color.GRAY, {"values": {"pickups": {}}})
	var taken: Dictionary = Skins.check("unpainted", PickupsTest.ROOT)
	return "an empty pickups value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the pickups slot or the budget.
func test_a_broken_or_oversized_pickups_texture_is_refused() -> String:
	var dir: String = _pickups._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("pickups.roughness.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", PickupsTest.ROOT).get("error", ""))
	if not reason.contains("slot \"pickups.roughness\": file \"pickups.roughness.png\" is not a readable PNG"):
		return "a broken pickups image: \"%s\"" % reason
	if Skins.apply("broken", PickupsTest.ROOT) == "" or Skins.active_id() != Skins.DEFAULT_ID:
		Skins.apply(Skins.DEFAULT_ID)
		return "a broken pickups pack was put in use"
	_pickups._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = PickupsTest.PX / 2
	reason = String(SkinPack.load_dir(PickupsTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"pickups.albedo\": \"pickups.albedo.png\" is %dx%d, must be square" % [PickupsTest.PX, PickupsTest.PX]):
		return "an oversized pickups image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(PickupsTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(PickupsTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four pickups images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the pickups' four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_pickups_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var pickups: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 57.3 MiB of the 64 MiB budget with the hazards (#1988) and the exit
	# (#1989); the pickups' four 256 px images are 1.3 MiB.
	return "" if total == 60118340 and pickups == 1398100 \
			else "a full pack needs %d bytes (pickups %d); update the pinned figures and docs/skins.md" % [total, pickups]
