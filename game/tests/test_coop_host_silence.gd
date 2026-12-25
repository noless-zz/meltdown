extends RefCounted

## A co-op joiner whose host goes quiet in flight (#2930, MP-8, MP-6): a short
## gap shows the sign and costs nothing, a long one ends the level with the
## reason. A host and a joiner fly over 127.0.0.1 (`AcceptanceCoopRunPair`) on
## a simulated clock, 16 ms a frame, so a silence takes a fraction of its time.

const RUN_SEED: int = 2930
const FRAME_MSEC: int = 16
## Three seconds without the host, which must cost nothing.
const GAP_MSEC: int = 3000
const AFTER_FRAMES: int = 200

var _clock: int = 0


func test_a_three_second_gap_shows_the_sign_and_the_joiner_flies_on_in_step() -> String:
	return _with_pair(_gap_and_back)


func test_a_longer_silence_ends_the_level_with_the_reason_and_banks_nothing() -> String:
	return _with_pair(_long_silence)


func test_a_dropped_connection_ends_the_level_on_the_same_poll() -> String:
	return _with_pair(_drop)


func test_no_sign_once_the_level_has_ended() -> String:
	return _with_pair(_quiet_after_the_end)


func test_the_shipped_times_and_words_are_read_and_a_bad_file_keeps_the_defaults() -> String:
	var shipped: HostSilence = HostSilence.new()
	if HostSilence.parse(FileAccess.get_file_as_string(HostSilence.FILE)).is_empty():
		return "the shipped file is rejected"
	if shipped.sign_msec != 500 or shipped.lost_msec != 8000 or shipped.sign_text != "Waiting for the host":
		return "shipped: sign %d, lost %d, '%s'" % [shipped.sign_msec, shipped.lost_msec, shipped.sign_text]
	for text: String in ["", "[]", "{}", '{"sign_msec": 500, "lost_msec": 6000}',
			'{"sign_msec": 0, "lost_msec": 6000, "sign_text": "a"}',
			'{"sign_msec": true, "lost_msec": 6000, "sign_text": "a"}',
			'{"sign_msec": 500.5, "lost_msec": 6000, "sign_text": "a"}',
			'{"sign_msec": 6000, "lost_msec": 6000, "sign_text": "a"}',
			'{"sign_msec": 500, "lost_msec": 60001, "sign_text": "a"}',
			'{"sign_msec": 500, "lost_msec": 6000, "sign_text": " "}',
			'{"sign_msec": 500, "lost_msec": 6000, "sign_text": 1}',
			'{"sign_msec": 500, "lost_msec": 6000, "sign_text": "a", "more": 1}']:
		if not HostSilence.parse(text).is_empty():
			return "%s was accepted" % text
	return ""


func _with_pair(flow: Callable) -> String:
	_clock = 0
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _together(pair, 30)
	if problem == "":
		problem = flow.call(pair)
	pair.stop()
	return problem


func _gap_and_back(pair: AcceptanceCoopRunPair) -> String:
	var silence: HostSilence = HostSilence.new()
	var client: NetClient = pair.bot.coop.client
	var from_msec: int = _clock
	while _clock - from_msec < GAP_MSEC:
		_joiner_frame(pair)
		if pair.bot.ended_early(_clock):
			return "the level ended after %d ms: %s" % [_clock - from_msec, pair.bot.end_reason]
		# The last word from the host may have come in the gap's first frames.
		var quiet_msec: int = _clock - from_msec
		var shown: bool = pair.bot.waiting_words() == silence.sign_text
		if shown and quiet_msec < silence.sign_msec:
			return "the sign showed after %d ms" % quiet_msec
		if not shown and quiet_msec > silence.sign_msec + 10 * FRAME_MSEC:
			return "no sign after %d ms" % quiet_msec
		if pair.host.waiting_words() != "":
			return "the host itself was told to wait"
	var checks: int = client.hash_checks
	var tick: int = client.sim.tick
	var problem: String = _together(pair, AFTER_FRAMES)
	if problem != "":
		return "after the gap: %s" % problem
	if pair.bot.waiting_words() != "":
		return "the sign stayed after the host was back"
	if client.sim.tick < tick + AFTER_FRAMES / 2 or client.hash_checks <= checks:
		return "after the gap the game moved %d ticks and %d hashes were compared" % [
				client.sim.tick - tick, client.hash_checks - checks]
	return "" if client.desyncs.is_empty() else "hashes differ after the gap: %s" % client.desyncs[0]


func _long_silence(pair: AcceptanceCoopRunPair) -> String:
	var limit: int = HostSilence.new().lost_msec
	var from_msec: int = _clock
	while not pair.bot.ended_early(_clock):
		if _clock - from_msec > limit + 10 * FRAME_MSEC:
			return "the host was not lost after %d ms" % (_clock - from_msec)
		_joiner_frame(pair)
	if _clock - from_msec < limit:
		return "the host was lost after only %d ms" % (_clock - from_msec)
	if not pair.bot.end_reason.contains("stopped answering") or pair.bot.waiting_words() != "":
		return "the joiner reads '%s' and the sign '%s'" % [pair.bot.end_reason, pair.bot.waiting_words()]
	var profile: Profile = Profile.new()
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	var why: String = pair.bot.bank(profile, roles, pair.bot.agreed_sim())
	return "" if why == "" and not pair.bot.banked else "a lost level was banked: %s" % why


func _drop(pair: AcceptanceCoopRunPair) -> String:
	pair.host.stop()
	var deadline: int = Time.get_ticks_msec() + 3000
	while not pair.bot.coop.client.disconnected:
		if Time.get_ticks_msec() > deadline:
			return "the drop never reached the joiner"
		if pair.bot.ended_early(_clock):
			return "the level ended before the drop: %s" % pair.bot.end_reason
		pair.bot_session.advance(ShipState.TICK_DT)
		OS.delay_msec(1)
	if not pair.bot.ended_early(_clock) or not pair.bot.end_reason.contains("left the game"):
		return "on the poll of the drop the joiner reads '%s'" % pair.bot.end_reason
	return ""


func _quiet_after_the_end(pair: AcceptanceCoopRunPair) -> String:
	for ship: ShipState in pair.bot.coop.client.sim.ships:
		ship.escaped = true
	for frame: int in GAP_MSEC / FRAME_MSEC:
		_joiner_frame(pair)
		if pair.bot.ended_early(_clock) or pair.bot.waiting_words() != "":
			return "after the level: ended '%s', sign '%s'" % [pair.bot.end_reason, pair.bot.waiting_words()]
	return ""


## One frame of the joiner alone: the host says nothing.
func _joiner_frame(pair: AcceptanceCoopRunPair) -> void:
	pair.bot_session.advance(ShipState.TICK_DT)
	_clock += FRAME_MSEC


## `frames` frames of both; "" or why the joiner's level ended.
func _together(pair: AcceptanceCoopRunPair, frames: int) -> String:
	for frame: int in frames:
		pair.host_session.advance(ShipState.TICK_DT)
		pair.bot_session.advance(ShipState.TICK_DT)
		_clock += FRAME_MSEC
		if pair.bot.ended_early(_clock):
			return "the joiner's level ended: %s" % pair.bot.end_reason
		OS.delay_msec(1)
	return ""
