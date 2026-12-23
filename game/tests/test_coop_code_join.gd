extends RefCounted

## Joining a co-op game by room code (#2297, MP-4, MP-5, #2294, #2295): the
## host's Co-op station registers a room and shows its code; a player at
## another home types the code on the letter pad and reaches the host's lobby
## through the room-code server's relay, then flies the launched level through
## the same seat. Everything runs over real ENet sockets on 127.0.0.1 with the
## room-code server in this process, and every loop is bounded by `TRIES`.

const Flights := preload("res://tests/test_coop_flight_network.gd")
const SEED: int = 2297
const TRIES: int = 3000

var _flights: Flights = Flights.new()


## The server, two stations pointed at it, and the flights once launched.
class Rig:
	var service: RoomService = RoomService.new(RoomRegistry.new(SEED))
	var host: CoopStation
	var joiner: CoopStation
	var flights: Array[CoopFlight] = [null, null]
	var _now: float = 0.0

	func poll() -> void:
		_now += 0.016
		service.poll(_now)
		host.poll(0.016)
		joiner.poll(0.016)
		for flight: CoopFlight in flights:
			if flight != null and flight.coop != null:
				flight.coop.tick()

	func until(done: Callable) -> bool:
		for tries: int in TRIES:
			poll()
			if done.call():
				return true
			OS.delay_msec(1)
		return false

	func stop() -> void:
		for flight: CoopFlight in flights:
			if flight != null:
				flight.stop()
		host.stop()
		joiner.stop()
		service.stop()


func test_the_host_shows_a_room_code_and_a_joiner_types_it_into_the_lobby() -> String:
	var rig: Rig = _rig()
	var problem: String = _into_lobby(rig)
	if problem == "" and rig.joiner.lobby.players.size() != 2:
		problem = "the joiner's lobby shows %d players" % rig.joiner.lobby.players.size()
	if problem == "" and rig.service.relay.seated() != 1:
		problem = "the server seats %d joiners" % rig.service.relay.seated()
	if problem == "":
		var colours: String = rig.host.rows_maker.colours.names_of(RoomColours.of_code(rig.host.room_code))
		var shown: bool = rig.host.rows().any(func(row: Dictionary) -> bool:
			return String(row["text"]).contains(colours))  # Shown as its colours (#2702).
		if not shown:
			problem = "the host's lobby does not show its code: %s" % [rig.host.rows()]
	rig.stop()
	return problem


func test_a_wrong_code_shows_why_on_the_joining_screen() -> String:
	var rig: Rig = _rig()
	var problem: String = ""
	for key: String in CoopCodePad.keys_for("ACDEF"):  # Typed as its colours (#2702).
		rig.joiner.press(CoopStationRows.KEY + key)
	rig.joiner.press(CoopStationRows.JOIN_CODE)
	if not rig.until(func() -> bool: return rig.joiner.join_problem != ""):
		problem = "a code with no room never failed: %s" % [rig.joiner.rows()]
	elif rig.joiner.screen() != CoopStationRows.JOINING or rig.joiner.relay != null:
		problem = "the failed join left screen %s with its seat open" % rig.joiner.screen()
	rig.stop()
	return problem


func test_a_host_whose_server_cannot_be_reached_keeps_its_lobby_for_this_network() -> String:
	var station: CoopStation = _flights._station(20.0)
	station.server_address = "127.0.0.1"
	station.server_port = 9  # Nothing answers room codes there.
	station.press(CoopStationRows.HOST)
	var problem: String = ""
	station.relay.host.room.refusal = "refused for the test"  # As a server's refusal would.
	station.poll(0.016)
	if station.relay != null or station.room_code != "" or station.lobby_host == null:
		problem = "a refused room left relay %s, code '%s'" % [station.relay, station.room_code]
	elif not station.rows().any(func(row: Dictionary) -> bool:
			return row["text"] == station.rows_maker.labels["room_code_local"]):
		problem = "the lobby does not say that only this network can join: %s" % [station.rows()]
	station.stop()
	return problem


func test_the_station_reads_the_room_server_from_its_settings() -> String:
	var station: CoopStation = _flights._station(20.0)
	station.use_room_server(RoomServerSettings.parse_json('{"address": "rooms.example.org", "port": 24761}'))
	if station.server_address != "rooms.example.org" or station.server_port != 24761:
		return "the station uses %s:%d" % [station.server_address, station.server_port]
	station.use_room_server(RoomServerSettings.parse_json('{"address": "x"}'))
	if station.server_address != "rooms.example.org":
		return "a rejected file changed the server"
	return ""


