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
##
## The server passes no packet over `RoomRelay.MAX_PACKET_BYTES`, and a launch
## carries every player's fitted ship, so it is larger (#3047), as is the
## host's state for a joiner out of step (#3030). A packet too large goes as
## numbered parts (`parts`) on the reserved channel `PART_CHANNEL`, each with
## its real channel, its number and the count, and `RelayAssembler` puts it
## back together. The server relays each part in order on one reliable
## channel, so the parts arrive in order unless the server dropped one.

const HEADER_SIZE: int = 1
## A part's header: the first byte, the real channel, then its number and the
## count of parts, each a u16.
const PART_HEADER_SIZE: int = 6
## The channel byte that marks a part; no game channel uses it.
const PART_CHANNEL: int = 15
## The most a part may carry, so it with its header passes the server.
const PART_BYTES: int = RoomRelay.MAX_PACKET_BYTES - PART_HEADER_SIZE
## Channels and phases each take four bits.
const MAX_CHANNEL: int = 15
const MAX_PHASE: int = 15


## `packet` with its channel and phase in front.
static func wrap(phase: int, channel: int, packet: PackedByteArray) -> PackedByteArray:
	var framed: PackedByteArray = PackedByteArray([(clampi(phase, 0, MAX_PHASE) << 4) | clampi(channel, 0, MAX_CHANNEL)])
	framed.append_array(packet)
	return framed


## `packet` framed as `wrap` does, as one packet when it passes the server and
## as numbered parts when it does not.
static func parts(phase: int, channel: int, packet: PackedByteArray) -> Array[PackedByteArray]:
	if HEADER_SIZE + packet.size() <= RoomRelay.MAX_PACKET_BYTES:
		return [RelayFrames.wrap(phase, channel, packet)]
	var count: int = ceili(float(packet.size()) / float(PART_BYTES))
	var out: Array[PackedByteArray] = []
	for index: int in count:
		var part: PackedByteArray = PackedByteArray([(clampi(phase, 0, MAX_PHASE) << 4) | PART_CHANNEL,
			clampi(channel, 0, MAX_CHANNEL - 1), 0, 0, 0, 0])
		part.encode_u16(2, index)
		part.encode_u16(4, count)
		part.append_array(packet.slice(index * PART_BYTES, (index + 1) * PART_BYTES))
		out.append(part)
	return out


## `{"phase", "channel", "packet"}`, or `{"error"}` for a packet with no header.
static func unwrap(framed: PackedByteArray) -> Dictionary:
	if framed.size() < HEADER_SIZE:
		return {"error": "a relayed packet has no header"}
	return {"phase": framed[0] >> 4, "channel": framed[0] & MAX_CHANNEL, "packet": framed.slice(HEADER_SIZE)}


## The room server's connections carry a game packet on the lane of the
## game's channel, so a Wi-Fi cut that holds back one lane does not hold back
## the others (#3031), as the game's own spare channels do on a direct
## connection (#3005). Lane `UNSEQUENCED_LANE` is never held back: it takes what
## the game itself sends unsequenced (voice, heads, the request for missed
## ticks). A connection to a server or headset with fewer lanes uses lane 0.
const LANES: int = NetVoice.CHANNELS
const UNSEQUENCED_LANE: int = NetVoice.CHANNEL
## The game messages sent unsequenced besides voice: they name their own place.
const UNSEQUENCED_TYPES: Array[int] = [NetSessionMessages.TYPE_HEAD, NetSessionMessages.TYPE_CATCH_UP]


## The lane for a game packet on `channel` that goes as `parts` relayed packets.
## Parts must arrive in order, so they never take the unsequenced lane.
static func lane(channel: int, packet: PackedByteArray, parts: int) -> int:
	var unsequenced: bool = channel == NetVoice.CHANNEL or (not packet.is_empty() and UNSEQUENCED_TYPES.has(packet[0]))
	if unsequenced:
		return UNSEQUENCED_LANE if parts == 1 else 0
	return channel if channel >= NetCatchUp.FIRST_SPARE and channel < LANES else 0


## How a lane's relayed packets are sent: unsequenced on its lane, reliably on the others.
static func lane_flags(p_lane: int) -> int:
	return ENetPacketPeer.FLAG_UNSEQUENCED if p_lane == UNSEQUENCED_LANE else ENetPacketPeer.FLAG_RELIABLE


## How a bridge passes a packet to its local game: the game's own channel
## reliably, voice unreliably, as the game itself sends them.
static func flags_for(channel: int) -> int:
	return ENetPacketPeer.FLAG_RELIABLE if channel != NetVoice.CHANNEL else NetVoice.FLAGS
