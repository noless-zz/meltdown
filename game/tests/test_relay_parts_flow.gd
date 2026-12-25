extends RefCounted

## Parts through a room server on 127.0.0.1 (#3047 review): a packet over the
## server's limit from a joiner reaches the host's game whole, and a part that
## goes missing ends the room or the seat with the reason, on both sides.

const SEED: int = 3047
const TIME_LIMIT_MSEC: int = 5000


func test_a_joiners_packet_over_the_limit_reaches_the_hosts_game_whole() -> String:
	var service: RoomService = RoomService.new(RoomRegistry.new(SEED))
	var game: ENetConnection = ENetConnection.new()
	if service.start(0, "127.0.0.1") != OK or game.create_host_bound("127.0.0.1", 0, 4, NetVoice.CHANNELS) != OK:
		return "the server or the game could not open a port"
	var room: RoomClient = RoomClient.new()
	var host: RelayHostBridge = RelayHostBridge.new(room, game.get_local_port())
	room.register("127.0.0.1", service.port, game.get_local_port())
	var join: RelayJoinBridge = RelayJoinBridge.new()
	var joiner: ENetConnection = ENetConnection.new()
	joiner.create_host(1, NetVoice.CHANNELS)
	var sent: PackedByteArray = _filled(3 * RoomRelay.MAX_PACKET_BYTES + 17)
	var got: PackedByteArray = PackedByteArray()
	var started: bool = false
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while got.is_empty() and Time.get_ticks_msec() < deadline:
		service.poll(Time.get_ticks_msec() / 1000.0)
		host.poll()
		if room.code != "" and not started:
			started = true
			join.start("127.0.0.1", service.port, room.code)
			joiner.connect_to_host("127.0.0.1", join.port, NetVoice.CHANNELS)
		if started:
			join.poll()
			var event: Array = joiner.service(0)
			if event[0] == ENetConnection.EVENT_CONNECT:
				event[1].send(NetHost.CHANNEL, sent, ENetPacketPeer.FLAG_RELIABLE)
			joiner.flush()
		var arrived: Array = game.service(0)
		if arrived[0] == ENetConnection.EVENT_RECEIVE:
			got = arrived[1].get_packet()
		OS.delay_msec(1)
	var problem: String = "" if got == sent else "the host's game got %d of %d bytes (room '%s', '%s', '%s')" % [
		got.size(), sent.size(), room.code, host.error, join.error]
	join.stop()
	joiner.destroy()
	host.stop()
	room.stop()
	game.destroy()
	service.stop()
	return problem


func test_a_lost_part_ends_the_room_and_the_seat_with_the_reason() -> String:
	var service: RoomService = RoomService.new(RoomRegistry.new(SEED))
	var lobby: ENetConnection = ENetConnection.new()
	if service.start(0, "127.0.0.1") != OK or lobby.create_host_bound("127.0.0.1", 0, 4, NetVoice.CHANNELS) != OK:
		return "the server or the lobby could not open a port"
	var hosting: CoopRelay = CoopRelay.hosting("127.0.0.1", service.port, lobby.get_local_port())
	var joining: CoopRelay = null
	var guest: ENetConnection = ENetConnection.new()
	guest.create_host(1, NetVoice.CHANNELS)
	var connected: bool = false
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not connected and Time.get_ticks_msec() < deadline:
		service.poll(Time.get_ticks_msec() / 1000.0)
		hosting.poll()
		lobby.service(0)
		if hosting.code() != "" and joining == null:
			joining = CoopRelay.joining("127.0.0.1", service.port, hosting.code())
			guest.connect_to_host("127.0.0.1", joining.local_port(), NetVoice.CHANNELS)
		if joining != null:
			joining.poll()
			connected = guest.service(0)[0] == ENetConnection.EVENT_CONNECT or connected
			joining.poll()
		OS.delay_msec(1)
	var problem: String = ""
	if not connected or hosting.problem() != "" or joining.problem() != "":
		problem = "the seat was never taken: '%s' '%s'" % [hosting.problem(), joining.problem() if joining else ""]
	else:
		# The second of a packet's parts, its first lost on the way.
		var stray: PackedByteArray = RelayFrames.parts(0, NetHost.CHANNEL, _filled(2500))[1]
		hosting.host.room.relayed.append([1, stray])
		joining.join.room.relayed.append([0, stray])
		# The joiner's bridge takes relayed packets once it has seen its game connect too.
		var until: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
		while (hosting.problem() == "" or joining.problem() == "") and Time.get_ticks_msec() < until:
			hosting.poll()
			joining.poll()
			guest.service(0)
			OS.delay_msec(1)
		for relay: CoopRelay in [hosting, joining]:
			if not relay.problem().contains("lost on the way"):
				problem = "the %s shows '%s'" % ["host" if relay == hosting else "joiner", relay.problem()]
	if joining != null:
		joining.stop()
	hosting.stop()
	guest.destroy()
	lobby.destroy()
	service.stop()
	return problem


static func _filled(size: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	for index: int in size:
		bytes[index] = index % 251
	return bytes
