class_name NetMeter
extends RefCounted

## Counts the bytes one end of a networked game sends and receives, to check
## MP-7: upstream under 128 kbps per client, under 512 kbps for a hosting
## headset (#2287). `NetHost` and `NetClient` each own one and report every
## message they queue, every message they receive and every flush.
##
## ENet hands Godot only the payload, so the wire's extra bytes are estimated
## with fixed constants from ENet's protocol, stated here:
##
## - Each message is one reliable send command: `COMMAND_BYTES` (a 4-byte
##   command header and a 2-byte data length) before its payload.
## - The messages queued for one peer between two flushes leave in one UDP
##   datagram (they are far below ENet's MTU): `DATAGRAM_BYTES` per datagram,
##   IPv4 (20) and UDP (8) headers and ENet's 4-byte protocol header.
## - Every reliable message received is acknowledged with an `ACK_BYTES`
##   command. Acks ride in the next datagram to that peer; when nothing else
##   goes to it at a flush, they need a datagram of their own.
##
## ENet's own pings (only on an idle link) and resends after loss are not
## counted. `sent_bytes` counts the datagrams the flushes really made, which
## depends on how many ticks each poll stepped. `per_tick_bytes` assumes one
## flush per simulation tick to each peer, as a headset polling once a frame
## at 72 Hz or more does, so it does not depend on the test machine's speed.
## `worst_case_bytes` charges every message and ack its own datagram, the
## upper bound when no two ever share one.
##
## Time is ticks of the 60 Hz simulation, not the clock, so a rate depends on
## what was sent, not on how fast the test machine ran (ARC-1).

const COMMAND_BYTES: int = 6
const DATAGRAM_BYTES: int = 32
const ACK_BYTES: int = 8
const TICKS_PER_SECOND: int = 60

## Payload bytes of every message sent, and how many messages.
var payload_sent: int = 0
var messages_sent: int = 0
## Datagrams sent, as `flush` counts them.
var datagrams_sent: int = 0
## Acknowledgements sent, one per reliable message received.
var acks_sent: int = 0
## Payload bytes of every message received, and how many messages.
var payload_received: int = 0
var messages_received: int = 0

## Every peer anything was sent to, for `per_tick_bytes`.
var _peers: Dictionary[Object, bool] = {}
## Per peer since the last flush: messages queued and acks owed.
var _queued: Dictionary[Object, int] = {}
var _owed: Dictionary[Object, int] = {}


## A message of `size` payload bytes was queued for `peer`.
func sent(peer: Object, size: int) -> void:
	payload_sent += size
	messages_sent += 1
	_queued[peer] = int(_queued.get(peer, 0)) + 1
	_peers[peer] = true


## A message of `size` payload bytes arrived from `peer`; a reliable one owes
## an ack, an unreliable one (voice, #2310) does not.
func received(peer: Object, size: int, reliable: bool = true) -> void:
	payload_received += size
	messages_received += 1
	if reliable:
		_owed[peer] = int(_owed.get(peer, 0)) + 1
	_peers[peer] = true


## Everything queued leaves: one datagram per peer with messages or acks.
func flush() -> void:
	var peers: Dictionary[Object, bool] = {}
	for peer: Object in _queued:
		peers[peer] = true
	for peer: Object in _owed:
		peers[peer] = true
		acks_sent += _owed[peer]
	datagrams_sent += peers.size()
	_queued.clear()
	_owed.clear()


## Bytes on the wire upstream, as the class comment estimates them.
func sent_bytes() -> int:
	return payload_sent + messages_sent * COMMAND_BYTES + datagrams_sent * DATAGRAM_BYTES \
			+ acks_sent * ACK_BYTES


## Upstream over `ticks` ticks with one flush per tick: one datagram per
## peer each tick, carrying that tick's messages and acks.
func per_tick_bytes(ticks: int) -> int:
	return payload_sent + messages_sent * COMMAND_BYTES + ticks * _peers.size() * DATAGRAM_BYTES \
			+ acks_sent * ACK_BYTES


## Bytes received, payload and command headers; datagram headers are the
## sender's to count.
func received_bytes() -> int:
	return payload_received + messages_received * COMMAND_BYTES


## Upstream if every message and every ack had a datagram of its own.
func worst_case_bytes() -> int:
	return payload_sent + messages_sent * (COMMAND_BYTES + DATAGRAM_BYTES) \
			+ acks_sent * (ACK_BYTES + DATAGRAM_BYTES)


## `bytes` over `ticks` of simulation as kilobits per second (1000 bits).
static func kbps(bytes: int, ticks: int) -> float:
	if ticks <= 0:
		return 0.0
	return float(bytes) * 8.0 * TICKS_PER_SECOND / float(ticks) / 1000.0


## Starts counting again from zero.
func reset() -> void:
	payload_sent = 0
	messages_sent = 0
	datagrams_sent = 0
	acks_sent = 0
	payload_received = 0
	messages_received = 0
	_queued.clear()
	_owed.clear()
	_peers.clear()
