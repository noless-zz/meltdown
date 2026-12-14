class_name RelayFrames
extends RefCounted

## What the two relay bridges put around each game packet they pass through
## the room-code server (#2295, #2297). The server relays a packet as bytes and
## knows nothing of ENet channels, so one leading byte carries the packet's
## channel (the game on 0, voice on 1, #2310) and its phase: a joiner's first
## local connection is phase 0 and each later one, such as the game after the
## lobby, one more. A bridge drops a packet from a phase it has left, so a late
## lobby packet never reaches the game. Only the bridges read this byte; the
## server's protocol is unchanged.

const HEADER_SIZE: int = 1
## Channels and phases each take four bits.
const MAX_CHANNEL: int = 15
const MAX_PHASE: int = 15


## `packet` with its channel and phase in front.
static func wrap(phase: int, channel: int, packet: PackedByteArray) -> PackedByteArray:
	var framed: PackedByteArray = PackedByteArray([(clampi(phase, 0, MAX_PHASE) << 4) | clampi(channel, 0, MAX_CHANNEL)])
	framed.append_array(packet)
	return framed


## `{"phase", "channel", "packet"}`, or `{"error"}` for a packet with no header.
static func unwrap(framed: PackedByteArray) -> Dictionary:
	if framed.size() < HEADER_SIZE:
		return {"error": "a relayed packet has no header"}
	return {"phase": framed[0] >> 4, "channel": framed[0] & MAX_CHANNEL, "packet": framed.slice(HEADER_SIZE)}


## How a bridge passes a packet to its local game: the game's own channel
## reliably, voice unreliably, as the game itself sends them.
static func flags_for(channel: int) -> int:
	return ENetPacketPeer.FLAG_RELIABLE if channel != NetVoice.CHANNEL else NetVoice.FLAGS
