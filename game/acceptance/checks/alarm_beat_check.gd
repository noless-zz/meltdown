extends RefCounted

## The `alarm_beat` check (#2541, PLT-6, RUN-2, DEV-6, decision record 0005),
## lane-b's file under `acceptance/checks/`. In `suites/m6/sound.json`:
##
##     {"id": "alarm_beat",
##      "replay": "res://acceptance/replays/bot_g2_escape_alarm.replay",
##      "checks": ["final_hash", "alarm_beat"]}
##
## The replay flies through the scene's own frames to the reactor and out, so
## the beat is driven by the real wiring (`main.boost_haptics.alarm`). Each
## pulse handed to a hand's OpenXR output action is logged and kept in
## `AlarmHaptics.sent`, whether or not an XR session was there to make a
## controller buzz, so the step passes in the simulator and shows on the device
## (where the log line says "to the controllers") that the beat left for both
## hands. It passes when at least `LEAST_BEATS` beats were sent, each to both
## hands, one period apart. Whether the beat is felt and not tiring stays a
## headset check (checklist step `haptics`).

const CHECK: String = "alarm_beat"
const LEAST_BEATS: int = 2


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var haptics: HandHaptics = runner.main.get("boost_haptics") as HandHaptics
	if haptics == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no hand haptics"]
	if haptics.spec == null:
		return [AcceptanceReport.RESULT_FAIL, "the haptics file was refused, so no beat can be sent"]
	var sent: Array[Array] = haptics.alarm.sent
	measurements["alarm_beat_pulses"] = sent.size()
	measurements["alarm_beat_reached_controllers"] = sent.filter(func(entry: Array) -> bool: return entry[2]).size()
	return judge_sent(sent, haptics.alarm.period_ticks())


## Pass or fail for the `sent` pulses ([tick, hand, reached], oldest first)
## with beats `period` ticks apart.
static func judge_sent(sent: Array[Array], period: int) -> Array:
	var ticks: Array[int] = []
	var hands: Dictionary[int, Array] = {}
	for entry: Array in sent:
		var tick: int = entry[0]
		if not hands.has(tick):
			hands[tick] = []
			ticks.append(tick)
		hands[tick].append(entry[1])
	if ticks.size() < LEAST_BEATS:
		return [AcceptanceReport.RESULT_FAIL, "%d alarm beats were sent to the output action, not at least %d"
			% [ticks.size(), LEAST_BEATS]]
	for tick: int in ticks:
		if hands[tick] != ["left", "right"]:
			return [AcceptanceReport.RESULT_FAIL, "the beat at tick %d was sent to %s, not both hands" % [tick, hands[tick]]]
	for i: int in range(1, ticks.size()):
		if ticks[i] - ticks[i - 1] != period:
			return [AcceptanceReport.RESULT_FAIL, "beats at ticks %d and %d are not %d ticks apart"
				% [ticks[i - 1], ticks[i], period]]
	return [AcceptanceReport.RESULT_PASS, "%d beats sent to both hands' output action, %d ticks apart, from tick %d"
		% [ticks.size(), period, ticks[0]]]
