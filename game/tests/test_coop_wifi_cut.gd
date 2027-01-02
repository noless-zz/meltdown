extends RefCounted

## A joiner whose connection is cut both ways for up to five seconds flies on in
## the same level, soon after the cut ends (#3005, MP-8, MP-6, MP-2). Each game is
## a host and a joiner with a `HostedCoop` of their own, as two headsets have, the
## joiner behind a UDP relay (`udp_cut_relay.gd`). It takes wall time, because
## ENet's resending and giving up do: all games fly side by side to keep it short.

const CutRelay := preload("res://tests/udp_cut_relay.gd")
const SEED: int = 3005
const SHIP: String = "res://data/ships/default_ship.json"
const CUTS_MSEC: Array[int] = [1000, 3000, 5000]
## Which game is cut twice: 3 s at 75 ms.
const TWICE: int = 4
const LATENCIES_MSEC: Array[int] = [5, 75]
## The longest from the end of a cut until the joiner's agreed game moves again.
const BACK_WITHIN_MSEC: int = 2000
## And until the joiner's ship takes their input again.
const STEERS_WITHIN_MSEC: int = 2500
## The longest until a host that is really gone ends the level.
const GONE_WITHIN_MSEC: int = 10000
## From one cut's return to the next cut, in the game that has two.
const BETWEEN_MSEC: int = 1000
const FLY_ON_MSEC: int = 3000
## The host sends a state hash once in 60 ticks, and a busy machine flies fewer than
## that in what is left of `FLY_ON_MSEC` once a game is back. So it flies on until one
## has been compared, or for this long after its cut (#3382, as #3116).
const HASH_LIMIT_MSEC: int = 15000
const START_LIMIT_MSEC: int = 10000
## Less than the host waits for a player before it goes on without them (`QuietPlayers`).
const MOST_STALL_MSEC: int = 600
## Three frames over that wait, for a joiner who had not asked for the missed ticks.
const STALL_OVER_MSEC: int = 50
## Ticks over a round trip a headset may be ahead of the agreed game, two more
## than in `test_coop_lead.gd`: here a slow machine's frames are late.
const LEAD_OVER: int = 8
const BEFORE_FRAMES: int = 60
const FRAME_USEC: int = 1000000 / 60


## Drifts and turns slowly, firing, every tick.
class Gunner extends ShipInputSource:
	func next_input(tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -100), Vector3i(0, 60 + tick % 50, 0), false, false, true)


