extends RefCounted

## When the control room comes and goes (#3198, MP-1, CMF-3, CMF-8, PLT-5, ARC-4):
## its file, its two opacities and what the controls ask for.

const DT: float = 0.1
const RULES: Dictionary = {"after_seconds": 2.0, "fade_seconds": 0.5, "stick_on": 0.7, "stick_off": 0.3}
const A: String = "right_button_lower"


## Runs `fade` for `seconds`. "" or what broke: the room outside the dark, or both moving at once.
static func _run(fade: WatchFade, seconds: float, due: bool = true, reading: bool = true, screen_up: bool = false,
		screen_dark: float = 0.0) -> String:
	for frame: int in roundi(seconds / DT):
		var dark: float = fade.dark
		var room: float = fade.room
		fade.advance(DT, due, reading, screen_up, screen_dark)
		if fade.room > 0.0 and fade.dark < 1.0:
			return "the room showed at %.2f in a view %.2f dark" % [fade.room, fade.dark]
		if fade.dark != dark and fade.room != room:
			return "the dark and the room moved in one frame"
	return ""


func test_the_shipped_file_matches_the_fallback_and_a_bad_one_is_refused() -> String:
	var shipped: String = FileAccess.get_file_as_string(WatchRules.DEFAULT_FILE)
	if WatchRules.parse(shipped) != WatchRules.FALLBACK:
		return "the shipped file gives %s" % WatchRules.parse(shipped)
	var bad: Array[Array] = [["after_seconds", 0.5], ["fade_seconds", true], ["stick_on", "far"], ["stick_off", 0.7],
		["extra", 1.0]]
	for each: Array in bad:
		var data: Dictionary = JSON.parse_string(shipped)
		data[each[0]] = each[1]
		var error: String = WatchRules.parse(JSON.stringify(data)).get("error", "")
		if not error.contains(each[0]):
			return "%s = %s gave \"%s\"" % [each[0], each[1], error]
	return "" if WatchRules.parse("{}").has("error") and WatchRules.parse("[").has("error") else "an empty file was taken"


func test_it_comes_by_itself_after_the_words_and_a_press_goes_back_for_good() -> String:
	var fade: WatchFade = WatchFade.new(RULES)
	var problem: String = _run(fade, 1.9)
	if problem != "" or fade.up():
		return "the words did not stand for two seconds %s" % problem
	problem = _run(fade, 1.3)
	if problem != "" or fade.room < 1.0:
		return "after the words the room is at %.2f %s" % [fade.room, problem]
	fade.toggle()
	problem = _run(fade, 1.3)
	if problem != "" or fade.up():
		return "a press left the view %.2f dark %s" % [fade.dark, problem]
	problem = _run(fade, 10.0)
	if fade.up():
		return "the room came back without a press"
	fade.toggle()
	problem = _run(fade, 1.2)
	return "" if problem == "" and fade.room >= 1.0 else "a second press did not bring it back %s" % problem


func test_a_press_need_not_wait_and_an_open_menu_stops_the_clock() -> String:
	var fade: WatchFade = WatchFade.new(RULES)
	_run(fade, 10.0, true, false)
	if fade.up():
		return "the room came while the menu was open"
	fade.toggle()
	_run(fade, 1.2)
	return "" if fade.room >= 1.0 else "a press during the words did not bring the room"


func test_it_goes_while_nobody_can_be_watched_and_comes_back() -> String:
	var fade: WatchFade = WatchFade.new(RULES)
	_run(fade, 4.0)
	var problem: String = _run(fade, 1.3, false)
	if problem != "" or fade.up():
		return "with nobody to watch the view is %.2f dark %s" % [fade.dark, problem]
	_run(fade, 1.2)
	return "" if fade.room >= 1.0 else "it did not come back when somebody could be watched again"


func test_a_level_that_ends_is_one_dark() -> String:
	var fade: WatchFade = WatchFade.new(RULES)
	_run(fade, 4.0)
	# The end screen darkens over one second from the frame the level ends.
	for frame: int in 12:
		var screen: float = minf(frame * DT, 1.0)
		var problem: String = _run(fade, DT, false, true, true, screen)
		if problem != "" or maxf(fade.dark, screen) < 1.0:
			return "%.1f s after the end the view is %.2f dark %s" % [frame * DT, maxf(fade.dark, screen), problem]
	return "" if not fade.up() and fade.room == 0.0 else "it never handed the dark over"


func test_a_view_already_dark_goes_straight_to_the_room() -> String:
	var fade: WatchFade = WatchFade.new(RULES)
	fade.toggle()
	_run(fade, DT * 2.0, true, true, true, 1.0)
	if fade.room <= 0.0:
		return "in the dark of the lost screen it darkened a second time"
	fade.drop()
	return "" if not fade.up() and fade.room == 0.0 and not fade.wanted else "a drop left something of it"


func test_the_controls_ask_once_and_never_for_what_was_held_before() -> String:
	var controls: WatchControls = WatchControls.new(RULES)
	var held: Dictionary = {"buttons": {A: true}, "left_stick": Vector2(0.0, 1.0)}
	controls.read(held, AimHand.RIGHT)
	if controls.pressed or controls.step != Vector2i.ZERO:
		return "a button and a stick held from the flight counted"
	controls.read({}, AimHand.RIGHT)
	var asked: Array[Vector2i] = []
	for stick: Vector2 in [Vector2(0.9, 0.2), Vector2(1.0, 0.0), Vector2(0.5, 0.0), Vector2(0.9, 0.0), Vector2(0.1, 0.0),
			Vector2(-0.8, 0.3), Vector2.ZERO, Vector2(0.2, 0.9), Vector2.ZERO, Vector2(0.0, -0.9), Vector2.ZERO,
			Vector2(0.6, 0.0)]:
		controls.read({"right_stick": stick}, AimHand.RIGHT)
		if controls.step != Vector2i.ZERO:
			asked.append(controls.step)
	if asked != [Vector2i.RIGHT, Vector2i.LEFT, Vector2i(0, 1), Vector2i(0, -1)]:
		return "the stick asked for %s" % [asked]
	controls.read({"left_stick": Vector2(1.0, 0.0), "buttons": {A: true}}, AimHand.RIGHT)
	if controls.step != Vector2i.RIGHT or not controls.pressed:
		return "the left stick or the press was not read"
	controls.read({"buttons": {A: true}}, AimHand.RIGHT)
	if controls.pressed:
		return "a held button pressed twice"
	controls.read({}, AimHand.LEFT)
	controls.read({"buttons": {A: true}}, AimHand.LEFT)
	return "a left-handed pilot confirmed with A" if controls.pressed else ""


func test_in_the_room_only_the_menu_button_and_the_grips_pass() -> String:
	var kept: Dictionary = WatchControls.kept({"left_stick": Vector2.ONE, "right_trigger": 1.0, "left_grip": 0.8,
		"right_grip": 0.9, "buttons": {A: true, ResetHold.BUTTON: true}})
	var wanted: Dictionary = ControllerSampler.idle_values()
	wanted["left_grip"] = 0.8
	wanted["right_grip"] = 0.9
	wanted["buttons"] = {ResetHold.BUTTON: true}
	return "" if kept == wanted else "in the room %s passed" % kept
