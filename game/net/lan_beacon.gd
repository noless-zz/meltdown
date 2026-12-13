class_name LanBeacon
extends RefCounted

## A host's announcement on the local network (MP-5, #2293): one UDP broadcast
## a second to `LanListener.PORT`, so headsets on the same Wi-Fi find it with
## no internet and no router change. Runs only when `poll` is called with the
## time in seconds, and holds no nodes (ARC-1).

const INTERVAL: float = 1.0
const BROADCAST: String = "255.255.255.255"

## The most recent socket problem; empty if none.
var error: String = ""

var _peer: PacketPeerUDP = null
var _packet: PackedByteArray = PackedByteArray()
var _next: float = -1.0


## Starts announcing `packet` (`LanAnnouncement.encode`) to `address`:`port`;
## tests send to 127.0.0.1 and a listener's own port.
func start(packet: PackedByteArray, address: String = BROADCAST,
		port: int = LanListener.PORT) -> Error:
	stop()
	_peer = PacketPeerUDP.new()
	_peer.set_broadcast_enabled(address == BROADCAST)
	var result: Error = _peer.set_dest_address(address, port)
	if result != OK:
		error = "cannot announce to %s:%d (%s)" % [address, port, error_string(result)]
		_peer = null
		return result
	_packet = packet
	_next = -1.0
	return OK


## Changes what is announced, for example when a player joins.
func update(packet: PackedByteArray) -> void:
	_packet = packet


## Sends the announcement when it is due; the first one at once.
func poll(now: float) -> void:
	if _peer == null or (_next >= 0.0 and now < _next):
		return
	var result: Error = _peer.put_packet(_packet)
	if result != OK:
		error = "the announcement could not be sent (%s)" % error_string(result)
	_next = now + INTERVAL


func stop() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
