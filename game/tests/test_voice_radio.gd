extends RefCounted

## A pilot who is out is heard on the radio (#3240, MP-9, COOP-4, MP-2, ARC-4). Over
## 127.0.0.1: one escapes while the other is more than 120 m away, one is lost and towed
## home. The voices are real ones, so the TwoVoIP extension is needed.

const AWAY_M: float = 180.0
const MOST_FRAMES: int = 3000
## Not the shipped one, which is as loud as a voice from a ship.
const LOUDNESS_DB: float = -6.5


## One pilot's voices and names; the pilot of `speaker` talks to them all the time.
class Headset extends RefCounted:
	var world: Node3D = Node3D.new()
	var voice: VoiceWiring = VoiceWiring.new()
	var session: LocalSession
	var speaker: HostedCoop
	var tone: Array[PackedByteArray] = VoiceTone.frames(50)
	var now: float = 5.0
	var said: int = 0

	func _init(p_session: LocalSession, p_speaker: HostedCoop) -> void:
		session = p_session
		speaker = p_speaker
		voice.attach(world, VoiceMicPermission.new(func() -> bool: return false, func() -> bool: return false), world)
		voice.clock = func() -> float: return now
		voice.update(session)  # Makes the speakers.

	## The other pilot talks and this headset plays it, as one drawn frame does.
	func frame() -> void:
		now += ShipState.TICK_DT
		said += 1
		if said % 6 != 0:  # 50 a second.
			speaker.client.speak(tone[said % tone.size()])
		voice.speakers.radio_db = LOUDNESS_DB
		voice.update(session)

	func own_place() -> Vector3:
		return session.current_ship().position

	## "" when ship `ship` is heard on the radio, or from its ship as it is drawn with `radio` false.
	func heard(ship: int, radio: bool) -> String:
		var drawn: Vector3 = VoiceWiring.voice_places(session.hosted.others.ships, session.previous_others(),
			session.current_others(), session.interpolation_fraction)[ship]
		var place: Vector3 = own_place() if radio else drawn
		var player: AudioStreamPlayer3D = voice.speakers.player_of(ship)
		if player == null:
			return "ship %d has no voice" % ship
		if not player.position.is_equal_approx(place) or voice.places[ship] != player.position:
			return "the voice is at %s, not %s" % [player.position, place]
		var sound: Array = [player.attenuation_model, player.max_distance, player.panning_strength, player.volume_db]
		var wanted: Array = [AudioStreamPlayer3D.ATTENUATION_DISABLED, 0.0, 0.0, LOUDNESS_DB] if radio \
			else [AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE, VoiceSpeakers.MAX_DISTANCE, 1.0, 0.0]
		return "" if sound == wanted else "the voice plays with %s, not %s" % [sound, wanted]


func test_an_escaped_pilot_is_heard_far_away_and_the_others_from_their_ship() -> String:
	var flight: CoopOutFirstFlight = CoopOutFirstFlight.new()
	flight.players = 2
	flight.joiners_away_m = AWAY_M
	var problem: String = flight.start()
	if problem != "":
		flight.stop()
		return problem
	var flying: Headset = Headset.new(flight.sessions[1], flight.games[0])
	var leaving: Headset = Headset.new(flight.sessions[0], flight.games[1])
	problem = _escape(flight, flying, leaving)
	var client: NetClient = flight.games[1].client
	if problem == "" and (not client.desyncs.is_empty() or client.hash_checks == 0):
		problem = "%d hashes matched, %s" % [client.hash_checks, client.desyncs]
	flight.stop()
	flying.world.free()
	leaving.world.free()
	return problem


static func _escape(flight: CoopOutFirstFlight, flying: Headset, leaving: Headset) -> String:
	var frames_out: int = 0
	var frames_in: int = 0
	for waited: int in MOST_FRAMES:
		flight.frame()
		flying.frame()
		leaving.frame()
		if flying.voice.heard.is_empty() or leaving.voice.heard.is_empty():
			continue
		var out: bool = flight.agreed(1).ships[0].escaped
		var problem: String = flying.heard(0, out)
		if problem == "":
			problem = leaving.heard(1, false)
		if problem != "":
			return "%s, the other flies: %s" % ["out" if out else "before the escape", problem]
		var apart: float = flight.agreed(1).ships[0].position.distance_to(flying.own_place())
		if apart <= VoiceSpeakers.MAX_DISTANCE:
			return "test is wrong: the ships are %.0f m apart" % apart
		var names: Array[String] = flying.voice.who.sign.texts()
		if not names.is_empty() and names != (["Pilot 1"] if out else ["Pilot 1, too far"]):
			return "with the pilot out: %s, the names are %s" % [out, names]
		frames_in += 0 if out else 1
		frames_out += 1 if out else 0
		if frames_out == 60:
			break
	if frames_in == 0 or frames_out < 60 or flying.voice.who.sign.texts() != ["Pilot 1"]:
		return "judged %d frames before the escape and %d after, named %s" % [
			frames_in, frames_out, flying.voice.who.sign.texts()]
	return _muted(flight, flying)


