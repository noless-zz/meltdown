extends RefCounted

## The Workbench picture's look file (#1556, ARC-4, CRW-2): the shipped file
## is read whole, a bad one is refused naming its key, and every branch band
## is dark enough that the caption's words on it keep the screens' contrast
## (#1359).


func test_the_shipped_file_is_read() -> String:
	var look: Dictionary = HubTreeLook.parse(FileAccess.get_file_as_string(HubTreeLook.DEFAULT_FILE))
	if look.has("error"):
		return "the shipped look is refused: %s" % look["error"]
	for branch: String in UpgradeDef.BRANCHES:
		if not (look["band_colors"] as Dictionary).has(branch) or not (look["stripe_colors"] as Dictionary).has(branch):
			return "the look has no colour for %s" % branch
	if float(look["min_picture_share"]) < 0.6:
		return "the look asks only %.2f of the face" % look["min_picture_share"]
	return ""


func test_a_bad_file_is_refused_naming_its_key() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTreeLook.DEFAULT_FILE))
	var cases: Dictionary = {
		"min_picture_share": 1.5,
		"cost_icon_m": "big",
		"max_numbers": 1.5,
		"band_colors": {"weapons": [0.1, 0.1, 0.1]},
		"stripe_colors": [0.1, 0.1, 0.1],
		"number_join": 3,
		"band_bottom_m": 0.09,
	}
	for key: String in cases:
		var bad: Dictionary = good.duplicate(true)
		bad[key] = cases[key]
		var parsed: Dictionary = HubTreeLook.parse(JSON.stringify(bad))
		if not parsed.has("error") or not str(parsed["error"]).contains(key):
			return "%s = %s gave %s" % [key, cases[key], parsed]
	var extra: Dictionary = good.duplicate(true)
	extra["glow"] = 1
	if not str(HubTreeLook.parse(JSON.stringify(extra)).get("error", "")).contains("glow"):
		return "an unknown key was accepted"
	var missing: Dictionary = good.duplicate(true)
	missing.erase("item_gap_m")
	if not str(HubTreeLook.parse(JSON.stringify(missing)).get("error", "")).contains("item_gap_m"):
		return "a missing key was accepted"
	return ""


func test_the_captions_words_keep_their_contrast_on_every_band() -> String:
	var look: Dictionary = HubTreeLook.load_file()
	var screen: Dictionary = HubScreenLook.load_file()
	var least: float = screen["min_contrast"]
	for branch: String in UpgradeDef.BRANCHES:
		var band: Color = look["band_colors"][branch]
		for key: String in ["title_color", "text_color", "reason_color"]:
			var contrast: float = HubScreenMeasure.contrast(screen[key], band)
			if contrast < least:
				return "%s on the %s band is %.1f:1, under %.1f:1" % [key, branch, contrast, least]
	return ""
