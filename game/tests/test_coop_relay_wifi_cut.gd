extends RefCounted

## A player joined by room code flies on after a Wi-Fi cut of up to five seconds
## (#3031, MP-8, MP-4, MP-6): each game is a host and a joiner with a
## `HostedCoop` of their own, reaching each other only through a room server on
## 127.0.0.1, and a UDP relay (`udp_cut_relay.gd`) cuts either the joiner's
## connection to the server or the host's, both ways. A cut that outlasts the
## wait still ends the level for the joiner, with the reason. It takes wall time,
## as ENet's resending does: all games fly side by side to keep it short.

const CutRelay := preload("res://tests/udp_cut_relay.gd")
const SEED: int = 3031
const SHIP: String = "res://data/ships/default_ship.json"
const CUTS_MSEC: Array[int] = [1000, 3000, 5000]
const LATENCIES_MSEC: Array[int] = [5, 75]
## The aim, as #3005 has it; the measured times go in the pull request.
const BACK_WITHIN_MSEC: int = 2000
const GONE_WITHIN_MSEC: int = 10000
const FLY_ON_MSEC: int = 3000
## The host sends a state hash once in 60 ticks, and a busy machine flies fewer than
## that in `FLY_ON_MSEC`. So a game that is back flies on until one has been compared,
## or for this long after its cut (#3116).
const HASH_LIMIT_MSEC: int = 15000
const START_LIMIT_MSEC: int = 15000
const BEFORE_TICKS: int = 60
const FRAME_USEC: int = 1000000 / 60


## Drifts and turns slowly, firing, every tick.
class Gunner extends ShipInputSource:
	func next_input(tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -100), Vector3i(0, 60 + tick % 50, 0), false, false, true)


## One host and one joiner through their own room server, and what the cut did.
class Game:
	var host_side: bool = false
	var cut_msec: int = 0
	var service: RoomService = RoomService.new(RoomRegistry.new(SEED))
	var relay: CutRelay = CutRelay.new()
	var room: RoomClient = RoomClient.new()
	var host_bridge: RelayHostBridge = null
	var join_bridge: RelayJoinBridge = RelayJoinBridge.new()
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var watch: CoopHostWatch = CoopHostWatch.new()
	var cut_from: int = 0
	var tick_at_end: int = -1
	var back_msec: int = -1
	var checks_when_back: int = 0
	var host_tick_at_cut: int = 0
	var host_tick_at_end: int = 0
	var lost_msec: int = -1

	func name() -> String:
		return "a cut of %d ms on the %s's side at %d ms one way" % [cut_msec,
			"host" if host_side else "joiner", relay.latency_msec]

	## Opens the server, the host's room (through the cut relay when `host_side`)
	## and the joiner's seat (through it otherwise). "" or why not.
	func start(header: Callable, latency_msec: int, cut_for_msec: int, on_host: bool) -> String:
		cut_msec = cut_for_msec
		host_side = on_host
		if service.start(0, "127.0.0.1") != OK or relay.start(service.port, latency_msec) != OK:
			return "the server or the cut relay could not open a port"
		var problem: String = host.open(header.call(), Gunner.new(), "127.0.0.1")
		if problem != "":
			return problem
		host_bridge = RelayHostBridge.new(room, host.port())
		room.register("127.0.0.1", relay.port if host_side else service.port, host.port())
		var limit: int = Time.get_ticks_msec() + START_LIMIT_MSEC
		while room.code == "" and room.refusal == "" and Time.get_ticks_msec() < limit:
			poll()
			OS.delay_msec(1)
		if room.code == "":
			return "the host got no room: '%s'" % room.refusal
		if join_bridge.start("127.0.0.1", service.port if host_side else relay.port, room.code) != OK:
			return "the joiner's seat could not open: %s" % join_bridge.error
		return joiner.join(header.call(), Gunner.new(), "127.0.0.1", join_bridge.port)

	## The server, the relay and both bridges, about every millisecond.
	func poll() -> void:
		service.poll(Time.get_ticks_msec() / 1000.0)
		relay.poll()
		room.poll()
		if host_bridge != null:
			host_bridge.poll()
		join_bridge.poll()

	func frame(now: int) -> void:
		host.tick()
		joiner.tick()
		if cut_from == 0 or lost_msec >= 0:
			return
		if watch.observe(joiner.client, now):
			lost_msec = now - cut_from
		if relay.cut and now - cut_from >= cut_msec:
			relay.cut = false
			tick_at_end = joiner.client.sim.tick
			host_tick_at_end = host.client.sim.tick
		elif tick_at_end >= 0 and back_msec < 0 and joiner.client.sim.tick > tick_at_end:
			back_msec = now - cut_from - cut_msec
			checks_when_back = joiner.client.hash_checks

	func cut(now: int) -> void:
		relay.cut = true
		cut_from = now
		host_tick_at_cut = host.client.sim.tick
		watch.start(joiner.client, now)

	func done(now: int) -> bool:
		var since_cut: int = now - cut_from - cut_msec
		return lost_msec >= 0 or since_cut >= FLY_ON_MSEC and (back_msec < 0 or compared() or since_cut >= HASH_LIMIT_MSEC)

	## Whether a state hash was compared since the joiner's game moved again.
	func compared() -> bool:
		return joiner.client.hash_checks > checks_when_back or not joiner.client.desyncs.is_empty()

	func problems() -> String:
		return " ".join([host.problems(), joiner.problems(), room.refusal, host_bridge.error if host_bridge else "",
			join_bridge.error, ", ".join(service.events.filter(func(line: String) -> bool:
				return line.contains("cut off")))]).strip_edges()

	func stop() -> void:
		joiner.stop()
		join_bridge.stop()
		if host_bridge != null:
			host_bridge.stop()
		room.stop()
		host.stop()
		relay.stop()
		service.stop()


