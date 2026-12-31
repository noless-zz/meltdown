class_name CoopStationJoin
extends RefCounted

## The Co-op station's ways into a lobby (#2297, MP-4), moved out of
## `CoopStation` to keep that file short (#3301): hosting one, and asking to
## join one from the network list or by its room code. It changes only the
## station and its lobby, never the simulation (MP-2).


## Opens a lobby on this network, with a room code when a server is set; why it
## could not, or "".
static func host(station: CoopStation) -> String:
	var opened: CoopLobbyHost = CoopLobbyHost.new()
	var problem: String = opened.start(_name(station), station.ship_text(), 0, "*",
		station.beacon_address, station.beacon_port)
	if problem != "":
		opened.stop()
		return problem
	station.stop_lobby()
	station.lobby_host = opened
	station.lobby = opened.lobby
	station.hosting = true
	station.kept.look()
	station.show_screen(CoopStationRows.LOBBY)
	if station.server_address != "":
		station.relay = CoopRelay.hosting(station.server_address, station.server_port, opened.port)
		CoopStationRelay.follow(station)
	return ""


## `game` is "address:port" from the network list, or a typed room code.
static func ask(station: CoopStation, game: String) -> String:
	var at: int = game.rfind(":")
	if at < 0 and station.server_address == "":
		return str(station.rows_maker.labels.get("code_needs_server", ""))
	station.stop_lobby()
	station.joining = game
	station.show_screen(CoopStationRows.JOINING)
	station.guest = CoopLobbyGuest.new()
	if at >= 0:
		station.join_problem = station.guest.start(game.left(at), int(game.substr(at + 1)),
			_name(station), station.ship_text())
		return ""
	station.relay = CoopRelay.joining(station.server_address, station.server_port, game)
	station.join_problem = station.relay.problem()
	if station.join_problem == "":  # The lobby connects as soon as the seat is taken.
		station.join_problem = station.guest.start(CoopStation.LOCAL_ADDRESS, station.relay.local_port(),
			_name(station), station.ship_text())
	return ""


static func _name(station: CoopStation) -> String:
	return str(station.rows_maker.labels.get("pilot", ""))
