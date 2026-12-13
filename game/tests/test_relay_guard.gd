extends RefCounted

## The relay's guard on the internet-facing room server, over real ENet sockets
## on 127.0.0.1 (MP-4, MP-7, #2295 review): a seated joiner may send only game
## packets, so asking for codes or opening a room from a seat ends the seat
## with no answer; and a host or joiner that pushes more than `RelayBudget`
## allows has the excess dropped, and is cut off if it keeps on.

const TIME_LIMIT_MSEC: int = 10000
const GAME_PORT: int = 24760

## The time the service is told, in seconds.
var _now: float = 0.0


func test_a_seated_joiner_asking_anything_but_relay_is_unseated_without_an_answer() -> String:
	var asks: Array[PackedByteArray] = [RoomMessages.encode_join("BCDFG"),
		RoomMessages.encode_relay_join("BCDFG"), RoomMessages.encode_register(GAME_PORT),
		RoomMessages.encode_close(), PackedByteArray([250, 1, 2])]
	for index: int in asks.size():
		var problem: String = _ask_from_a_seat(asks[index])
		if not problem.is_empty():
			return "ask %d: %s" % [index, problem]
	return ""


func test_a_joiner_flooding_the_relay_is_held_to_its_budget_then_cut_off() -> String:
	var parts: Array = _seated_room()
	if parts.size() == 1:
		return parts[0]
	var service: RoomService = parts[0]
	var host: RoomClient = parts[1]
	var joiner: RoomClient = parts[2]
	var packet: PackedByteArray = PackedByteArray()
	packet.resize(1000)
	# One simulated second of flooding: about a second's credit passes, the rest is dropped.
	for _round: int in 50:
		for _packet: int in 10:
			joiner.relay_send(0, packet)
		_now += 0.02
		_poll(service, [host, joiner])
	_settle(service, [host, joiner])
	var passed: int = host.relayed.size()
	var problem: String = ""
	if service.budget.dropped == 0 or passed > 2 * RelayBudget.JOINER_BYTES_PER_SECOND / 1000 + 2:
		problem = "the joiner's 500 kB in a second passed %d packets and dropped %d" % [passed, service.budget.dropped]
	elif not joiner._server.is_active():
		problem = "the joiner was cut off after one second over budget"
	# Keep flooding past `ABUSE_SECONDS`: the joiner is cut off and its host told.
	var deadline: float = _now + RelayBudget.ABUSE_SECONDS + 1.0
	while problem.is_empty() and _now < deadline and joiner._server.is_active():
		for _packet: int in 10:
			joiner.relay_send(0, packet)
		_now += 0.02
		_poll(service, [host, joiner])
	_settle(service, [host, joiner])
	if problem.is_empty() and joiner._server != null and joiner._server.is_active():
		problem = "the joiner kept flooding for %.0f s and was not cut off" % RelayBudget.ABUSE_SECONDS
	elif problem.is_empty() and not host.left_seats.has(joiner.seat):
		problem = "the host was not told seat %d left" % joiner.seat
	elif problem.is_empty() and not host._server.is_active():
		problem = "the host was cut off for its joiner's flood"
	_stop([host, joiner], service)
	return problem


func test_a_host_flooding_the_relay_loses_its_room() -> String:
	var parts: Array = _seated_room()
	if parts.size() == 1:
		return parts[0]
	var service: RoomService = parts[0]
	var host: RoomClient = parts[1]
	var joiner: RoomClient = parts[2]
	var packet: PackedByteArray = PackedByteArray()
	packet.resize(1000)
	var deadline: float = _now + RelayBudget.ABUSE_SECONDS + 2.0
	while _now < deadline and host._server.is_active():
		for _packet: int in 40:
			host.relay_send(joiner.seat, packet)
		_now += 0.02
		_poll(service, [host, joiner])
	_settle(service, [host, joiner])
	var problem: String = ""
	if host._server != null and host._server.is_active():
		problem = "the host kept flooding and was not cut off"
	elif service.registry.lookup(host.code, _now).is_empty() or not service.registry.lookup(host.code, _now).has("error"):
		problem = "the flooding host's room is still open"
	elif service.relay.seated() != 0:
		problem = "the flooding host's joiner kept its seat"
	_stop([host, joiner], service)
	return problem


## Seats a joiner, then sends `ask` from its connection. Returns "" or what
## went wrong.
func _ask_from_a_seat(ask: PackedByteArray) -> String:
	var parts: Array = _seated_room()
	if parts.size() == 1:
		return parts[0]
	var service: RoomService = parts[0]
	var host: RoomClient = parts[1]
	var joiner: RoomClient = parts[2]
	var rooms: int = service.events.size()
	joiner.refusal = ""
	joiner._send(ask)
	var ended: bool = _wait(service, [host, joiner], func() -> bool:
		return joiner._server == null or not joiner._server.is_active())
	_settle(service, [host, joiner])
	var problem: String = ""
	if not ended:
		problem = "the seat stayed open"
	elif not joiner.refusal.is_empty() or joiner.port != 0 or not joiner.address.is_empty():
		problem = "the seat was answered: '%s' %s:%d" % [joiner.refusal, joiner.address, joiner.port]
	elif service.events.size() != rooms:
		problem = "the seat changed the rooms: %s" % service.events.slice(rooms)
	elif not host.left_seats.has(joiner.seat):
		problem = "the host was not told seat %d left" % joiner.seat
	elif service.relay.seated() != 0:
		problem = "the seat is still taken"
	_stop([host, joiner], service)
	return problem


## [service, host, seated joiner], or [problem].
func _seated_room() -> Array:
	var service: RoomService = RoomService.new(RoomRegistry.new(2295))
	if service.start(0, "127.0.0.1") != OK:
		return ["the service could not open a port"]
	var host: RoomClient = RoomClient.new()
	var joiner: RoomClient = RoomClient.new()
	host.register("127.0.0.1", service.port, GAME_PORT)
	if not _wait(service, [host], host.answered) or host.code.is_empty():
		_stop([host, joiner], service)
		return ["the host got no room: %s" % host.refusal]
	joiner.relay_join("127.0.0.1", service.port, host.code)
	if not _wait(service, [host, joiner], joiner.answered) or joiner.seat == 0:
		_stop([host, joiner], service)
		return ["the joiner got no seat: %s" % joiner.refusal]
	return [service, host, joiner]


func _poll(service: RoomService, clients: Array[RoomClient]) -> void:
	service.poll(_now)
	for client: RoomClient in clients:
		client.poll()


## Lets packets in flight land, without moving the clock.
func _settle(service: RoomService, clients: Array[RoomClient]) -> void:
	for _round: int in 40:
		_poll(service, clients)
		OS.delay_usec(500)


func _wait(service: RoomService, clients: Array[RoomClient], done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		_poll(service, clients)
		OS.delay_usec(200)
	return true


func _stop(clients: Array[RoomClient], service: RoomService) -> void:
	for client: RoomClient in clients:
		client.stop()
	service.stop()
