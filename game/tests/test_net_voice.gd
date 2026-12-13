extends RefCounted

## Voice chat on the game connection (MP-9, MP-7, MP-2, #2310), over real ENet
## sockets on 127.0.0.1: frames travel on their own unreliable channel, pass
## through the host labelled with the speaker's real ship, never change the
## simulation, can be muted by one listener alone, and four players talking at
## once still fit MP-7's upstream limits with the game's own traffic (#2287).

const SHIP: String = "res://data/ships/default_ship.json"
const SEED: int = 2310
const TIME_LIMIT_MSEC: int = 20000
## One 20 ms Opus frame at the capture's bitrate: 30 bytes at 12 kbps.
const OPUS_BYTES: int = VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND
const CLIENT_LIMIT_KBPS: float = 128.0
const HOST_LIMIT_KBPS: float = 512.0


## Thrusts, turns, fires and aims every tick, as in `test_net_bandwidth`, so
## inputs are the largest kind.
class BusyPilot:
	extends ShipInputSource

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new(Vector3i(100, 0, -400),
				Vector3i(0, 300 if tick % 120 < 60 else -300, 0), false, false, true)
		input.aim_q = Vector3i(120, -80, -ShipInput.SCALE)
		return input


func test_voice_rides_its_own_channel_and_never_touches_the_simulation() -> String:
	var session: Array = _start(2, false)
	if session.is_empty():
		return "the two-player session did not start"
	var host: NetHost = session[0]
	var clients: Array[NetClient] = []
	clients.assign(session[1])
	var talker: NetClient = _flying(clients, 1)
	var listener: NetClient = _flying(clients, 0)
	var problem: String = _talk(host, clients, [talker], 240)
	# Something that is not a voice frame on the voice channel is dropped by
	# the host, never read as a game message.
	talker.voice._send(talker._host, talker.meter, PackedByteArray([1, 2, 3]))
	if problem.is_empty():
		problem = _talk(host, clients, [talker], 60)
	if problem.is_empty():
		problem = _check_errors(host, clients)
	if problem.is_empty() and host.voice.refused != 1:
		problem = "the host refused %d frames, expected the one bad one" % host.voice.refused
	# The talker's frames say ship 0; the host makes them ship 1, the talker's
	# real ship, or the listener would drop them as its own.
	var heard: int = listener.voice.inbox.pop(1).size()
	if problem.is_empty() and (heard == 0 or listener.voice.inbox.taken < talker.voice.sent / 2):
		problem = "the listener took %d of %d frames, %d waiting from ship 1" % [
				listener.voice.inbox.taken, talker.voice.sent, heard]
	# Game messages are the hello and one input a tick; voice is counted apart.
	var game_messages: int = talker.meter.messages_sent - talker.voice.sent
	if problem.is_empty() and (game_messages < host.sim.tick or game_messages > host.sim.tick + 1 + NetClient.INPUT_LEAD):
		problem = "the talker sent %d game messages in %d ticks" % [game_messages, host.sim.tick]
	if problem.is_empty():
		problem = _check_same_as_silent(host)
	_stop(host, clients)
	return problem


func test_muting_a_player_stops_their_voice_for_that_listener_only() -> String:
	var session: Array = _start(3, false)
	if session.is_empty():
		return "the three-player session did not start"
	var host: NetHost = session[0]
	var clients: Array[NetClient] = []
	clients.assign(session[1])
	var muter: NetClient = _flying(clients, 2)
	var other: NetClient = _flying(clients, 1)
	muter.voice.inbox.mute(0, true)
	var problem: String = _talk(host, clients, [_flying(clients, 0), other], 120)
	if problem.is_empty():
		problem = _check_errors(host, clients)
	if problem.is_empty() and not muter.voice.inbox.pop(0).is_empty():
		problem = "the muting listener still heard ship 0"
	if problem.is_empty() and muter.voice.inbox.pop(1).is_empty():
		problem = "muting ship 0 silenced ship 1 too"
	if problem.is_empty() and other.voice.inbox.pop(0).is_empty():
		problem = "another listener lost ship 0's voice"
	_stop(host, clients)
	return problem


