extends RefCounted

## The room-code server over real ENet sockets on 127.0.0.1 (MP-4, #2294): a
## host registers and gets a code, a joiner gives the code and gets the host's
## address and game port, the room closes when the host closes it or leaves,
## unknown and expired codes are refused clearly, and the room limit holds.
## Every loop is bounded by `TIME_LIMIT_MSEC`.

const TIME_LIMIT_MSEC: int = 10000
const GAME_PORT: int = 24750


## The time the service is told, in seconds; a test moves it to expire rooms.
var _now: float = 0.0


func _start(max_rooms: int = 10, lifetime: float = RoomRegistry.DEFAULT_LIFETIME) -> RoomService:
	var service: RoomService = RoomService.new(RoomRegistry.new(2294, max_rooms, lifetime))
	return service if service.start(0, "127.0.0.1") == OK else null


func _wait(service: RoomService, clients: Array[RoomClient], done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		service.poll(_now)
		for client: RoomClient in clients:
			client.poll()
		OS.delay_usec(200)
	return true


func _register(service: RoomService, host: RoomClient) -> String:
	if host.register("127.0.0.1", service.port, GAME_PORT) != OK:
		return "the host could not reach the service: %s" % host.error
	if not _wait(service, [host], host.answered):
		return "the service did not answer the register"
	return "" if not host.code.is_empty() else "register refused: %s" % host.refusal


func _join(service: RoomService, joiner: RoomClient, code: String, others: Array[RoomClient]) -> String:
	if joiner.join("127.0.0.1", service.port, code) != OK:
		return "the joiner could not ask: %s %s" % [joiner.error, joiner.refusal]
	var polled: Array[RoomClient] = others.duplicate()
	polled.append(joiner)
	if not _wait(service, polled, joiner.answered):
		return "the service did not answer the join"
	return ""


func test_register_join_and_close_a_room() -> String:
	var service: RoomService = _start()
	if service == null:
		return "the service could not open a port"
	var host: RoomClient = RoomClient.new()
	var joiner: RoomClient = RoomClient.new()
	var problem: String = _register(service, host)
	if problem.is_empty() and RoomCodes.normalise(host.code) != host.code:
		problem = "the code '%s' is not five letters of the alphabet" % host.code
	if problem.is_empty():
		problem = _join(service, joiner, host.code.to_lower().insert(2, "-"), [host])
	if problem.is_empty() and (joiner.address != "127.0.0.1" or joiner.port != GAME_PORT):
		problem = "the joiner was sent to %s:%d (%s)" % [joiner.address, joiner.port, joiner.refusal]
	var code: String = host.code
	if problem.is_empty():
		host.close_room()
		problem = _expect_refusal(service, [host], code, "no room has the code %s" % code)
	if problem.is_empty() and service.events != ["room %s opened" % code, "room %s closed: its host closed it" % code]:
		problem = "events %s" % [service.events]
	host.stop()
	joiner.stop()
	service.stop()
	return problem


func test_a_room_closes_when_its_host_leaves() -> String:
	var service: RoomService = _start()
	if service == null:
		return "the service could not open a port"
	var host: RoomClient = RoomClient.new()
	var problem: String = _register(service, host)
	var code: String = host.code
	host.stop()
	if problem.is_empty() and not _wait(service, [], func() -> bool: return service.registry.open_rooms() == 0):
		problem = "the room stayed open after its host left"
	if problem.is_empty():
		problem = _expect_refusal(service, [], code, "no room has the code %s" % code)
	service.stop()
	return problem


func test_unknown_and_expired_codes_are_refused() -> String:
	var service: RoomService = _start(10, 60.0)
	if service == null:
		return "the service could not open a port"
	var host: RoomClient = RoomClient.new()
	var problem: String = _register(service, host)
	if problem.is_empty():
		problem = _expect_refusal(service, [host], "WWWWW", "no room has the code WWWWW; check it with the host")
	if problem.is_empty():
		_now = 61.0
		problem = _expect_refusal(service, [host], host.code,
				"room %s has expired; ask the host for a new code" % host.code)
	var typo: RoomClient = RoomClient.new()
	if problem.is_empty() and (typo.join("127.0.0.1", service.port, "AB") == OK
			or typo.refusal != "\"AB\" is not a room code: codes are 5 letters"):
		problem = "a two-letter code was sent or refused as '%s'" % typo.refusal
	host.stop()
	service.stop()
	return problem


func test_the_service_refuses_rooms_past_its_limit() -> String:
	var service: RoomService = _start(2)
	if service == null:
		return "the service could not open a port"
	var hosts: Array[RoomClient] = [RoomClient.new(), RoomClient.new(), RoomClient.new()]
	var problem: String = _register(service, hosts[0])
	if problem.is_empty():
		problem = _register(service, hosts[1])
	if problem.is_empty():
		hosts[2].register("127.0.0.1", service.port, GAME_PORT)
		if not _wait(service, hosts, hosts[2].answered):
			problem = "the third register was not answered"
		elif hosts[2].refusal != "the server already has its limit of 2 rooms open; try again later":
			problem = "the third room got code '%s', refusal '%s'" % [hosts[2].code, hosts[2].refusal]
	for host: RoomClient in hosts:
		host.stop()
	service.stop()
	return problem


func test_a_joiner_is_dropped_after_its_answer() -> String:
	var service: RoomService = _start()
	if service == null:
		return "the service could not open a port"
	var host: RoomClient = RoomClient.new()
	var joiner: RoomClient = RoomClient.new()
	var problem: String = _register(service, host)
	if problem.is_empty():
		problem = _join(service, joiner, host.code, [host])
	if problem.is_empty() and not _wait(service, [host, joiner], func() -> bool: return not joiner._server.is_active()):
		problem = "the joiner's connection stayed open after its answer"
	if problem.is_empty() and joiner.port != GAME_PORT:
		problem = "the joiner lost its answer: '%s'" % joiner.refusal
	if problem.is_empty() and not host._server.is_active():
		problem = "the host holding a room was dropped"
	host.stop()
	joiner.stop()
	service.stop()
	return problem


func test_a_host_can_register_after_many_joiners_that_never_leave() -> String:
	var service: RoomService = _start(2)
	if service == null:
		return "the service could not open a port"
	var problem: String = ""
	# More joiners than the socket's spare slots; none disconnects itself.
	var joiners: Array[RoomClient] = []
	for i: int in RoomService.EXTRA_PEERS + 8:
		var joiner: RoomClient = RoomClient.new()
		joiners.append(joiner)
		# Earlier joiners keep polling, as real clients do, so they see the drop.
		problem = _join(service, joiner, "WWWWW", joiners.slice(0, i))
		if problem.is_empty() and not joiner.refusal.begins_with("no room has the code WWWWW"):
			problem = "joiner %d was answered '%s'" % [i, joiner.refusal]
		if not problem.is_empty():
			break
	if problem.is_empty():
		problem = _register(service, RoomClient.new())
	for joiner: RoomClient in joiners:
		joiner.stop()
	service.stop()
	return problem


func test_a_refused_host_is_dropped_and_a_host_cannot_join() -> String:
	var service: RoomService = _start(1)
	if service == null:
		return "the service could not open a port"
	var first: RoomClient = RoomClient.new()
	var second: RoomClient = RoomClient.new()
	var problem: String = _register(service, first)
	if problem.is_empty():
		second.register("127.0.0.1", service.port, GAME_PORT)
		if not _wait(service, [first, second], second.answered):
			problem = "the second register was not answered"
	if problem.is_empty() and not _wait(service, [first, second], func() -> bool: return not second._server.is_active()):
		problem = "the refused host's connection stayed open"
	if problem.is_empty():
		first._server.send(RoomClient.CHANNEL, RoomMessages.encode_join(first.code), ENetPacketPeer.FLAG_RELIABLE)
		if not _wait(service, [first], func() -> bool: return not first.refusal.is_empty()):
			problem = "the host's join was not answered"
		elif first.refusal != "a host cannot join a room":
			problem = "the host's join was answered '%s'" % first.refusal
		elif service.registry.open_rooms() != 1 or not first._server.is_active():
			problem = "a host's join changed its room: %s" % [service.events]
	first.stop()
	second.stop()
	service.stop()
	return problem


func test_the_server_launch_answers_room_codes() -> String:
	var launched: ServerMain = ServerMain.new()
	var options: ServerOptions = ServerOptions.parse(PackedStringArray(["--rooms", "--max-rooms", "4"]))
	options.port = 0  # Any free port; the options themselves refuse 0.
	launched.start(options, "build", "127.0.0.1")
	if launched.room_service == null:
		return "the room server did not start: %s" % [launched.log_lines]
	var host: RoomClient = RoomClient.new()
	host.register("127.0.0.1", launched.room_service.port, GAME_PORT)
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	var ended: bool = false
	while not host.answered() and Time.get_ticks_msec() < deadline and not ended:
		ended = launched.advance()
		host.poll()
		OS.delay_usec(200)
	launched.advance()
	host.stop()
	launched.room_service.stop()
	if ended or host.code.is_empty():
		return "no code: ended %s, refusal '%s', log %s" % [ended, host.refusal, launched.log_lines]
	var expected: Array[String] = ["Meltdown server: answering room codes on UDP port %d, at most 4 rooms" % launched.room_service.port,
		"Meltdown server: room %s opened" % host.code]
	if launched.log_lines != expected:
		return "logged %s" % [launched.log_lines]
	if launched.polls_per_second() > 20:
		return "the room server polls %d times a second, which keeps a small VM busy" % launched.polls_per_second()
	return ""


func test_the_server_build_with_no_options_answers_room_codes() -> String:
	var none: PackedStringArray = PackedStringArray()
	if ServerMain.launch_args(none, true) != PackedStringArray(["--rooms"]):
		return "the server build with no options got %s" % [ServerMain.launch_args(none, true)]
	if not ServerMain.launch_args(none, false).is_empty():
		return "the game build with no options was made a server"
	var host: PackedStringArray = PackedStringArray(["--host", "--seed", "7"])
	return "" if ServerMain.launch_args(host, true) == host else "the server build's own options were replaced"


func _expect_refusal(service: RoomService, others: Array[RoomClient], code: String, reason: String) -> String:
	var asker: RoomClient = RoomClient.new()
	var problem: String = _join(service, asker, code, others)
	if problem.is_empty() and not asker.refusal.begins_with(reason):
		problem = "asking for %s gave '%s' (%s:%d), expected '%s'" % [code, asker.refusal, asker.address, asker.port, reason]
	asker.stop()
	return problem
