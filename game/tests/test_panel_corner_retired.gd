extends RefCounted

## The corner setting is retired (#1462, criterion 3): the console carries the
## read-outs the floating panel used to show, so the dev menu no longer offers
## a corner, no helper takes a corner choice, and a launch no longer reads a
## saved corner or `--panel=`. What still sits by the corner (the flight-test
## panel, the escape cue, the map's clearance) stays at the default corner
## until #1545 gives it a place of its own.


func test_the_shipped_menu_has_no_corner_entry_or_corners_list() -> String:
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	if spec.error != "":
		return "the shipped dev_menu.json was rejected: %s" % spec.error
	for entry: Dictionary in spec.entries:
		if str(entry["kind"]) == "corner":
			return "the shipped menu still lists a corner entry"
	for section: Dictionary in spec.sections:
		if (section["kinds"] as Array).has("corner"):
			return "the %s section still lists the corner" % section["label"]
	if spec.icons.has("corner"):
		return "the shipped menu still names a corner icon"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DevMenuSpec.DEFAULT_FILE))
	if data is Dictionary and (data as Dictionary).has("corners"):
		return "the shipped file still has a corners list"
	return ""


func test_the_menu_knows_no_corner_kind_built_in_or_from_a_file() -> String:
	if DevMenuSpec.KINDS.has("corner"):
		return "corner is still a menu kind"
	for entry: Dictionary in DevMenuSpec.fallback().entries:
		if str(entry["kind"]) == "corner":
			return "the built-in menu still offers a corner"
	var with_entry: DevMenuSpec = DevMenuSpec.parse(
		'{"entries": [{"kind": "corner", "label": "Panel corner"}, {"kind": "close", "label": "Close"}]}')
	if with_entry.error == "":
		return "a file with a corner entry was accepted"
	var with_list: DevMenuSpec = DevMenuSpec.parse(
		'{"entries": [{"kind": "close", "label": "Close"}], "corners": ["bottom_left"]}')
	if not with_list.error.contains("corners"):
		return "a file with a corners list gave \"%s\"" % with_list.error
	var plain: DevMenuSpec = DevMenuSpec.parse('{"entries": [{"kind": "close", "label": "Close"}]}')
	if plain.error != "":
		return "a file without a corners list was rejected: %s" % plain.error
	return ""


func test_no_menu_helper_takes_a_corner_choice() -> String:
	var wiring: DevMenuWiring = DevMenuWiring.new()
	if wiring.entry_for("corner") != null:
		return "a helper still serves the corner entry"
	for entry: DevMenuEntry in wiring.entries:
		if entry.takes("corner:top_left"):
			return "a helper still takes corner:top_left"
	return ""


func test_adding_the_status_panel_reads_no_saved_corner() -> String:
	# Before the retirement this reloaded the saved corner; now the one in use stays.
	var kept: String = PanelCorner.current
	PanelCorner.current = "top_right"
	var rig: Node3D = Node3D.new()
	var panel: StatusPanel = RigViews.add_status_panel(rig)
	var after: String = PanelCorner.current
	var added: bool = panel != null
	PanelCorner.current = kept
	rig.free()
	if not added:
		return "no status panel was added"
	if after != "top_right":
		return "adding the panel changed the corner to %s" % after
	return ""
