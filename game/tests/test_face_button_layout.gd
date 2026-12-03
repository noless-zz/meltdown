extends RefCounted

## The face buttons after the owner's 2026-11-28 change (#1542, decision record
## 0013, PLT-5, FLT-1, FLT-2): up on B, down on A, boost on X and Y free of
## flight, since #1602 the headlight switch; left-handed mode swaps each with
## its twin (up on Y, down on X, boost on A, the switch on B). The paired layout keeps its own lift and roll pairs and boosts on
## the same button. Read from each layout file, so a remap in data cannot
## drift from the record.

const Z: Vector2 = Vector2.ZERO
const LAYOUT_FILES: Array[String] = [
	ThumbstickMapping.DEFAULT_LAYOUT_FILE, ThumbstickMapping.PAIRED_LAYOUT_FILE,
]
## Right-handed button -> the action it should give in the default layout:
## [thrust y, afterburner].
const DEFAULT_BUTTONS: Dictionary = {
	"right_button_upper": [1, false],
	"right_button_lower": [-1, false],
	"left_button_lower": [0, true],
	"left_button_upper": [0, false],
}


func _mapping(path: String, left_handed: bool) -> ThumbstickMapping:
	var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
	mapping.left_handed = left_handed
	return mapping


func _press(mapping: ThumbstickMapping, control: String) -> ShipInput:
	return mapping.map_controls(Z, Z, 0.0, 0.0, 0.0, 0.0, {control: true})


func _mode(path: String, left_handed: bool) -> String:
	return "%s%s" % [path.get_file(), " left-handed" if left_handed else ""]


func _for_hand(control: String, left_handed: bool) -> String:
	return ControlLabels.other_hand(control) if left_handed else control


func test_layout_files_load() -> String:
	for path: String in LAYOUT_FILES:
		var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
		if mapping.error != "":
			return "%s rejected: %s" % [path, mapping.error]
	return ""


func test_the_built_in_default_equals_its_file() -> String:
	var file: ThumbstickMapping = ThumbstickMapping.from_file(ThumbstickMapping.DEFAULT_LAYOUT_FILE)
	if file.layout != ThumbstickMapping.default_layout():
		return "thumbsticks_default.json and default_layout() differ"
	return ""


func test_up_is_on_b_and_y_when_left_handed_in_every_layout() -> String:
	for path: String in LAYOUT_FILES:
		for left_handed: bool in [false, true]:
			var up_button: String = _for_hand("right_button_upper", left_handed)
			var lift: int = _press(_mapping(path, left_handed), up_button).thrust_q.y
			if lift != ShipInput.SCALE:
				return "%s: %s should lift up, got %d" % [_mode(path, left_handed), up_button, lift]
	return ""


## Every face button of the default layout in each hand mode: B up, A down,
## X boost and Y nothing; mirrored, Y up, X down, A boost and B nothing.
func test_each_default_button_gives_its_action_in_each_hand_mode() -> String:
	var path: String = ThumbstickMapping.DEFAULT_LAYOUT_FILE
	for left_handed: bool in [false, true]:
		var mapping: ThumbstickMapping = _mapping(path, left_handed)
		for control: String in DEFAULT_BUTTONS:
			var button: String = _for_hand(control, left_handed)
			var input: ShipInput = _press(mapping, button)
			var want_lift: int = int(DEFAULT_BUTTONS[control][0]) * ShipInput.SCALE
			var want_boost: bool = DEFAULT_BUTTONS[control][1]
			# Boost alone gives full forward thrust (record 0004); nothing else moves.
			var want_thrust: Vector3i = Vector3i(0, want_lift, -ShipInput.SCALE if want_boost else 0)
			if input.thrust_q != want_thrust or input.afterburner != want_boost \
					or input.turn_q != Vector3i.ZERO or input.fire_primary or input.slot_held:
				return "%s: %s gave thrust %s, boost %s; want %s, %s" % [_mode(path, left_handed),
					button, input.thrust_q, input.afterburner, want_thrust, want_boost]
	return ""


## Up and down sit together under one thumb: the right, or the
## left when left-handed.
func test_up_and_down_share_one_hand_in_the_default_layout() -> String:
	for left_handed: bool in [false, true]:
		var mapping: ThumbstickMapping = _mapping(ThumbstickMapping.DEFAULT_LAYOUT_FILE, left_handed)
		var hand: String = "left_" if left_handed else "right_"
		var controls: Array[String] = mapping.physical_controls("lift")
		if controls.size() != 2 or not (controls.has(hand + "button_upper")
				and controls.has(hand + "button_lower")):
			return "%s: lift should be on %sbutton_upper and _lower only, got %s" % [
				_mode(ThumbstickMapping.DEFAULT_LAYOUT_FILE, left_handed), hand, controls]
	return ""


func test_boost_is_on_x_and_a_when_left_handed_in_every_layout() -> String:
	for path: String in LAYOUT_FILES:
		for left_handed: bool in [false, true]:
			var mapping: ThumbstickMapping = _mapping(path, left_handed)
			var boost_button: String = _for_hand("left_button_lower", left_handed)
			var input: ShipInput = _press(mapping, boost_button)
			if not input.afterburner or input.thrust_q != Vector3i(0, 0, -ShipInput.SCALE):
				return "%s: %s should boost at full forward thrust, got %s" % [
					_mode(path, left_handed), boost_button, input.thrust_q]
			if mapping.physical_controls("afterburner") != [boost_button]:
				return "%s: boost should be on %s only, got %s" % [
					_mode(path, left_handed), boost_button, mapping.physical_controls("afterburner")]
	return ""


