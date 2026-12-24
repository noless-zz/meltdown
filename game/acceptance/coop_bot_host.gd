class_name CoopBotHost
extends RefCounted

## A four-player co-op session hosted inside the running game for the m5 soak
## (#2311, PRF-9, G5), and the base of the `coop_host` step's session, which
## holds no other player's simulation (`CoopHostGame`, #2703): one `NetHost`
## and four `NetClient`s on 127.0.0.1, each client flown by `BotPilot`. Client 0 stands for the
## headset's own ship, clients 1 to 3 are the three bot players, so the host
## simulates and relays for four players while the scene draws.
##
## It is driven by the frames the check gets (`frame`), with the wall time
## since the start: the host is polled only while its tick is behind 60 per
## second, so the session runs at the game's rate and not as fast as the frames
## come. With `latency_msec` and `loss` (the G5 soak) every end gets a
## `NetLink` (#2286) whose clock moves with the wall time.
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
## Ticks the host had stepped when the session was started for measuring.
var start_tick: int = 0

var _last_msec: int = 0
## Frame time not yet handed to the host because it skipped polling.
var _unpolled_msec: int = 0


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


## One frame, `now_msec` of wall time after the start. Clients connect one at a
## time, so client i always flies ship i.
func frame(now_msec: int) -> void:
	if error != "" or host == null:
		return
	var step_msec: int = maxi(0, now_msec - _last_msec)
	_last_msec = now_msec
	for link: NetLink in links:
		link.advance(step_msec)
	_unpolled_msec += step_msec
	if host.sim.tick < start_tick + now_msec * 60 / 1000 or not connected():
		# The host's voice budget runs on this time (#2310), so a frame it
		# skips still counts on the next poll.
		host.poll(_unpolled_msec)
		_unpolled_msec = 0
	for client: NetClient in clients:
		client.poll()
	if not connected():
		if clients[-1].accepted:
			error = _connect_next()
		elif not clients[-1].refusal.is_empty() or clients[-1].disconnected:
			error = "bot client %d was not let in: %s%s" % [clients.size() - 1, clients[-1].refusal, clients[-1].error]
	if host.error != "":
		error = "the host reported: %s" % host.error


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


func _connect_next() -> String:
	var i: int = clients.size()
	var sim: Sim = _sim()
	var client: NetClient = NetClient.new(sim, BotPilot.new(sim, i), BUILD)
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
