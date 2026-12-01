extends RefCounted

## The rest of the status panel on the console (#1462, GFX-2, CMF-8, PLT-5,
## SLV-1, CMB-1, ARC-3, ARC-4): the same place on all four presets, room for
## the gauges, the dash, the panel's place and the map, text at least the
## panel's size with contrast to read it, and the values a frame hands it.

const TEXT_CONTRAST: float = 4.5
const DIM_CONTRAST: float = 3.0


static func _specs() -> Array[CockpitSpec]:
	var specs: Array[CockpitSpec] = []
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		specs.append(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)))
	return specs


static func _instrument_rect(instrument: CockpitInstrument) -> Rect2:
	var half: Vector2 = Vector2(rad_to_deg(atan(instrument.size_m.x * 0.5 / instrument.distance_m)),
		rad_to_deg(atan(instrument.size_m.y * 0.5 / instrument.distance_m)))
	return Rect2(Vector2(instrument.yaw_deg, instrument.pitch_deg) - half, half * 2.0)


static func _panel_text_deg() -> float:
	var height: float = float(StatusPanel.SMALL_FONT) * StatusPanel.PIXEL_SIZE
	var placed: Transform3D = StatusPanelLook.placement(StatusPanelLook.shared())
	return rad_to_deg(2.0 * atan(height * 0.5 / placed.origin.length()))


func test_every_preset_has_each_read_out_in_the_same_place() -> String:
	var specs: Array[CockpitSpec] = _specs()
	for spec: CockpitSpec in specs:
		if spec.error != "":
			return spec.error
		if spec.readouts.size() != specs[0].readouts.size():
			return "the presets declare different read-outs"
	for index: int in specs[0].readouts.size():
		var first: CockpitReadout = specs[0].readouts[index]
		for number: int in specs.size():
			var readout: CockpitReadout = specs[number].readouts[index]
			var a: Rect2 = first.seen_rect()
			var b: Rect2 = readout.seen_rect()
			if readout.id != first.id or readout.shows != first.shows or readout.slot != first.slot \
					or readout.label != first.label or readout.color != first.color:
				return "preset %d's read-out %d is not preset 1's %s" % [number + 1, index, first.id]
			if a.position.distance_to(b.position) > 0.1 or a.size.distance_to(b.size) > 0.1:
				return "preset %d's %s covers %s, preset 1's %s" % [number + 1, first.id, b, a]
	return ""


func test_the_read_outs_sit_a_small_look_down() -> String:
	for spec: CockpitSpec in _specs():
		for readout: CockpitReadout in spec.readouts:
			var seen: Rect2 = readout.seen_rect()
			if seen.end.y > -20.0 or seen.position.y < -45.0 or absf(seen.get_center().x) > 30.0:
				return "%s covers %s, not a small look down" % [readout.id, seen]
	return ""


func test_the_read_outs_clear_each_other_the_gauges_the_dash_the_panel_and_the_map() -> String:
	for spec: CockpitSpec in _specs():
		var taken: Array[Rect2] = []
		for instrument: CockpitInstrument in spec.instruments:
			taken.append(_instrument_rect(instrument))
		for readout: CockpitReadout in spec.readouts:
			var rect: Rect2 = readout.seen_rect()
			for other: Rect2 in taken:
				if rect.intersects(other):
					return "%s overlaps another read-out or a gauge" % readout.id
			taken.append(rect)
			if readout.distance_m + ConsoleReadouts.PLATE_DEPTH_M >= spec.frame_distance_m:
				return "%s reaches the shell" % readout.id
			for piece: CockpitDashPiece in spec.dash:
				var piece_rect: Rect2 = Rect2()
				var corners: Array[Vector3] = CockpitGeometry.corners(piece.placed(), true)
				for k: int in corners.size():
					var at: Vector2 = CockpitGeometry.yaw_pitch(corners[k])
					piece_rect = Rect2(at, Vector2.ZERO) if k == 0 else piece_rect.expand(at)
				if rect.intersects(piece_rect):
					return "%s overlaps a dash piece at yaw %s, pitch %s" % [readout.id, piece.yaw_deg, piece.pitch_deg]
			# The panel draws no more, but its place still holds the flight test
			# panel and the escape cue.
			if rect.intersects(MapPanelClearance.panel_rect()):
				return "%s overlaps the panel's place" % readout.id
			var mount: CockpitMapMount = spec.map_mount
			if mount != null:
				var half: float = rad_to_deg(atan(mount.size_m * 0.5 / mount.distance_m))
				var map: Rect2 = Rect2(Vector2(mount.yaw_deg, mount.pitch_deg) - Vector2(half, half), Vector2(half, half) * 2.0)
				if rect.intersects(map):
					return "%s overlaps the map" % readout.id
	return ""


