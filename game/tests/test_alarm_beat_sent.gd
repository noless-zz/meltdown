extends RefCounted

## The meltdown alarm's beat leaves for both controllers (#2541, PLT-6, RUN-2):
## a scripted meltdown flown through `HandHaptics.follow` as `main_frame.gd`
## calls it, with real controller nodes and an XR session said to run, must
## hand a pulse to the OpenXR output action on both hands every 2.5 s, and skip
## a beat only while a menu or panel holds the controls.

const FRAME: float = 1.0 / 90.0
## Long enough that the meltdown outlasts every flight here.
const MELTDOWN_SECONDS: int = 30


## A tunnel session whose reactor has just been destroyed, as a shot would
## leave it. The start (and so the exit) is taken on the first tick, so the ship
## is moved 3 m on after it; left at the start it would escape at once.
static func _meltdown_session() -> LocalSession:
	var session: LocalSession = LocalSession.new()
	var reactor: ReactorState = ReactorState.new()
	reactor.meltdown_ticks_left = MELTDOWN_SECONDS * ReactorState.TICKS_PER_SECOND
	reactor.exit_radius_mm = 1000
	session.sim.reactor = reactor
	session.advance(ShipState.TICK_DT)
	session.sim.ships[0].position += Vector3(0.0, 0.0, -3.0)
	reactor.destroyed = true
	return session


static func _haptics(left: XRController3D, right: XRController3D) -> HandHaptics:
	var haptics: HandHaptics = HandHaptics.new()
	haptics.left_controller = left
	haptics.right_controller = right
	haptics.alarm.log_beats = false
	return haptics


## Flies `frames` frames; `held_frames` (frame indices) have a menu open.
static func _fly(session: LocalSession, haptics: HandHaptics, frames: int, held_frames: Array[int] = []) -> void:
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	for frame: int in frames:
		session.advance(FRAME)
		haptics.follow(session, mapping, true, held_frames.has(frame))


## The ticks of the beats in `sent`, each checked to reach both hands; a message on a lone hand.
static func _beats(sent: Array[Array]) -> Variant:
	var by_tick: Dictionary[int, Array] = {}
	for entry: Array in sent:
		if not entry[2]:
			return "a pulse was not handed to the controller: %s" % [entry]
		if not by_tick.has(entry[0]):
			by_tick[entry[0]] = []
		by_tick[entry[0]].append(entry[1])
	var ticks: Array[int] = []
	for tick: int in by_tick:
		if by_tick[tick] != ["left", "right"]:
			return "the beat at tick %d went to %s" % [tick, by_tick[tick]]
		ticks.append(tick)
	ticks.sort()
	return ticks


func test_a_meltdown_sends_the_beat_to_both_hands_every_two_and_a_half_seconds() -> String:
	var left: XRController3D = XRController3D.new()
	var right: XRController3D = XRController3D.new()
	var session: LocalSession = _meltdown_session()
	var haptics: HandHaptics = _haptics(left, right)
	var start: int = session.sim.tick
	_fly(session, haptics, 90 * 8)  # Eight seconds: beats at 0, 2.5, 5 and 7.5 s.
	var ended_at: int = session.sim.tick
	left.free()
	right.free()
	if not HandHaptics.alarm_sounds(session):
		return "the scripted meltdown stopped sounding by tick %d" % ended_at
	var beats: Variant = _beats(haptics.alarm.sent)
	if beats is String:
		return beats
	var period: int = haptics.alarm.period_ticks()
	if period != 150:
		return "2.5 s is %d ticks" % period
	var ticks: Array[int] = beats
	if ticks.size() != 4:
		return "8 s of meltdown sent %d beats on %s" % [ticks.size(), ticks]
	if ticks[0] > start + 1:
		return "the first beat came at tick %d, the meltdown was already sounding at %d" % [ticks[0], start]
	for i: int in range(1, ticks.size()):
		if ticks[i] - ticks[i - 1] != period:
			return "beats %s are not %d ticks apart" % [ticks, period]
	if haptics.alarm.sent_count != 8:
		return "%d pulses counted for 4 beats on two hands" % haptics.alarm.sent_count
	return ""


func test_only_a_menu_or_panel_skips_a_beat() -> String:
	var left: XRController3D = XRController3D.new()
	var right: XRController3D = XRController3D.new()
	var session: LocalSession = _meltdown_session()
	var haptics: HandHaptics = _haptics(left, right)
	# The second beat falls at 2.5 s, frame 225 or so: a menu is open from 2 s to 3 s.
	var held: Array[int] = []
	for frame: int in range(180, 270):
		held.append(frame)
	_fly(session, haptics, 90 * 6, held)
	left.free()
	right.free()
	var beats: Variant = _beats(haptics.alarm.sent)
	if beats is String:
		return beats
	var ticks: Array[int] = beats
	var period: int = haptics.alarm.period_ticks()
	if ticks.size() != 2 or ticks[1] - ticks[0] != period * 2:
		return "with a menu over the second beat the beats were %s" % [ticks]
	return ""


func test_without_an_xr_session_the_beat_is_logged_as_not_reaching_a_controller() -> String:
	var left: XRController3D = XRController3D.new()
	var right: XRController3D = XRController3D.new()
	var session: LocalSession = _meltdown_session()
	var haptics: HandHaptics = _haptics(left, right)
	session.advance(FRAME)
	haptics.follow(session, ThumbstickMapping.new(), false, false)
	left.free()
	right.free()
	var sent: Array[Array] = haptics.alarm.sent
	if sent.size() != 2 or sent[0][2] or sent[1][2]:
		return "a flat frame noted %s" % [sent]
	return ""


func test_the_shipped_beat_asks_the_runtime_for_its_own_frequency() -> String:
	# The firing and hit pulses leave the frequency to the runtime (0); the beat
	# asked for 120 Hz, which a runtime may play weakly or not at all on a given
	# controller, so it no longer asks.
	var pulse: Dictionary = HapticsSpec.load_file().pulse_for(HapticsSpec.MELTDOWN_ALARM)
	if pulse.is_empty() or pulse["frequency_hz"] != 0.0:
		return "the alarm pulse is %s" % [pulse]
	return ""
