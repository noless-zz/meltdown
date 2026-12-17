extends RefCounted

## The remark control (#2548, DEV-7, ARC-3, MP-9): both stick clicks held
## together record and fly nothing; one click alone still does its own job,
## a moment late at most; the grips are never touched, so co-op talk works
## while a remark records.

const LEFT: String = "left_stick_click"
const RIGHT: String = "right_stick_click"


func _values(buttons: Dictionary, grips: float = 0.0) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	values["left_grip"] = grips
	values["right_grip"] = grips
	return values


func _pressed(values: Dictionary, button: String) -> bool:
	return bool((values.get("buttons", {}) as Dictionary).get(button, false))


func _same_input(a: ShipInput, b: ShipInput) -> bool:
	return a.thrust_q == b.thrust_q and a.turn_q == b.turn_q and a.afterburner == b.afterburner \
			and a.fire_primary == b.fire_primary and a.fire_secondary == b.fire_secondary \
			and a.headlight_toggle == b.headlight_toggle and a.slot_held == b.slot_held \
			and a.slot_choice == b.slot_choice and a.reset_to_start == b.reset_to_start


func test_the_shipped_rules_load_and_name_both_stick_clicks() -> String:
	var rules: RemarkRules = RemarkRules.new()
	if rules.error != "":
		return rules.error
	if rules.chord != [LEFT, RIGHT] or rules.keyboard_key != KEY_N:
		return "chord %s, key %s" % [rules.chord, OS.get_keycode_string(rules.keyboard_key)]
	return ""


func test_a_rules_file_with_a_bad_chord_is_rejected() -> String:
	var path: String = "user://test_remark_rules.json"
	var data: Dictionary = RemarkRules.FALLBACK.duplicate(true)
	data["chord"] = [LEFT, "left_grip"]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var rules: RemarkRules = RemarkRules.new(path)
	DirAccess.remove_absolute(path)
	if not rules.error.contains("chord"):
		return "a grip in the chord was accepted: '%s'" % rules.error
	return ""


func test_both_clicks_record_and_fly_nothing_in_either_layout() -> String:
	for layout: String in [ThumbstickMapping.DEFAULT_LAYOUT_FILE, ThumbstickMapping.PAIRED_LAYOUT_FILE]:
		var mapping: ThumbstickMapping = ThumbstickMapping.from_file(layout)
		if mapping.error != "":
			return "%s: %s" % [layout, mapping.error]
		var hold: RemarkHold = RemarkHold.new()
		var idle: ShipInput = ControllerSampler.map_values(mapping, _values({}))
		var raw: ShipInput = ControllerSampler.map_values(mapping, _values({LEFT: true, RIGHT: true}))
		if _same_input(raw, idle):
			return "test is wrong: both stick clicks fly nothing in %s even without the hold" % layout
		var frames: Array[Dictionary] = [{LEFT: true}, {LEFT: true, RIGHT: true}, {LEFT: true, RIGHT: true}, {RIGHT: true}]
		for index: int in frames.size():
			var flying: Dictionary = hold.read(_values(frames[index]), 0.01 * index)
			if _pressed(flying, LEFT) or _pressed(flying, RIGHT):
				return "%s frame %d: a chord click reached the flight controls" % [layout, index]
			if not _same_input(ControllerSampler.map_values(mapping, flying), idle):
				return "%s frame %d: the chord flew something" % [layout, index]
		if not hold.recording:
			return "%s: the chord with one thumb still down stopped recording" % layout
		hold.read(_values({}), 0.1)
		if hold.recording:
			return "%s: still recording with both clicks let go" % layout
	return ""


func test_the_left_click_alone_reaches_the_map_and_labels_once_and_whole() -> String:
	var hold: RemarkHold = RemarkHold.new()
	var map_click: ClickHold = ClickHold.new()
	var clicks: int = 0
	var now: float = 0.0
	for down: bool in [true, true, false, false]:
		var flying: Dictionary = hold.read(_values({LEFT: down}), now)
		map_click.feed(_pressed(flying, LEFT), now)
		clicks += 1 if map_click.short_click_released() else 0
		now += 1.0 / 72.0
	if hold.recording:
		return "a single click recorded a remark"
	if clicks != 1:
		return "a quick left click toggled the map %d times, not once" % clicks
	return ""


func test_a_click_held_past_the_window_flies_as_itself_and_forms_no_chord() -> String:
	var hold: RemarkHold = RemarkHold.new()
	var window: float = RemarkRules.new().chord_window_seconds
	var flying: Dictionary = hold.read(_values({RIGHT: true}), 0.0)
	if _pressed(flying, RIGHT):
		return "the right click flew before its window ran out"
	flying = hold.read(_values({RIGHT: true}), window + 0.01)
	if not _pressed(flying, RIGHT):
		return "the right click held past the window did not fly"
	flying = hold.read(_values({LEFT: true, RIGHT: true}), window + 0.1)
	if hold.recording or not _pressed(flying, LEFT) or not _pressed(flying, RIGHT):
		return "a late left click turned a long right press into a remark"
	hold.read(_values({}), window + 0.2)
	hold.read(_values({LEFT: true, RIGHT: true}), window + 0.3)
	if not hold.recording:
		return "a fresh chord after letting go did not record"
	return ""


func test_co_op_talk_still_works_while_a_remark_records() -> String:
	var hold: RemarkHold = RemarkHold.new()
	var talk: VoiceTalkHold = VoiceTalkHold.new()
	hold.read(_values({LEFT: true}, 1.0), 0.0)
	var flying: Dictionary = hold.read(_values({LEFT: true, RIGHT: true}, 1.0), 0.02)
	talk.read(flying, false)
	if not hold.recording or not talk.talking:
		return "remark %s, talking %s with both grips and both clicks held" % [hold.recording, talk.talking]
	if float(flying["left_grip"]) != 1.0 or float(flying["right_grip"]) != 1.0:
		return "the remark hold changed the grips"
	return ""


func test_the_flat_builds_key_records() -> String:
	var hold: RemarkHold = RemarkHold.new()
	hold.read(_values({RemarkHold.KEYBOARD_BUTTON: true}), 0.0)
	if not hold.recording:
		return "the remark key did not record"
	return ""
