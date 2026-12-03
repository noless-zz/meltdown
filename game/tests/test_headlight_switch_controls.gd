extends RefCounted

## Where the pilot presses the headlight switch, and what the view shows of it
## (#1602; CMB-5, PLT-5, MP-2): Y in the default layout and the gripped scheme
## (B left-handed), A in the paired layout, L on the keyboard, a label on the
## button, and a light visible only while the ship's `headlight_on` is.

const GRIP: float = 1.0


static func _values(buttons: Dictionary) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values["left_grip"] = GRIP
	values["right_grip"] = GRIP
	values["buttons"] = buttons
	var pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, -0.3))
	values[ControllerSampler.POSES] = {"left": pose, "right": pose}
	return values


static func _switch(path: String, left_handed: bool, button: String) -> bool:
	var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
	mapping.left_handed = left_handed
	return ControllerSampler.map_values(mapping, _values({button: true})).headlight_toggle


func test_y_switches_right_handed_and_b_left_handed() -> String:
	var cases: Array = [
		[ThumbstickMapping.DEFAULT_LAYOUT_FILE, false, "left_button_upper"],
		[ThumbstickMapping.DEFAULT_LAYOUT_FILE, true, "right_button_upper"],
		[ThumbstickMapping.PAIRED_LAYOUT_FILE, false, "right_button_lower"],
		[ThumbstickMapping.PAIRED_LAYOUT_FILE, true, "left_button_lower"],
	]
	for case: Array in cases:
		if not _switch(case[0], case[1], case[2]):
			return "%s left-handed %s: %s does not switch the light" % [String(case[0]).get_file(), case[1], case[2]]
		for other: String in ThumbstickMapping.BUTTONS:
			if other != case[2] and _switch(case[0], case[1], other):
				return "%s left-handed %s: %s switches the light too" % [String(case[0]).get_file(), case[1], other]
	return ""


func test_the_gripped_scheme_switches_on_y_or_b_left_handed() -> String:
	for left_handed: bool in [false, true]:
		var thumbs: ThumbstickMapping = ThumbstickMapping.new()
		thumbs.left_handed = left_handed
		var want: String = "right_button_upper" if left_handed else "left_button_upper"
		for button: String in ThumbstickMapping.BUTTONS:
			var sampler: GrippedSampler = GrippedSampler.new()
			var toggled: bool = sampler.map_values(_values({button: true}), thumbs).headlight_toggle
			if toggled != (button == want):
				return "gripped left-handed %s: %s switches %s" % [left_handed, button, toggled]
	return ""


func test_l_on_the_keyboard_presses_y() -> String:
	var keyboard: KeyboardSampler = KeyboardSampler.new()
	var values: Dictionary = keyboard.sample([KeyboardSampler.HEADLIGHT_KEY] as Array[int])
	if not bool((values["buttons"] as Dictionary).get("left_button_upper", false)):
		return "L does not press Y"
	var mapping: ThumbstickMapping = ThumbstickMapping.from_file(ThumbstickMapping.DEFAULT_LAYOUT_FILE)
	if not ControllerSampler.map_values(mapping, values).headlight_toggle:
		return "L does not switch the light"
	for key: int in KeyboardSampler.default_bindings():
		if key != KeyboardSampler.HEADLIGHT_KEY and KeyboardSampler.default_bindings()[key][0] == "left_button_upper":
			return "another key also presses Y"
	return ""


func test_the_switch_is_labelled_on_its_button() -> String:
	var mapping: ThumbstickMapping = ThumbstickMapping.from_file(ThumbstickMapping.PAIRED_LAYOUT_FILE)
	var labels: Dictionary = ControlLabels.for_mapping(mapping)
	if labels.get("right_button_lower", "") != "light on/off":
		return "paired A reads '%s'" % labels.get("right_button_lower", "")
	return ""


func test_the_light_shows_the_ship_switch_and_writes_nothing() -> String:
	var rig: Node3D = Node3D.new()
	var lamp: Headlight = Headlight.new()
	rig.add_child(lamp)
	var ship: ShipState = ShipState.new()
	var problem: String = ""
	HeadlightFollow.feed(rig, null, ship)
	if not lamp.visible:
		problem = "the light is dark while the ship's is on"
	ship.headlight_on = false
	HeadlightFollow.feed(rig, null, ship)
	if problem == "" and lamp.visible:
		problem = "the light shows while the ship's is off"
	if problem == "" and ship.headlight_on:
		problem = "showing the light wrote the ship"
	lamp.load_look()
	if problem == "" and lamp.visible:
		problem = "reloading the look turned the light back on"
	ship.headlight_on = true
	HeadlightFollow.feed(rig, null, ship)
	if problem == "" and (not lamp.visible or lamp.switch_changes != 2):
		problem = "on again: visible %s after %d changes" % [lamp.visible, lamp.switch_changes]
	rig.free()
	return problem
