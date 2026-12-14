extends RefCounted

## When the microphone goes out in co-op and what the grips fly meanwhile
## (MP-9, ARC-3, #2310), when the microphone may start, and where each other
## player's voice sits.


func _values(left_grip: float, right_grip: float, buttons: Dictionary = {}) -> Dictionary:
	return {"left_grip": left_grip, "right_grip": right_grip, "buttons": buttons}


func _flies(mapping: ThumbstickMapping, values: Dictionary) -> ShipInput:
	return mapping.map_controls(Vector2.ZERO, Vector2.ZERO, 0.0, 0.0, float(values["left_grip"]),
			float(values["right_grip"]), values["buttons"])


func test_both_grips_squeezed_talk_and_one_grip_does_not() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	hold.read(_values(0.9, 0.5), false)
	if not hold.talking:
		return "both grips past half way did not talk"
	hold = VoiceTalkHold.new()
	hold.read(_values(0.9, 0.49), false)
	if hold.talking:
		return "one grip short of half way talked"
	return ""


func test_an_uneven_squeeze_that_talks_flies_nothing_in_either_layout() -> String:
	var layouts: Dictionary[String, ThumbstickMapping] = {
		"default": ThumbstickMapping.new(),
		"paired": ThumbstickMapping.from_file(ThumbstickMapping.PAIRED_LAYOUT_FILE),
	}
	for name: String in layouts:
		if not layouts[name].error.is_empty():
			return "the %s layout did not load: %s" % [name, layouts[name].error]
		for squeeze: Array in [[1.0, 0.5], [0.5, 1.0], [0.9, 0.6]]:
			var hold: VoiceTalkHold = VoiceTalkHold.new()
			var flying: Dictionary = hold.read(_values(squeeze[0], squeeze[1]), false)
			var raw: ShipInput = _flies(layouts[name], _values(squeeze[0], squeeze[1]))
			var input: ShipInput = _flies(layouts[name], flying)
			if raw.turn_q == Vector3i.ZERO and raw.thrust_q == Vector3i.ZERO:
				return "test is wrong: %s at %s flies nothing even without talking" % [name, squeeze]
			if not hold.talking or input.turn_q != Vector3i.ZERO or input.thrust_q != Vector3i.ZERO:
				return "%s at %s: talking %s, turn %s, thrust %s" % [name, squeeze, hold.talking, input.turn_q, input.thrust_q]
	return ""


func test_a_grip_that_talked_flies_again_only_once_let_go() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	hold.read(_values(1.0, 1.0), false)
	var flying: Dictionary = hold.read(_values(0.0, 0.9), false)
	if hold.talking:
		return "still talking with the left grip let go"
	if float(flying["right_grip"]) != 0.0:
		return "the right grip, still held from talking, rolled the ship"
	hold.read(_values(0.0, 0.05), false)
	flying = hold.read(_values(0.0, 0.9), false)
	if hold.talking or float(flying["right_grip"]) != 0.9:
		return "a fresh right squeeze after letting go did not roll (%s)" % flying["right_grip"]
	return ""


func test_the_flat_builds_key_talks_and_leaves_the_grips_flying() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	var flying: Dictionary = hold.read(_values(0.7, 0.0, {VoiceTalkHold.KEYBOARD_BUTTON: true}), false)
	if not hold.talking:
		return "the talk key did not talk"
	if float(flying["left_grip"]) != 0.7:
		return "the talk key stopped the left grip rolling"
	return ""


func test_the_gripped_scheme_and_open_mic_always_talk_and_keep_the_grips() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	var flying: Dictionary = hold.read(_values(1.0, 1.0), true)
	if not hold.talking:
		return "the gripped scheme, whose grips hold the stick, had no open microphone"
	if float(flying["left_grip"]) != 1.0 or float(flying["right_grip"]) != 1.0:
		return "the gripped scheme lost its grips"
	hold.open_mic = true
	hold.read(_values(0.0, 0.0), false)
	if not hold.talking:
		return "open mic did not talk"
	return ""


func test_the_microphone_is_asked_for_on_the_first_talk_only() -> String:
	var asked: Array[int] = [0]
	var permission: VoiceMicPermission = VoiceMicPermission.new(func() -> bool: return false,
			func() -> bool:
				asked[0] += 1
				return false)
	if permission.allows(false) or asked[0] != 0:
		return "the microphone was asked for before the player talked"
	if permission.allows(true) or asked[0] != 1:
		return "the first talk asked %d times" % asked[0]
	permission.allows(true)
	if asked[0] != 1:
		return "a held talk asked again"
	permission.answered(VoiceMicPermission.ANDROID_PERMISSION, true)
	if not permission.allows(true):
		return "allowed, but the microphone may not start"
	return ""


func test_a_refusal_is_asked_again_on_the_next_talk() -> String:
	var asked: Array[int] = [0]
	var permission: VoiceMicPermission = VoiceMicPermission.new(func() -> bool: return false,
			func() -> bool:
				asked[0] += 1
				return false)
	permission.allows(true)
	permission.answered(VoiceMicPermission.ANDROID_PERMISSION, false)
	permission.allows(true)
	if asked[0] != 1:
		return "asked again while the same talk was held"
	permission.released()
	permission.allows(true)
	if asked[0] != 2 or permission.state != VoiceMicPermission.ASKED:
		return "a new talk after a refusal asked %d times, state %s" % [asked[0], permission.state]
	return ""


func test_an_allowed_system_needs_no_question() -> String:
	var permission: VoiceMicPermission = VoiceMicPermission.new(func() -> bool: return true,
			func() -> bool: return true)
	if not permission.allows(false) or permission.requests != 0:
		return "an allowed microphone was asked about"
	return ""


func test_each_voice_sits_where_its_ship_is_drawn() -> String:
	var before: ShipState = ShipState.new()
	before.position = Vector3(0, 0, 0)
	var after: ShipState = ShipState.new()
	after.position = Vector3(10, 0, 0)
	var still: ShipState = ShipState.new()
	still.position = Vector3(0, 5, 0)
	var ships: Array[int] = [2, 3]
	var places: Dictionary[int, Vector3] = VoiceWiring.voice_places(ships, [before, still] as Array[ShipState],
			[after, still] as Array[ShipState], 0.5)
	if places.size() != 2:
		return "%d voices placed for two ships" % places.size()
	var drawn: Vector3 = OtherShipsView.pose_between(before, after, 0.5).origin
	if not places[2].is_equal_approx(drawn):
		return "ship 2's voice at %s, its ship drawn at %s" % [places[2], drawn]
	if not places[3].is_equal_approx(Vector3(0, 5, 0)):
		return "ship 3's voice at %s, not at its ship" % places[3]
	return ""
