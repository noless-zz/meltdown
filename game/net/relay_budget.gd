class_name RelayBudget
extends RefCounted

## What one room-server connection may push through the relay (#2295 review).
## The port faces the internet and the server is a small VM, so a connection
## gets a byte and a packet budget a little above MP-7's rates: a joiner is a
## client (128 kbps), a host relays for up to three joiners (512 kbps). Credit
## refills with the time and holds at most one second's worth, so a short burst
## passes. A packet over budget is dropped; a connection still over budget
## after `ABUSE_SECONDS` of dropping is cut off. Pure bookkeeping over plain
## objects, driven by the time it is given (ARC-1).

const JOINER_BYTES_PER_SECOND: int = 160 * 1000 / 8
const HOST_BYTES_PER_SECOND: int = 640 * 1000 / 8
## Inputs, heads and the odd reply: a few packets a tick for a joiner, and
## that for each of a host's three joiners.
const JOINER_PACKETS_PER_SECOND: int = 240
const HOST_PACKETS_PER_SECOND: int = 3 * JOINER_PACKETS_PER_SECOND
## Dropping must last this long, with no full second's break, to cut a connection.
const ABUSE_SECONDS: float = 5.0

const PASS: int = 0
const DROP: int = 1
const CUT: int = 2

## Packets dropped over budget, across every connection.
var dropped: int = 0

## Connection to [bytes credit, packets credit, last time, first drop of this
## run of drops or -1, last drop or -1].
var _state: Dictionary[Object, Array] = {}


## Whether `connection`, a room's host if `host`, may send `size` bytes at
## `now` seconds: `PASS`, `DROP` or `CUT`.
func check(connection: Object, size: int, host: bool, now: float) -> int:
	var byte_rate: float = HOST_BYTES_PER_SECOND if host else JOINER_BYTES_PER_SECOND
	var packet_rate: float = HOST_PACKETS_PER_SECOND if host else JOINER_PACKETS_PER_SECOND
	var state: Array = _state.get(connection, [byte_rate, packet_rate, now, -1.0, -1.0])
	var since: float = maxf(0.0, now - float(state[2]))
	state[0] = minf(byte_rate, float(state[0]) + since * byte_rate)
	state[1] = minf(packet_rate, float(state[1]) + since * packet_rate)
	state[2] = now
	if float(state[4]) >= 0.0 and now - float(state[4]) >= 1.0:
		state[3] = -1.0  # A full second without a drop ends the run.
	_state[connection] = state
	if float(state[0]) >= size and float(state[1]) >= 1.0:
		state[0] = float(state[0]) - size
		state[1] = float(state[1]) - 1.0
		return PASS
	dropped += 1
	state[4] = now
	if float(state[3]) < 0.0:
		state[3] = now
	return CUT if now - float(state[3]) >= ABUSE_SECONDS else DROP


## `connection` has gone; its budget goes with it.
func forget(connection: Object) -> void:
	_state.erase(connection)
