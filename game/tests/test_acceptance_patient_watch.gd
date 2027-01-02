extends RefCounted

## The stand-in joiner's patience with a long frame (#3376, DEV-6, MP-8), on a simulated
## clock: one frame longer than the game waits for a host costs nothing, and a host who is
## quiet over many frames, or gone, is lost as in the game. ENet counts on the wall clock, so
## one test, and the m5 `coop_watch` step's, lets a real frame take that long.

const RUN_SEED: int = 3376
const FRAME_MSEC: int = 16

var _clock: int = 0


func test_one_long_frame_is_not_a_silent_host() -> String:
	return _with_pair(func(pair: AcceptanceCoopRunPair) -> String:
		var silence: HostSilence = HostSilence.new()
		var long_frame: int = silence.lost_msec * 3
		if not _lost_to_the_game(pair, long_frame):
			return "the game's own watch bears a frame of %d ms, so this tests nothing" % long_frame
		for again: int in 2:
			_clock += long_frame
			if pair.bot.ended_early(_clock):
				return "a frame of %d ms lost the host: %s" % [long_frame, pair.bot.end_reason]
		if pair.bot.waiting_words() != "":
			return "after two long frames the joiner reads \"%s\"" % pair.bot.waiting_words()
		var longest: int = (pair.bot.watch as AcceptancePatientWatch).longest_msec
		return "" if longest == long_frame else "the longest frame was %d ms, not %d" % [longest, long_frame])


func test_a_host_quiet_over_many_frames_is_waited_for_and_lost() -> String:
	return _with_pair(func(pair: AcceptanceCoopRunPair) -> String:
		var silence: HostSilence = HostSilence.new()
		var from: int = _clock
		var sign_after: int = -1
		while not pair.bot.ended_early(_clock):
			if sign_after < 0 and pair.bot.waiting_words() != "":
				sign_after = _clock - from
			_clock += FRAME_MSEC
			if _clock - from > silence.lost_msec + 10 * FRAME_MSEC:
				return "the host was not lost after %d ms" % (_clock - from)
		if sign_after < silence.sign_msec or sign_after > silence.sign_msec + 10 * FRAME_MSEC:
			return "the sign came after %d ms, not %d" % [sign_after, silence.sign_msec]
		if _clock - from < silence.lost_msec or not pair.bot.end_reason.contains("stopped answering"):
			return "after %d ms the joiner reads \"%s\"" % [_clock - from, pair.bot.end_reason]
		return "")


func test_a_host_who_is_gone_is_lost_at_once() -> String:
	return _with_pair(func(pair: AcceptanceCoopRunPair) -> String:
		pair.host.stop()
		for tries: int in AcceptanceCoopRunPair.TRIES:
			pair.tick()
			if pair.bot.ended_early(_clock):
				return "" if pair.bot.end_reason.contains("left the game") else "the joiner reads \"%s\"" % pair.bot.end_reason
			OS.delay_msec(1)
		return "the joiner never noticed that the host is gone")


func test_a_host_alone_bears_it_too() -> String:
	return _with_pair(func(pair: AcceptanceCoopRunPair) -> String:
		pair.bot.stop()
		pair.bot = null
		pair.bear_long_frames()
		return "")


## Whether a frame of `msec` loses the host to the watch a player's game has.
func _lost_to_the_game(pair: AcceptanceCoopRunPair, msec: int) -> bool:
	var own: CoopHostWatch = CoopHostWatch.new()
	own.start(pair.bot.coop.client, _clock)
	return own.observe(pair.bot.coop.client, _clock + msec)


func _with_pair(flow: Callable) -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		pair.bear_long_frames()
		_clock = Time.get_ticks_msec()  # As the watch was started.
		pair.bot.ended_early(_clock)
		(pair.bot.watch as AcceptancePatientWatch).longest_msec = 0
		problem = flow.call(pair)
	pair.stop()
	return problem


## One real frame longer than ENet waits, for every kind of game that stands in one process.
func test_no_game_in_one_process_loses_a_player_over_a_long_frame() -> String:
	var hosting: Replay = Replay.load_file(CoopHostGame.PILOTS)
	var step: AcceptanceStep = AcceptanceStep.new()
	step.coop_host = true
	var hosted: LocalSession = AcceptanceCoopHost.new_session(step, hosting, ReplayInputSource.new(hosting, true))
	var measured: CoopHostGame = CoopHostGame.new()
	var problem: String = measured.start()
	var joined: CoopJoinedGame = CoopJoinedGame.new()
	if problem == "":
		problem = joined.begin(hosting, ReplayInputSource.new(hosting, true, CoopJoinedGame.OWN_SHIP), true)
	var window: CoopWatchWindow = CoopWatchWindow.new(CoopWatchWindow.HOST, 1)
	var watched: HostedCoop = window.open(hosting)
	var games: Dictionary[String, HostedCoop] = {"a hosting step": hosted.hosted, "the measured host": measured.hosted,
		"a joining step": joined, "its host": joined.hosting, "the measured room": watched}
	if problem == "":
		problem = window.problem
	if problem == "":
		_tick_all(games)
		OS.delay_msec(ConnectionRules.new().timeout_max_msec + 500)
		_tick_all(games)
		for named: String in games:
			var game: HostedCoop = games[named]
			if game.client.disconnected or game.bots.any(func(bot: NetBot) -> bool: return bot.disconnected) \
					or (game.host != null and game.host.client_count() != hosting.ship_count):
				problem = "%s lost a player over the frame: %s" % [named, game.problems()]
				break
	for named: String in games:
		if games[named] != null:
			games[named].stop()
	return problem


func _tick_all(games: Dictionary[String, HostedCoop]) -> void:
	for tick: int in 30:
		for named: String in games:
			if named != "its host":  # Runs with the joiner beside it.
				games[named].tick()
		OS.delay_msec(1)
