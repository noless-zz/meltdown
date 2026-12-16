extends RefCounted

## Skin packs cannot take the hazard warning colour away (#2452; SKN-2, SKN-3,
## RUN-4): a pack painting a pickup, a component heap, a robot or a hazard in
## the hazards' reserved outline colour, or giving the hazards outline values,
## is refused with a reason naming the slot or key, and `default` stays. The
## skin preview's panel shows the same check as a row.

const ROOT: String = "user://skin_warning_tests"


func _rule() -> Dictionary:
	return SkinWarningColour.load_rule()


func _pink() -> Color:
	return HazardLook.load_or_fallback()[HazardLook.COLOR_KEY]


func _image(color: Color, px: int = 64) -> Image:
	var image: Image = Image.create(px, px, false, Image.FORMAT_RGB8)
	image.fill(color)
	return image


func _slot(file: String) -> Dictionary:
	return {"file": file, "source": "test", "generator": "Godot Image", "licence": "CC0-1.0"}


## Writes pack `id` filling `slots` ({slot: Image}) and `values`; its folder.
func _pack(id: String, slots: Dictionary, values: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	var entries: Dictionary = {}
	for slot: String in slots:
		var file: String = "%s.png" % slot
		(slots[slot] as Image).save_png(dir.path_join(file))
		entries[slot] = _slot(file)
	var manifest: Dictionary = {"id": id, "name": "Test %s" % id, "slots": entries}
	if not values.is_empty():
		manifest["values"] = values
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


func _refused(id: String, slots: Dictionary, values: Dictionary, check: String, words: Array[String]) -> String:
	var result: Dictionary = SkinPack.load_dir(_pack(id, slots, values), Skins.slot_list())
	if not result.has("error"):
		return "pack %s was taken" % id
	if result.get("check") != check:
		return "pack %s refused by %s, expected %s: %s" % [id, result.get("check"), check, result["error"]]
	for word: String in words:
		if not String(result["error"]).contains(word):
			return "pack %s's reason \"%s\" does not name %s" % [id, result["error"], word]
	return ""


func test_the_rule_file_matches_its_fallback_and_takes_the_hazard_look_band() -> String:
	var parsed: Dictionary = SkinWarningColour.parse(FileAccess.get_file_as_string(SkinWarningColour.DEFAULT_FILE))
	for key: String in SkinWarningColour.FALLBACK:
		if str(parsed.get(key)) != str(SkinWarningColour.FALLBACK[key]):
			return "%s is %s in the file, %s in the fallback" % [key, parsed.get(key), SkinWarningColour.FALLBACK[key]]
	var rule: Dictionary = _rule()
	var look: Dictionary = HazardLook.load_or_fallback()
	if rule[HazardLook.COLOR_KEY] != look[HazardLook.COLOR_KEY] or rule["min_hue_degrees"] != look["min_hue_degrees"]:
		return "the rule %s does not carry the hazard look's colour and band" % [rule]
	for bad: String in ["{\"targets\": []}", "{\"max_share\": 2}", "{\"colour\": 1}", "[]"]:
		if not SkinWarningColour.parse(bad).has("error"):
			return "%s was taken" % bad
	return ""


func test_the_band_holds_the_outline_colour_and_not_grey_dark_or_far_hues() -> String:
	var rule: Dictionary = _rule()
	var cases: Dictionary = {
		_pink(): true,
		Color(0.9, 0.3, 0.75): true,
		Color(0.5, 0.5, 0.5): false,
		Color(0.1, 0.01, 0.07): false,
		Color(0.2, 0.6, 0.9): false,
		Color(0.9, 0.6, 0.1): false,
	}
	for color: Color in cases:
		if SkinWarningColour.in_band(color, rule) != cases[color]:
			return "%s in band: %s, expected %s" % [color, not cases[color], cases[color]]
	return ""


func test_a_pickup_tinted_into_the_warning_hue_is_refused_naming_the_slot() -> String:
	var problem: String = _refused("pink_pickups", {"pickups.albedo": _image(_pink())}, {},
			SkinPack.CHECK_WARNING, ["pickups.albedo", "read as a hazard"])
	if problem != "":
		return problem
	return _refused("pink_robots", {"robots.emission": _image(Color(0.85, 0.2, 0.65))}, {},
			SkinPack.CHECK_WARNING, ["robots.emission"])


func test_hazard_images_or_values_that_hide_the_outline_are_refused() -> String:
	var problem: String = _refused("pink_rock", {"hazards.albedo": _image(_pink())}, {},
			SkinPack.CHECK_WARNING, ["hazards.albedo", "hide the hazards' outline"])
	if problem != "":
		return problem
	for key: String in ["outline_energy", "outline_color"]:
		var value: Variant = 0.0 if key == "outline_energy" else [0.3, 0.3, 0.3]
		problem = _refused("no_outline", {}, {"hazards": {key: value}}, SkinPack.CHECK_SURFACES, ["hazards", key, "outline"])
		if problem != "":
			return problem
	return ""


func test_a_refused_pack_leaves_default_in_use() -> String:
	_pack("pink_apply", {"pickups.albedo": _image(_pink())})
	var reason: String = Skins.apply("pink_apply", ROOT)
	var problem: String = "" if reason.contains("pickups.albedo") and Skins.active_id() == Skins.DEFAULT_ID \
			else "apply said \"%s\" and %s is in use" % [reason, Skins.active_id()]
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func test_a_fleck_of_the_colour_normal_maps_and_other_targets_pass() -> String:
	var fleck: Image = _image(Color(0.4, 0.42, 0.45))
	fleck.fill_rect(Rect2i(0, 0, 8, 8), _pink())
	var slots: Dictionary = {
		"pickups.albedo": fleck,
		"robots.albedo": _image(Color(0.8, 0.1, 0.08)),
		"hazards.normal": _image(_pink()),
		"cockpit.albedo": _image(_pink()),
	}
	var result: Dictionary = SkinPack.load_dir(_pack("allowed", slots), Skins.slot_list())
	if result.has("error"):
		return "refused: %s" % result["error"]
	var share: float = SkinWarningColour.share(fleck, _rule())
	return "" if share > 0.0 and share <= float(_rule()["max_share"]) else "the fleck's share is %f" % share


func test_default_passes_and_a_test_image_pack_passes() -> String:
	var default_pack: Dictionary = Skins.check(Skins.DEFAULT_ID)
	if default_pack.has("error"):
		return "default refused: %s" % default_pack["error"]
	var picture: Image = _image(SkinTestImage.GROUND)
	picture.fill_rect(Rect2i(8, 8, 16, 40), SkinTestImage.ARROW)
	picture.fill_rect(Rect2i(36, 8, 16, 40), SkinTestImage.LETTER)
	var slots: Dictionary = {}
	for target: String in ["pickups", "robots", "hazards"]:
		slots["%s.albedo" % target] = picture
	var result: Dictionary = SkinPack.load_dir(_pack("test_picture", slots), Skins.slot_list())
	return "" if not result.has("error") else "the test picture's colours were refused: %s" % result["error"]


func test_the_panel_shows_the_warning_row() -> String:
	_pack("pink_panel", {"pickups.emission": _image(_pink())})
	var rows: Array[Dictionary] = SkinPreviewPanel.rows("pink_panel", ROOT)
	var found: Dictionary = {}
	for row: Dictionary in rows:
		found[row["check"]] = row
	var warning: Dictionary = found.get(SkinPreviewPanel.WARNING, {})
	if warning.is_empty() or warning["pass"] or not String(warning["value"]).contains("pickups.emission"):
		return "warning row %s" % [warning]
	if not found[SkinPreviewPanel.MEMORY]["pass"] or not found[SkinPreviewPanel.SURFACES]["pass"]:
		return "memory or surfaces row failed for a pack only the warning check refuses: %s" % [rows]
	var text: String = SkinPreviewPanel.text("pink_panel", rows)
	if not text.contains("FAIL  Hazard warning colour kept for hazards"):
		return "panel text: %s" % text
	var plain: Array[Dictionary] = SkinPreviewPanel.rows(Skins.DEFAULT_ID)
	for row: Dictionary in plain:
		if row["check"] == SkinPreviewPanel.WARNING and row["pass"]:
			return ""
	return "default's rows have no passing warning row: %s" % [plain]
