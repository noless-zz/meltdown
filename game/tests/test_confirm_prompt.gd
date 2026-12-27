extends RefCounted

## The headset prompts name the pointing hand's confirm button (#1573, PLT-5,
## ARC-4, RUN-7): A right-handed, X left-handed, filled into the data words by
## `ConfirmPrompt`. Right-handed they read exactly as before; the flat prompts
## are untouched.

const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]
const LETTER: Dictionary[String, String] = {AimHand.RIGHT: "A", AimHand.LEFT: "X"}
## The headset prompts as they read before #1573, right-handed.
const ESCAPE_RIGHT: String = "Press A to fly again"
const BASE_RIGHT: String = "Press A: return to base"
const NEXT_SHAFT_RIGHT: String = "Press A: choose the next shaft"
const DESTROYED_RIGHT: String = "Press A to restart"
const SHAFT_RIGHT: String = "Stick: choose    A: fly"
const SHAFTS: Array[String] = ["deep", "hot", "steady"]


static func _rig(hand: String) -> Node3D:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = hand == AimHand.LEFT
	rig.set("mapping", mapping)
	return rig


## `right` as it reads for `hand`: the A swapped for that hand's letter.
static func _for(right: String, hand: String) -> String:
	return right.replace("A", LETTER[hand]) if hand == AimHand.LEFT else right


func test_the_helper_names_a_right_handed_and_x_left_handed() -> String:
	if ConfirmPrompt.button_name(AimHand.RIGHT) != "A" or ConfirmPrompt.button_name(AimHand.LEFT) != "X":
		return "buttons named %s and %s" % [ConfirmPrompt.button_name(AimHand.RIGHT),
			ConfirmPrompt.button_name(AimHand.LEFT)]
	if ConfirmPrompt.fill("Press {confirm}, then {confirm}", AimHand.LEFT) != "Press X, then X":
		return "every tag is not filled in"
	if ConfirmPrompt.fill("Press Enter", AimHand.LEFT) != "Press Enter":
		return "a text without the tag changed"
	if ConfirmPrompt.fill_for_rig("{confirm}", null) != "A":
		return "without a rig the prompt does not name A"
	return ""


func test_the_helper_follows_the_rigs_hand_mode() -> String:
	var problem: String = ""
	for hand: String in HANDS:
		var rig: Node3D = _rig(hand)
		var shown: String = ConfirmPrompt.fill_for_rig("{confirm}", rig)
		rig.free()
		if shown != LETTER[hand]:
			problem = "the %s-handed rig names %s" % [hand, shown]
	return problem


func test_the_shipped_prompts_carry_the_tag_and_read_as_before_right_handed() -> String:
	var texts: Dictionary[String, Array] = {
		"escape_screen.json prompt_xr": [EscapeScreenLook.load_file()["prompt_xr"], ESCAPE_RIGHT],
		"end_screen_lists.json base_prompt_xr": [EndScreenListsLook.load_file()["base_prompt_xr"], BASE_RIGHT],
		"end_screen_lists.json shaft_prompt_xr": [EndScreenListsLook.load_file()["shaft_prompt_xr"], NEXT_SHAFT_RIGHT],
		"shaft_panel.json prompt_xr": [ShaftPanelLook.load_file()["prompt_xr"], SHAFT_RIGHT],
		"DestroyedScreen.PROMPT_XR": [DestroyedScreen.PROMPT_XR, DESTROYED_RIGHT],
	}
	for name: String in texts:
		var text: String = texts[name][0]
		if not text.contains(ConfirmPrompt.TAG):
			return "%s '%s' does not name the button through %s" % [name, text, ConfirmPrompt.TAG]
		for hand: String in HANDS:
			var wanted: String = _for(texts[name][1], hand)
			if ConfirmPrompt.fill(text, hand) != wanted:
				return "%s reads '%s' %s-handed, not '%s'" % [name, ConfirmPrompt.fill(text, hand), hand, wanted]
	return ""


func test_the_flat_prompts_are_unchanged() -> String:
	if EscapeScreenLook.load_file()["prompt_flat"] != "Press Enter to fly again" \
			or EndScreenListsLook.load_file()["base_prompt_flat"] != "Press Enter: return to base" \
			or DestroyedScreen.PROMPT_FLAT != "Press Enter to restart" \
			or not (ShaftPanelLook.load_file()["prompt_flat"] as String).contains("Up / Down"):
		return "a flat prompt changed"
	return ""


func test_a_headset_prompt_without_the_tag_is_rejected() -> String:
	var files: Dictionary[String, Array] = {
		"res://xr/escape_screen.json": ["prompt_xr", EscapeScreenLook.parse],
		"res://xr/end_screen_lists.json": ["base_prompt_xr", EndScreenListsLook.parse],
		"res://xr/shaft_panel.json": ["prompt_xr", ShaftPanelLook.parse],
	}
	for path: String in files:
		var key: String = files[path][0]
		var parse: Callable = files[path][1]
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		if (parse.call(JSON.stringify(data)) as Dictionary).has("error"):
			return "%s is rejected as shipped" % path
		data[key] = "Press A"
		var error: String = (parse.call(JSON.stringify(data)) as Dictionary).get("error", "")
		if not error.contains(key):
			return "%s with a fixed button in %s gives '%s'" % [path, key, error]
	return ""


func test_the_base_prompt_names_the_hands_button() -> String:
	var lists: EndScreenLists = EndScreenLists.new()
	for hand: String in HANDS:
		if lists.base_prompt(true, hand) != _for(BASE_RIGHT, hand):
			return "%s-handed base prompt '%s'" % [hand, lists.base_prompt(true, hand)]
		if lists.base_prompt(false, hand) != "Press Enter: return to base":
			return "the flat base prompt changed %s-handed" % hand
	return ""


func test_each_screen_under_a_rig_names_the_hands_button() -> String:
	var problem: String = ""
	for hand: String in HANDS:
		var rig: Node3D = _rig(hand)
		problem = _check_screens(rig, hand)
		rig.free()
		if problem != "":
			break
	return problem


func _check_screens(rig: Node3D, hand: String) -> String:
	var escape: EscapeScreen = EscapeScreen.new()
	var destroyed: DestroyedScreen = DestroyedScreen.new()
	var panel: ShaftPanel = ShaftPanel.new()
	for screen: Node3D in [escape, destroyed, panel]:
		rig.add_child(screen)
	escape.show_state(true, true, 30.0, true)
	destroyed.show_state(true, true, true)
	var run: RunWiring = RunWiring.new(12345, null, func() -> int: return 77, "")
	panel.show_model(ShaftPanelModel.build(SHAFTS, run.shafts, ShaftPanelLook.FALLBACK), true)
	var shown: Dictionary[String, Array] = {
		"escape": [escape.prompt_text(), ESCAPE_RIGHT],
		"destroyed": [destroyed.prompt_text(), DESTROYED_RIGHT],
		"shaft panel": [panel.prompt_text(), SHAFT_RIGHT],
	}
	for name: String in shown:
		if shown[name][0] != _for(shown[name][1], hand):
			return "the %s screen reads '%s' %s-handed" % [name, shown[name][0], hand]
	escape.show_state(true, true, 30.0, false)
	destroyed.show_state(true, true, false)
	if escape.prompt_text() != "Press Enter to fly again" or destroyed.prompt_text() != "Press Enter to restart":
		return "the flat prompts read '%s' and '%s'" % [escape.prompt_text(), destroyed.prompt_text()]
	return ""
