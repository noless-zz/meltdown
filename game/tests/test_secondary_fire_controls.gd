extends RefCounted

## The left trigger fires the secondaries (#1562, part 3 of #1543; CMB-1,
## PLT-5, ARC-3): `fire_secondary` as a layout action in both thumbstick
## layouts, mirrored by left-handed mode, on the throttle hand's trigger in the
## gripped scheme, on one key of the flat build, labelled "secondary", and
## never produced while a menu or panel holds the controls.

const LAYOUT_FILES: Array[String] = [
	ThumbstickMapping.DEFAULT_LAYOUT_FILE, ThumbstickMapping.PAIRED_LAYOUT_FILE,
]


static func _pull(mapping: ThumbstickMapping, left_trigger: float, right_trigger: float) -> ShipInput:
	return mapping.map_controls(Vector2.ZERO, Vector2.ZERO, left_trigger, right_trigger, 0.0, 0.0)


## Empty when `input` holds exactly the two fire flags given and nothing else.
static func _only_fire(input: ShipInput, primary: bool, secondary: bool) -> String:
	if input.fire_primary != primary or input.fire_secondary != secondary:
		return "primary %s secondary %s, expected %s %s" % [
			input.fire_primary, input.fire_secondary, primary, secondary]
	if input.thrust_q != Vector3i.ZERO or input.turn_q != Vector3i.ZERO or input.afterburner \
			or input.slot_held or input.reset_to_start:
		return "a trigger also moved, boosted or slotted: thrust %s turn %s" % [input.thrust_q, input.turn_q]
	return ""


func test_each_layout_file_binds_the_left_trigger_to_secondary_fire() -> String:
	for path: String in LAYOUT_FILES:
		var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
		if mapping.error != "":
			return "%s rejected: %s" % [path, mapping.error]
		if mapping.layout.get("fire_secondary", {}) != {"left_trigger": 1.0}:
			return "%s binds fire_secondary to %s" % [path, mapping.layout.get("fire_secondary")]
	if ThumbstickMapping.default_layout()["fire_secondary"] != {"left_trigger": 1.0}:
		return "the built-in layout does not bind the left trigger"
	return ""


func test_each_layout_and_hand_mode_fires_from_the_right_trigger() -> String:
	for path: String in LAYOUT_FILES:
		for left_handed: bool in [false, true]:
			var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
			mapping.left_handed = left_handed
			var where: String = "%s left_handed=%s" % [path, left_handed]
			# Right-handed the left trigger fires the secondaries; left-handed mirrors both.
			var secondary_pull: Array = [0.0, 1.0] if left_handed else [1.0, 0.0]
			var primary_pull: Array = [1.0, 0.0] if left_handed else [0.0, 1.0]
			var problem: String = _only_fire(_pull(mapping, secondary_pull[0], secondary_pull[1]), false, true)
			if problem != "":
				return "%s, secondary trigger: %s" % [where, problem]
			problem = _only_fire(_pull(mapping, primary_pull[0], primary_pull[1]), true, false)
			if problem != "":
				return "%s, primary trigger: %s" % [where, problem]
			problem = _only_fire(_pull(mapping, 1.0, 1.0), true, true)
			if problem != "":
				return "%s, both triggers: %s" % [where, problem]
			problem = _only_fire(_pull(mapping, 0.0, 0.0), false, false)
			if problem != "":
				return "%s, no trigger: %s" % [where, problem]
	return ""


func test_secondary_fire_needs_half_a_pull() -> String:
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	if _pull(mapping, 0.49, 0.0).fire_secondary:
		return "a trigger under half way fired"
	if not _pull(mapping, ThumbstickMapping.BUTTON_THRESHOLD, 0.0).fire_secondary:
		return "a trigger at half way did not fire"
	return ""


func test_secondary_fire_is_remappable() -> String:
	var layout: Dictionary = ThumbstickMapping.default_layout()
	layout["fire_secondary"] = {"right_button_upper": 1.0}
	layout.erase("lift")
	var mapping: ThumbstickMapping = ThumbstickMapping.new(layout)
	if _pull(mapping, 1.0, 0.0).fire_secondary:
		return "the left trigger still fires after the remap"
	var input: ShipInput = mapping.map_controls(Vector2.ZERO, Vector2.ZERO, 0.0, 0.0, 0.0, 0.0,
		{"right_button_upper": true})
	if not input.fire_secondary:
		return "the remapped button does not fire the secondaries"
	var physical: Array[String] = mapping.physical_controls("fire_secondary")
	if physical.size() != 1 or physical[0] != "right_button_upper":
		return "physical controls are %s" % [physical]
	return ""


