class_name CoopBotHost
extends RefCounted

## A four-player co-op session hosted inside the running game for the m5 soak
## (#2311, PRF-9, G5), and the base of the `coop_host` step's session, which
## holds no other player's simulation (`CoopHostGame`, #2703): one `NetHost`
## and four `NetClient`s on 127.0.0.1, each flying its own ship ahead (#2291)
## with a `BotPilot` that reads its predicted sim, as every headset does (#2960).
## Client 0 stands for the headset's own ship, clients 1 to 3 are the three bot
## players, so the host simulates and relays for four players while the scene draws.
##
## It is driven by the frames the check gets (`frame`), with the wall time
## since the start: every 60 Hz tick of it polls the ends once and has each
## client send one input, as `HostedCoop.tick` does, so the host steps at the
## game's rate whatever the round trip is. With `latency_msec` and `loss` (the
## G5 soak) every end gets a `NetLink` (#2286) whose clock moves with those ticks.
##
## Nothing here writes the scene's own session (MP-2): this session is separate.

const SHIP: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const WEAPONS: String = "res://data/weapons/"
const PLAYERS: int = 4
const DRONES: int = 3
const SESSION_SEED: int = 2311
const BUILD: String = "m5"

var host: NetHost = null
var clients: Array[NetClient] = []
## The host's link first, then each client's; empty without a link.
var links: Array[NetLink] = []
## Why the session could not go on; empty while it runs.
var error: String = ""
## Inputs not sampled because a client was `ClientPrediction.MAX_AHEAD` ticks
## ahead of the agreed sim, over all clients.
var stalls: int = 0

## Ticks the wall time has asked for so far, flown or dropped, and those flown.
var _ticks_asked: int = 0
var _ticks_run: int = 0


## `latency_msec` and `loss` of 0 give a plain local link.
func _init(latency_msec: int = 0, loss: float = 0.0, link_seed: int = 0) -> void:
	if latency_msec <= 0 and loss <= 0.0:
		return
	for i: int in PLAYERS + 1:
		links.append(NetLink.new(link_seed * 31 + i, latency_msec, loss))


## Opens the host and starts connecting client 0. Returns "" or the problem.
func start() -> String:
	host = NetHost.new(_sim(), BUILD)
	if not links.is_empty():
		host.link = links[0]
	if host.start() != OK:
		error = "the host could not open a port on 127.0.0.1"
		return error
	return _connect_next()


## True once every client was accepted.
func connected() -> bool:
	return clients.size() == PLAYERS and clients.all(func(client: NetClient) -> bool: return client.accepted)


## Players let in.
func players() -> int:
	return clients.size()


## One frame, `now_msec` of wall time after the start: runs the ticks due by
## then. As in the game (`LocalSession.advance`) a frame runs only so many and
## drops the rest, so a machine too slow for the session shows as too few ticks
## a second and not as ever longer frames.
func frame(now_msec: int) -> void:
	if error != "" or host == null:
		return
	var due: int = now_msec * 60 / 1000 - _ticks_asked
	_ticks_asked += due
	for tick: int in mini(due, LocalSession.MAX_TICKS_PER_ADVANCE):
		_tick()
		if error != "":
			return


## The lowest tick any client has flown to.
func slowest_tick() -> int:
	var lowest: int = host.sim.tick if host != null else 0
	for client: NetClient in clients:
		lowest = mini(lowest, client.sim.tick)
	return lowest


## Every desync any client reported, as "client i at tick t".
func desyncs() -> Array[String]:
	var found: Array[String] = []
	for i: int in clients.size():
		for desync: Dictionary in clients[i].desyncs:
			found.append("client %d at tick %d" % [i, desync["tick"]])
		if clients[i].error != "":
			found.append("client %d: %s" % [i, clients[i].error])
	return found


## The fewest state-hash checks any client made; 0 with no clients. A client
## that never compared a hash cannot show a desync, so 0 fails the session.
func fewest_hash_checks() -> int:
	if clients.is_empty():
		return 0
	var fewest: int = clients[0].hash_checks
	for client: NetClient in clients:
		fewest = mini(fewest, client.hash_checks)
	return fewest


## Packets the links lost at least once (resent later), over all ends.
func lost_packets() -> int:
	var lost: int = 0
	for link: NetLink in links:
		lost += link.lost
	return lost


func stop() -> void:
	for client: NetClient in clients:
		client.stop()
	if host != null:
		host.stop()


## One 60 Hz tick. Clients connect one at a time, so client i always flies ship
## i, and none flies before all are in: the first would only run into
## `ClientPrediction.MAX_AHEAD` and keep that lead for the whole session.
func _tick() -> void:
	# Whole milliseconds that add up to a second every 60 ticks.
	var msec: int = (_ticks_run + 1) * 1000 / 60 - _ticks_run * 1000 / 60
	_ticks_run += 1
	for link: NetLink in links:
		link.advance(msec)
	host.poll(msec)
	for client: NetClient in clients:
		client.poll()
	if connected():
		for client: NetClient in clients:
			if not client.tick_local():
				stalls += 1
	elif clients[-1].accepted:
		error = _connect_next()
	elif not clients[-1].refusal.is_empty() or clients[-1].disconnected:
		error = "bot client %d was not let in: %s%s" % [clients.size() - 1, clients[-1].refusal, clients[-1].error]
	if host.error != "":
		error = "the host reported: %s" % host.error


func _connect_next() -> String:
	var i: int = clients.size()
	var client: NetClient = NetClient.new(_sim(), null, BUILD)
	client.set_input_source(BotPilot.new(client.enable_prediction().predicted, i))
	if not links.is_empty():
		client.link = links[i + 1]
	if client.connect_to(host.port) != OK:
		return "bot client %d could not start connecting: %s" % [i, client.error]
	clients.append(client)
	return ""


## Four armed ships and three armed drones ahead of them, as the net soak flies.
func _sim() -> Sim:
	var sim: Sim = Sim.new(SESSION_SEED, PLAYERS)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	var weapon: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPONS + def.weapon + ".json"))
	for i: int in DRONES:
		sim.spawn_robot(def, Vector3(-12.0 + 12.0 * i, 0.0, -40.0), Basis.IDENTITY, weapon)
	for ship: int in PLAYERS:
		sim.set_start_pose(ship, Vector3(-6.0 + 4.0 * ship, 0.0, 0.0), Basis.IDENTITY)
	return sim
