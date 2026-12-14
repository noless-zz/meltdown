extends RefCounted

## Head direction over the network (#2305, MP-10): each player's head goes in
## its own small unreliable message ten times a second, beside the inputs and
## never in the simulation or its hash (MP-2). A lost head is replaced by the
## next one and a late one is ignored, so neither can change what is stepped.
##
## The networked test runs a host and two clients over real ENet sockets on
## 127.0.0.1, bounded by `TIME_LIMIT_MSEC`.

const SHIP: String = "res://data/ships/default_ship.json"
const SEED: int = 2305
const TICKS: int = 240
const TIME_LIMIT_MSEC: int = 30000
## One axis of a quantised direction is within this of the original.
const QUANT_TOLERANCE: float = 0.0002


## Thrusts and turns by a pattern of the tick alone, so a local sim can replay
## exactly what the host stepped.
class PatternPilot:
	extends ShipInputSource
	var turn: int = 0

	func _init(p_turn: int) -> void:
		turn = p_turn

	func next_input(tick: int) -> ShipInput:
		var thrust: int = ShipInput.SCALE if tick % 90 < 45 else -ShipInput.SCALE / 2
		return ShipInput.new(Vector3i(0, 0, -thrust), Vector3i(0, turn, 0), false, false, tick % 30 == 0)


