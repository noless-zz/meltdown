class_name NetClientOutbox
extends RefCounted

## What a `NetClient` sends the host while it flies: its ship's input for each
## tick with the pilot's head beside it (MP-2, #2305), counted by the client's
## meter (MP-7).

## The connection to the host; null until the client connects.
var host: ENetPacketPeer = null
## The next tick `send_ahead` will send input for.
var next_tick: int = 0
## The channel the game's messages go on; another after a cut (`NetCatchUp`).
var channel: int = NetHost.CHANNEL

var _meter: NetMeter
var _heads: NetHeads
## The inputs sent lately, by tick, for `send_again`.
var _inputs: Dictionary[int, PackedByteArray] = {}


func _init(meter: NetMeter, heads: NetHeads) -> void:
	_meter = meter
	_heads = heads


func send(bytes: PackedByteArray, flags: int = ENetPacketPeer.FLAG_RELIABLE) -> void:
	_meter.sent(host, bytes.size())
	host.send(channel, bytes, flags)


## Sends the input for `tick`. Returns why it could not, or "".
func send_input(tick: int, input: ShipInput) -> String:
	# The host fills in the ship from the connection, so 0 is sent here.
	var bytes: PackedByteArray = NetMessages.encode_input(tick, 0, input)
	if bytes.is_empty():
		return "input for tick %d does not fit a packet" % tick
	send(bytes)
	_inputs[tick] = bytes
	_inputs.erase(tick - NetHost.MAX_INPUT_LEAD)
	var head: PackedByteArray = _heads.outgoing(tick)
	if not head.is_empty():
		send(head, ENetPacketPeer.FLAG_UNSEQUENCED)
	return ""


## Sends `source`'s input for every tick before `end_tick` not sent yet.
## Returns why it stopped early, or "".
func send_ahead(source: ShipInputSource, end_tick: int) -> String:
	while next_tick < end_tick:
		var problem: String = send_input(next_tick, source.next_input(next_tick))
		if not problem.is_empty():
			return problem
		next_tick += 1
	return ""


## Moves to `new_channel` and sends the inputs for `from_tick` and later there
## again: those on the old one may be stuck behind a cut (#3005).
func send_again(from_tick: int, new_channel: int) -> void:
	channel = new_channel
	for tick: int in _inputs.keys():
		if tick < from_tick:
			_inputs.erase(tick)
		else:
			send(_inputs[tick])
