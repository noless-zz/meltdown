class_name NetClientOutbox
extends RefCounted

## What a `NetClient` sends the host while it flies: its ship's input for each
## tick with the pilot's head beside it (MP-2, #2305), counted by the client's
## meter (MP-7).

## The connection to the host; null until the client connects.
var host: ENetPacketPeer = null
## The next tick `send_ahead` will send input for.
var next_tick: int = 0

var _meter: NetMeter
var _heads: NetHeads


func _init(meter: NetMeter, heads: NetHeads) -> void:
	_meter = meter
	_heads = heads


func send(bytes: PackedByteArray, flags: int = ENetPacketPeer.FLAG_RELIABLE) -> void:
	_meter.sent(host, bytes.size())
	host.send(NetHost.CHANNEL, bytes, flags)


## Sends the input for `tick`. Returns why it could not, or "".
func send_input(tick: int, input: ShipInput) -> String:
	# The host fills in the ship from the connection, so 0 is sent here.
	var bytes: PackedByteArray = NetMessages.encode_input(tick, 0, input)
	if bytes.is_empty():
		return "input for tick %d does not fit a packet" % tick
	send(bytes)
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