func _sim() -> Sim:
	var sim: Sim = Sim.new(SEED, 2)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	sim.set_start_pose(0, Vector3(-20.0, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(20.0, 0.0, 0.0), Basis.IDENTITY)
	return sim


func _head_bytes(ship: int, sequence: int, direction: Vector3) -> PackedByteArray:
	return NetSessionMessages.encode_head(ship, sequence, direction)


func test_a_head_is_a_small_message_sent_ten_times_a_second() -> String:
	var due: int = 0
	for tick: int in 60:
		if NetHeads.due(tick):
			due += 1
	if due != 10:
		return "%d heads due in one second, expected 10" % due
	var direction: Vector3 = Vector3(0.3, -0.2, -0.9).normalized()
	var bytes: PackedByteArray = _head_bytes(3, 1234, direction)
	if bytes.size() != NetSessionMessages.HEAD_SIZE or NetSessionMessages.HEAD_SIZE > 13:
		return "a head is %d bytes, expected %d" % [bytes.size(), NetSessionMessages.HEAD_SIZE]
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error"):
		return "the head did not decode: %s" % message["error"]
	if message["type"] != NetSessionMessages.TYPE_HEAD or message["ship"] != 3 or message["sequence"] != 1234 \
			or message["map_held"]:
		return "decoded %s" % message
	if not NetMessages.decode(NetSessionMessages.encode_head(3, 1240, direction, true))["map_held"]:
		return "a held map did not travel with the head"
	var back: Vector3 = message["direction"]
	for axis: int in 3:
		if absf(back[axis] - direction[axis]) > QUANT_TOLERANCE:
			return "axis %d came back %f, sent %f" % [axis, back[axis], direction[axis]]
	var zero: PackedByteArray = _head_bytes(0, 6, Vector3.FORWARD)
	for i: int in 6:
		zero.encode_u8(6 + i, 0)
	if not NetMessages.decode(zero).has("error"):
		return "a zero direction was accepted"
	if not _head_bytes(0, -1, Vector3.FORWARD).is_empty():
		return "a negative sequence was encoded"
	return ""


func test_a_late_head_is_ignored_and_the_newest_kept() -> String:
	var heads: NetHeads = NetHeads.new()
	if heads.direction(1) != Vector3.FORWARD:
		return "a ship with no head yet should look straight ahead"
	var left: Vector3 = Vector3.LEFT
	var up: Vector3 = Vector3.UP
	heads.take(1, 12, left)
	heads.take(1, 6, up)
	heads.take(1, 12, up)
	if heads.direction(1) != left or heads.taken != 1 or heads.stale != 2:
		return "after a late and a repeated head: %s, taken %d, stale %d" % [
				heads.direction(1), heads.taken, heads.stale]
	heads.take(1, 18, up)
	if heads.direction(1) != up:
		return "a newer head was not kept"
	return ""


func test_lost_and_reordered_heads_never_change_the_sim() -> String:
	var client: NetClient = NetClient.new(_sim())
	var before: int = client.sim.state_hash()
	var looks: Array[Vector3] = [Vector3.LEFT, Vector3.UP, Vector3.RIGHT, Vector3.DOWN, Vector3.BACK]
	# Sequences 6 to 30 arrive shuffled, with 18 lost on the way.
	for sequence: int in [12, 6, 30, 24]:
		client._receive(_head_bytes(1, sequence, looks[sequence / 6 - 1]))
	if not client.error.is_empty():
		return "the client reported: %s" % client.error
	if client.heads.direction(1).distance_to(looks[4]) > QUANT_TOLERANCE:
		return "ship 1 looks %s, expected the newest head %s" % [client.heads.direction(1), looks[4]]
	# 12 and 30 are kept; 6 and 24 come after a newer one and are dropped.
	if client.heads.taken != 2 or client.heads.stale != 2:
		return "taken %d and stale %d, expected 2 and 2" % [client.heads.taken, client.heads.stale]
	if client.sim.state_hash() != before or client.sim.tick != 0:
		return "heads changed the sim"
	return ""


func test_heads_travel_beside_the_inputs_and_out_of_the_hash() -> String:
	var host: NetHost = NetHost.new(_sim(), "host")
	if host.start() != OK:
		return "the host could not open a port on 127.0.0.1"
	var pilots: Array[PatternPilot] = [PatternPilot.new(200), PatternPilot.new(-150)]
	var looks: Array[Vector3] = [Vector3(-0.5, 0.2, -1.0).normalized(), Vector3(0.4, -0.3, -1.0).normalized()]
	var clients: Array[NetClient] = []
	for i: int in 2:
		var client: NetClient = NetClient.new(_sim(), pilots[i], "client-%d" % i)
		var look: Vector3 = looks[i]
		client.heads.source = func() -> Vector3: return look
		if client.connect_to(host.port) != OK:
			return "client %d could not start connecting: %s" % [i, client.error]
		clients.append(client)
		_run(host, clients, func() -> bool: return client.accepted or not client.refusal.is_empty())
	var problem: String = ""
	if not _run(host, clients, func() -> bool:
			return host.sim.tick >= TICKS and clients[0].sim.tick >= TICKS and clients[1].sim.tick >= TICKS):
		problem = "%d ticks did not finish in time (host at %d)" % [TICKS, host.sim.tick]
	for i: int in 2:
		if problem.is_empty() and not clients[i].error.is_empty():
			problem = "client %d reported: %s" % [i, clients[i].error]
		if problem.is_empty() and (not clients[i].desyncs.is_empty() or clients[i].hash_checks == 0):
			problem = "client %d: %d hashes matched, desyncs %s" % [i, clients[i].hash_checks, clients[i].desyncs]
	if problem.is_empty():
		problem = _check_heads(host, clients, looks)
	if problem.is_empty():
		problem = _check_replay(host, pilots)
	for client: NetClient in clients:
		client.stop()
	host.stop()
	return problem


## Each player sees the other's head, and the host kept both.
func _check_heads(host: NetHost, clients: Array[NetClient], looks: Array[Vector3]) -> String:
	if not host.error.is_empty():
		return "host reported: %s" % host.error
	for i: int in 2:
		var other: int = 1 - i
		if clients[i].heads.sent < TICKS / NetHeads.INTERVAL_TICKS - 2:
			return "client %d sent %d heads in %d ticks" % [i, clients[i].heads.sent, TICKS]
		if clients[i].heads.direction(other).distance_to(looks[other]) > 0.001:
			return "client %d sees ship %d look %s, expected %s" % [
					i, other, clients[i].heads.direction(other), looks[other]]
		if clients[i].heads.directions.has(i):
			return "client %d was sent its own head back" % i
		if host.heads.direction(i).distance_to(looks[i]) > 0.001:
			return "the host has ship %d looking %s" % [i, host.heads.direction(i)]
	return ""


## A sim stepped from the same inputs with no heads at all ends where the
## host's did, so the heads changed nothing that is stepped or hashed.
func _check_replay(host: NetHost, pilots: Array[PatternPilot]) -> String:
	var local: Sim = _sim()
	while local.tick < host.sim.tick:
		var inputs: Array[ShipInput] = [pilots[0].next_input(local.tick), pilots[1].next_input(local.tick)]
		local.step(inputs)
	if local.state_hash() != host.sim.state_hash():
		return "the host's sim at tick %d differs from a replay without heads" % host.sim.tick
	return ""


func _run(host: NetHost, clients: Array[NetClient], done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		var progress: int = host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		for client: NetClient in clients:
			progress += client.poll()
		if progress == 0:
			OS.delay_usec(100)
	return true
