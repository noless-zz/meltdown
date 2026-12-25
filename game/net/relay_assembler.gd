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

var _gathered: PackedByteArray = PackedByteArray()
var _next: int = 0
var _count: int = 0
var _phase: int = -1
var _channel: int = -1


## Takes one relayed packet as `RelayFrames.wrap` or `parts` made it. Returns
## `{"phase", "channel", "packet"}` once a packet is whole, `{}` while parts
## are still to come, and `{"error"}` for a packet thrown away.
func take(framed: PackedByteArray) -> Dictionary:
	var unwrapped: Dictionary = RelayFrames.unwrap(framed)
	if unwrapped.has("error") or unwrapped["channel"] != RelayFrames.PART_CHANNEL:
		return unwrapped
	if framed.size() < RelayFrames.PART_HEADER_SIZE:
		return _thrown("a relayed part has no header")
	var index: int = framed.decode_u16(2)
	var count: int = framed.decode_u16(4)
	if index == 0:
		_reset()
		_phase = unwrapped["phase"]
		_channel = framed[1]
		_count = count
	elif index != _next or count != _count or unwrapped["phase"] != _phase or framed[1] != _channel:
		return _thrown("part %d of %d came after part %d of %d" % [index + 1, count, _next, _count])
	if count == 0 or index >= count or _gathered.size() + framed.size() - RelayFrames.PART_HEADER_SIZE > MOST_BYTES:
		return _thrown("a relayed packet of %d parts is more than this game takes" % count)
	_gathered.append_array(framed.slice(RelayFrames.PART_HEADER_SIZE))
	_next = index + 1
	if _next < _count:
		return {}
	var whole: Dictionary = {"phase": _phase, "channel": _channel, "packet": _gathered}
	_gathered = PackedByteArray()
	_reset()
	return whole


func _thrown(reason: String) -> Dictionary:
	error = reason
	_reset()
	return {"error": reason}


func _reset() -> void:
	_gathered = PackedByteArray()
	_next = 0
	_count = 0
	_phase = -1
	_channel = -1
