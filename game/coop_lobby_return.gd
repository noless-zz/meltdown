class_name CoopLobbyReturn
extends RefCounted

## Puts a pilot back in the co-op lobby when the launch led to no game (#3331, MP-1, MP-8,
## CMF-8): the host's game did not open, or the level the team was launched on never
## started. Everyone stays connected to the host's lobby until that level starts
## (`HostedCoop.lobby_guest`), so nobody has to find it or join again. `give_up` takes the
## lobby, and the room-code relay it may go through, out of the flight before the game
## closes, and `arrive` hands them to the Co-op station once the pilot is home.
##
## A pilot who chose to leave the team goes home without it, as does one whose host is
## gone. It writes no simulation state (MP-2), and sits beside `main.gd` with `CoopFlight`.

## What the joiners read when the host ended the game before it started.
const HOST_CLOSED: String = "the host closed the game before it started"

## The host's lobby or the joiner's; one of them is null.
var host: CoopLobbyHost = null
var guest: CoopLobbyGuest = null
## The room-code relay; null on one network.
var relay: CoopRelay = null
## What a joiner asked for to get in, as the station has it for the next launch.
var joining: String = ""


## Ends `flight` because of `why`, which it returns. Everything closes but a lobby to go
## back to, which waits in `CoopFlight.lobby_back`.
static func give_up(flight: CoopFlight, why: String) -> String:
	var back: CoopLobbyReturn = flight.lobby_back if flight.lobby_back != null else _taken_from(flight, why)
	flight.lobby_back = null
	flight.stop()
	flight.lobby_back = back
	return why


## The pilot of `flight` is home, at `station`: shows why it ended early, if it did, in
## `words`, offers `rejoin` and puts them back in the lobby.
static func arrive(flight: CoopFlight, station: CoopStation, words: String, rejoin: CoopRejoin) -> void:
	if flight.end_reason == "":
		return
	print("%s level ended early: %s" % [CoopFlight.LOG_PREFIX, flight.end_reason])
	station.show_ended(flight.end_reason, words)
	station.offer_rejoin(rejoin)
	if flight.lobby_back != null:
		flight.lobby_back._enter(station)
		flight.lobby_back = null


## Joiner: why the host says there is no game after all; "" while there may be one.
static func called_off(flight: CoopFlight) -> String:
	var lobby: CoopLobbyGuest = _guest_of(flight)
	return lobby.lobby.gather.failure if lobby != null else ""


## Joiner: a frame at the base while the launch plays, before the level is built. The host
## sees that this pilot is still coming (#3148).
static func keep_up(flight: CoopFlight) -> void:
	if flight.lobby_guest == null:
		return
	if flight.relay != null:
		flight.relay.poll()
	flight.lobby_guest.keep_open()


## The lobby `flight` was launched from, no longer `flight`'s; null when there is none to go back to.
static func _taken_from(flight: CoopFlight, why: String) -> CoopLobbyReturn:
	if flight.rejoin != null or why == RunAbandon.LEFT_REASON or not CoopStartWait.launched_here(flight) \
			or (flight.coop != null and not flight.coop.waiting()):
		return null
	var back: CoopLobbyReturn = CoopLobbyReturn.new()
	back.relay = flight.relay
	if flight.is_host():
		back.host = flight.lobby_host if flight.lobby_host != null or flight.coop == null else flight.coop.lobby
		if back.host == null or not back.host.is_open():
			return null
		if back.relay != null:
			back.relay.call_off()
		back.host.call_off(HOST_CLOSED if why == RunAbandon.ENDED_REASON else why)
	else:
		back.guest = _guest_of(flight)
		if back.guest == null or not back.guest.is_open() or (back.relay != null and back.relay.problem() != ""):
			return null
		back.guest.come_home()
		if back.guest.lobby.launched != null:
			return null  # The host is out of reach.
		back.joining = back.relay.room_code if back.relay != null else "%s:%d" % [flight.address, flight.lobby_port]
	flight.lobby_host = null
	flight.lobby_guest = null
	flight.relay = null
	if flight.coop != null:
		flight.coop.lobby = null
		flight.coop.lobby_guest = null
		flight.coop.relay = null
	return back


static func _guest_of(flight: CoopFlight) -> CoopLobbyGuest:
	return flight.lobby_guest if flight.lobby_guest != null or flight.coop == null else flight.coop.lobby_guest


func stop() -> void:
	if host != null:
		host.stop()
	if guest != null:
		guest.stop()
	if relay != null:
		relay.stop()


func _enter(station: CoopStation) -> void:
	station.lobby_host = host
	station.guest = guest
	station.relay = relay
	station.hosting = host != null
	station.lobby = host.lobby if host != null else guest.lobby
	station.joining = joining
	for player: CoopLobbyPlayer in station.lobby.players:
		if station.lobby.voice.inbox.is_muted(player.id):
			station.muted[player.id] = true
	if guest != null:
		guest.lobby.gather.take_failure()  # This pilot has read why by now.
	station.show_screen(CoopStationRows.LOBBY)
