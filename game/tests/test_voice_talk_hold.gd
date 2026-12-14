extends RefCounted

## When the microphone goes out in co-op (MP-9, #2310) and where each other
## player's voice sits.


func _values(left_grip: float, right_grip: float, buttons: Dictionary = {}) -> Dictionary:
	return {"left_grip": left_grip, "right_grip": right_grip, "buttons": buttons}


func test_both_grips_squeezed_talk() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	if not hold.is_talking(_values(0.9, 0.6), false):
		return "both grips squeezed did not talk"
	if hold.is_talking(_values(0.9, 0.2), false):
		return "one grip alone talked; it only rolls"
	if hold.is_talking(_values(0.0, 0.0), false):
		return "nothing held talked"
	return ""


func test_both_grips_held_roll_nowhere_so_talking_flies_nothing_new() -> String:
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	var input: ShipInput = mapping.map_controls(Vector2.ZERO, Vector2.ZERO, 0.0, 0.0, 1.0, 1.0, {})
	if input.turn_q != Vector3i.ZERO:
		return "both grips held turned the ship: %s" % input.turn_q
	return ""


func test_the_flat_builds_key_talks() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	if not hold.is_talking(_values(0.0, 0.0, {VoiceTalkHold.KEYBOARD_BUTTON: true}), false):
		return "the talk key did not talk"
	return ""


func test_the_gripped_scheme_and_open_mic_always_talk() -> String:
	var hold: VoiceTalkHold = VoiceTalkHold.new()
	if not hold.is_talking(_values(0.0, 0.0), true):
		return "the gripped scheme, whose grips hold the stick, had no open microphone"
	hold.open_mic = true
	if not hold.is_talking(_values(0.0, 0.0), false):
		return "open mic did not talk"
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