## Record 0004's rules, on the new button: boost raises a part-way stick to
## full, and a stick pulled back keeps its reverse thrust with the burner on.
func test_boost_rules_of_0004_hold_on_x_in_every_layout() -> String:
	for path: String in LAYOUT_FILES:
		for left_handed: bool in [false, true]:
			var mapping: ThumbstickMapping = _mapping(path, left_handed)
			var boost: Dictionary = {_for_hand("left_button_lower", left_handed): true}
			# The flying stick is the left one, or the right one when left-handed.
			var part: Vector2 = Vector2(0.0, 0.4)
			var back: Vector2 = Vector2(0.0, -1.0)
			var forward: ShipInput = mapping.map_controls(Z, part, 0.0, 0.0, 0.0, 0.0, boost) \
				if left_handed else mapping.map_controls(part, Z, 0.0, 0.0, 0.0, 0.0, boost)
			if forward.thrust_q.z != -ShipInput.SCALE:
				return "%s: boost should raise part forward to full, got %d" % [
					_mode(path, left_handed), forward.thrust_q.z]
			var reverse: ShipInput = mapping.map_controls(Z, back, 0.0, 0.0, 0.0, 0.0, boost) \
				if left_handed else mapping.map_controls(back, Z, 0.0, 0.0, 0.0, 0.0, boost)
			if reverse.thrust_q.z != ShipInput.SCALE or not reverse.afterburner:
				return "%s: a stick pulled back should win over boost with the burner on, got %s, %s" % [
					_mode(path, left_handed), reverse.thrust_q, reverse.afterburner]
	return ""


## The paired layout's own pairs are untouched by record 0013: B up and the
## right grip down, Y roll left and the left grip roll right.
func test_paired_lift_and_roll_pairs_stay() -> String:
	var path: String = ThumbstickMapping.PAIRED_LAYOUT_FILE
	for left_handed: bool in [false, true]:
		var mapping: ThumbstickMapping = _mapping(path, left_handed)
		var roll_button: String = _for_hand("left_button_upper", left_handed)
		var roll: int = _press(mapping, roll_button).turn_q.z
		if roll <= 0:
			return "%s: %s should roll left, got %d" % [_mode(path, left_handed), roll_button, roll]
		var grip_down: ShipInput = mapping.map_controls(Z, Z, 0.0, 0.0, 1.0, 0.0) if left_handed \
			else mapping.map_controls(Z, Z, 0.0, 0.0, 0.0, 1.0)
		if grip_down.thrust_q.y != -ShipInput.SCALE:
			return "%s: the lift hand's grip should move down, got %d" % [
				_mode(path, left_handed), grip_down.thrust_q.y]
		var lower: ShipInput = _press(mapping, _for_hand("right_button_lower", left_handed))
		if lower.thrust_q != Vector3i.ZERO or lower.turn_q != Vector3i.ZERO or lower.afterburner:
			return "%s: the lift hand's lower button is free in the paired layout" % _mode(path, left_handed)
	return ""


## The four face buttons are labelled: up, down and boost as record 0013 puts
## them, and the button it left free names the headlight switch (#1602).
func test_labels_name_the_four_face_buttons() -> String:
	var light: String = ControlLabels.WORDS["headlight"][1]
	for left_handed: bool in [false, true]:
		var labels: Dictionary = ControlLabels.for_layout(ThumbstickMapping.default_layout(), left_handed)
		var want: Dictionary = {
			"right_button_upper": light if left_handed else "up",
			"right_button_lower": "boost" if left_handed else "down",
			"left_button_lower": "down" if left_handed else "boost",
			"left_button_upper": "up" if left_handed else light,
		}
		for control: String in want:
			if str(labels.get(control, "")) != want[control]:
				return "%s: %s reads '%s', want '%s'" % [
					"left-handed" if left_handed else "right-handed", control,
					labels.get(control, ""), want[control]]
	return ""


## The keys the player uses do not change: F down, R up, Shift boost.
func test_keyboard_keys_keep_their_actions() -> String:
	var keyboard: KeyboardSampler = KeyboardSampler.new()
	var mapping: ThumbstickMapping = ThumbstickMapping.from_file(ThumbstickMapping.DEFAULT_LAYOUT_FILE)
	var down: ShipInput = ControllerSampler.map_values(mapping, keyboard.sample([KEY_F]))
	var up: ShipInput = ControllerSampler.map_values(mapping, keyboard.sample([KEY_R]))
	var boost: ShipInput = ControllerSampler.map_values(mapping, keyboard.sample([KEY_SHIFT]))
	if down.thrust_q.y != -ShipInput.SCALE or up.thrust_q.y != ShipInput.SCALE:
		return "F / R should move down / up, got %d / %d" % [down.thrust_q.y, up.thrust_q.y]
	if down.afterburner or up.afterburner:
		return "F and R should not boost"
	if not boost.afterburner or boost.thrust_q != Vector3i(0, 0, -ShipInput.SCALE):
		return "Shift should boost at full forward thrust, got %s" % boost.thrust_q
	return ""


## The keys press the buttons record 0013 names: F is A, R is B, Shift is X.
func test_keyboard_keys_press_the_buttons_of_0013() -> String:
	var bindings: Dictionary[int, Array] = KeyboardSampler.default_bindings()
	var want: Dictionary = {
		KEY_F: "right_button_lower", KEY_R: "right_button_upper", KEY_SHIFT: "left_button_lower",
	}
	for key: int in want:
		if str(bindings[key][0]) != want[key]:
			return "%s presses %s, want %s" % [OS.get_keycode_string(key), bindings[key][0], want[key]]
	return ""