func test_four_talking_players_stay_under_the_mp7_upstream_limits() -> String:
	var session: Array = _start(4, true)
	if session.is_empty():
		return "the four-player session did not start"
	var host: NetHost = session[0]
	var clients: Array[NetClient] = []
	clients.assign(session[1])
	host.meter.reset()
	for client: NetClient in clients:
		client.meter.reset()
	var start: int = host.sim.tick
	var problem: String = _talk(host, clients, clients, 600)
	var ticks: int = host.sim.tick - start
	if problem.is_empty():
		problem = _check_errors(host, clients)
	for client: NetClient in clients:
		var rate: float = NetMeter.kbps(client.meter.per_tick_bytes(ticks), ticks)
		print("  client %d upstream talking: %.1f kbps (limit %.0f)" % [client.own_ship, rate, CLIENT_LIMIT_KBPS])
		if problem.is_empty() and rate >= CLIENT_LIMIT_KBPS:
			problem = "client %d sends %.1f kbps while talking, over MP-7's %.0f" % [
					client.own_ship, rate, CLIENT_LIMIT_KBPS]
		for ship: int in clients.size():
			if problem.is_empty() and ship != client.own_ship and client.voice.inbox.pop(ship).is_empty():
				problem = "client %d heard nothing from ship %d" % [client.own_ship, ship]
	var host_rate: float = NetMeter.kbps(host.meter.per_tick_bytes(ticks), ticks)
	print("  host upstream with four talking: %.1f kbps (limit %.0f), %d frames passed on" % [
			host_rate, HOST_LIMIT_KBPS, host.voice.sent])
	if problem.is_empty() and host_rate >= HOST_LIMIT_KBPS:
		problem = "the host sends %.1f kbps with four talking, over MP-7's %.0f" % [host_rate, HOST_LIMIT_KBPS]
	if problem.is_empty() and host.voice.over_budget > 0:
		problem = "the host dropped %d frames of players talking at the normal rate" % host.voice.over_budget
	_stop(host, clients)
	return problem


func test_one_player_flooding_voice_is_held_to_one_talkers_rate() -> String:
	var session: Array = _start(3, false)
	if session.is_empty():
		return "the three-player session did not start"
	var host: NetHost = session[0]
	var clients: Array[NetClient] = []
	clients.assign(session[1])
	var flooder: NetClient = _flying(clients, 0)
	var frame: PackedByteArray = PackedByteArray()
	frame.resize(VoiceMessages.MAX_OPUS_BYTES)
	frame.fill(0x33)
	var start: int = host.sim.tick
	var flood: Callable = func() -> void:
		for _frame: int in 20:
			flooder.speak(frame)
	var finished: bool = _run_until(host, clients, func() -> bool: return host.sim.tick >= start + 120, flood)
	# Let the last frames in flight reach the host before counting.
	for _round: int in 20:
		host.poll()
		OS.delay_usec(500)
	var ticks: int = host.sim.tick - start
	var cap: int = NetVoice.BURST_FRAMES + ceili(float(ticks + 1) * VoiceMessages.FRAMES_PER_SECOND
			/ NetMeter.TICKS_PER_SECOND)
	# Every frame the host passed on was the flooder's, sent to the two others.
	var passed: int = host.voice.sent / (clients.size() - 1)
	var problem: String = "" if finished else "the flood did not run 120 ticks in %d ms" % TIME_LIMIT_MSEC
	if problem.is_empty():
		problem = _check_errors(host, clients)
	print("  flood: %d frames sent, %d passed on (cap %d over %d ticks), %d dropped" % [flooder.voice.sent,
			passed, cap, ticks, host.voice.over_budget])
	if problem.is_empty() and flooder.voice.sent < 4 * cap:
		problem = "test is wrong: the flooder sent only %d frames" % flooder.voice.sent
	elif problem.is_empty() and passed > cap:
		problem = "the host passed on %d of the flooder's frames, over the cap of %d" % [passed, cap]
	elif problem.is_empty() and (host.voice.over_budget == 0 or passed < cap / 2):
		problem = "the host passed on %d and dropped %d, not one talker's rate" % [passed, host.voice.over_budget]
	_stop(host, clients)
	return problem


