extends RefCounted

## The relay over real ENet sockets on 127.0.0.1 (MP-4, MP-7, #2295): the host
## and its joiners reach each other only through the room-code server. The
## host's `NetHost` and each joiner's `NetClient` are the unchanged game ends;
## `RelayHostBridge` and `RelayJoinBridge` carry their packets to the server.
##
## Every loop is bounded by `TIME_LIMIT_MSEC`, and rates are per simulated
## second, as in `test_net_bandwidth.gd`.

const SHIP: String = "res://data/ships/default_ship.json"
const SEED: int = 2295
const TICKS: int = 600
const TIME_LIMIT_MSEC: int = 30000
const CLIENT_LIMIT_KBPS: float = 128.0
const HOST_LIMIT_KBPS: float = 512.0


## Thrusts, turns, fires and aims every tick: the largest input packet.
class BusyPilot:
	extends ShipInputSource

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new(Vector3i(100, 0, -400),
				Vector3i(0, 300 if tick % 120 < 60 else -300, 0), false, false, true)
		input.aim_q = Vector3i(120, -80, -ShipInput.SCALE)
		return input


## One relayed game: the server, the host's two ends and each joiner's two.
class Relayed:
	var service: RoomService
	var host: NetHost
	var host_room: RoomClient = RoomClient.new()
	var host_bridge: RelayHostBridge
	var bridges: Array[RelayJoinBridge] = []
	var clients: Array[NetClient] = []
	## The host's own player, connected straight to its game on this machine.
	var own: NetClient = null

	func poll() -> int:
		# The server's clock is the game's simulated time, so its relay budget
		# is measured per simulated second like every rate here.
		service.poll(float(host.sim.tick) / NetMeter.TICKS_PER_SECOND)
		var progress: int = host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		host_bridge.poll()
		if own != null:
			progress += own.poll()
		for index: int in clients.size():
			bridges[index].poll()
			progress += clients[index].poll()
		return progress

	func stop() -> void:
		for index: int in clients.size():
			clients[index].stop()
			bridges[index].stop()
		if own != null:
			own.stop()
		host_bridge.stop()
		host_room.stop()
		host.stop()
		service.stop()


func _sim(players: int) -> Sim:
	var sim: Sim = Sim.new(SEED, players)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	return sim


