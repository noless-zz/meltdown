extends RefCounted

## What the talk sign says and how it looks (#3271, MP-9, ARC-3, ARC-4): its state is
## told from the frames that left and their loudness, not from the grips.

const FRAME: float = 0.02
const LOUD: float = 0.3


## A pilot at the sign: what is told each frame, on a clock of its own.
class Pilot extends RefCounted:
	var look: VoiceSignLook = VoiceSignLook.new()
	var state: VoiceSignState = VoiceSignState.new(look)
	var now: float = 50.0
	var sent: int = 7
	var open: bool = false

	## Talks for `seconds`, `loudest` loud; `sends`: a frame leaves each time. The states seen, each change once.
	func talk(seconds: float, loudest: float = LOUD, sends: bool = true, trouble: String = "") -> Array[String]:
		var seen: Array[String] = []
		for step: int in roundi(seconds / FRAME):
			now += FRAME
			sent += 1 if sends else 0
			state.read(true, open, sent, loudest if sends else 0.0, trouble, now)
			if seen.is_empty() or seen[-1] != state.state:
				seen.append(state.state)
		return seen

	func let_go() -> void:
		now += FRAME
		state.read(false, open, sent, 0.0, "", now)


func test_it_says_sending_only_while_frames_leave() -> String:
	var pilot: Pilot = Pilot.new()
	pilot.let_go()
	if pilot.state.state != VoiceSignState.HIDDEN:
		return "it shows before the control is held"
	var seen: Array[String] = pilot.talk(1.0)
	if seen != [VoiceSignState.WAITING, VoiceSignState.SENDING] or pilot.state.words != "":
		return "talking showed %s, words \"%s\"" % [seen, pilot.state.words]
	seen = pilot.talk(0.2, LOUD, false)
	if seen != [VoiceSignState.SENDING]:
		return "0.2 s without a frame showed %s" % [seen]
	pilot.talk(0.1, LOUD, false)
	if pilot.state.state != VoiceSignState.NOT_SENDING or pilot.state.words != VoiceSignState.NO_FRAMES:
		return "0.3 s without a frame says %s" % pilot.state.state
	pilot.let_go()
	return "" if pilot.state.state == VoiceSignState.HIDDEN else "it stays after the control is let go"


func test_held_with_no_frame_at_all_it_says_not_sending() -> String:
	var pilot: Pilot = Pilot.new()
	var seen: Array[String] = pilot.talk(1.0, LOUD, false)
	return "" if seen == [VoiceSignState.WAITING, VoiceSignState.NOT_SENDING] else "it showed %s" % [seen]


func test_a_new_hold_does_not_remember_the_last_one() -> String:
	var pilot: Pilot = Pilot.new()
	pilot.talk(1.0)
	pilot.let_go()
	pilot.now += 30.0
	pilot.sent += 5  # Whatever else counts meanwhile is not this hold's.
	return "" if pilot.talk(FRAME, LOUD, false) == [VoiceSignState.WAITING] else "it began with %s" % pilot.state.state


func test_silence_is_told_from_a_quiet_moment() -> String:
	var pilot: Pilot = Pilot.new()
	var seen: Array[String] = pilot.talk(1.0)
	seen = pilot.talk(0.9, 0.0)
	if seen != [VoiceSignState.SENDING]:
		return "0.9 s between words showed %s" % [seen]
	pilot.talk(0.2, 0.0)
	if pilot.state.state != VoiceSignState.NO_SOUND or pilot.state.words != VoiceSignState.NO_SOUND:
		return "1.1 s of silence says %s" % pilot.state.state
	return "" if pilot.talk(FRAME) == [VoiceSignState.SENDING] else "a voice after silence says %s" % pilot.state.state


func test_the_level_follows_the_voice_up_at_once_and_down_smoothly() -> String:
	var pilot: Pilot = Pilot.new()
	pilot.talk(FRAME, 0.05)
	var soft: float = pilot.state.level
	pilot.talk(FRAME, 0.35)
	var loud: float = pilot.state.level
	if soft <= 0.0 or loud <= soft + 0.2 or loud > 1.0:
		return "a soft voice is %.2f and a loud one %.2f" % [soft, loud]
	pilot.talk(FRAME, 0.0)
	if pilot.state.level >= loud or pilot.state.level < loud - 0.1:
		return "one silent frame took the level from %.2f to %.2f" % [loud, pilot.state.level]
	pilot.talk(1.0, 0.0)
	return "" if is_zero_approx(pilot.state.level) else "a second of silence leaves %.2f" % pilot.state.level


