extends RefCounted

## The room server's lanes (#3031, MP-8): a relayed packet travels on the lane
## of its game channel, so a cut that holds back one lane holds back no other,
## and what the game sends unsequenced is never held back. A headset or server
## of an older build, with one lane, still gets everything on lane 0.

const TIME_LIMIT_MSEC: int = 5000


func test_each_game_packet_takes_its_channels_lane() -> String:
	var tick: PackedByteArray = NetMessages.encode_state_hash(5, 9)
	var request: PackedByteArray = NetSessionMessages.encode_catch_up(1, 40)
	var cases: Array = [[NetHost.CHANNEL, tick, 1, 0], [NetCatchUp.FIRST_SPARE + 1, tick, 1, NetCatchUp.FIRST_SPARE + 1],
		[NetHost.CHANNEL, request, 1, RelayFrames.UNSEQUENCED_LANE], [NetVoice.CHANNEL, tick, 1, RelayFrames.UNSEQUENCED_LANE],
		[NetVoice.CHANNEL, tick, 3, 0], [RelayFrames.LANES + 2, tick, 1, 0]]
	for case: Array in cases:
		var got: int = RelayFrames.lane(case[0], case[1], case[2])
		if got != case[3]:
			return "channel %d, type %d, %d parts took lane %d, not %d" % [case[0], case[1][0], case[2], got, case[3]]
	if RelayFrames.lane_flags(RelayFrames.UNSEQUENCED_LANE) != ENetPacketPeer.FLAG_UNSEQUENCED \
			or RelayFrames.lane_flags(0) != ENetPacketPeer.FLAG_RELIABLE:
		return "the lanes' flags are wrong"
	return ""


func test_two_packets_parts_on_two_lanes_interleave_and_both_join_again() -> String:
	var first: PackedByteArray = _filled(2500, 1)
	var second: PackedByteArray = _filled(1800, 2)
	var a: Array[PackedByteArray] = RelayFrames.parts(0, NetHost.CHANNEL, first)
	var b: Array[PackedByteArray] = RelayFrames.parts(0, NetCatchUp.FIRST_SPARE, second)
	var assembler: RelayAssembler = RelayAssembler.new()
	var whole: Array[PackedByteArray] = []
	for index: int in maxi(a.size(), b.size()):
		for parts: Array[PackedByteArray] in [a, b]:
			if index < parts.size():
				var taken: Dictionary = assembler.take(parts[index])
				if taken.has("error"):
					return "part %d was thrown away: %s" % [index, taken["error"]]
				if taken.has("packet"):
					whole.append(taken["packet"])
	var in_order: Array[PackedByteArray] = [first, second]
	var swapped: Array[PackedByteArray] = [second, first]
	if whole != in_order and whole != swapped:
		return "%d packets came out whole" % whole.size()
	return ""


func test_the_server_passes_a_packet_on_in_the_lane_it_came_in() -> String:
	var relay: RoomRelay = RoomRelay.new()
	var host: RefCounted = RefCounted.new()
	var joiner: RefCounted = RefCounted.new()
	relay.seat(joiner, host)
	relay.outbox.clear()
	relay.from_joiner(joiner, PackedByteArray([1, 2]), 3)
	relay.from_host(host, 1, PackedByteArray([3]), RelayFrames.UNSEQUENCED_LANE)
	var lanes: Array = relay.outbox.map(func(sending: Array) -> int: return sending[2])
	return "" if lanes == [3, RelayFrames.UNSEQUENCED_LANE] else "the packets went on lanes %s" % [lanes]


## A host of an older build connects with one lane; what a new joiner sends on a spare lane still reaches it.
func test_a_host_with_one_lane_gets_a_spare_lanes_packet_on_lane_0() -> String:
	var service: RoomService = RoomService.new(RoomRegistry.new(3031))
	if service.start(0, "127.0.0.1") != OK:
		return "the server did not start"
	var old: ENetConnection = ENetConnection.new()
	old.create_host(1, 1)
	var old_host: ENetPacketPeer = old.connect_to_host("127.0.0.1", service.port, 1)
	var joiner: RoomClient = RoomClient.new()
	var code: String = ""
	var got: Array = []
	var sent: bool = false
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while got.is_empty() and Time.get_ticks_msec() < deadline:
		service.poll(Time.get_ticks_msec() / 1000.0)
		joiner.poll()
		var event: Array = old.service(0)
		if event[0] == ENetConnection.EVENT_CONNECT:
			old_host.send(0, RoomMessages.encode_register(4000), ENetPacketPeer.FLAG_RELIABLE)
		elif event[0] == ENetConnection.EVENT_RECEIVE:
			var message: Dictionary = RoomMessages.decode(old_host.get_packet())
			if message.get("type", -1) == RoomMessages.TYPE_ROOM:
				code = message["code"]
				joiner.relay_join("127.0.0.1", service.port, code)
			elif message.get("type", -1) == RoomMessages.TYPE_DATA:
				got = [event[3], message["packet"]]
		if joiner.seat != 0 and not sent:
			sent = true
			joiner.relay_send(0, PackedByteArray([7, 7, 7]), NetCatchUp.FIRST_SPARE)
		old.flush()
		OS.delay_msec(1)
	joiner.stop()
	old.destroy()
	service.stop()
	if got != [0, PackedByteArray([7, 7, 7])]:
		return "the old host got %s (room '%s', seat %d, '%s')" % [got, code, joiner.seat, joiner.refusal]
	return ""


static func _filled(size: int, value: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	bytes.fill(value)
	return bytes
