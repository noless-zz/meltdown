extends RefCounted

## The voice tests' own measure (#3340, MP-9) lets a small loss pass and nothing else.

const Checks := preload("res://tests/voice_heard_checks.gd")


func test_a_small_loss_passes_and_a_tenth_does_not() -> String:
	for count: int in [25, 50, 250]:
		var few: int = floori(count * Checks.LOSS_ALLOWED)
		if few < 1:
			return "of %d frames none may be lost" % count
		for lost: int in [0, few]:
			var problem: String = _heard(_frames(2, count - lost), count)
			if problem != "":
				return "%d of %d lost: %s" % [lost, count, problem]
		var gaps: Array = _frames(2, count)
		for index: int in range(count - 1, -1, -10):
			gaps.remove_at(index)
		if _heard(gaps, count) == "":
			return "a tenth of %d frames lost passes" % count
		if _heard(_frames(2, count - few - 1), count) == "":
			return "more than allowed of %d lost passes" % count
	return ""


func test_what_was_not_said_or_not_then_fails() -> String:
	var twice: Array = _frames(2, 50)
	twice[20] = twice[19]
	var swapped: Array = _frames(2, 50)
	swapped[20] = _said(2, 21)
	swapped[21] = _said(2, 20)
	var anothers: Array = _frames(2, 50)
	anothers[49] = _said(3, 49)
	var more: Array = _frames(2, 51)
	for case: Array in [twice, swapped, anothers, more]:
		if _heard(case, 50) == "":
			return "a wrong frame passes: twice, swapped, another's or one too many"
	return ""


func test_a_pilot_heard_or_missing_against_the_list_fails() -> String:
	var heard: Dictionary[int, Dictionary] = {1: {2: _frames(2, 50), 3: [_said(3, 7)]}}
	if Checks.problem(heard, {1: [2]}, 50, _said) == "":
		return "one frame of a muted pilot passes"
	return "" if Checks.problem({}, {1: [2]}, 50, _said) != "" else "a silent lobby passes"


func _heard(packets: Array, count: int) -> String:
	return Checks.problem({1: {2: packets}} as Dictionary[int, Dictionary], {1: [2]}, count, _said)


static func _frames(speaker: int, count: int) -> Array:
	return range(count).map(func(frame: int) -> PackedByteArray: return _said(speaker, frame))


static func _said(speaker: int, frame: int) -> PackedByteArray:
	return PackedByteArray([speaker, frame])
