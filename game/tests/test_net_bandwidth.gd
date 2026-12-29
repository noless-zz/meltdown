extends RefCounted

## MP-7's bandwidth check (#2287): a four-player session over real ENet sockets
## on 127.0.0.1, measured by each end's `NetMeter`, stays under 128 kbps
## upstream per client and 512 kbps upstream for the host.
##
## The rates are per simulated second, so a slow test machine does not change
## them. The headset estimate is `NetMeter.per_tick_bytes` (one flush a tick);
## the worst case, every message in its own datagram, is printed beside it.
## The four-player run also sends every player's head direction (#2305).

const SHIP: String = "res://data/ships/default_ship.json"
const SEED: int = 2287
const PLAYERS: int = 4
const TICKS: int = 600
const TIME_LIMIT_MSEC: int = 20000
const CLIENT_LIMIT_KBPS: float = 128.0
const HOST_LIMIT_KBPS: float = 512.0
## The game's own share, so voice on the same connection still fits under MP-7
## (#2350): the rest of each limit is the room voice has.
const HOST_GAME_BUDGET_KBPS: float = 370.0
const CLIENT_GAME_BUDGET_KBPS: float = 64.0


## Thrusts, turns, fires and aims off the nose every tick, so every input
## packet is the largest kind (`NetMessages.INPUT_AIM_SIZE`).
class BusyPilot:
	extends ShipInputSource

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new(Vector3i(100, 0, -400),
				Vector3i(0, 300 if tick % 120 < 60 else -300, 0), false, false, true)
		input.aim_q = Vector3i(120, -80, -ShipInput.SCALE)
		return input


func _sim() -> Sim:
	var sim: Sim = Sim.new(SEED, PLAYERS)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	return sim