func test_room_server_settings_accept_the_shipped_file_and_refuse_bad_ones() -> String:
	var shipped: RoomServerSettings = RoomServerSettings.load_file()
	if shipped.error != "" or shipped.port != ServerOptions.DEFAULT_ROOMS_PORT:
		return "the shipped file: '%s', port %d" % [shipped.error, shipped.port]
	for text: String in ['{"address": "a:1", "port": 1}', '{"address": "a", "port": 0}',
			'{"address": "a", "port": 1.5}', '{"address": "a", "port": 1, "x": 1}', '{"port": 1}', '[]']:
		if RoomServerSettings.parse_json(text).error == "":
			return "accepted %s" % text
	return ""


## Hosts with a code, types it on the joiner's pad and waits for the lobby.
func _into_lobby(rig: Rig) -> String:
	if rig.host.press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	if not rig.until(func() -> bool: return rig.host.room_code != ""):
		return "the host got no room code: %s" % (rig.host.relay.problem() if rig.host.relay != null else "")
	rig.joiner.press(CoopStationRows.TYPE_CODE)
	for key: String in CoopCodePad.keys_for(rig.host.room_code):  # The joiner taps the host's colours (#2702).
		rig.joiner.press(CoopStationRows.KEY + key)
	var why: String = rig.joiner.press(CoopStationRows.JOIN_CODE)
	if why != "":
		return "the code join was refused: %s" % why
	if not rig.until(func() -> bool: return rig.joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in: %s" % [rig.joiner.rows()]
	return ""


func _rig() -> Rig:
	var rig: Rig = Rig.new()
	rig.service.start(0, "127.0.0.1")
	rig.host = _flights._station(20.0)
	rig.joiner = _flights._station(24.0)
	for station: CoopStation in [rig.host, rig.joiner]:
		station.server_address = "127.0.0.1"
		station.server_port = rig.service.port
	return rig


func test_a_code_joined_player_flies_the_launched_level_through_the_relay() -> String:
	var rig: Rig = _rig()
	var problem: String = _into_lobby(rig)
	if problem == "":
		rig.joiner.press(CoopStationRows.MUTE + str(rig.joiner.lobby.players[0].id))
		rig.joiner.press(CoopStationRows.READY)
		rig.host.press(CoopStationRows.READY)
		rig.until(func() -> bool: return rig.host.lobby.launch_problem() == "")
		var why: String = rig.host.press(CoopStationRows.LAUNCH)
		rig.flights[0] = rig.host.take_flight()
		if rig.flights[0] == null or rig.flights[0].relay == null:
			problem = "the host's launch left no flight with its room: '%s'" % why
	var sessions: Array[LocalSession] = [null, null]
	if problem == "":
		rig.flights[0].run_seed = Flights.RUN_SEED
		rig.flights[0].level_seed = Flights.LEVEL_SEED
		sessions[0] = _flights._session(rig.flights[0])
		problem = rig.flights[0].fly(sessions[0], ShipInputSource.new())
	if problem == "":
		var flown: bool = rig.until(func() -> bool:
			if rig.flights[1] == null and rig.joiner.flight != null:
				rig.flights[1] = rig.joiner.take_flight()
				sessions[1] = _flights._session(rig.flights[1])
				var joined: String = rig.flights[1].fly(sessions[1], ShipInputSource.new())
				if joined != "":
					problem = joined
			return rig.flights[1] != null and rig.flights[1].coop != null and not rig.flights[1].coop.waiting() \
				and rig.flights[1].coop.client.own_ship >= 0)
		if problem == "" and rig.flights[1] != null and rig.flights[1].relay == null:
			problem = "the joiner's flight did not keep its seat"
		problem = _flights._flown(flown, rig.flights, sessions) if problem == "" else problem
	if problem == "" and rig.service.relay.seated() != 1:
		problem = "the joiner flies with %d seats taken" % rig.service.relay.seated()
	for flight: CoopFlight in rig.flights:
		if flight != null:
			flight.stop()
	if problem == "" and not rig.until(func() -> bool: return rig.service.relay.seated() == 0):
		problem = "a seat stayed taken after the game stopped"
	rig.stop()
	return problem