func test_text_is_no_smaller_than_the_status_panels_and_reads_on_the_plate() -> String:
	var panel_deg: float = _panel_text_deg()
	if ConsoleReadouts.LABEL_DEG < panel_deg or ConsoleReadouts.VALUE_DEG < panel_deg:
		return "label %.2f and value %.2f degrees, the panel's text %.2f" % [
			ConsoleReadouts.LABEL_DEG, ConsoleReadouts.VALUE_DEG, panel_deg]
	var frame: CockpitFrame = CockpitFrame.new(_specs()[2])
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var problem: String = ""
	for index: int in console.readouts.size():
		var readout: CockpitReadout = console.readouts[index]
		var label: Label3D = frame.get_node("%s/Label_%s" % [ConsoleReadouts.NODE_NAME, readout.id]) as Label3D
		var label_deg: float = ConsoleReadouts.text_angle_deg(label, readout.distance_m)
		if problem == "" and absf(label_deg - ConsoleReadouts.LABEL_DEG) > 0.01:
			problem = "%s's label is %.2f degrees tall" % [readout.id, label_deg]
	frame.free()
	if problem != "":
		return problem
	var plate: Color = ConsoleReadouts.PLATE_COLOR
	if ConsoleGauges.contrast(ConsoleReadouts.LABEL_COLOR, plate) < TEXT_CONTRAST:
		return "labels on the plate are %.2f:1" % ConsoleGauges.contrast(ConsoleReadouts.LABEL_COLOR, plate)
	for readout: CockpitReadout in _specs()[0].readouts:
		var idle: Color = readout.color * ConsoleReadouts.IDLE_SHARE
		if ConsoleGauges.contrast(readout.color, plate) < TEXT_CONTRAST \
				or ConsoleGauges.contrast(Color(idle.r, idle.g, idle.b), plate) < DIM_CONTRAST:
			return "%s's value does not stand out from the plate" % readout.id
	if ConsoleGauges.contrast(StatusPanel.HULL_WARNING_COLOR, plate) < DIM_CONTRAST:
		return "the countdown's warning red does not stand out from the plate"
	return ""


func test_the_frame_builds_the_read_outs_and_rebuilds_them_with_the_preset() -> String:
	var specs: Array[CockpitSpec] = _specs()
	var frame: CockpitFrame = CockpitFrame.new(specs[0])
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var problem: String = ""
	if console == null or console.get_parent() != frame:
		problem = "the frame has no console read-outs as its child"
	else:
		for index: int in console.readouts.size():
			var want: CockpitReadout = console.readouts[index]
			var seen: Vector2 = CockpitGeometry.yaw_pitch(console.place(index).origin)
			if problem == "" and seen.distance_to(Vector2(want.yaw_deg, want.pitch_deg)) > 0.01:
				problem = "%s is built at %s" % [want.id, seen]
		var draws: int = 0
		for child: Node in console.get_children():
			if child is GeometryInstance3D:
				draws += 1
		if problem == "" and draws != 1 + console.readouts.size():
			problem = "the read-outs draw %d nodes, not one plate set and a caption each" % draws
		for index: int in console.readouts.size():
			if problem == "" and console.face_view(index).get_parent() != console:
				problem = "%s has no face of pictures" % console.readouts[index].id
	if problem == "":
		console.show_values(ConsoleReadoutValues.new())
		frame.set_spec(specs[1])
		var rebuilt: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
		if rebuilt == null or rebuilt.updates != 0:
			problem = "a new preset did not rebuild the read-outs"
	frame.free()
	return problem


func test_shown_values_follow_the_frame_and_empty_ones_are_dimmer() -> String:
	var frame: CockpitFrame = CockpitFrame.new(_specs()[0])
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	values.primary = ["Pulse Cannon", ""]
	values.secondary = ["", "Seeker"]
	values.held = "Needle Gun"
	values.carried = "2 Cell Salts"
	values.miners = 1
	console.show_values(values)
	var want: Dictionary = {"primary1": "Pulse Cannon", "primary2": "empty", "secondary1": "empty",
		"secondary2": "Seeker", "held0": "Needle Gun", "carried0": "2 Cell Salts", "miners0": "1", "countdown0": ""}
	var problem: String = ""
	for key: String in want:
		var shows: String = key.rstrip("0123456789")
		var readout: CockpitReadout = console.readout_showing(shows, int(key.substr(shows.length())))
		if problem == "" and (readout == null or console.shown[readout.id] != want[key]):
			problem = "%s shows %s, expected %s" % [key, console.shown.get(readout.id if readout != null else "", "?"), want[key]]
	var full: CockpitReadout = console.readout_showing(CockpitReadout.PRIMARY, 1)
	var empty: CockpitReadout = console.readout_showing(CockpitReadout.PRIMARY, 2)
	var full_icon: Color = console.face_view(console.readouts.find(full)).icon_nodes()[0].part_colors()[0]
	var empty_icon: Color = console.face_view(console.readouts.find(empty)).icon_nodes()[0].part_colors()[0]
	if problem == "" and (console.faces[empty.id].icon_keys() != [ConsoleReadoutLook.EMPTY_SLOT]
			or empty_icon.get_luminance() >= console.look.icon(ConsoleReadoutLook.EMPTY_SLOT)["color"].get_luminance()):
		problem = "an empty slot draws %s in %s, not the dimmed empty icon" % [console.faces[empty.id].icon_keys(), empty_icon]
	if problem == "" and full_icon.get_luminance() <= empty_icon.get_luminance():
		problem = "a filled slot's icon %s is no brighter than an empty one's %s" % [full_icon, empty_icon]
	if problem == "" and console.updates != 1:
		problem = "%d updates counted" % console.updates
	frame.free()
	return problem


