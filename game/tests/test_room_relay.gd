extends RefCounted

## The relay's bookkeeping without sockets (MP-4, #2295): seats come from the
## connection, packets stay inside one room, a full room refuses, and a host
## or joiner leaving cleans up after itself. Connections are plain objects.


func _decoded(sending: Array) -> Dictionary:
	return RoomMessages.decode(sending[1])


func test_a_joiner_is_seated_and_packets_go_both_ways() -> String:
	var relay: RoomRelay = RoomRelay.new()
	var host: RefCounted = RefCounted.new()
	var joiner: RefCounted = RefCounted.new()
	if not relay.seat(joiner, host).is_empty() or not relay.is_seated(joiner):
		return "the joiner was not seated"
	if relay.outbox.size() != 1 or relay.outbox[0][0] != joiner or _decoded(relay.outbox[0]) != {"type": RoomMessages.TYPE_SEATED, "seat": 1}:
		return "the joiner was told %s" % [relay.outbox]
	relay.outbox.clear()
	relay.from_joiner(joiner, PackedByteArray([1, 2, 3]))
	relay.from_host(host, 1, PackedByteArray([4]))
	var expected: Array[Array] = [
		[host, {"type": RoomMessages.TYPE_DATA, "seat": 1, "packet": PackedByteArray([1, 2, 3])}],
		[joiner, {"type": RoomMessages.TYPE_DATA, "seat": 0, "packet": PackedByteArray([4])}],
	]
	for index: int in expected.size():
		if relay.outbox[index][0] != expected[index][0] or _decoded(relay.outbox[index]) != expected[index][1]:
			return "packet %d went as %s" % [index, _decoded(relay.outbox[index])]
	return ""


func test_packets_stay_inside_one_room() -> String:
	var relay: RoomRelay = RoomRelay.new()
	var host_a: RefCounted = RefCounted.new()
	var host_b: RefCounted = RefCounted.new()
	var joiner_a: RefCounted = RefCounted.new()
	var joiner_b: RefCounted = RefCounted.new()
	relay.seat(joiner_a, host_a)
	relay.seat(joiner_b, host_b)
	relay.outbox.clear()
	# Both joiners hold seat 1, each in their own room: a host naming seat 1
	# reaches only its own joiner, and a joiner reaches only its own host.
	relay.from_host(host_a, 1, PackedByteArray([0xA]))
	relay.from_host(host_b, 1, PackedByteArray([0xB]))
	relay.from_joiner(joiner_a, PackedByteArray([0xA]))
	relay.from_joiner(joiner_b, PackedByteArray([0xB]))
	# A host naming a seat its room does not have reaches no one.
	relay.from_host(host_a, 2, PackedByteArray([0xC]))
	var to: Array = relay.outbox.map(func(sending: Array) -> Array:
		return [sending[0], _decoded(sending)["packet"][0]])
	var expected: Array = [[joiner_a, 0xA], [joiner_b, 0xB], [host_a, 0xA], [host_b, 0xB]]
	return "" if to == expected else "packets went to the wrong rooms: %s" % [to]


func test_a_room_holds_three_relayed_joiners() -> String:
	var relay: RoomRelay = RoomRelay.new()
	var host: RefCounted = RefCounted.new()
	var joiners: Array[RefCounted] = []
	for index: int in RoomRelay.SEATS_PER_ROOM:
		joiners.append(RefCounted.new())
		if not relay.seat(joiners[index], host).is_empty():
			return "joiner %d was refused" % index
	if not relay.seat(RefCounted.new(), host).begins_with("the room is full"):
		return "a fourth relayed joiner was seated"
	if not relay.seat(joiners[0], RefCounted.new()).begins_with("this connection is already in a room"):
		return "a seated joiner took a second seat"
	if not relay.seat(host, RefCounted.new()).begins_with("this connection is already in a room"):
		return "a host took a seat in another room"
	relay.joiner_left(joiners[1])
	var again: RefCounted = RefCounted.new()
	relay.outbox.clear()
	relay.seat(again, host)
	return "" if _decoded(relay.outbox[0])["seat"] == 2 else "the freed seat was not reused"


func test_leaving_cleans_up_both_ways() -> String:
	var relay: RoomRelay = RoomRelay.new()
	var host: RefCounted = RefCounted.new()
	var first: RefCounted = RefCounted.new()
	var second: RefCounted = RefCounted.new()
	relay.seat(first, host)
	relay.seat(second, host)
	relay.outbox.clear()
	relay.joiner_left(first)
	if relay.outbox.size() != 1 or relay.outbox[0][0] != host or _decoded(relay.outbox[0]) != {"type": RoomMessages.TYPE_LEFT, "seat": 1}:
		return "the host was not told seat 1 left: %s" % [relay.outbox]
	if not relay.from_joiner(first, PackedByteArray([1])).begins_with("this connection has no seat"):
		return "a joiner that left could still send"
	relay.release(host, 2)
	if relay.dropped != [second] or relay.is_seated(second):
		return "a released joiner was not dropped"
	relay.dropped.clear()
	var third: RefCounted = RefCounted.new()
	relay.seat(third, host)
	relay.host_left(host)
	if relay.dropped != [third] or relay.seated() != 0:
		return "the host leaving left %d seated" % relay.seated()
	return ""


func test_oversized_packets_are_refused() -> String:
	var relay: RoomRelay = RoomRelay.new()
	var host: RefCounted = RefCounted.new()
	var joiner: RefCounted = RefCounted.new()
	relay.seat(joiner, host)
	relay.outbox.clear()
	var big: PackedByteArray = PackedByteArray()
	big.resize(RoomRelay.MAX_PACKET_BYTES + 1)
	if relay.from_joiner(joiner, big).is_empty() or relay.from_host(host, 1, big).is_empty():
		return "an oversized packet was relayed"
	return "" if relay.outbox.is_empty() else "an oversized packet reached the outbox"
