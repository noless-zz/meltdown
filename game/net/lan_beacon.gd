class_name LanBeacon
extends RefCounted

## A host's announcement on the local network (MP-5, #2293): one UDP broadcast
## a second to `LanListener.PORT`, so headsets on the same Wi-Fi find it with
## no internet and no router change. Runs only when `poll` is called with the
## time in seconds, and holds no nodes (ARC-1).
##
## Some Wi-Fi access points and phones drop the all-ones broadcast
## (255.255.255.255) but pass a subnet's own (#2701). So a broadcast is also
## sent to each local private IPv4 address's /24 broadcast (192.168.1.255 for
## 192.168.1.20): a home network is almost always a /24, and on a wider one the
## all-ones packet still goes. A listener hears a host once however many
## copies arrive, since it lists by address and port.

const INTERVAL: float = 1.0
const BROADCAST: String = "255.255.255.255"

## The most recent socket problem; empty if none.
var error: String = ""

var _peer: PacketPeerUDP = null
var _packet: PackedByteArray = PackedByteArray()
var _next: float = -1.0
var _targets: Array[String] = []
var _port: int = 0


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
	_targets = [address]
	if address == BROADCAST:
		_targets.append_array(subnet_broadcasts(IP.get_local_addresses()))
	_port = port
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
	_next = now + INTERVAL
	var sent: bool = false
	for target: String in _targets:
		if _peer.set_dest_address(target, _port) == OK and _peer.put_packet(_packet) == OK:
			sent = true
	if not sent:
		error = "the announcement could not be sent"


## Also sends every announcement to `address`, on the same port; a test's
## second listener.
func also_to(address: String) -> void:
	if _peer != null and not _targets.has(address):
		_targets.append(address)


## The addresses this beacon sends to, the one asked for first.
func targets() -> Array[String]:
	return _targets.duplicate()


## The /24 broadcast address of each private IPv4 address in `addresses`
## (10/8, 172.16/12, 192.168/16), once each; others are left out.
static func subnet_broadcasts(addresses: Array) -> Array[String]:
	var found: Array[String] = []
	for address: Variant in addresses:
		var parts: PackedStringArray = str(address).split(".")
		if parts.size() != 4 or not str(address).is_valid_ip_address():
			continue
		var first: int = int(parts[0])
		var second: int = int(parts[1])
		var private: bool = first == 10 or (first == 172 and second >= 16 and second <= 31) \
			or (first == 192 and second == 168)
		var broadcast: String = "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
		if private and not found.has(broadcast):
			found.append(broadcast)
	return found


func stop() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	_targets = []
