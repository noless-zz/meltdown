extends RefCounted

## One host and four clients over real ENet sockets on 127.0.0.1, every end
## behind a `NetLink`, for the soak tests (#2286, gate G5's automated half).
## `test_net_soak.gd` runs short soaks in CI; `net_soak_30min.gd` runs the
## 30-minute one by hand. Both use this file so they fly the same session.
##
## Each client is flown by a `BotPilot` reading its own copy of the sim, and
## the session is four armed ships against armed drones from the same seed.
## With `predict` each client flies its own ship ahead (#2291): its bot reads
## the predicted sim, and it samples one input per 60 Hz tick of link time
## from the moment it is welcomed, as a headset would.
##
## With `level` set the session flies that generated level instead of open
## space (#2935). `drop` cuts a player off and `rejoin` brings them back (#2962).
##
## Time is the links' clock. A frame polls every end, then keeps polling until
## every message sent has been received (the meters' counts agree), and only
## then moves every link's clock on by `FRAME_MSEC`. So when a packet arrives
## never depends on how fast the machine or its sockets are, and the same
## seeds give the same session: a failing soak replays.

const NetSoakLevel := preload("res://tests/net_soak_level.gd")
const SHIP: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const WEAPONS: String = "res://data/weapons/"
const PLAYERS: int = 4
const DRONES: int = 3
## One frame of a 72 Hz headset, rounded to whole milliseconds.
const FRAME_MSEC: int = 14
## Wall-clock limit for one frame's messages to cross the sockets.
const DRAIN_LIMIT_MSEC: int = 3000
## How long the host waits for a client without prediction (#2928): for ever.
## Such a client answers each tick only once it has the last, so a tick always
## waits a round trip, and two after a loss. No headset flies that way.
const LOCKSTEP_QUIET_MSEC: int = 1 << 40

## Set before `start` to change the session: how many ships and drones, where
## the ships start (empty: 4 m apart) and face (empty: all along -z), and
## scripted pilots by ship (empty: each client's `BotPilot`).
var players: int = PLAYERS
var drones: int = DRONES
var positions: Array[Vector3] = []
var facings: Array[Basis] = []
var pilots: Array[ShipInputSource] = []
## Nobody flies ahead before every player is in, as in the game (#3095). Without it
## the first one in stays 60 ticks ahead for good, each to fly again for every answer.
var start_together: bool = false
## The generated level to fly, built for `players` ships; null for open space.
var level: NetSoakLevel = null
var host: NetHost = null
var clients: Array[NetClient] = []
## The host's link first, then each client's.
var links: Array[NetLink] = []
var frames: int = 0
## Set when the session could not be set up or a frame could not drain.
var error: String = ""

var _seed: int = 0
var _predict: bool = false
var _all_in: bool = false
## Link time each client was welcomed at, or -1, and the tick it started from.
var _welcomed_at: Array[int] = []
var _first_tick: Array[int] = []
## Messages sent to and by players since replaced by their rejoin.
var _gone_received: int = 0
var _gone_sent: int = 0


## `link_seed` seeds every link (each end adds its own index), so the same
## value drops and delays the same packets.
func _init(sim_seed: int, link_seed: int, latency_msec: int, loss: float, resend: bool = true,
		jitter_msec: int = 0, predict: bool = false) -> void:
	_seed = sim_seed
	_predict = predict
	for i: int in PLAYERS + 1:
		var link: NetLink = NetLink.new(link_seed * 31 + i, latency_msec, loss, jitter_msec)
		link.resend = resend
		links.append(link)


