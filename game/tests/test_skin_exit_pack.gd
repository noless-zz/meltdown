extends RefCounted

## The `exit` skin target's pack checks (#1989, part 3f of #1945; SKN-2,
## SKN-3, PRF-6): a pack giving the exit colours (the sign's or the blades'),
## a broken or oversized exit image and a pack over the budget are refused
## with the reason; a full pack with the exit fits the budget. The rest is
## `test_skin_exit.gd`.

const ExitTest := preload("res://tests/test_skin_exit.gd")

var _exit: ExitTest = ExitTest.new()


func test_a_pack_giving_the_exit_colours_is_refused() -> String:
	_exit._write_pack("painted", Color.GRAY, {"values": {"exit": {"albedo": [0.0, 1.0, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", ExitTest.ROOT)
	if not String(pack.get("error", "")).contains("values for \"exit\" must be {}"):
		return "the pack was not refused for its exit colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_exit._write_pack("unpainted", Color.GRAY, {"values": {"exit": {}}})
	var taken: Dictionary = Skins.check("unpainted", ExitTest.ROOT)
	return "an empty exit value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the exit slot or the budget.
func test_a_broken_or_oversized_exit_texture_is_refused() -> String:
	var dir: String = _exit._write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("exit.roughness.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", ExitTest.ROOT).get("error", ""))
	if not reason.contains("slot \"exit.roughness\": file \"exit.roughness.png\" is not a readable PNG"):
		return "a broken exit image: \"%s\"" % reason
	if Skins.apply("broken", ExitTest.ROOT) == "" or Skins.active_id() != Skins.DEFAULT_ID:
		Skins.apply(Skins.DEFAULT_ID)
		return "a broken exit pack was put in use"
	_exit._write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = ExitTest.PX / 2
	reason = String(SkinPack.load_dir(ExitTest.ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"exit.albedo\": \"exit.albedo.png\" is %dx%d, must be square" % [ExitTest.PX, ExitTest.PX]):
		return "an oversized exit image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(ExitTest.PX) * 3
	var refused: Dictionary = SkinPack.load_dir(ExitTest.ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four exit images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the exit's four
## included, stays within `max_pack_bytes`, with room left.
func test_a_full_pack_with_the_exit_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var exit_bytes: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 57.3 MiB of the 64 MiB budget with the miners (#1990); the exit's four 256 px images are 1.3 MiB.
	return "" if total == 60118340 and exit_bytes == 1398100 \
			else "a full pack needs %d bytes (exit %d); update the pinned figures and docs/skins.md" % [total, exit_bytes]
