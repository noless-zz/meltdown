extends RefCounted

## What a `RoomClient`'s meter says against what ENet counted at its socket (#3341,
## MP-7, MP-4): a host, a joiner who talks and a joiner who only listens, through a
## room server on 127.0.0.1, with voice, poses and reliable messages mixed.
##
## The time is the test's own, a step for each tick. Each client is polled before and
## after it sends, as the relay's bridges poll it.

const SECONDS: int = 10
const STEPS: int = SECONDS * NetMeter.TICKS_PER_SECOND
const TRIES: int = 3000
## How far the meter may be from ENet's own count.
const ALLOWED: float = 0.05
## IPv4 and UDP, which ENet's own count of its datagrams leaves out.
const UDP_BYTES: int = 28
## ENet's own header, which the meter leaves out of what it received.
const ENET_HEADER_BYTES: int = NetMeter.DATAGRAM_BYTES - UDP_BYTES
## Bytes of the game packets: an input, a voice frame and a pose.
const MESSAGE_BYTES: int = 45
const VOICE_BYTES: int = 64
const POSE_BYTES: int = 38
## ENet may hold back a share of the unreliable packets by the machine's clock.
## This has it hold back none, so that what is sent is what leaves.
const THROTTLE_MSEC: int = 5000
const NAMES: PackedStringArray = ["the host", "the talker", "the listener"]

var _service: RoomService
## The host, the joiner who talks and the one who only listens.
var _clients: Array[RoomClient] = []
var _now: float = 0.0
## Relayed packets each client sent reliably.
var _reliable_sent: Array[int] = [0, 0, 0]


func test_the_meter_is_near_enets_own_count_with_everything_mixed() -> String:
	var problem: String = _open()
	if problem == "":
		for client: RoomClient in _clients:
			client.meter.reset()
			_enet(client)
		for step: int in STEPS:
			_play(step)
		for index: int in _clients.size():
			if problem == "":
				problem = _compare(index)
		if problem == "" and _service.budget.dropped > 0:
			problem = "the server dropped %d packets" % _service.budget.dropped
	_stop()
	return problem


## The lane decides, not what is in the packet: voice that an older headset or server
## puts on lane 0 is acknowledged there.
func test_each_lane_owes_what_relay_frames_says() -> String:
	var problem: String = _open()
	for lane: int in RelayFrames.LANES:
		if problem != "":
			break
		var listener: RoomClient = _clients[2]
		listener.meter.reset()
		listener.relayed.clear()
		_clients[0].relay_send(2, _packet(VOICE_BYTES), lane)
		if not _until(func() -> bool: return not listener.relayed.is_empty()):
			problem = "nothing came on lane %d" % lane
			break
		var owed: int = 1 if RelayFrames.lane_flags(lane) == ENetPacketPeer.FLAG_RELIABLE else 0
		if listener.meter.acks_sent != owed:
			problem = "a packet on lane %d owes %d acknowledgements, not %d" % [lane, listener.meter.acks_sent, owed]
	_stop()
	return problem


## "" when what client `index` sent and received is within `ALLOWED` of ENet's count.
func _compare(index: int) -> String:
	var meter: NetMeter = _clients[index].meter
	var enet: Dictionary[String, int] = _enet(_clients[index])
	var up: int = enet["sent"] + UDP_BYTES * enet["sent_packets"]
	# `received_bytes` is the messages alone, as `NetMeter` states. ENet's count also has
	# its own header and the acknowledgements of what this client sent.
	var down: int = enet["received"] - ENET_HEADER_BYTES * enet["received_packets"] \
			- NetMeter.ACK_BYTES * _reliable_sent[index]
	print("  %s: up %d of ENet's %d bytes (%.1f kbps), down %d of %d" % [NAMES[index], meter.sent_bytes(), up,
			NetMeter.kbps(up, STEPS), meter.received_bytes(), down])
	if absf(meter.sent_bytes() - up) > up * ALLOWED:
		return "%s sent %d bytes by the meter and %d by ENet" % [NAMES[index], meter.sent_bytes(), up]
	if absf(meter.received_bytes() - down) > down * ALLOWED:
		return "%s received %d bytes by the meter and %d by ENet" % [NAMES[index], meter.received_bytes(), down]
	return ""


## A tick: everyone sends a reliable message every third, and all but the listener
## speak 50 times a second and say where they are ten times a second.
func _play(step: int) -> void:
	_now += 1.0 / NetMeter.TICKS_PER_SECOND
	_service.poll(_now)
	for index: int in _clients.size():
		var client: RoomClient = _clients[index]
		client.poll()
		client.relayed.clear()
		for seat: int in ([1, 2] if index == 0 else [0]):
			if step % 3 == 0:
				client.relay_send(seat, _packet(MESSAGE_BYTES))
				_reliable_sent[index] += 1
			if index < 2 and step % 6 != 0:
				client.relay_send(seat, _packet(VOICE_BYTES), RelayFrames.UNSEQUENCED_LANE)
			if index < 2 and step % 6 == 3:
				client.relay_send(seat, _packet(POSE_BYTES), RelayFrames.UNSEQUENCED_LANE)
		client.poll()


## Opens a room with both joiners seated, where ENet holds nothing back.
func _open() -> String:
	_service = RoomService.new(RoomRegistry.new(3341))
	if _service.start(0, "127.0.0.1") != OK:
		return "the server did not start: %s" % _service.error
	_clients = [RoomClient.new(), RoomClient.new(), RoomClient.new()]
	_clients[0].register("127.0.0.1", _service.port, 4000)
	if not _until(func() -> bool: return _clients[0].code != ""):
		return "the host got no room: %s" % _clients[0].refusal
	for seat: int in [1, 2]:  # One after the other, so that each has the seat of its index.
		_clients[seat].relay_join("127.0.0.1", _service.port, _clients[0].code)
		if not _until(func() -> bool: return _clients[seat].seat == seat):
			return "joiner %d got no seat: %s" % [seat, _clients[seat].refusal]
	var peers: Array[ENetPacketPeer] = _service._connection.get_peers()
	for client: RoomClient in _clients:
		client._server.throttle_configure(THROTTLE_MSEC, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)
		peers.append(client._server)
	peers = peers.filter(func(peer: ENetPacketPeer) -> bool: return peer.get_state() == ENetPacketPeer.STATE_CONNECTED)
	for tries: int in 20:  # The server's end hears of it, and the last answers are in.
		_step()
	return "" if _until(func() -> bool: return peers.all(func(peer: ENetPacketPeer) -> bool:
			return peer.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE) == ENetPacketPeer.PACKET_THROTTLE_SCALE)) \
			else "a connection still holds packets back"


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		_step()
		if done.call():
			return true
	return false


func _step() -> void:
	_service.poll(_now)
	for client: RoomClient in _clients:
		client.poll()
	OS.delay_msec(1)


func _stop() -> void:
	for client: RoomClient in _clients:
		client.stop()
	_service.stop()


## What ENet counted at `client`'s socket since this was last asked.
static func _enet(client: RoomClient) -> Dictionary[String, int]:
	var connection: ENetConnection = client._connection
	return {
		"sent": int(connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)),
		"sent_packets": int(connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)),
		"received": int(connection.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)),
		"received_packets": int(connection.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)),
	}


static func _packet(size: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	return bytes
