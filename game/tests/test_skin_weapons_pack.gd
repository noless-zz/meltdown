extends RefCounted

## The `weapons` skin target's pack checks (#1986, part 3c of #1945; SKN-2,
## SKN-3, PRF-6): a pack giving the guns colours, a broken or oversized
## weapons image and a pack over the budget are refused with the reason; a
## full pack with the guns fits the budget. The rest is `test_skin_weapons.gd`.

const WeaponsTest := preload("res://tests/test_skin_weapons.gd")

var _weapons: WeaponsTest = WeaponsTest.new()


func test_a_pack_giving_the_guns_colours_is_refused() -> String:
	_weapons._write_pack("painted", Color.GRAY, {"values": {"weapons": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", WeaponsTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"weapons\" must be {}"):
		return "the pack was not refused for its gun colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_weapons._write_pack("unpainted", Color.GRAY, {"values": {"weapons": {}}})
	var taken: Dictionary = Skins.check("unpainted", WeaponsTest.ROOT)
	return "an empty weapons value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the weapons slot or the budget.
func test_a_broken_or_oversized_weapons_texture_is_refused() -> String:
	var dir: String = _weapons._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("weapons.normal.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", WeaponsTest.ROOT).get("error", ""))
	if not reason.contains("slot \"weapons.normal\": file \"weapons.normal.png\" is not a readable PNG"):
		return "a broken weapons image: \"%s\"" % reason
	_weapons._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = WeaponsTest.PX / 2
	reason = String(SkinPack.load_dir(WeaponsTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"weapons.albedo\": \"weapons.albedo.png\" is %dx%d, must be square" % [WeaponsTest.PX, WeaponsTest.PX]):
		return "an oversized weapons image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(WeaponsTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(WeaponsTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four weapons images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the guns' four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_guns_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var guns: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 54.7 MiB of the 64 MiB budget with the other pickups (#1987), the
	# hazards (#1988) and the exit (#1989); the guns' four 256 px images are
	# 1.3 MiB.
	return "" if total == 57322140 and guns == 1398100 \
			else "a full pack needs %d bytes (guns %d); update the pinned figures and docs/skins.md" % [total, guns]
