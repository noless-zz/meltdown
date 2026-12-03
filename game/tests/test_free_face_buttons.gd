extends RefCounted

## The free face buttons (decision record 0013, #1542, PLT-5, CMF-1, CMF-4).
## X, free since record 0011 (#1260), boosts again; the buttons 0013 left free
## are Y in the default layout, A in the paired layout (its lift pair is B and
## the right grip) and both Y and A in the gripped scheme. Since #1602 the
## headlight switch sits on each layout's free button and on Y in the gripped
## scheme, and on nothing else. Pressing one in flight changes neither the
## comfort preset nor any `ShipInput` field but the headlight switch, in either
## hand setting; left-handed mode frees each one's twin. The preset still
## changes through the menu's Comfort entry; `test_dev_menu_comfort.gd` covers
## that path.

const THUMBSTICK_FILES: Array[String] = [
	ThumbstickMapping.DEFAULT_LAYOUT_FILE, ThumbstickMapping.PAIRED_LAYOUT_FILE,
]
## Layout file -> the buttons it leaves free, right-handed.
const FREE_BUTTONS: Dictionary = {
	ThumbstickMapping.DEFAULT_LAYOUT_FILE: ["left_button_upper"],
	ThumbstickMapping.PAIRED_LAYOUT_FILE: ["right_button_lower"],
}
const GRIPPED_FREE_BUTTONS: Array[String] = ["left_button_upper", "right_button_lower"]
const GRIP: float = 1.0
## The one action a free button may carry (#1602).
const HEADLIGHT: String = "headlight"


## `control`, or its twin on the other hand when left-handed.
static func _for_hand(control: String, left_handed: bool) -> String:
	return ControlLabels.other_hand(control) if left_handed else control


## Every field the simulation reads from one tick's input but the headlight
## switch, for comparison.
static func _fields(input: ShipInput) -> String:
	return str([input.thrust_q, input.turn_q, input.afterburner, input.reset_to_start,
		input.fire_primary, input.slot_held, input.aim_q])


## Values with the sticks, grips and triggers part way, so a binding anywhere
## would show; poses too, so the gripped scheme flies.
static func _values(buttons: Dictionary) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values["left_stick"] = Vector2(0.3, 0.6)
	values["right_stick"] = Vector2(-0.4, 0.2)
	values["left_grip"] = GRIP
	values["right_grip"] = GRIP
	values["right_trigger"] = 0.8
	values["buttons"] = buttons
	var pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, -0.3))
	values[ControllerSampler.POSES] = {"left": pose, "right": pose}
	return values


static func _mode(name: String, left_handed: bool) -> String:
	return "%s%s" % [name, " left-handed" if left_handed else ""]


func test_shipped_layouts_bind_their_free_button_only_to_the_headlight() -> String:
	for path: String in THUMBSTICK_FILES:
		var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
		if mapping.error != "":
			return "%s rejected: %s" % [path, mapping.error]
		for free_button: String in FREE_BUTTONS[path]:
			for action: Variant in mapping.layout:
				if action == HEADLIGHT:
					if mapping.layout[action].keys() != [free_button]:
						return "%s binds the headlight to %s" % [path.get_file(), mapping.layout[action].keys()]
					continue
				var bindings: Dictionary = mapping.layout[action]
				if bindings.has(free_button) and not is_zero_approx(float(bindings[free_button])):
					return "%s binds %s to %s" % [path.get_file(), free_button, action]
	return ""


## Y carries only the headlight switch in the default layout: its file names
## it once, under `headlight`.
func test_the_default_layout_file_names_y_only_for_the_headlight() -> String:
	var text: String = FileAccess.get_file_as_string(ThumbstickMapping.DEFAULT_LAYOUT_FILE)
	if text.count("left_button_upper") != 1 or not text.contains('"headlight": {"left_button_upper": 1.0}'):
		return "thumbsticks_default.json names left_button_upper other than for the headlight"
	return ""