func test_a_rejected_layout_file_names_the_field() -> String:
	var cases: Dictionary = {
		"{\"fire_secondary\": {\"left_trigge\": 1.0}}": "left_trigge",
		"{\"fire_secondary\": {\"left_trigger\": true}}": "fire_secondary",
		"{\"fire_secondary\": {\"left_trigger\": 2.0}}": "fire_secondary",
		"{\"fire_secondary\": \"left_trigger\"}": "fire_secondary",
		"{\"fire_secondry\": {\"left_trigger\": 1.0}}": "fire_secondry",
	}
	for text: String in cases:
		var mapping: ThumbstickMapping = ThumbstickMapping.from_json(text)
		if mapping.error.find(str(cases[text])) < 0:
			return "%s gave error \"%s\", which does not name %s" % [text, mapping.error, cases[text]]
		if mapping.layout != ThumbstickMapping.default_layout():
			return "%s did not keep the built-in layout" % text
	return ""


func test_the_gripped_scheme_fires_from_the_throttle_hand_trigger() -> String:
	for left_handed: bool in [false, true]:
		var thumbs: ThumbstickMapping = ThumbstickMapping.new()
		thumbs.left_handed = left_handed
		var sampler: GrippedSampler = GrippedSampler.new()
		var throttle: String = "right" if left_handed else "left"
		for hand: String in ["left", "right"]:
			var values: Dictionary = ControllerSampler.idle_values()
			values[hand + "_trigger"] = 1.0
			var input: ShipInput = sampler.map_values(values, thumbs)
			var problem: String = _only_fire(input, hand != throttle, hand == throttle)
			if problem != "":
				return "gripped, left_handed=%s, %s trigger: %s" % [left_handed, hand, problem]
		if sampler.throttle_hand() != throttle:
			return "left_handed=%s throttle hand is %s" % [left_handed, sampler.throttle_hand()]
	return ""


func test_the_flat_build_fires_from_one_key_no_other_action_uses() -> String:
	var keyboard: KeyboardSampler = KeyboardSampler.new()
	var key: int = KeyboardSampler.SECONDARY_FIRE_KEY
	var uses: int = 0
	for bound: int in keyboard.bindings:
		if keyboard.bindings[bound][0] == "left_trigger":
			uses += 1
	if uses != 1 or keyboard.bindings.get(key, ["", 0.0])[0] != "left_trigger":
		return "the left trigger has %d keys, and %s is bound to %s" % [uses, key, keyboard.bindings.get(key)]
	for other: int in [ResetHold.KEYBOARD_KEY, DestroyedWiring.KEYBOARD_KEY]:
		if other == key:
			return "the secondary fire key is also another action's key"
	var problem: String = _only_fire(ControllerSampler.map_values(ThumbstickMapping.new(), keyboard.sample([key])), false, true)
	if problem != "":
		return "the key: %s" % problem
	problem = _only_fire(ControllerSampler.map_values(ThumbstickMapping.new(), keyboard.sample([KEY_SPACE])), true, false)
	if problem != "":
		return "Space: %s" % problem
	return ""


func test_the_secondary_trigger_is_labelled_secondary_in_both_hand_modes() -> String:
	var right_handed: Dictionary = ControlLabels.for_layout(ThumbstickMapping.default_layout())
	if right_handed.get("left_trigger", "") != "secondary":
		return "right-handed left trigger reads \"%s\"" % right_handed.get("left_trigger", "")
	if right_handed.get("right_trigger", "") != "fire both":
		return "right-handed right trigger reads \"%s\"" % right_handed.get("right_trigger", "")
	var left_handed: Dictionary = ControlLabels.for_layout(ThumbstickMapping.default_layout(), true)
	if left_handed.get("right_trigger", "") != "secondary":
		return "left-handed right trigger reads \"%s\"" % left_handed.get("right_trigger", "")
	if left_handed.get("left_trigger", "") != "fire both":
		return "left-handed left trigger reads \"%s\"" % left_handed.get("left_trigger", "")
	return ""


func test_an_open_menu_or_panel_keeps_the_trigger_from_firing() -> String:
	# The base, the shaft choice and the menus all hand the frame's values on
	# through `DevMenuWiring.neutral`, so the trigger keeps their meaning (#1538).
	var values: Dictionary = ControllerSampler.idle_values()
	values["left_trigger"] = 1.0
	values["right_trigger"] = 1.0
	for left_handed: bool in [false, true]:
		var mapping: ThumbstickMapping = ThumbstickMapping.new()
		mapping.left_handed = left_handed
		var input: ShipInput = ControllerSampler.map_values(mapping, DevMenuWiring.neutral(values))
		if input.fire_secondary or input.fire_primary:
			return "a held panel let a trigger fire (left_handed=%s)" % left_handed
	return ""
