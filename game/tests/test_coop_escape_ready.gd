extends RefCounted

## The rule by which a co-op team leaves the escape screen (#3152, decision record
## 0024, MP-1), without a network, and its two packets.

const WAIT: int = 10000
const LEAD: int = CoopEscapeReady.LEAD_MSEC
const Stand: Dictionary = CoopEscapeReady.Stand


static func _pressed(ships: Array[int]) -> CoopEscapeReady:
	var ready: CoopEscapeReady = CoopEscapeReady.new()
	for ship: int in ships:
		ready.press(ship)
	return ready


func test_everyone_goes_on_once_all_have_pressed() -> String:
	var ready: CoopEscapeReady = _pressed([])
	ready.count([0, 1, 2], 0)
	if ready.over or ready.seconds_left != -1 or ready.stand != Stand.TOGETHER:
		return "the wait runs before anyone pressed"
	ready.press(1)
	ready.count([0, 1, 2], 1000)
	ready.press(0)
	ready.count([0, 1, 2], 2500)
	if ready.over or ready.seconds_left != 9 or ready.stand_of(1) != Stand.TOGETHER or ready.goes_on(true):
		return "two of three went on, with %d s left" % ready.seconds_left
	ready.press(2)
	ready.count([0, 1, 2], 3000)
	if not ready.over or ready.stand_of(1) != Stand.GO or ready.stand_of(2) != Stand.GO:
		return "all three pressed and stay"
	if ready.goes_on(false):
		return "the host left before its word was across"
	ready.count([0, 1, 2], 3000 + LEAD)
	return "" if ready.goes_on(false) else "the host stays behind"


func test_the_time_runs_out_for_those_who_have_not_pressed() -> String:
	var ready: CoopEscapeReady = _pressed([2])
	ready.count([0, 1, 2], 500)
	ready.count([0, 1, 2], 500 + WAIT - 1)
	if ready.over or ready.seconds_left != 1:
		return "it ended early, or %d s were left" % ready.seconds_left
	ready.count([0, 1, 2], 500 + WAIT)
	ready.count([0, 1, 2], 500 + WAIT + LEAD)
	return "" if ready.stand_of(1) == Stand.GO and not ready.pressed and ready.goes_on(false) \
		else "a pilot who did not press stays behind"


func test_a_second_press_changes_nothing() -> String:
	var ready: CoopEscapeReady = _pressed([1])
	ready.count([0, 1], 0)
	ready.press(1)
	ready.count([0, 1], 4000)
	return "" if ready.ready == ([1] as Array[int]) and ready.seconds_left == 6 and not ready.over \
		else "ships %s are ready with %d s left" % [ready.ready, ready.seconds_left]


func test_one_pilot_alone_goes_on_at_their_press() -> String:
	var ready: CoopEscapeReady = CoopEscapeReady.new()
	ready.count([0], 0)
	if ready.goes_on(false):
		return "it went on without a press"
	return "" if ready.goes_on(true) else "the press led nowhere"


func test_a_pilot_who_drops_before_pressing_is_not_waited_for() -> String:
	var ready: CoopEscapeReady = _pressed([0, 1])
	ready.count([0, 1, 2], 0)
	ready.count([0, 1], 100)
	return "" if ready.over and ready.stand_of(1) == Stand.GO else "the team waits for a pilot who dropped"


func test_a_pilot_who_drops_after_pressing_takes_the_time_along() -> String:
	var ready: CoopEscapeReady = _pressed([2])
	ready.count([0, 1, 2], 0)
	ready.count([0, 1], WAIT * 2)
	if ready.over or ready.seconds_left != -1 or not ready.ready.is_empty():
		return "a press that has gone still counts"
	ready.press(1)
	ready.count([0, 1], WAIT * 2)
	if ready.over or ready.seconds_left != 10:
		return "the next press got %d s" % ready.seconds_left
	ready.count([0, 1, 2], WAIT * 2 + 100)  # Ship 2's pilot is back: they press again.
	ready.press(0)
	ready.count([0, 1, 2], WAIT * 2 + 200)
	return "" if not ready.over else "the pilot who came back was not waited for"


func test_a_pilot_who_comes_back_once_the_team_has_gone_presses_for_themselves() -> String:
	var ready: CoopEscapeReady = _pressed([0, 1, 2])
	ready.count([0, 1, 2], 0)
	ready.count([0, 1], 100)
	ready.count([0, 1, 2], 200)
	if ready.stand_of(1) != Stand.GO or ready.stand_of(2) != Stand.ALONE:
		return "ship 1 stands at %d and ship 2, who is back, at %d" % [ready.stand_of(1), ready.stand_of(2)]
	var back: CoopEscapeReady = CoopEscapeReady.new()
	back.hear(NetMessages.decode(NetEscapeMessages.encode_team(0, ready.stand_of(2), 0, ready.pilots, ready.ready)))
	return "" if not back.goes_on(false) and back.goes_on(true) else "the pilot who is back went on without a press, or not with one"


func test_the_packets_round_trip() -> String:
	var press: Dictionary = NetMessages.decode(NetEscapeMessages.encode_press(3))
	if press != {"type": NetEscapeMessages.TYPE_PRESS, "level_index": 3}:
		return "a press came back as %s" % press
	var team: Dictionary = NetMessages.decode(NetEscapeMessages.encode_team(6, Stand.GO, 10, [0, 2, 3], [3, 0]))
	if team.get("type", -1) != NetEscapeMessages.TYPE_TEAM or team["level_index"] != 6 or team["stand"] != Stand.GO \
			or team["seconds_left"] != 10 or team["pilots"] != [0, 2, 3] or team["ready"] != [0, 3]:
		return "the team came back as %s" % team
	return ""


func test_wrong_packets_are_refused() -> String:
	var kinds: int = NetEscapeMessages.TYPE_TEAM
	for bytes: PackedByteArray in [PackedByteArray([NetEscapeMessages.TYPE_PRESS]),
			PackedByteArray([NetEscapeMessages.TYPE_PRESS, 1, 1]), PackedByteArray([kinds, 1, 0, 9]),
			PackedByteArray([kinds, 1, 0, 9, 2, 0, 1]), PackedByteArray([kinds, 1, 3, 9, 1, 0, 1]),
			PackedByteArray([kinds, 1, 0, 9, 2, 0, 1, 0, 0]), PackedByteArray([kinds, 1, 0, 9, 1, 0, 2])]:
		if not NetMessages.decode(bytes).has("error"):
			return "%s was taken" % bytes
	if not NetEscapeMessages.encode_press(256).is_empty() or not NetEscapeMessages.encode_team(0, Stand.GO, 256, [0], []).is_empty() \
			or not NetEscapeMessages.encode_team(0, Stand.GO, 1, [256], []).is_empty():
		return "a number out of range was encoded"
	return ""
