extends RefCounted

## The Fitting Bay picture's data and sources (#1555, GFX-2, ARC-3, ARC-4, MP-2):
## the look file read and a bad one named, the fill keeping a thin ship's stretch
## within it, and the picture files writing nothing and reading no comfort. Split
## from `test_hub_fitting_picture.gd` (#2072) because none of these opens the bay,
## so they need none of its stations and stay apart from the screen checks.

const Picture: GDScript = preload("res://tests/test_hub_fitting_picture.gd")
const XR_FILES: Array[String] = ["res://xr/hub_fitting_picture.gd", "res://xr/hub_fitting_fill.gd",
	"res://xr/hub_fitting_look.gd", "res://xr/hub_item_card_view.gd", "res://xr/hub_card_words.gd",
	"res://xr/hub_card_lay.gd"]


func test_the_look_file_is_read_and_a_bad_one_is_named() -> String:
	var shipped: Dictionary = HubFittingLook.parse(FileAccess.get_file_as_string(HubFittingLook.DEFAULT_FILE))
	if shipped.has("error"):
		return "the shipped look: %s" % shipped["error"]
	if shipped != HubFittingLook.FALLBACK:
		return "the built-in look differs from the shipped file: %s" % [shipped]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubFittingLook.DEFAULT_FILE))
	for case: Array in [["min_picture_share", 1.5, "within"], ["max_stretch", 0.5, "within"], ["slot_icon_m", true, "number"],
			["caption_pad_m", 0.003, "unknown key"], ["nope", 1, "unknown key"]]:
		var bad: Dictionary = data.duplicate()
		bad[case[0]] = case[1]
		var read: Dictionary = HubFittingLook.parse(JSON.stringify(bad))
		if not str(read.get("error", "")).contains(case[2]):
			return "%s = %s gave %s" % [case[0], case[1], read]
	var short: Dictionary = data.duplicate()
	short.erase("max_stretch")
	if not str(HubFittingLook.parse(JSON.stringify(short)).get("error", "")).contains("missing"):
		return "a file without max_stretch was read"
	return ""


func test_the_fill_keeps_the_ships_stretch_within_the_look_files() -> String:
	var look: Dictionary = HubFittingLook.load_file().duplicate()
	var drawing: Dictionary = {"outline": [Vector2(-0.1, -0.01), Vector2(0.1, -0.01), Vector2(0.1, 0.01), Vector2(-0.1, 0.01)],
		"slots": [{"slot": "a", "at": Vector2.ZERO, "selected": true}]}
	var planned: Dictionary = HubFittingFill.plan(drawing, Picture.FACE, look)
	var scale: Vector2 = planned["scale"]
	if scale.y > scale.x * float(look["max_stretch"]) + 0.0001:
		return "a thin ship is stretched %s, more than %s" % [scale, look["max_stretch"]]
	if not is_equal_approx(HubFittingFill.area(drawing["outline"]), 0.004):
		return "a 0.2 by 0.02 m outline has area %s" % HubFittingFill.area(drawing["outline"])
	return ""


func test_the_picture_files_write_nothing_and_read_no_comfort() -> String:
	var sources: Dictionary = {}
	for path: String in XR_FILES:
		sources[path] = FileAccess.get_file_as_string(path)
	return _comfort_scan(sources)


## #2534: the scan reads the files it is given, so comfort read in the card's
## lay file (split out by #2489) must fail it.
func test_the_comfort_scan_catches_a_banned_word_in_the_lay_file() -> String:
	var sources: Dictionary = {}
	for path: String in XR_FILES:
		sources[path] = FileAccess.get_file_as_string(path)
	sources["res://xr/hub_card_lay.gd"] += "\nvar slipped: Variant = ComfortSettings\n"
	if not _comfort_scan(sources).contains("hub_card_lay.gd names ComfortSettings"):
		return "a lay file naming ComfortSettings passed the scan: \"%s\"" % _comfort_scan(sources)
	return ""


static func _comfort_scan(sources: Dictionary) -> String:
	for path: String in sources:
		var source: String = sources[path]
		if source.split("\n").size() > 300:
			return "%s has more than 300 lines" % path
		for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel"]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path, banned]
	return ""