## Opens the host and connects the clients one at a time, so client i always
## flies ship i. Returns "" or what went wrong.
func start(max_frames: int) -> String:
	if level != null and not level.error.is_empty():
		error = level.error
		return error
	host = NetHost.new(_sim(), "soak")
	host.link = links[0]
	if not _predict:
		host.quiet.quiet_msec = LOCKSTEP_QUIET_MSEC
	if host.start() != OK:
		error = "the host could not open a port on 127.0.0.1"
		return error
	links.resize(players + 1)
	for i: int in players:
		var client: NetClient = _client(i)
		_welcomed_at.append(-1)
		_first_tick.append(0)
		if client.connect_to(host.port) != OK:
			error = "client %d could not start connecting: %s" % [i, client.error]
			return error
		clients.append(client)
		if not run_until(func() -> bool: return client.accepted, max_frames):
			error = error if not error.is_empty() else "client %d was not accepted in %d frames" % [i, max_frames]
			return error
	return ""


## Cuts player `ship` off between two frames, as a lost Wi-Fi does: what they
## had on its way to the host never arrives. Returns "" or what went wrong.
func drop(ship: int) -> String:
	var peer: ENetPacketPeer = host.door.clients[ship]
	links[0]._held.assign(links[0]._held.filter(func(packet: Dictionary) -> bool: return packet["peer"] != peer))
	clients[ship].stop()
	var deadline: int = Time.get_ticks_msec() + DRAIN_LIMIT_MSEC
	while host.door.clients[ship] != null:
		if Time.get_ticks_msec() > deadline:
			return "the host never saw ship %d's player drop" % ship
		OS.delay_usec(50)
		host.poll(0)
	return ""


## Brings back the player `drop` cut off: a new client with the old one's token
## and a link of its own. What the old one had found wrong is kept in `error`.
func rejoin(ship: int) -> String:
	var old: NetClient = clients[ship]
	error = _check_client(ship)
	_gone_received += old.meter.messages_received
	_gone_sent += old.meter.messages_sent
	links.append(links[ship + 1])
	links[ship + 1] = NetLink.new(links[0].link_seed + links.size(), links[0].latency_msec,
			links[0].loss, links[0].jitter_msec)
	_welcomed_at[ship] = -1
	clients[ship] = _client(ship)
	clients[ship].rejoin_as(old.own_ship, old.rejoin_token)
	if error.is_empty() and clients[ship].connect_to(host.port) != OK:
		error = "ship %d's player could not start connecting: %s" % [ship, clients[ship].error]
	return error


## Runs frames until `done` returns true; false if `max_frames` ran out first
## or a frame failed.
func run_until(done: Callable, max_frames: int) -> bool:
	var last: int = frames + max_frames
	while not done.call():
		if frames >= last or not frame():
			return false
	return true


## One frame: poll, drain the sockets, move the clocks on.
func frame() -> bool:
	var deadline: int = Time.get_ticks_msec() + DRAIN_LIMIT_MSEC
	if _predict:
		_sample()
	_poll_all(FRAME_MSEC if frames > 0 else 0)
	while not _drained():
		if Time.get_ticks_msec() > deadline:
			error = "messages did not cross the sockets within %d ms at frame %d" % [DRAIN_LIMIT_MSEC, frames]
			return false
		OS.delay_usec(50)
		_poll_all(0)
	for link: NetLink in links:
		link.advance(FRAME_MSEC)
	frames += 1
	return true


## "" when no end reported a problem and every client matched the host's hash
## at every `HASH_INTERVAL` it reached; else the first problem.
func check() -> String:
	if not error.is_empty():
		return error
	if not host.error.is_empty():
		return "host reported: %s" % host.error
	for i: int in clients.size():
		var problem: String = _check_client(i)
		if not problem.is_empty():
			return problem
	return ""


func _check_client(i: int) -> String:
	var client: NetClient = clients[i]
	if not client.error.is_empty():
		return "client %d reported: %s" % [i, client.error]
	if not client.desyncs.is_empty():
		return "client %d desynced at tick %s" % [i, client.desyncs[0]["tick"]]
	# The host's hash for the last interval may still be on its way, and one who
	# came back has only the intervals since.
	var reached: int = client.sim.tick / NetHost.HASH_INTERVAL \
			- maxi(client.rejoined_at, 0) / NetHost.HASH_INTERVAL
	if client.hash_checks < reached - 1:
		return "client %d matched %d hashes by tick %d, expected %d" % [
				i, client.hash_checks, client.sim.tick, reached]
	return ""