## One host and one joiner, and what their cut did.
class Game:
	var cut_msec: int = 0
	## Cuts still to come, `BETWEEN_MSEC` after the game is back from the one before.
	var more_cuts: int = 0
	var relay: CutRelay = CutRelay.new()
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var watch: CoopHostWatch = CoopHostWatch.new()
	var cut_from: int = 0
	## The joiner's agreed tick when the cut had ended, and when it moved on, or -1.
	var tick_at_end: int = -1
	var back_msec: int = -1
	## When the joiner's ship took their input again, and how long the host's game
	## stood still at most from the joiner's return on.
	var steers_msec: int = -1
	var longest_stall_msec: int = 0
	var still_frames: int = 0
	var host_tick: int = 0
	var host_tick_at_cut: int = 0
	var host_tick_at_end: int = 0
	var checks_when_back: int = 0
	## The joiner's requests for missed ticks when the cut came, and whether after every
	## cut one had gone out by the time the game moved again.
	var asked_at_cut: int = 0
	var asked_for_ticks: bool = true
	var lost_msec: int = -1
	var host_kept_joiner: bool = false

	func name() -> String:
		return "a cut of %d ms at %d ms one way" % [cut_msec, relay.latency_msec]

	func start(header: Callable, latency_msec: int, cut_for_msec: int) -> String:
		cut_msec = cut_for_msec
		var problem: String = host.open(header.call(), Gunner.new(), "127.0.0.1")
		if problem == "" and relay.start(host.port(), latency_msec) != OK:
			problem = "the relay could not open its ports"
		return problem if problem != "" else joiner.join(header.call(), Gunner.new(), "127.0.0.1", relay.port)

	func frame(now: int) -> void:
		host.tick()
		joiner.tick()
		if cut_from == 0 or lost_msec >= 0:
			return
		if watch.observe(joiner.client, now):
			lost_msec = now - cut_from
			host_kept_joiner = host.host.client_count() == 2
		if relay.cut and now - cut_from >= cut_msec:
			relay.cut = false
			tick_at_end = joiner.client.sim.tick
			host_tick_at_end = host.client.sim.tick
		elif tick_at_end >= 0 and back_msec < 0 and joiner.client.sim.tick > tick_at_end:
			back_msec = now - cut_from - cut_msec
			checks_when_back = joiner.client.hash_checks
			asked_for_ticks = asked_for_ticks and joiner.client.catch_up.asked > asked_at_cut
		elif more_cuts > 0 and back_msec >= 0 and back_msec <= BACK_WITHIN_MSEC \
				and now - cut_from >= cut_msec + back_msec + BETWEEN_MSEC:
			more_cuts -= 1
			tick_at_end = -1
			back_msec = -1
			steers_msec = -1
			cut(now)

		if tick_at_end >= 0 and steers_msec < 0 and host.client.lockstep.last_applied[1].turn_q != Vector3i.ZERO:
			steers_msec = now - cut_from - cut_msec
		if host.client.sim.tick != host_tick or back_msec < 0:
			host_tick = host.client.sim.tick
			still_frames = 0
		else:
			still_frames += 1  # The host's own time, whatever this machine's pace.
		longest_stall_msec = maxi(longest_stall_msec, still_frames * 1000 / 60)

	func cut(now: int) -> void:
		relay.cut = true
		cut_from = now
		host_tick_at_cut = host.client.sim.tick
		asked_at_cut = joiner.client.catch_up.asked
		watch.start(joiner.client, now)

	func done(now: int) -> bool:
		var since_cut: int = now - cut_from - cut_msec
		# A game that is back too late has failed, and its second cut never comes.
		return lost_msec >= 0 or since_cut >= FLY_ON_MSEC and (back_msec < 0 or back_msec > BACK_WITHIN_MSEC
				or more_cuts == 0 and (compared() or since_cut >= HASH_LIMIT_MSEC))

	## Whether a state hash was compared since the joiner's game moved again.
	func compared() -> bool:
		return joiner.client.hash_checks > checks_when_back or not joiner.client.desyncs.is_empty()

	## How long the joiner's return may hold the host's game. A joiner who was cut off for
	## under a second of the game's own time, which a slow machine makes of a longer cut,
	## never asked for the missed ticks. ENet then brings them one by one, and only the
	## host's patience ends the wait.
	func most_stall_msec() -> int:
		return MOST_STALL_MSEC if asked_for_ticks else host.host.quiet.quiet_msec + STALL_OVER_MSEC

	func stop() -> void:
		joiner.stop()
		host.stop()
		relay.stop()


func test_a_joiner_flies_on_soon_after_a_cut_and_a_lost_host_ends_the_level() -> String:
	var games: Array[Game] = []
	var problem: String = ""
	# The last one's cut outlasts the wait: its host is gone for good.
	for case: Array in _cases() + [[5, GONE_WITHIN_MSEC]]:
		var game: Game = Game.new()
		games.append(game)
		if problem == "":
			problem = game.start(_header, case[0], case[1])
	games[TWICE].more_cuts = 1
	if problem == "":
		problem = _fly(games)
	for game: Game in games:
		if problem == "":
			problem = _check_gone(game) if game == games[-1] else _check(game)
		game.stop()
	return problem


static func _cases() -> Array:
	var cases: Array = []
	for latency: int in LATENCIES_MSEC:
		for cut: int in CUTS_MSEC:
			cases.append([latency, cut])
	return cases


static func _header() -> Replay:
	var header: Replay = Replay.new(SEED, 2)
	header.set_box(Vector3i(-12000, -10000, -30000), Vector3i(12000, 10000, 5000))
	for ship: int in 2:
		header.set_start_pose(ship, Vector3(8 * ship - 4, 0, 0), Vector3(0, 0, -1))
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string("res://data/weapons/%s.json" % id)
	loadout.resolve(texts)
	header.loadout = loadout
	return header