func _run_until(game: Relayed, done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		if game.poll() == 0:
			OS.delay_usec(200)
	return true


## Starts the server and the host's room, then seats `relayed` joiners, after
## the host's own player when `own` is true. Sets `problem[0]` when something
## fails.
func _start(relayed: int, own: bool, problem: Array[String]) -> Relayed:
	var players: int = relayed + (1 if own else 0)
	var game: Relayed = Relayed.new()
	game.service = RoomService.new(RoomRegistry.new(SEED))
	game.host = NetHost.new(_sim(players), "host-build")
	if game.service.start(0, "127.0.0.1") != OK or game.host.start() != OK:
		problem[0] = "the server or the host could not open a port"
		return game
	game.host_bridge = RelayHostBridge.new(game.host_room, game.host.port)
	game.host_room.register("127.0.0.1", game.service.port, game.host.port)
	if not _run_until(game, game.host_room.answered) or game.host_room.code.is_empty():
		problem[0] = "the host got no room: %s" % game.host_room.refusal
		return game
	if own:
		game.own = NetClient.new(_sim(players), BusyPilot.new(), "own")
		game.own.connect_to(game.host.port)
	for index: int in relayed:
		var bridge: RelayJoinBridge = RelayJoinBridge.new()
		var client: NetClient = NetClient.new(_sim(players), BusyPilot.new(), "client-%d" % index)
		game.bridges.append(bridge)
		game.clients.append(client)
		if bridge.start("127.0.0.1", game.service.port, game.host_room.code) != OK \
				or client.connect_to(bridge.port) != OK:
			problem[0] = "joiner %d could not start: %s %s" % [index, bridge.error, client.error]
			return game
	if not _run_until(game, func() -> bool: return game.host.started):
		problem[0] = "the host did not start: %d of %d seated, refusals %s" % [
				game.service.relay.seated(), relayed, game.host.refusals]
	return game


func _errors(game: Relayed) -> String:
	for text: String in [game.host.error, game.host_bridge.error]:
		if not text.is_empty():
			return "host: %s" % text
	for index: int in game.clients.size():
		var client: NetClient = game.clients[index]
		if not client.error.is_empty() or not game.bridges[index].error.is_empty():
			return "joiner %d: %s %s" % [index, client.error, game.bridges[index].error]
		if not client.desyncs.is_empty():
			return "joiner %d desynced: %s" % [index, client.desyncs]
	return ""


func test_a_host_and_two_relayed_clients_play_600_ticks_in_step() -> String:
	var problem: Array[String] = [""]
	var game: Relayed = _start(2, false, problem)
	if problem[0].is_empty() and not game.service.relaying():
		problem[0] = "the server does not report relaying"
	if problem[0].is_empty() and not _run_until(game, func() -> bool:
			return game.clients.all(func(client: NetClient) -> bool: return client.sim.tick >= TICKS)):
		problem[0] = "%d ticks did not finish in time (host at %d)" % [TICKS, game.host.sim.tick]
	if problem[0].is_empty():
		problem[0] = _errors(game)
	if problem[0].is_empty():
		for index: int in game.clients.size():
			var client: NetClient = game.clients[index]
			if client.hash_checks < TICKS / NetHost.HASH_INTERVAL:
				problem[0] = "joiner %d matched only %d of the host's hashes" % [index, client.hash_checks]
	game.stop()
	return problem[0]


func test_a_joiner_leaving_frees_its_seat_and_the_host_is_told() -> String:
	var problem: Array[String] = [""]
	var game: Relayed = _start(2, false, problem)
	if problem[0].is_empty():
		game.clients[1].stop()
		if not _run_until(game, func() -> bool: return game.host.left == 1):
			problem[0] = "the host's game never saw the relayed joiner leave"
		elif game.service.relay.seated() != 1 or game.host_bridge.joiners() != 1:
			problem[0] = "%d seats and %d local connections after one left" % [
					game.service.relay.seated(), game.host_bridge.joiners()]
	if problem[0].is_empty():
		game.host_room.stop()  # The host goes: the other joiner's game is told.
		if not _run_until(game, func() -> bool: return game.clients[0].disconnected):
			problem[0] = "the remaining joiner's game was not disconnected when the host left"
	game.stop()
	return problem[0]


## Four players: the host's own and three relayed, the most a room seats.
func test_four_players_through_the_relay_stay_under_the_mp7_upstream_limits() -> String:
	var problem: Array[String] = [""]
	var game: Relayed = _start(RoomRelay.SEATS_PER_ROOM, true, problem)
	var start: int = game.host.sim.tick
	var meters: Array[NetMeter] = [game.host_room.meter]
	var sent: Array[int] = [game.host_bridge.sent_to_relay]
	for bridge: RelayJoinBridge in game.bridges:
		meters.append(bridge.room.meter)
		sent.append(bridge.sent_to_relay)
	for meter: NetMeter in meters:
		meter.reset()
	if problem[0].is_empty() and not _run_until(game, func() -> bool:
			return game.host.sim.tick >= start + TICKS):
		problem[0] = "%d ticks did not finish in time (host at %d)" % [TICKS, game.host.sim.tick]
	var ticks: int = game.host.sim.tick - start
	if problem[0].is_empty():
		problem[0] = _errors(game)
	if problem[0].is_empty():
		problem[0] = _check_relay_rates(game, meters, sent, ticks)
	if problem[0].is_empty() and game.service.budget.dropped > 0:
		problem[0] = "the relay budget dropped %d packets of a normal game" % game.service.budget.dropped
	game.stop()
	return problem[0]


func _check_relay_rates(game: Relayed, meters: Array[NetMeter], sent: Array[int], ticks: int) -> String:
	var relayed: Array[int] = [game.host_bridge.sent_to_relay]
	for bridge: RelayJoinBridge in game.bridges:
		relayed.append(bridge.sent_to_relay)
	for index: int in meters.size():
		var meter: NetMeter = meters[index]
		var name: String = "host" if index == 0 else "joiner %d" % (index - 1)
		# Every message after the reset is a relayed game packet, so the
		# relay's header and the bridges' own byte are the whole difference.
		var packets: int = relayed[index] - sent[index]
		if meter.payload_sent != packets + meter.messages_sent * (RoomMessages.DATA_HEADER_BYTES + RelayFrames.HEADER_SIZE):
			return "%s: %d payload bytes for %d bytes of game packets in %d messages" % [
					name, meter.payload_sent, packets, meter.messages_sent]
		var limit: float = HOST_LIMIT_KBPS if index == 0 else CLIENT_LIMIT_KBPS
		var rate: float = NetMeter.kbps(meter.per_tick_bytes(ticks), ticks)
		print("  %s upstream through the relay: %.1f kbps (worst case %.1f, limit %.0f)" % [
				name, rate, NetMeter.kbps(meter.worst_case_bytes(), ticks), limit])
		if rate >= limit:
			return "%s sends %.1f kbps through the relay, over MP-7's %.0f" % [name, rate, limit]
	return ""



func test_the_room_server_polls_at_the_game_rate_only_while_relaying() -> String:
	var launched: ServerMain = ServerMain.new()
	var options: ServerOptions = ServerOptions.parse(PackedStringArray(["--rooms"]))
	options.port = 0  # Any free port; the options themselves refuse 0.
	launched.start(options, "build", "127.0.0.1")
	if launched.room_service == null:
		return "the room server did not start: %s" % [launched.log_lines]
	var idle: int = launched.polls_per_second()
	var joiner: RefCounted = RefCounted.new()
	launched.room_service.relay.seat(joiner, RefCounted.new())
	var relaying: int = launched.polls_per_second()
	launched.room_service.relay.joiner_left(joiner)
	var after: int = launched.polls_per_second()
	launched.room_service.stop()
	if idle != ServerMain.ROOMS_POLLS_PER_SECOND or after != idle:
		return "the idle room server polls %d and %d times a second" % [idle, after]
	return "" if relaying == ServerMain.MAX_POLLS_PER_SECOND else "a relaying server polls %d times a second" % relaying