func test_with_an_open_microphone_only_a_voice_shows_it() -> String:
	var pilot: Pilot = Pilot.new()
	pilot.open = true
	if pilot.talk(5.0, 0.01) != [VoiceSignState.HIDDEN]:
		return "a quiet room shows the sign"
	if pilot.talk(5.0, 0.0) != [VoiceSignState.HIDDEN] or pilot.talk(1.0, 0.0, false) != [VoiceSignState.HIDDEN]:
		return "silence, or no frame, shows the sign"
	if pilot.talk(0.5) != [VoiceSignState.SENDING] or pilot.talk(0.5, 0.01) != [VoiceSignState.SENDING]:
		return "it does not show a voice and the gap between two words"
	pilot.talk(0.3, 0.01)
	return "" if pilot.state.state == VoiceSignState.HIDDEN else "it stays after the voice"


func test_a_trouble_is_said_at_once_in_its_own_words() -> String:
	var pilot: Pilot = Pilot.new()
	for trouble: String in [VoiceSignState.NO_VOICE, VoiceSignState.ASKED, VoiceSignState.REFUSED, VoiceSignState.CLOSED]:
		pilot.let_go()
		if pilot.talk(FRAME, 0.0, false, trouble) != [VoiceSignState.NOT_SENDING] or pilot.state.words != trouble:
			return "%s says %s, \"%s\"" % [trouble, pilot.state.state, pilot.state.words]
		if str(pilot.look.words.get(trouble, "")) == "":
			return "%s has no words" % trouble
	return ""


func test_the_sign_draws_each_state() -> String:
	var pilot: Pilot = Pilot.new()
	var camera: Node3D = Node3D.new()
	var sign: VoiceSign = VoiceSign.hang_under(camera, pilot.look)
	var problem: String = "it shows before anything was said" if sign.visible else ""
	pilot.talk(0.1)
	sign.show_state(pilot.state)
	var tall: float = sign.bars.scale.y
	if not sign.visible or not sign.bars.visible or sign.stroke.visible or sign.label.visible:
		problem = "sending: bars %s, stroke %s, words %s" % [sign.bars.visible, sign.stroke.visible, sign.label.visible]
	pilot.talk(1.5, 0.0)
	sign.show_state(pilot.state)
	if problem == "" and (sign.bars.scale.y >= tall or sign.label.text != "No sound" or not sign.label.visible):
		problem = "silence: bars %.2f of %.2f, \"%s\"" % [sign.bars.scale.y, tall, sign.label.text]
	pilot.talk(0.1, 0.0, false, VoiceSignState.REFUSED)
	sign.show_state(pilot.state)
	if problem == "" and (sign.bars.visible or not sign.stroke.visible or sign.label.text != "Microphone\nnot allowed"):
		problem = "refused: bars %s, stroke %s, \"%s\"" % [sign.bars.visible, sign.stroke.visible, sign.label.text]
	pilot.let_go()
	sign.show_state(pilot.state)
	if problem == "" and sign.visible:
		problem = "it stays after the control is let go"
	camera.free()
	return problem


## Off the sights, which are ahead, and on the other side from the red dot.
func test_it_stands_clear_of_the_sights_and_the_remark_dot() -> String:
	var at: Vector3 = VoiceSignLook.new().position
	var off: float = rad_to_deg(at.angle_to(Vector3.FORWARD))
	if off < 12.0 or off > 30.0:
		return "it is %.1f degrees off the line of sight" % off
	return "" if at.x > 0.0 and RemarkMark.OFFSET.x < 0.0 else "it is on the red dot's side"


func test_the_shipped_file_is_read_and_a_bad_one_refused_whole() -> String:
	var look: VoiceSignLook = VoiceSignLook.new()
	if look.error != "":
		return look.error
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VoiceSignLook.DEFAULT_FILE))
	for change: Array in [["silence_seconds", 0.0], ["quiet_db", -8.0], ["position_m", [0.1, 0.0, 0.5]],
			["position_m", [0.0, 0.0]], ["colors", {}], ["words", {"no_sound": "No sound"}], ["font_size", "big"]]:
		var bad: Dictionary = good.duplicate(true)
		bad[change[0]] = change[1]
		if not look.read(bad).begins_with(change[0]):
			return "%s = %s: \"%s\"" % [change[0], change[1], look.read(bad)]
	var long: Dictionary = good.duplicate(true)
	long["words"]["refused"] = "The microphone of this headset is not allowed"
	if look.read(long) == "" or look.read([]) == "":
		return "a long line or a list was taken"
	good.erase("loud_db")
	return "" if look.read(good) != "" and look.number("loud_db") == -8.0 else "a file with a key missing was taken"
