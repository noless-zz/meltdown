class_name RelayAssembler
extends RefCounted

## Puts a packet that crossed the room-code server as parts back together
## (#3047, `RelayFrames.parts`): one for each stream of relayed packets, a
## joiner's one seat or each of a host's seats. A whole packet passes straight
## through. A part that is not the next one expected (the server dropped one,
## or a phase was left half way) throws away what was gathered, so a broken
## packet never reaches the game; the sender's game resends nothing, so the
## gap is told (`error`) rather than hidden. What one packet may grow to is
## bounded, so no sender can make this hold more (#3047, criterion 4).

## Far above a launch of four fitted ships or the host's whole state.
const MOST_BYTES: int = 1024 * 1024

## Why the last packet was thrown away; empty while none has been.
var error: String = ""

## Each channel's packet being gathered (#3031): the room server's lanes may
## interleave two packets' parts. Channel to [gathered, next, count, phase].
var _channels: Dictionary[int, Array] = {}


## Takes one relayed packet as `RelayFrames.wrap` or `parts` made it. Returns
## `{"phase", "channel", "packet"}` once a packet is whole, `{}` while parts
## are still to come, and `{"error"}` for a packet thrown away.
func take(framed: PackedByteArray) -> Dictionary:
	var unwrapped: Dictionary = RelayFrames.unwrap(framed)
	if unwrapped.has("error") or unwrapped["channel"] != RelayFrames.PART_CHANNEL:
		return unwrapped
	if framed.size() < RelayFrames.PART_HEADER_SIZE:
		return _thrown("a relayed part has no header", -1)
	var channel: int = framed[1]
	var index: int = framed.decode_u16(2)
	var count: int = framed.decode_u16(4)
	if index == 0:
		_channels[channel] = [PackedByteArray(), 0, count, unwrapped["phase"]]
	var state: Array = _channels.get(channel, [PackedByteArray(), -1, -1, -1])
	if index != state[1] or count != state[2] or unwrapped["phase"] != state[3]:
		return _thrown("part %d of %d came after part %d of %d" % [index + 1, count, state[1], state[2]], channel)
	var gathered: PackedByteArray = state[0]
	if count == 0 or index >= count or _held() + framed.size() - RelayFrames.PART_HEADER_SIZE > MOST_BYTES:
		return _thrown("a relayed packet of %d parts is more than this game takes" % count, channel)
	gathered.append_array(framed.slice(RelayFrames.PART_HEADER_SIZE))
	state[0] = gathered
	state[1] = index + 1
	if index + 1 < count:
		return {}
	_channels.erase(channel)
	return {"phase": state[3], "channel": channel, "packet": gathered}


## Bytes held across every channel, which `MOST_BYTES` bounds.
func _held() -> int:
	var held: int = 0
	for state: Array in _channels.values():
		held += (state[0] as PackedByteArray).size()
	return held


func _thrown(reason: String, channel: int) -> Dictionary:
	error = reason
	_channels.erase(channel)
	return {"error": reason}
