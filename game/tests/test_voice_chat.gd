extends RefCounted

## Voice chat's parts that do not need the network (MP-9, MP-2, #2310): the
## voice frame, muting for one listener only, stale and own frames, and that
## voice never touches the simulation's hash. The Opus parts need the TwoVoIP
## extension (`tools/fetch_twovoip.sh`).

const TONE_HZ: float = 440.0
const SEED: int = 2310


func test_a_voice_frame_round_trips_and_garbage_is_refused() -> String:
	var opus: PackedByteArray = PackedByteArray([1, 2, 3, 4, 5])
	var frame: Dictionary = VoiceMessages.decode(VoiceMessages.encode(2, 70000, opus))
	if frame != {"type": VoiceMessages.TYPE_VOICE, "ship": 2, "sequence": 70000 - VoiceMessages.SEQUENCE_RANGE, "opus": opus}:
		return "decoded %s" % frame
	var big: PackedByteArray = PackedByteArray()
	big.resize(VoiceMessages.MAX_OPUS_BYTES + 1)
	var oversized: PackedByteArray = VoiceMessages.encode(0, 0, PackedByteArray([1]))
	oversized.append_array(big)
	for bad: PackedByteArray in [PackedByteArray(), PackedByteArray([VoiceMessages.TYPE_VOICE, 0, 0, 0]),
			PackedByteArray([NetMessages.TYPE_INPUT, 0, 0, 0, 1]), oversized]:
		if not VoiceMessages.decode(bad).has("error"):
			return "garbage %s decoded" % bad
	var relabelled: Dictionary = VoiceMessages.decode(VoiceMessages.from_ship(VoiceMessages.encode(3, 9, opus), 1))
	return "" if relabelled["ship"] == 1 and relabelled["sequence"] == 9 else "the host could not set the speaker"


func test_sequences_compare_across_the_wrap() -> String:
	var cases: Array[Array] = [[1, 0, true], [0, 1, false], [5, 5, false], [0, 65535, true], [65535, 0, false],
			[40000, 0, false], [32767, 0, true]]
	for case: Array in cases:
		if VoiceMessages.newer(case[0], case[1]) != case[2]:
			return "newer(%d, %d) should be %s" % case
	return ""


func test_muting_a_player_stops_their_voice_for_this_listener_only() -> String:
	var me: VoiceInbox = VoiceInbox.new(0)
	var other: VoiceInbox = VoiceInbox.new(3)
	me.mute(1, true)
	for sequence: int in 3:
		for ship: int in [1, 2]:
			var frame: PackedByteArray = VoiceMessages.encode(ship, sequence, PackedByteArray([ship, sequence]))
			me.take(frame)
			other.take(frame)
	if not me.pop(1).is_empty() or me.pop(2).size() != 3:
		return "the muting listener heard ship 1 or lost ship 2"
	if other.pop(1).size() != 3 or other.pop(2).size() != 3:
		return "another listener lost a voice the first one muted"
	me.mute(1, false)
	me.take(VoiceMessages.encode(1, 3, PackedByteArray([9])))
	return "" if me.pop(1) == [PackedByteArray([9])] else "unmuting did not bring ship 1 back"


func test_own_stale_and_repeated_frames_are_dropped() -> String:
	var inbox: VoiceInbox = VoiceInbox.new(0)
	inbox.take(VoiceMessages.encode(0, 1, PackedByteArray([1])))
	for sequence: int in [10, 11, 10, 9, 12]:
		inbox.take(VoiceMessages.encode(2, sequence, PackedByteArray([sequence])))
	var heard: Array[PackedByteArray] = inbox.pop(2)
	if heard != [PackedByteArray([10]), PackedByteArray([11]), PackedByteArray([12])]:
		return "played %s" % [heard]
	if inbox.speaking().size() != 0 or inbox.dropped != 3:
		return "%d dropped, expected own plus two stale" % inbox.dropped
	for sequence: int in VoiceInbox.MAX_WAITING + 10:
		inbox.take(VoiceMessages.encode(1, sequence + 1, PackedByteArray([1])))
	return "" if inbox.pop(1).size() == VoiceInbox.MAX_WAITING else "a stalled view let frames pile up"


func test_voice_never_touches_the_simulation() -> String:
	var sim: Sim = Sim.new(SEED, 2)
	var inputs: Array[ShipInput] = [ShipInput.new(Vector3i(0, 0, -300)), ShipInput.new()]
	for tick: int in 30:
		sim.step(inputs)
	var before: int = sim.state_hash()
	var inbox: VoiceInbox = VoiceInbox.new(0)
	for sequence: int in 200:
		inbox.take(VoiceMessages.encode(1, sequence, PackedByteArray([sequence % 256, 7, 7])))
		inbox.pop(1)
	return "" if sim.state_hash() == before and sim.tick == 30 else "voice changed the sim"


func test_a_captured_tone_plays_from_the_speaking_ship() -> String:
	var capture: VoiceCapture = VoiceCapture.new()
	var speakers: VoiceSpeakers = VoiceSpeakers.new()
	if not capture.available or not speakers.available:
		speakers.free()
		return "the TwoVoIP extension is missing: run tools/fetch_twovoip.sh, then import the project"
	var size: int = int(capture.encoder.call("get_audiosamplesize"))
	var rate: float = float(capture.encoder.call("get_audiosamplerate"))
	var listener: VoiceInbox = VoiceInbox.new(0)
	var sent: int = 0
	for chunk: int in 50:
		capture.talking = chunk >= 10  # The first ten chunks are before push-to-talk.
		var samples: PackedVector2Array = PackedVector2Array()
		samples.resize(size)
		for index: int in size:
			var value: float = 0.5 * sin(TAU * TONE_HZ * float(chunk * size + index) / rate)
			samples[index] = Vector2(value, value)
		capture.encoder.call("push_chunk", samples)
		for frame: Array in capture.take_frames():
			listener.take(VoiceMessages.encode(2, frame[0], frame[1]))
			sent += 1
	if sent != 40:
		speakers.free()
		return "%d frames sent; 40 chunks were spoken" % sent
	speakers.feed(2, listener.pop(2))
	speakers.place(2, Vector3(3.0, 0.0, -5.0))
	var problem: String = ""
	if speakers.waiting(2) == 0:
		problem = "the decoder got nothing to play"
	elif speakers.get_node("Voice2").position != Vector3(3.0, 0.0, -5.0):
		problem = "the voice is not at its ship"
	speakers.forget(2)
	if problem.is_empty() and speakers.waiting(2) != 0:
		problem = "a forgotten voice kept playing"
	speakers.free()
	return problem
