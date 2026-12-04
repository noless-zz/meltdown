extends RefCounted

## The slot popup and the console agree (#1799, SLV-1, PLT-5, decision record
## 0011): in every cockpit file, the read-out of the slot stick left replaces
## is drawn left of the one stick right replaces, for primaries and
## secondaries, and each popup choice is worded with that read-out's label.

const COCKPIT_FOLDER: String = "res://xr/cockpits/"


static func _cockpit_files() -> Array[String]:
	var files: Array[String] = []
	for file: String in DirAccess.get_files_at(COCKPIT_FOLDER):
		if file.ends_with(".json"):
			files.append(COCKPIT_FOLDER + file)
	return files


static func _readouts(path: String) -> Variant:
	var spec: CockpitSpec = CockpitSpec.load_file(path)
	if spec.error != "":
		return "%s rejected: %s" % [path, spec.error]
	return spec.readouts


func test_the_four_cockpits_are_found() -> String:
	var files: Array[String] = _cockpit_files()
	for name: String in ["anchored", "glass", "guided", "open"]:
		if not files.has(COCKPIT_FOLDER + name + ".json"):
			return "no %s.json among %s" % [name, files]
	return ""


func test_the_sides_follow_the_stick_mapping() -> String:
	if SlotPopupSides.slot_for(SlotPopupSides.LEFT) != 2 or SlotPopupSides.slot_for(SlotPopupSides.RIGHT) != 1:
		return "left replaces slot %d and right slot %d; decision 0011 says 2 and 1" % [
			SlotPopupSides.slot_for(SlotPopupSides.LEFT), SlotPopupSides.slot_for(SlotPopupSides.RIGHT)]
	return ""


func test_in_every_cockpit_the_left_choice_has_the_smaller_yaw_and_its_label() -> String:
	var look: Dictionary = SlotPopupLook.load_file()
	for path: String in _cockpit_files():
		var read: Variant = _readouts(path)
		if read is String:
			return read
		var readouts: Array[CockpitReadout] = read
		for secondary: bool in [false, true]:
			var kind: String = "secondary" if secondary else "primary"
			var left: CockpitReadout = SlotPopupSides.readout_for(readouts, SlotPopupSides.LEFT, secondary)
			var right: CockpitReadout = SlotPopupSides.readout_for(readouts, SlotPopupSides.RIGHT, secondary)
			if left == null or right == null:
				return "%s lacks a %s read-out for one side" % [path, kind]
			if left.yaw_deg >= right.yaw_deg:
				return "%s: stick left replaces %s at yaw %s, right of %s at yaw %s" % [path, left.label,
					left.yaw_deg, right.label, right.yaw_deg]
			var left_text: String = SlotPopupSides.text_for(look, readouts, SlotPopupSides.LEFT, secondary)
			var right_text: String = SlotPopupSides.text_for(look, readouts, SlotPopupSides.RIGHT, secondary)
			if left.label == "" or not left_text.contains(left.label) or left_text.contains(right.label):
				return "%s: the left %s choice reads '%s', not %s" % [path, kind, left_text, left.label]
			if not right_text.contains(right.label) or right_text.contains(left.label):
				return "%s: the right %s choice reads '%s', not %s" % [path, kind, right_text, right.label]
			if SlotPopupSides.crossed_problem(readouts) != "":
				return "%s: %s" % [path, SlotPopupSides.crossed_problem(readouts)]
	return ""


func test_the_shipped_words_name_label_and_side() -> String:
	var look: Dictionary = SlotPopupLook.load_file()
	var read: Variant = _readouts(COCKPIT_FOLDER + "open.json")
	if read is String:
		return read
	var readouts: Array[CockpitReadout] = read
	var got: Array[String] = [
		SlotPopupSides.text_for(look, readouts, SlotPopupSides.LEFT, false),
		SlotPopupSides.text_for(look, readouts, SlotPopupSides.RIGHT, false),
		SlotPopupSides.text_for(look, readouts, SlotPopupSides.LEFT, true),
		SlotPopupSides.text_for(look, readouts, SlotPopupSides.RIGHT, true),
	]
	var want: Array[String] = ["Replace PRI 2 (left)", "Replace PRI 1 (right)", "Replace SEC 2 (left)",
		"Replace SEC 1 (right)"]
	return "" if got == want else "the choices read %s, not %s" % [got, want]