func test_a_code_joined_player_flies_on_after_a_cut_on_either_side() -> String:
	var games: Array[Game] = []
	var problem: String = ""
	# The last two outlast the wait: the host, or the server, is gone for good.
	for case: Array in _cases() + [[5, GONE_WITHIN_MSEC, false], [5, GONE_WITHIN_MSEC, true]]:
		var game: Game = Game.new()
		games.append(game)
		if problem == "":
			problem = game.start(_header, case[0], case[1], case[2])
			if problem != "":
				problem = "%s: %s" % [game.name(), problem]
	if problem == "":
		problem = _fly(games)
	var times: Array[String] = []
	for game: Game in games:
		if problem == "":
			problem = _check_gone(game) if game.cut_msec == GONE_WITHIN_MSEC else _check(game)
		if game.cut_msec != GONE_WITHIN_MSEC:
			times.append("%d ms %s side %d ms: back after %d ms" % [game.cut_msec,
				"host" if game.host_side else "joiner", game.relay.latency_msec, game.back_msec])
		game.stop()
	print("relay cut: " + "; ".join(times))
	return problem


static func _cases() -> Array:
	var cases: Array = []
	for host_side: bool in [false, true]:
		for latency: int in LATENCIES_MSEC:
			for cut: int in CUTS_MSEC:
				cases.append([latency, cut, host_side])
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
	while not games.all(func(game: Game) -> bool: return game.joiner.client.sim.tick >= BEFORE_TICKS):
		if Time.get_ticks_msec() > limit:
			return "a game never started: %s" % ", ".join(games.map(func(game: Game) -> String:
					return "%d %s" % [game.joiner.client.sim.tick, game.problems()]))
		_frame(games)
	for game: Game in games:
		game.cut(Time.get_ticks_msec())
	# A game that is done is flown no further, which leaves its time to the longer cuts.
	var flying: Array[Game] = games.duplicate()
	while not flying.is_empty():
		_frame(flying)
		flying = flying.filter(func(game: Game) -> bool: return not game.done(Time.get_ticks_msec()))
	return ""


## One 60 Hz frame of every game, with the servers, relays and bridges running all through it.
static func _frame(games: Array[Game]) -> void:
	var until: int = Time.get_ticks_usec() + FRAME_USEC
	for game: Game in games:
		game.poll()
		game.frame(Time.get_ticks_msec())
	while Time.get_ticks_usec() < until:
		for game: Game in games:
			game.poll()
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
	if game.problems() != "":
		return "%s: %s" % [game.name(), game.problems()]
	if client.sim.tick < game.host.client.sim.tick - 60:
		return "%s: the joiner stays %d ticks behind" % [game.name(), game.host.client.sim.tick - client.sim.tick]
	return ""


static func _check_gone(game: Game) -> String:
	if game.lost_msec < 0 or game.lost_msec > GONE_WITHIN_MSEC or not game.watch.reason.contains("stopped answering"):
		return "%s: lost after %d ms: '%s'" % [game.name(), game.lost_msec, game.watch.reason]
	return ""