func test_the_countdown_shows_only_in_a_meltdown_and_turns_red_late() -> String:
	var frame: CockpitFrame = CockpitFrame.new(_specs()[0])
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var readout: CockpitReadout = console.readout_showing(CockpitReadout.COUNTDOWN)
	var index: int = console.readouts.find(readout)
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	var problem: String = ""
	console.show_values(values)
	if console.is_drawn(index):
		problem = "the countdown draws with no meltdown running"
	values.countdown = 83.4
	console.show_values(values)
	if problem == "" and (not console.is_drawn(index) or console.shown[readout.id] != "1:23"
			or console.faces[readout.id].counts() != ["1:23"] or _count_color(console, index) != readout.color):
		problem = "83.4 s shows %s, drawn %s" % [console.shown[readout.id], console.is_drawn(index)]
	values.countdown = 9.0
	console.show_values(values)
	if problem == "" and (console.shown[readout.id] != "0:09"
			or _count_color(console, index) != StatusPanel.HULL_WARNING_COLOR):
		problem = "9 s shows %s in %s" % [console.shown[readout.id], _count_color(console, index)]
	frame.free()
	return problem


func test_a_row_too_wide_for_its_plate_is_drawn_smaller_but_never_below_the_floor() -> String:
	var frame: CockpitFrame = CockpitFrame.new(_specs()[0])
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var readout: CockpitReadout = console.readout_showing(CockpitReadout.CARRIED)
	var index: int = console.readouts.find(readout)
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	values.carried_counts = {"cell_salts": 1}
	console.show_values(values)
	var short: float = console.face_view(index).fit_scale
	values.carried_counts = {"cell_salts": 999, "core_glass": 999, "scrap_alloy": 999}
	console.show_values(values)
	var long: float = console.face_view(index).fit_scale
	var room: float = readout.size_m.x - 2.0 * ConsoleReadouts.MARGIN_M
	var face: ConsoleFaceView = ConsoleFaceView.new(readout.distance_m)
	var many: ConsoleFace = ConsoleFace.new()
	for n: int in 12:
		many.items.append({"icon": "component/cell_salts", "count": "999", "dim": false, "empty": false})
	var white: Array[Color] = []
	face.show_face(many, white, console.look, room)
	var floor_scale: float = face.fit_scale
	var min_scale: float = console.look.numbers["min_scale"]
	face.free()
	frame.free()
	if short != 1.0:
		return "one kind is drawn at %.2f of full size" % short
	if long >= 1.0:
		return "three kinds at 999 were not drawn smaller (%.2f)" % long
	if absf(floor_scale - min_scale) > 0.001:
		return "a far too wide row is drawn at %.2f, not the floor" % floor_scale
	return ""


static func _count_color(console: ConsoleReadouts, index: int) -> Color:
	var labels: Array[Label3D] = console.face_view(index).count_labels()
	return labels[0].modulate if not labels.is_empty() else Color.TRANSPARENT


func test_feeding_reads_a_ship_and_writes_nothing_back() -> String:
	var ship: ShipState = ShipState.new()
	var weapon: WeaponDef = WeaponDef.new()
	weapon.name = "Pulse Cannon"
	ship.primary_slots[0] = weapon
	ship.secondary_slots[1] = WeaponDef.new()
	ship.hold = ["needle_gun"]
	var before: String = var_to_str([ship.hull, ship.shield, ship.energy, ship.hold, ship.primary_ids])
	var gauges: ShipGauges = ShipGauges.of(1.0, 1.0, 1.0)
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(ship, null, gauges)
	var frame: CockpitFrame = CockpitFrame.new(_specs()[0])
	ConsoleReadouts.feed(frame, values)
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var shown: Dictionary = console.shown.duplicate()
	frame.free()
	if var_to_str([ship.hull, ship.shield, ship.energy, ship.hold, ship.primary_ids]) != before:
		return "feeding the console changed the ship"
	if shown["primary_1"] != "Pulse Cannon" or shown["secondary_2"] != "Weapon" or shown["held"] != "Needle Gun":
		return "the console shows %s" % shown
	return ""