func _run_until(host: NetHost, clients: Array[NetClient], done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		var progress: int = host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		for client: NetClient in clients:
			progress += client.poll()
		if progress == 0:
			OS.delay_usec(200)
	return true


func _stop(host: NetHost, clients: Array[NetClient]) -> void:
	for client: NetClient in clients:
		client.stop()
	host.stop()


func test_the_meter_counts_headers_datagrams_and_acks() -> String:
	var meter: NetMeter = NetMeter.new()
	var a: RefCounted = RefCounted.new()
	var b: RefCounted = RefCounted.new()
	meter.sent(a, 44)
	meter.sent(a, 44)
	meter.sent(b, 13)
	meter.received(b, 44)
	meter.received(b, 44)
	meter.flush()
	# Only acks are owed to b this time: they need a datagram of their own.
	meter.received(b, 44)
	meter.flush()
	if meter.messages_sent != 3 or meter.payload_sent != 101:
		return "sent %d messages of %d bytes, expected 3 of 101" % [meter.messages_sent, meter.payload_sent]
	if meter.datagrams_sent != 3 or meter.acks_sent != 3:
		return "%d datagrams and %d acks, expected 3 and 3" % [meter.datagrams_sent, meter.acks_sent]
	var expected: int = 101 + 3 * NetMeter.COMMAND_BYTES + 3 * NetMeter.DATAGRAM_BYTES \
			+ 3 * NetMeter.ACK_BYTES
	if meter.sent_bytes() != expected:
		return "sent_bytes %d, expected %d" % [meter.sent_bytes(), expected]
	var worst: int = 101 + 3 * (NetMeter.COMMAND_BYTES + NetMeter.DATAGRAM_BYTES) \
			+ 3 * (NetMeter.ACK_BYTES + NetMeter.DATAGRAM_BYTES)
	if meter.worst_case_bytes() != worst:
		return "worst_case_bytes %d, expected %d" % [meter.worst_case_bytes(), worst]
	var per_tick: int = 101 + 3 * NetMeter.COMMAND_BYTES + 10 * 2 * NetMeter.DATAGRAM_BYTES \
			+ 3 * NetMeter.ACK_BYTES
	if meter.per_tick_bytes(10) != per_tick:
		return "per_tick_bytes over 10 ticks %d, expected %d" % [meter.per_tick_bytes(10), per_tick]
	if meter.received_bytes() != 132 + 3 * NetMeter.COMMAND_BYTES:
		return "received_bytes %d" % meter.received_bytes()
	meter.reset()
	if meter.sent_bytes() != 0 or meter.per_tick_bytes(10) != 0 or meter.received_bytes() != 0:
		return "reset left bytes counted"
	return ""


func test_kbps_is_per_simulated_second() -> String:
	# 60 ticks are one second: 1000 bytes in a second are 8 kbps.
	if not is_equal_approx(NetMeter.kbps(1000, 60), 8.0):
		return "1000 bytes in 60 ticks gave %f kbps" % NetMeter.kbps(1000, 60)
	if not is_equal_approx(NetMeter.kbps(1000, 120), 4.0):
		return "1000 bytes in 120 ticks gave %f kbps" % NetMeter.kbps(1000, 120)
	if NetMeter.kbps(1000, 0) != 0.0:
		return "no ticks should give 0 kbps"
	return ""


func test_the_counters_match_the_encoded_sizes_of_a_short_exchange() -> String:
	var host: NetHost = NetHost.new(Sim.new(SEED, 1), "host-build")
	if host.start() != OK:
		return "the host could not open a port on 127.0.0.1"
	var client: NetClient = NetClient.new(Sim.new(SEED, 1), BusyPilot.new(), "client-build")
	var clients: Array[NetClient] = [client]
	var problem: String = ""
	if client.connect_to(host.port) != OK:
		problem = "the client could not start connecting: %s" % client.error
	if problem.is_empty() and not _run_until(host, clients, func() -> bool:
			return host.sim.tick >= NetHost.HASH_INTERVAL * 2):
		problem = "120 ticks did not finish in time"
	if problem.is_empty():
		problem = _check_errors(host, clients)
	if problem.is_empty():
		# The client: its hello, then one aimed input per message after it.
		var inputs: int = client.meter.messages_sent - 1
		var expected: int = NetMessages.encode_hello("client-build").size() \
				+ inputs * NetMessages.INPUT_AIM_SIZE
		if client.meter.payload_sent != expected:
			problem = "client counted %d payload bytes, its hello and %d inputs encode to %d" % [
					client.meter.payload_sent, inputs, expected]
	if problem.is_empty():
		# The host: its hello and welcome, one tick message a tick (#2350), one
		# hash every HASH_INTERVAL.
		var ticks: int = host.sim.tick
		var hashes: int = ticks / NetHost.HASH_INTERVAL
		var expected: int = NetMessages.encode_hello("host-build").size() + NetSessionMessages.WELCOME_SIZE \
				+ ticks * (NetMessages.TICK_HEADER_SIZE + NetInputWire.SIZE + NetInputWire.AIM_BYTES + NetMessages.TICK_WAIT_SIZE) \
				+ hashes * NetMessages.STATE_HASH_SIZE
		if host.meter.messages_sent != 2 + ticks + hashes or host.meter.payload_sent != expected:
			problem = "host counted %d messages of %d bytes, expected %d of %d" % [
					host.meter.messages_sent, host.meter.payload_sent, 2 + ticks + hashes, expected]
	_stop(host, clients)
	return problem


func test_four_players_stay_under_the_mp7_upstream_limits() -> String:
	var host: NetHost = NetHost.new(_sim(), "host-build")
	if host.start() != OK:
		return "the host could not open a port on 127.0.0.1"
	var clients: Array[NetClient] = []
	for i: int in PLAYERS:
		var client: NetClient = NetClient.new(_sim(), BusyPilot.new(), "client-%d" % i)
		client.heads.source = func() -> Vector3: return Vector3(0.3, -0.1, -1.0)
		if client.connect_to(host.port) != OK:
			_stop(host, clients)
			return "client %d could not start connecting: %s" % [i, client.error]
		clients.append(client)
	var problem: String = ""
	if not _run_until(host, clients, func() -> bool: return host.started):
		problem = "the host did not start with %d clients" % PLAYERS
	var start: int = host.sim.tick
	host.meter.reset()
	for client: NetClient in clients:
		client.meter.reset()
		client.heads.sent = 0
	if problem.is_empty() and not _run_until(host, clients, func() -> bool:
			return host.sim.tick >= start + TICKS):
		problem = "%d ticks did not finish in %d ms (host at %d)" % [TICKS, TIME_LIMIT_MSEC, host.sim.tick]
	var ticks: int = host.sim.tick - start
	if problem.is_empty():
		problem = _check_errors(host, clients)
	if problem.is_empty():
		problem = _check_rates(host, clients, ticks)
	_stop(host, clients)
	return problem


func _check_errors(host: NetHost, clients: Array[NetClient]) -> String:
	if not host.error.is_empty():
		return "host reported: %s" % host.error
	for i: int in clients.size():
		if not clients[i].error.is_empty():
			return "client %d reported: %s" % [i, clients[i].error]
		if not clients[i].desyncs.is_empty():
			return "client %d desynced: %s" % [i, clients[i].desyncs]
	return ""


func _check_rates(host: NetHost, clients: Array[NetClient], ticks: int) -> String:
	var problem: String = ""
	var client_worst: float = 0.0
	for i: int in clients.size():
		var meter: NetMeter = clients[i].meter
		var heads: int = clients[i].heads.sent
		var inputs: int = meter.messages_sent - heads
		# Inputs run ahead of the tick by INPUT_LEAD, so allow that many extra.
		if inputs < ticks or inputs > ticks + NetClient.INPUT_LEAD:
			problem = "client %d sent %d inputs in %d ticks" % [i, inputs, ticks]
		elif heads < ticks / NetHeads.INTERVAL_TICKS or heads > ticks / NetHeads.INTERVAL_TICKS + 1:
			problem = "client %d sent %d heads in %d ticks" % [i, heads, ticks]
		elif meter.payload_sent != inputs * NetMessages.INPUT_AIM_SIZE + heads * NetSessionMessages.HEAD_SIZE:
			problem = "client %d sent %d payload bytes for %d aimed inputs and %d heads" % [
					i, meter.payload_sent, inputs, heads]
		var rate: float = NetMeter.kbps(meter.per_tick_bytes(ticks), ticks)
		print("  client %d upstream: %.1f kbps (worst case %.1f, limit %.0f)" % [
				i, rate, NetMeter.kbps(meter.worst_case_bytes(), ticks), CLIENT_LIMIT_KBPS])
		if problem.is_empty() and rate >= CLIENT_GAME_BUDGET_KBPS:
			problem = "client %d sends %.1f kbps, over the game's %.0f of MP-7's %.0f" % [
					i, rate, CLIENT_GAME_BUDGET_KBPS, CLIENT_LIMIT_KBPS]
		client_worst = maxf(client_worst, rate)
	var host_rate: float = NetMeter.kbps(host.meter.per_tick_bytes(ticks), ticks)
	print("  host upstream with %d clients: %.1f kbps (worst case %.1f, limit %.0f)" % [
			PLAYERS, host_rate, NetMeter.kbps(host.meter.worst_case_bytes(), ticks), HOST_LIMIT_KBPS])
	# Every tick the host sends every player one tick message (#2350), and
	# each head to the other players.
	var relays: int = ticks * PLAYERS \
			+ ticks / NetHeads.INTERVAL_TICKS * PLAYERS * (PLAYERS - 1)
	if problem.is_empty() and host.meter.messages_sent < relays:
		problem = "host sent %d messages in %d ticks, expected at least %d relays" % [
				host.meter.messages_sent, ticks, relays]
	print("  room left for voice under MP-7: host %.1f kbps, each client %.1f kbps" % [
			HOST_LIMIT_KBPS - host_rate, CLIENT_LIMIT_KBPS - client_worst])
	if problem.is_empty() and host_rate >= HOST_GAME_BUDGET_KBPS:
		problem = "host sends %.1f kbps, over the game's %.0f of MP-7's %.0f" % [
				host_rate, HOST_GAME_BUDGET_KBPS, HOST_LIMIT_KBPS]
	return problem