## Host and clients, connected and started, or [] if that failed.
func _start(players: int, with_heads: bool) -> Array:
	var host: NetHost = NetHost.new(_sim(players), "host-build")
	if host.start() != OK:
		return []
	var clients: Array[NetClient] = []
	for i: int in players:
		var client: NetClient = NetClient.new(_sim(players), BusyPilot.new(), "client-%d" % i)
		if with_heads:
			client.heads.source = func() -> Vector3: return Vector3(0.3, -0.1, -1.0)
		client.connect_to(host.port)
		clients.append(client)
	if not _run_until(host, clients, func() -> bool: return host.started, Callable()):
		_stop(host, clients)
		return []
	return [host, clients]


## Runs `ticks` more ticks with every client in `talkers` speaking fifty
## frames a second of simulated time.
func _talk(host: NetHost, clients: Array[NetClient], talkers: Array, ticks: int) -> String:
	var start: int = host.sim.tick
	var frame: PackedByteArray = PackedByteArray()
	frame.resize(OPUS_BYTES)
	frame.fill(0x5a)
	var before: Dictionary[NetClient, int] = {}
	for talker: NetClient in talkers:
		before[talker] = talker.voice.sent
	var speak: Callable = func() -> void:
		var due: int = (host.sim.tick - start) * VoiceMessages.FRAMES_PER_SECOND / NetMeter.TICKS_PER_SECOND
		for talker: NetClient in talkers:
			while talker.voice.sent < before[talker] + due and talker.speak(frame):
				pass
	if not _run_until(host, clients, func() -> bool: return host.sim.tick >= start + ticks, speak):
		return "%d ticks did not finish in %d ms (host at %d)" % [ticks, TIME_LIMIT_MSEC, host.sim.tick]
	return ""


func _run_until(host: NetHost, clients: Array[NetClient], done: Callable, each: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		if each.is_valid():
			each.call()
		var progress: int = host.poll()
		for client: NetClient in clients:
			progress += client.poll()
		if progress == 0:
			OS.delay_usec(200)
	return true


## The host's sim matches one stepped alone with the same inputs and no voice.
func _check_same_as_silent(host: NetHost) -> String:
	var silent: Sim = _sim(host.sim.ships.size())
	var pilot: BusyPilot = BusyPilot.new()
	for tick: int in host.sim.tick:
		var inputs: Array[ShipInput] = []
		for ship: int in silent.ships.size():
			# Through the wire and back, as the host received it.
			inputs.append(NetMessages.decode(NetMessages.encode_input(tick, 0, pilot.next_input(tick)))["input"])
		silent.step(inputs)
	if silent.state_hash() != host.sim.state_hash():
		return "the sim with voice differs from the silent one at tick %d" % host.sim.tick
	return ""


func _check_errors(host: NetHost, clients: Array[NetClient]) -> String:
	if not host.error.is_empty():
		return "host reported: %s" % host.error
	for client: NetClient in clients:
		if not client.error.is_empty():
			return "client %d reported: %s" % [client.own_ship, client.error]
		if not client.desyncs.is_empty():
			return "client %d desynced: %s" % [client.own_ship, client.desyncs]
		if client.hash_checks == 0:
			return "client %d checked no hashes" % client.own_ship
	return ""


func _flying(clients: Array[NetClient], ship: int) -> NetClient:
	for client: NetClient in clients:
		if client.own_ship == ship:
			return client
	return null


func _sim(players: int) -> Sim:
	var sim: Sim = Sim.new(SEED, players)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	return sim


func _stop(host: NetHost, clients: Array[NetClient]) -> void:
	for client: NetClient in clients:
		client.stop()
	host.stop()