func test_pressing_a_free_button_changes_no_ship_input_in_any_thumbstick_layout() -> String:
	for path: String in THUMBSTICK_FILES:
		for left_handed: bool in [false, true]:
			for control: String in FREE_BUTTONS[path]:
				var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
				mapping.left_handed = left_handed
				var free_button: String = _for_hand(control, left_handed)
				var without: ShipInput = ControllerSampler.map_values(mapping, _values({}))
				var with_it: ShipInput = ControllerSampler.map_values(mapping, _values({free_button: true}))
				if _fields(with_it) != _fields(without):
					return "%s: %s changed the input from %s to %s" % [
						_mode(path.get_file(), left_handed), free_button, _fields(without), _fields(with_it)]
	return ""


func test_pressing_a_free_button_changes_no_ship_input_in_the_gripped_scheme() -> String:
	for left_handed: bool in [false, true]:
		for control: String in GRIPPED_FREE_BUTTONS:
			var thumbs: ThumbstickMapping = ThumbstickMapping.new()
			thumbs.left_handed = left_handed
			var free_button: String = _for_hand(control, left_handed)
			var plain: GrippedSampler = GrippedSampler.new()
			var pressed: GrippedSampler = GrippedSampler.new()
			var without: ShipInput = plain.map_values(_values({}), thumbs)
			var with_it: ShipInput = pressed.map_values(_values({free_button: true}), thumbs)
			if plain.afterburner_button() == free_button:
				return "%s: the afterburner sits on the free button" % _mode("gripped", left_handed)
			if _fields(with_it) != _fields(without):
				return "%s: %s changed the input from %s to %s" % [
					_mode("gripped", left_handed), free_button, _fields(without), _fields(with_it)]
	return ""


## Boost is one button everywhere (record 0013): X in both thumbstick layouts
## and in the gripped scheme, A in each when left-handed.
func test_boost_is_the_same_button_in_every_scheme() -> String:
	for left_handed: bool in [false, true]:
		var want: String = _for_hand("left_button_lower", left_handed)
		var gripped: GrippedSampler = GrippedSampler.new()
		gripped.mapping.left_handed = left_handed
		if gripped.afterburner_button() != want:
			return "%s boosts on %s, want %s" % [_mode("gripped", left_handed), gripped.afterburner_button(), want]
		for path: String in THUMBSTICK_FILES:
			var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
			mapping.left_handed = left_handed
			if mapping.physical_controls("afterburner") != [want]:
				return "%s boosts on %s, want %s" % [_mode(path.get_file(), left_handed),
					mapping.physical_controls("afterburner"), want]
	return ""


## Through the main scene, as a frame runs: the preset stays and the input
## handed to the session is the one a frame without Y hands it.
func test_pressing_y_in_flight_changes_neither_preset_nor_input() -> String:
	var scene: PackedScene = load("res://main.tscn") as PackedScene
	for left_handed: bool in [false, true]:
		var free_button: String = _for_hand("left_button_upper", left_handed)
		var results: Array[String] = []
		var numbers: Array[int] = []
		for press: bool in [false, true]:
			var main: Node = scene.instantiate()
			(main.get("mapping") as ThumbstickMapping).left_handed = left_handed
			var buttons: Dictionary = {free_button: true} if press else {}
			for i: int in 3:
				main.call("apply_controls", _values(buttons))
			results.append(_fields((main.get("input_source") as LatestInputSource).latest_input()))
			numbers.append(int((main.get("comfort") as ComfortWiring).number))
			main.free()
		if numbers[1] != numbers[0]:
			return "%s: Y moved the preset from %d to %d" % [_mode("main", left_handed), numbers[0], numbers[1]]
		if results[1] != results[0]:
			return "%s: Y changed the input from %s to %s" % [_mode("main", left_handed), results[0], results[1]]
	return ""