## One line on how the soak went, for the test log.
func summary() -> String:
	var lost: int = 0
	var packets: int = 0
	for link: NetLink in links:
		lost += link.lost
		packets += link.packets
	var seconds: float = frames * FRAME_MSEC / 1000.0
	return "%d ticks in %.1f s of link time (%.1f ticks/s), %d of %d packets lost, hash %d" % [
			host.sim.tick, seconds, host.sim.tick / maxf(seconds, 0.001), lost, packets,
			host.sim.state_hash()]


func stop() -> void:
	for client: NetClient in clients:
		client.stop()
	if host != null:
		host.stop()


## A client for ship `i` on its link, not connected yet.
func _client(i: int) -> NetClient:
	var sim: Sim = _sim()
	var client: NetClient = NetClient.new(sim, _pilot(sim, i), "soak")
	if _predict:
		client.set_input_source(_pilot(client.enable_prediction().predicted, i))
	if not pilots.is_empty():
		client.set_input_source(pilots[i])
	if level != null and i == 0:
		client.agreed_tick = level.watch
	client.link = links[i + 1]
	return client


func _pilot(sim: Sim, ship: int) -> BotPilot:
	return level.pilot(sim, ship) if level != null else BotPilot.new(sim, ship)


func _sim() -> Sim:
	if level != null:
		return level.new_sim()
	var sim: Sim = Sim.new(_seed, players)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	var weapon: WeaponDef = WeaponDef.parse_json(
			FileAccess.get_file_as_string(WEAPONS + def.weapon + ".json"))
	for i: int in drones:
		sim.spawn_robot(def, Vector3(-12.0 + 12.0 * i, 0.0, -40.0), Basis.IDENTITY, weapon)
	for ship: int in players:
		var position: Vector3 = positions[ship] if ship < positions.size() \
				else Vector3(-6.0 + 4.0 * ship, 0.0, 0.0)
		sim.set_start_pose(ship, position, facings[ship] if ship < facings.size() else Basis.IDENTITY)
	return sim


## Each welcomed client samples every 60 Hz tick its link clock has passed.
func _sample() -> void:
	_all_in = _all_in or (clients.size() == players
			and clients.all(func(client: NetClient) -> bool: return client.own_ship >= 0))
	if start_together and not _all_in:
		return
	for i: int in clients.size():
		var client: NetClient = clients[i]
		# Set by the welcome, or after a rejoin by the host's state.
		if client.prediction.own_ship < 0:
			continue
		var now: int = links[i + 1].now_msec
		if _welcomed_at[i] < 0:
			_welcomed_at[i] = now
			_first_tick[i] = client.prediction.local_tick
		var due: int = _first_tick[i] + (now - _welcomed_at[i]) * 60 / 1000 + 1
		while client.prediction.local_tick < due and _fly_tick(i):
			pass


## One sampled tick of client `i`; `net_soak_drawn.gd` flies it through a session.
func _fly_tick(i: int) -> bool:
	return clients[i].tick_local()


## `elapsed_msec` is link time, so how long the host waits for a player does
## not depend on how often a frame had to poll (#2928).
func _poll_all(elapsed_msec: int) -> void:
	host.poll(elapsed_msec)
	for client: NetClient in clients:
		client.poll()


func _drained() -> bool:
	var to_clients: int = _gone_received
	var from_clients: int = _gone_sent
	for client: NetClient in clients:
		to_clients += client.meter.messages_received
		from_clients += client.meter.messages_sent
	return host.meter.messages_sent == to_clients and host.meter.messages_received == from_clients