## Starts every game, cuts them all at once and flies until each is done.
static func _fly(games: Array[Game]) -> String:
	var limit: int = Time.get_ticks_msec() + START_LIMIT_MSEC
	while not games.all(func(game: Game) -> bool: return game.joiner.client.sim.tick >= BEFORE_FRAMES):
		if Time.get_ticks_msec() > limit:
			return "a game never started: %s" % ", ".join(games.map(func(game: Game) -> String:
					return "%d %s %s" % [game.joiner.client.sim.tick, game.host.problems(), game.joiner.problems()]))
		_frame(games)
	for game: Game in games:
		game.cut(Time.get_ticks_msec())
	while not games.all(func(game: Game) -> bool: return game.done(Time.get_ticks_msec())):
		_frame(games)
	return ""


## One 60 Hz frame of every game, with the relays running all through it.
static func _frame(games: Array[Game]) -> void:
	var until: int = Time.get_ticks_usec() + FRAME_USEC
	for game: Game in games:
		game.relay.poll()
		game.frame(Time.get_ticks_msec())
	while Time.get_ticks_usec() < until:
		for game: Game in games:
			game.relay.poll()
		OS.delay_usec(500)


static func _check(game: Game) -> String:
	var client: NetClient = game.joiner.client
	if game.lost_msec >= 0:
		return "%s ended the level after %d ms: %s" % [game.name(), game.lost_msec, game.watch.reason]
	if game.back_msec < 0 or game.back_msec > BACK_WITHIN_MSEC:
		return "%s: the joiner's game moved again %d ms after its end" % [game.name(), game.back_msec]
	if not client.desyncs.is_empty() or client.hash_checks <= game.checks_when_back or client.rejoined_at >= 0:
		return "%s: %d hashes matched since, desyncs %s, rejoined at %d" % [game.name(),
				client.hash_checks - game.checks_when_back, client.desyncs, client.rejoined_at]
	if game.host.problems() + game.joiner.problems() != "":
		return "%s: '%s' '%s'" % [game.name(), game.host.problems(), game.joiner.problems()]
	# A quarter of the pace leaves room for the host's wait and a slow test machine.
	var flown: int = game.host_tick_at_end - game.host_tick_at_cut
	if game.cut_msec > 1000 and flown < game.cut_msec * 60 / 1000 / 4:
		return "%s: the host flew only %d ticks meanwhile" % [game.name(), flown]
	if client.sim.tick < game.host.client.sim.tick - 60:
		return "%s: the joiner stays %d ticks behind" % [game.name(), game.host.client.sim.tick - client.sim.tick]
	if game.steers_msec < 0 or game.steers_msec > STEERS_WITHIN_MSEC:
		return "%s: the joiner steered again %d ms after its end" % [game.name(), game.steers_msec]
	if game.longest_stall_msec > game.most_stall_msec():
		return "%s: the joiner's return held the game for %d ms" % [game.name(), game.longest_stall_msec]
	if game.more_cuts > 0:
		return "%s: the second cut never came" % game.name()
	# The real connection's part of #3095: the lead the cut left is gone at the end.
	for end: HostedCoop in [game.host, game.joiner]:
		var most: int = LEAD_OVER + (2 * game.relay.latency_msec * 60 / 1000 if end == game.joiner else 0)
		var lead: int = end.sim().tick - end.client.sim.tick
		if lead > most:
			return "%s: the %s is %d ticks ahead of the agreed game, at most %d allowed" % [game.name(),
					"host" if end == game.host else "joiner", lead, most]
	return ""


static func _check_gone(game: Game) -> String:
	if game.lost_msec < 0 or game.lost_msec > GONE_WITHIN_MSEC or not game.watch.reason.contains("stopped answering"):
		return "a host that is gone was lost after %d ms: '%s'" % [game.lost_msec, game.watch.reason]
	# The host waits longer than its joiner: ENet's own times would have dropped them.
	if not game.host_kept_joiner:
		return "the host dropped a joiner who was still waiting"
	return ""