func test_a_crossed_cockpit_is_caught() -> String:
	var left: CockpitReadout = CockpitReadout.new()
	left.shows = CockpitReadout.PRIMARY
	left.slot = 2
	left.yaw_deg = 9.5
	left.label = "PRI 2"
	var right: CockpitReadout = CockpitReadout.new()
	right.shows = CockpitReadout.PRIMARY
	right.slot = 1
	right.yaw_deg = -0.45
	right.label = "PRI 1"
	var readouts: Array[CockpitReadout] = [right, left]
	if not SlotPopupSides.crossed_problem(readouts).contains("PRI 2"):
		return "slot 2 drawn on the right was not caught"
	left.yaw_deg = -10.0
	return SlotPopupSides.crossed_problem(readouts)


func test_a_missing_readout_still_names_the_slot() -> String:
	var none: Array[CockpitReadout] = []
	var text: String = SlotPopupSides.text_for(SlotPopupLook.load_file(), none, SlotPopupSides.LEFT, false)
	return "" if text.contains("slot 2") else "with no read-outs the left choice reads '%s'" % text


func test_left_handed_mode_keeps_the_side_rule() -> String:
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = true
	var hand: String = SlotPopupInput.stick_hand(mapping)
	if hand != "left":
		return "left-handed mode chooses with the %s stick" % hand
	var popup: SlotPopup = SlotPopup.new()
	popup.place(ControllerAnchors.load_file(), hand)
	popup.show_open(true, null, false)
	var problem: String = ""
	var step: SlotPopupInput = SlotPopupInput.new()
	var left_slot: int = step.choice_for(Vector2(-1.0, 0.0)) - ShipInput.SLOT_CHOICE_SLOT_1 + 1
	var right_slot: int = step.choice_for(Vector2(1.0, 0.0)) - ShipInput.SLOT_CHOICE_SLOT_1 + 1
	var left_readout: CockpitReadout = SlotPopupSides.readout_for(popup.readouts, SlotPopupSides.LEFT, false)
	if popup.left_label.position.x >= 0.0 or popup.right_label.position.x <= 0.0:
		problem = "on the left hand the choices are not left and right of the centre"
	elif left_slot != SlotPopupSides.slot_for(SlotPopupSides.LEFT) \
			or right_slot != SlotPopupSides.slot_for(SlotPopupSides.RIGHT):
		problem = "stick left replaces slot %d and right slot %d on the left stick" % [left_slot, right_slot]
	elif left_readout == null or not popup.left_label.text.contains(left_readout.label):
		problem = "the left choice reads '%s'" % popup.left_label.text
	elif SlotPopupSides.crossed_problem(popup.readouts) != "":
		problem = SlotPopupSides.crossed_problem(popup.readouts)
	popup.free()
	return problem


func test_the_popup_takes_its_labels_from_the_console_beside_the_camera() -> String:
	var rig: Node3D = Node3D.new()
	var camera: Node3D = Node3D.new()
	rig.add_child(camera)
	var spec: CockpitSpec = CockpitSpec.load_file(COCKPIT_FOLDER + "open.json")
	for readout: CockpitReadout in spec.readouts:
		readout.label = "X" + readout.label
	rig.add_child(CockpitFrame.new(spec))
	var popup: SlotPopup = SlotPopup.new()
	popup.show_open(true, camera, true)
	var text: String = popup.left_label.text
	popup.free()
	rig.free()
	return "" if text == "Replace XSEC 2 (left)" else "the left choice reads '%s'" % text