## A mute is as before, also for a pilot on the radio.
static func _muted(flight: CoopOutFirstFlight, flying: Headset) -> String:
	flying.voice.mute(0, true)
	var heard: int = flying.voice.heard[0]
	for frame: int in 30:
		flight.frame()
		flying.frame()
	if flying.voice.heard[0] != heard or flying.voice.speakers.player_of(0) != null:
		return "the muted pilot is heard on the radio"
	flying.voice.mute(0, false)
	for frame: int in 30:
		flight.frame()
		flying.frame()
	return flying.heard(0, true) if flying.voice.heard[0] > heard else "the pilot is not heard after the unmute"


func test_a_lost_pilot_is_on_the_radio_until_the_frame_the_tow_ends() -> String:
	var flight: CoopLostPilotFlight = CoopLostPilotFlight.new()
	var problem: String = flight.start(1)
	if problem != "":
		flight.stop()
		return problem
	var flying: Headset = Headset.new(flight.sessions[0], flight.flights[1].coop)
	var changes: Array[bool] = []  # In the mine, lost with a pod, towed home, lost without one.
	for waited: int in MOST_FRAMES:
		flight.frame()
		flying.frame()
		if flying.voice.heard.is_empty():
			continue
		var lost: bool = flight.agreed(0).ships[1].is_destroyed()
		problem = flying.heard(1, lost)
		if problem != "":
			problem = "lost: %s after %s: %s" % [lost, changes, problem]
			break
		if changes.is_empty() or changes[-1] != lost:
			changes.append(lost)
		if changes.size() >= 3 and lost:
			break
	if problem == "" and changes.slice(-3) != [true, false, true]:
		problem = "the pilot was lost and towed home as %s" % [changes]
	flight.stop()
	flying.world.free()
	return problem


## The guess may have a pilot out whom the host still has in the mine.
func test_who_is_out_is_the_agreed_games_to_say() -> String:
	var agreed: Sim = Sim.new(1, 4)
	agreed.ships[1].escaped = true
	agreed.ships[3].hull = 0.0
	var out: Array[int] = VoiceWiring.pilots_out(agreed, [1, 2, 3] as Array[int])
	return "" if out == [1, 3] else "out are %s" % [out]


## Told by the wiring itself: the ships drawn say one thing and the agreed game another.
func test_a_ship_drawn_as_out_is_not_put_on_the_radio() -> String:
	var flight: CoopOutFirstFlight = CoopOutFirstFlight.new()
	flight.players = 2
	var problem: String = flight.start()
	if problem == "":
		var flying: Headset = Headset.new(flight.sessions[1], flight.games[0])
		for frame: int in 30:
			flight.pilots[0].sim = null  # Stays in the mine.
			flight.frame()
			flying.frame()
		for drawn: ShipState in flight.sessions[1].current_others():
			drawn.escaped = true
		flying.voice.update(flight.sessions[1])
		problem = flying.heard(0, false)
		flying.world.free()
	flight.stop()
	return problem


func test_the_loudness_is_data_and_refused_with_the_reason() -> String:
	var shipped: Dictionary = VoiceRadio.parse(FileAccess.get_file_as_string(VoiceRadio.DEFAULT_FILE))
	if shipped != {VoiceRadio.KEY: VoiceRadio.FALLBACK_DB}:
		return "the shipped file reads %s" % shipped
	for good: float in [VoiceRadio.LEAST_DB, -6.5, VoiceRadio.MOST_DB]:
		if VoiceRadio.parse('{"loudness_db": %s}' % good) != {VoiceRadio.KEY: good}:
			return "%s dB is refused" % good
	var bad: Dictionary[String, String] = {
		'{"loudness_db": 3.1}': "within", '{"loudness_db": -20.5}': "within", '{"loudness_db": true}': "a number",
		'{"loudness_db": "0"}': "a number", '{}': "missing", '{"loudness_db": 0, "loud": 1}': "unknown",
		'[0]': "object", '{': "invalid JSON"}
	for text: String in bad:
		var error: String = str(VoiceRadio.parse(text).get("error", ""))
		if not error.contains(bad[text]):
			return "%s says \"%s\"" % [text, error]
	return ""
