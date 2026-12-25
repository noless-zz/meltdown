extends RefCounted

## A UDP relay between one client and a game's host, for tests of a real cut in
## the connection (#3005): every datagram waits `latency_msec` of wall time, and
## while `cut` is set it is dropped, both ways. Unlike `NetLink`, which sits
## behind ENet, this makes ENet itself lose, resend and give up.

## Where the client connects.
var port: int = 0
var latency_msec: int = 0
var cut: bool = false

## The client's side and the host's, each with what waits to go out there:
## `[when in msec, datagram]`.
var _sides: Array[PacketPeerUDP] = [PacketPeerUDP.new(), PacketPeerUDP.new()]
var _waiting: Array[Array] = [[], []]
var _has_client: bool = false


func start(host_port: int, latency: int) -> Error:
	latency_msec = latency
	var result: Error = _sides[0].bind(0, "127.0.0.1")
	port = _sides[0].get_local_port()
	if result == OK:
		result = _sides[1].connect_to_host("127.0.0.1", host_port)
	return result


## Call it about every millisecond.
func poll() -> void:
	var now: int = Time.get_ticks_msec()
	for side: int in 2:
		while _sides[side].get_available_packet_count() > 0:
			var datagram: PackedByteArray = _sides[side].get_packet()
			if side == 0 and not _has_client:
				_has_client = true
				_sides[0].set_dest_address(_sides[0].get_packet_ip(), _sides[0].get_packet_port())
			if not cut:
				_waiting[1 - side].append([now + latency_msec, datagram])
	for side: int in 2:
		while not _waiting[side].is_empty() and int(_waiting[side][0][0]) <= now:
			var due: Array = _waiting[side].pop_front()
			if not cut:
				_sides[side].put_packet(due[1])


func stop() -> void:
	for side: PacketPeerUDP in _sides:
		side.close()
