extends RefCounted

## The console read-outs' look file (#1686, GFX-2, ARC-4): the shipped file
## is read, a bad one is refused with the defaults kept, the pictures stand out
## from the plate, and every cockpit's captions keep within the text limit.

const MIN_CONTRAST: float = 3.0


static func _shipped_text() -> String:
	return FileAccess.get_file_as_string(ConsoleReadoutLook.DEFAULT_FILE)


func test_the_shipped_look_is_read() -> String:
	var look: ConsoleReadoutLook = ConsoleReadoutLook.load_file()
	if look.error != "":
		return look.error
	if look.hub_icons == null or look.hub_icons.error != "":
		return "the home base icons were not read"
	for key: String in ConsoleReadoutLook.ICON_KEYS:
		if (look.icons[key]["parts"] as Array).is_empty():
			return "%s has no parts" % key
	return ""


func test_a_bad_file_is_refused_and_keeps_the_defaults() -> String:
	var data: Dictionary = JSON.parse_string(_shipped_text())
	var cases: Dictionary[String, Callable] = {
		"unknown key": func(d: Dictionary) -> void: d["blink"] = 1,
		"missing key": func(d: Dictionary) -> void: d.erase("miner"),
		"text_limit": func(d: Dictionary) -> void: d["text_limit"] = 40,
		"carried_max": func(d: Dictionary) -> void: d["carried_max"] = 2.5,
		"miner": func(d: Dictionary) -> void: d["miner"] = {"color": [1, 1, 1], "parts": []},
		"empty_rounds_color": func(d: Dictionary) -> void: d["empty_rounds_color"] = [2, 0, 0],
	}
	var defaults: ConsoleReadoutLook = ConsoleReadoutLook.new()
	for name: String in cases:
		var broken: Dictionary = data.duplicate(true)
		cases[name].call(broken)
		var look: ConsoleReadoutLook = ConsoleReadoutLook.parse_json(JSON.stringify(broken))
		if look.error == "":
			return "a file with a bad %s was read" % name
		if look.numbers != defaults.numbers:
			return "a refused file (%s) did not keep the default sizes" % name
	if ConsoleReadoutLook.parse_json("[1]").error == "":
		return "a list was read as a look"
	return ""


func test_the_pictures_stand_out_from_the_plate() -> String:
	var look: ConsoleReadoutLook = ConsoleReadoutLook.load_file()
	var plate: Color = ConsoleReadouts.PLATE_COLOR
	if ConsoleGauges.contrast(look.empty_rounds_color, plate) < MIN_CONTRAST:
		return "the empty rounds colour is %.2f:1 on the plate" % ConsoleGauges.contrast(look.empty_rounds_color, plate)
	for key: String in ["fire_mark", "miner"]:
		var color: Color = look.icons[key]["color"]
		if ConsoleGauges.contrast(color, plate) < MIN_CONTRAST:
			return "%s is %.2f:1 on the plate" % [key, ConsoleGauges.contrast(color, plate)]
	var empty: Color = ConsoleFaceView.dimmed(look.icons["empty_slot"], ConsoleReadouts.IDLE_SHARE)["color"]
	if ConsoleGauges.contrast(empty, plate) < 1.5:
		return "the dimmed empty icon vanishes on the plate (%.2f:1)" % ConsoleGauges.contrast(empty, plate)
	return ""


func test_every_cockpits_captions_keep_within_the_text_limit() -> String:
	var limit: int = ConsoleReadoutLook.load_file().text_limit()
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		for readout: CockpitReadout in CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)).readouts:
			if readout.label.length() > limit:
				return "preset %d's %s caption \"%s\" is over %d characters" % [number, readout.id, readout.label, limit]
	return ""


func test_a_held_part_finds_its_weapon_module_or_family_icon() -> String:
	var look: ConsoleReadoutLook = ConsoleReadoutLook.load_file()
	var want: Dictionary[String, String] = {
		"needle_gun": "weapon/needle_gun",
		"mine_scanner": "utility/mine_scanner",
		"glass_core_shield": "part_family/shield",
		"torsion_drive": "part_family/engine",
		"no_such_part": "weapon/no_such_part",
	}
	for id: String in want:
		if look.held_key(id) != want[id]:
			return "%s draws %s, not %s" % [id, look.held_key(id), want[id]]
	return ""
