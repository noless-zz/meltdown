class_name CoopStationGuest
extends RefCounted

## What the Co-op station does with its joined lobby (#2297), split out of
## `CoopStation` to bring it under 300 lines (#2996).


## Moves `station` to the lobby once the host lets this player in, leaves the
## flight once the host launches, and goes back to the JOINING screen with the
## reason when the game refuses them or ends. A launch of a run this build
## cannot plan, or not from the level it names (#3207), is refused the same way (#2996), so the pilot stays at the base.
static func follow(station: CoopStation) -> void:
	var guest: CoopLobbyGuest = station.guest
	var launch: CoopLaunch = guest.lobby.launched
	var refused: String = CoopRunRelaunch.refusal(launch) if launch != null else ""
	if refused != "":
		var game: String = station.joining
		station.stop_lobby()  # The launch would come back every frame.
		station.joining = game
		station.join_problem = refused
		station.show_screen(CoopStationRows.JOINING)
	elif launch != null and station.flight == null:
		var address: String = station.joining.left(station.joining.rfind(":"))
		if station.relay != null:
			launch.game_port = station.relay.local_port()  # The game follows the lobby through the seat.
			address = CoopStation.LOCAL_ADDRESS
		station.flight = CoopFlight.joining(launch, address, station.muted_ships())
		if station.relay == null:  # The lobby's port is the run's door after a drop (#2963).
			station.flight.lobby_port = int(station.joining.substr(station.joining.rfind(":") + 1))
			station.flight.lobby_guest = guest  # The host sees by it that this pilot is still coming (#3148).
		else:
			guest.stop()  # By room code the seat tells, and its next connection is the game's.
		station.hand_relay_to_flight()
		station.guest = null
	elif guest.problem != "":
		station.join_problem = guest.problem
		station.lobby = null
		station.show_screen(CoopStationRows.JOINING)
	elif guest.is_in():
		station.lobby = guest.lobby
		station.hosting = false
		station.show_screen(CoopStationRows.LOBBY)
