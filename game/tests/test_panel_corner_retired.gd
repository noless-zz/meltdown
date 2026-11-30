extends RefCounted

## The corner setting is retired (#1462, criterion 3): the console carries the
## read-outs the floating panel used to show, so the dev menu no longer offers
## a corner, no helper takes a corner choice, and a launch no longer reads a
## saved corner or `--panel=`. #1545 removed the corner store itself: the
## flight-test panel, the escape cue and the map's clearance use the status
## panel's fixed place, the look file's `place_m`.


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


func test_no_corner_store_or_switch_is_left() -> String:
	# #1545: the store, its `--panel=` switch and its saved file are gone.
	if ResourceLoader.exists("res://xr/panel_corner.gd"):
		return "xr/panel_corner.gd is still shipped"
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if str(entry["class"]) == "PanelCorner":
			return "a PanelCorner class is still declared"
	if StatusPanelLook.FALLBACK.has("corners"):
		return "the built-in look still lists corners"
	return ""


func test_the_flight_test_panel_and_escape_cue_hang_from_the_fixed_place() -> String:
	var cockpit: Transform3D = Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.2, 1.3, -0.1))
	var fixed: Transform3D = cockpit * StatusPanelLook.placement(StatusPanelLook.shared())
	var flight: FlightTestPanel = FlightTestPanel.new()
	var raised: Transform3D = fixed * Transform3D(Basis.IDENTITY, Vector3(0.0, flight.raise_m(), 0.0))
	var placed: Transform3D = flight.rig_transform(cockpit)
	flight.free()
	if not placed.is_equal_approx(raised):
		return "the flight-test panel sits at %s, want %s" % [placed.origin, raised.origin]
	# The escape cue is put at the panel's transform less its place: the eye point.
	var panel_at: Transform3D = StatusPanel.rig_transform(cockpit)
	var cue_at: Transform3D = panel_at * StatusPanel.rig_transform(Transform3D.IDENTITY).affine_inverse()
	if not cue_at.is_equal_approx(cockpit):
		return "the escape cue would sit at %s, not the eye point %s" % [cue_at.origin, cockpit.origin]
	return ""
