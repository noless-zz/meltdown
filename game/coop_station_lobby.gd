class_name CoopStationLobby
extends RefCounted

## What the Co-op station's lobby rows do (#2297), moved out of `CoopStation`
## to keep that file under 300 lines (#2744): this player's ready mark, the
## host's friendly fire switch, which run to launch (#3211) and the host's launch. It changes only the
## station and its lobby, never the simulation (MP-2).


## Marks this player ready, or takes the mark back.
static func ready(station: CoopStation) -> void:
	var lobby: CoopLobby = station.lobby
	var me: CoopLobbyPlayer = lobby.find(lobby.my_id) if lobby != null else null
	if me == null:
		return
	if station.lobby_host != null:
		station.lobby_host.set_ready(not me.ready)
	elif station.guest != null:
		station.guest.set_ready(not me.ready)  # Shown once the host answers.
	else:
		lobby.set_ready(me.id, not me.ready)


## Host: turns friendly fire on or off for the run about to launch. A joiner's
## press does nothing: the choice is the host's.
static func friendly_fire(station: CoopStation) -> void:
	if station.lobby_host != null:
		station.lobby_host.set_friendly_fire(not station.lobby.friendly_fire)


## Host: changes between a new run and the run kept on this headset. A press on a
## kept run that cannot be flown on does nothing: its row says why.
static func kept_run(station: CoopStation) -> void:
	if station.lobby_host == null or not station.kept.offered():
		return
	if station.lobby.kept_level > 0:
		station.lobby_host.set_kept_run(0, 0)
	else:
		station.lobby_host.set_kept_run(station.kept.next_level, station.kept.levels)


## Host: leaves the flight for the hub once everyone is ready; why not, or "".
## A kept run that can no longer be read leaves the lobby open, set to a new run.
static func launch(station: CoopStation) -> String:
	if station.lobby_host == null:
		return ""
	var problem: String = station.lobby.launch_problem()
	if problem != "":
		return problem
	var flight: CoopFlight = CoopFlight.hosting(station.lobby_host, station.muted_ships())
	if station.lobby.kept_level > 0:
		problem = station.kept.put_on(flight)
		if problem != "":
			station.kept.look()
			station.lobby_host.set_kept_run(0, 0)
			return problem
	station.flight = flight
	station.hand_relay_to_flight()
	station.lobby_host = null  # The flight keeps the lobby open until the launch is sent.
	return ""
