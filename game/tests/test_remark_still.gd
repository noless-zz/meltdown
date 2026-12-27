extends RefCounted

## What `RemarkStill` holds back and gives back (#3154, PLT-5, CMF-8): both
## sticks and A, B, X and Y read neutral while a remark records and, each on its
## own, until let go after it; everything else passes as it is.

const PUSHED: Vector2 = Vector2(0.4, -0.9)


func _values() -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values["left_stick"] = PUSHED
	values["right_stick"] = PUSHED
	values["left_trigger"] = 0.7
	values["right_trigger"] = 1.0
	values["left_grip"] = 0.8
	values["right_grip"] = 0.9
	values[ControllerSampler.POSES] = {"left": Transform3D.IDENTITY}
	var buttons: Dictionary = {ControllerSampler.MENU_BUTTON: true}
	for button: String in RemarkStill.FACE_BUTTONS:
		buttons[button] = true
	values["buttons"] = buttons
	return values


func test_sticks_and_face_buttons_read_neutral_and_the_rest_passes() -> String:
	var given: Dictionary = _values()
	var got: Dictionary = RemarkStill.new().read(given, true)
	for stick: String in RemarkStill.STICKS:
		if got[stick] != Vector2.ZERO or given[stick] != PUSHED:
			return "%s reads %s, the sampled values now say %s" % [stick, got[stick], given[stick]]
	for button: String in RemarkStill.FACE_BUTTONS:
		if bool(got["buttons"][button]) or not bool(given["buttons"][button]):
			return "%s reads pressed, or the sampled values were changed" % button
	for control: String in ["left_trigger", "right_trigger", "left_grip", "right_grip", ControllerSampler.POSES]:
		if got[control] != given[control]:
			return "%s changed from %s to %s" % [control, given[control], got[control]]
	return "" if bool(got["buttons"][ControllerSampler.MENU_BUTTON]) else "the menu button was held back"


func test_each_control_counts_again_only_after_it_was_let_go() -> String:
	var still: RemarkStill = RemarkStill.new()
	still.read(_values(), true)
	var held: Dictionary = still.read(_values(), false)
	if held["left_stick"] != Vector2.ZERO or held["right_stick"] != Vector2.ZERO or bool(held["buttons"]["right_button_lower"]):
		return "a control still held after the remark counted: %s" % held
	var one_let_go: Dictionary = _values()
	one_let_go["left_stick"] = Vector2(0.05, 0.05)  # Inside the dead zone: let go.
	one_let_go["buttons"]["right_button_lower"] = false
	still.read(one_let_go, false)
	var got: Dictionary = still.read(_values(), false)
	if got["left_stick"] != PUSHED or not bool(got["buttons"]["right_button_lower"]):
		return "a control let go and pressed again does not count: %s" % got
	if got["right_stick"] != Vector2.ZERO or bool(got["buttons"]["left_button_upper"]):
		return "letting one control go gave another back: %s" % got
	return ""


func test_with_nothing_held_back_the_values_pass_untouched() -> String:
	var still: RemarkStill = RemarkStill.new()
	var values: Dictionary = _values()
	if not is_same(still.read(values, false), values):
		return "the values were copied before any remark"
	still.read(ControllerSampler.idle_values(), true)
	still.read(ControllerSampler.idle_values(), false)
	if not is_same(still.read(values, false), values):
		return "sticks at rest as the remark ended were held back"
	return ""


## A worn stick rests off centre; its player widens the layout's dead zone. It must not stay dead.
func test_a_stick_resting_inside_a_wider_dead_zone_is_let_go() -> String:
	var still: RemarkStill = RemarkStill.new()
	still.mapping = ThumbstickMapping.new()
	still.mapping.stick_dead_zone = 0.3
	still.read(_values(), true)
	var worn: Dictionary = ControllerSampler.idle_values()
	worn["left_stick"] = Vector2(0.25, 0.0)
	still.read(worn, false)
	return "" if still.read(_values(), false)["left_stick"] == PUSHED else "the worn stick stayed dead after the remark"
