class_name CoopStation
extends RefCounted

## The base's Co-op station (#2297, MP-4, MP-5, CRW-2): what its screen
## shows and what its rows do, for the hub text (`HubOutside`), which calls it
## by method name. Its first screen hosts, opens the letter pad or joins a
## game heard on this network; the lobby shows each player with their ready
## mark and a mute toggle for their voice, the host's room code, ready, launch
## and leave.
##
## Hosting opens the lobby to this network (`CoopLobbyHost`, announced so
## other headsets list it); joining a listed game connects to its lobby
## (`CoopLobbyGuest`) and shows it once the host lets this player in. The
## host's Launch, and a joiner's launch from the host, leave a `flight` for
## the hub to fly (`CoopFlight`, #2297 part 4). The station listens for games
## on this network (`LanListener`) only while its first screen is up.
##
## With a room-code server set (`use_room_server`), hosting also registers a
## room and shows its code, and a typed code joins through the server's relay
## (`CoopRelay`): the lobby and then the game pass through one seat, so a
## player at another home needs no port opened. The relay goes with the
## flight at launch.
##
## It writes no simulation state, no profile and no fitting (MP-2, ARC-3):
## only its lobby, pad and screen. It sits beside `main.gd` because it holds
## the net layer's lobby and listener for the view, which may not.

var rows_maker: CoopStationRows = CoopStationRows.new()
var pad: CoopCodePad = CoopCodePad.new()
var lan: LanListener = null
var lobby: CoopLobby = null
## Whether this player hosts `lobby`.
var hosting: bool = false
## The room's code from the room-code server; "" until it answers.
var room_code: String = ""
## The room-code server's address; "" when none is set, so only this network can join.
var server_address: String = ""
var server_port: int = RoomServerSettings.DEFAULT_PORT
## The room and its relay while hosting with a code or joined by one; null otherwise.
var relay: CoopRelay = null
## Lobby ids this player muted; carried to the voice inbox when the run flies.
var muted: Dictionary[int, bool] = {}
## The game asked for on the JOINING screen: a room code or "address:port".
var joining: String = ""
## Why joining failed or the joined game ended, shown on the JOINING screen.
var join_problem: String = ""
## The open lobby when hosting, or the joined one; null otherwise.
var lobby_host: CoopLobbyHost = null
var guest: CoopLobbyGuest = null
## Where the host announces its game; tests point it at their own listener.
var beacon_address: String = LanBeacon.BROADCAST
var beacon_port: int = LanListener.PORT
## A co-op level ready to fly, which the hub takes with `take_flight`; null otherwise.
var flight: CoopFlight = null
## The way back into a game this player dropped out of (#2393), offered on the
## first screen until the host lets the ship go; null when there is none.
var rejoin: CoopRejoin = null
## Why the last co-op level ended early, shown at the top of the first screen
## until the pilot does something else here (MP-8); empty otherwise.
var ended: String = ""
## Set when the network changed what the station shows (`poll`); the caller
## redraws and clears it. A press is drawn by the press itself.
var changed: bool = false

## A code join's lobby and game reach the relay's seat on this machine.
const LOCAL_ADDRESS: String = "127.0.0.1"

var _screen: String = CoopStationRows.MENU
var _ship: Callable
var _seconds: float = 0.0


## `ship` returns this player's fitted ship as the lobby sends it
## (`ReplayShipLines.ship_text`); `listener` lists the games on this network,
## null for none (tests).
func _init(ship: Callable, listener: LanListener = null) -> void:
	_ship = ship
	lan = listener


## Points the station at the room-code server in `settings`; a rejected or
## empty file leaves only this network.
func use_room_server(settings: RoomServerSettings) -> void:
	if settings.error != "":
		print("%s no room-code server: %s" % [CoopFlight.LOG_PREFIX, settings.error])
		return
	server_address = settings.address
	server_port = settings.port


func title() -> String:
	return str(rows_maker.labels.get("title", ""))


## Which screen it shows: one of `CoopStationRows`' screens.
func screen() -> String:
	return _screen


func rows() -> Array[Dictionary]:
	var heard: Array[Dictionary] = []
	if lan != null and _screen == CoopStationRows.MENU:
		heard = lan.hosts()
	var local_only: bool = server_address == "" or (hosting and relay == null)
	var left: int = ceili(rejoin.seconds_left(_seconds)) if rejoin != null else 0
	return rows_maker.rows(_screen, heard, pad, lobby, hosting, room_code, muted, local_only, joining,
		join_problem, ended, left)


## The tiles under the rows (#2702, `CoopStationTiles`): the lobby's slots and
## room code, or the pad's colours; `selected` is the selected row's action.
func drawing(selected: String = "") -> Dictionary:
	return rows_maker.drawing(_screen, pad, lobby, hosting, room_code, selected)


## Acts on a row's `action`; why it could not, or "".
func press(action: String) -> String:
	ended = ""
	if action.begins_with(CoopStationRows.KEY):
		pad.press(action.trim_prefix(CoopStationRows.KEY))
		return ""
	if action.begins_with(CoopStationRows.MUTE):
		var id: int = int(action.trim_prefix(CoopStationRows.MUTE))
		muted[id] = not muted.get(id, false)
		return ""
	if action.begins_with(CoopStationRows.JOIN_LAN):
		return _ask_to_join(action.trim_prefix(CoopStationRows.JOIN_LAN))
	match action:
		CoopStationRows.HOST:
			return _host()
		CoopStationRows.REJOIN:
			if rejoin != null and rejoin.seconds_left(_seconds) > 0.0:
				flight = rejoin.flight()
				rejoin = null
		CoopStationRows.TYPE_CODE:
			pad.clear()
			_screen = CoopStationRows.TYPING
		CoopStationRows.JOIN_CODE:
			return _ask_to_join(pad.code()) if pad.code() != "" else ""
		CoopStationRows.BACK:
			_screen = CoopStationRows.MENU
		CoopStationRows.READY:
			var me: CoopLobbyPlayer = lobby.find(lobby.my_id) if lobby != null else null
			if me != null and lobby_host != null:
				lobby_host.set_ready(not me.ready)
			elif me != null and guest != null:
				guest.set_ready(not me.ready)  # Shown once the host answers.
			elif me != null:
				lobby.set_ready(me.id, not me.ready)
		CoopStationRows.LAUNCH:
			if lobby_host == null:
				return ""
			var problem: String = lobby.launch_problem()
			if problem != "":
				return problem
			flight = CoopFlight.hosting(lobby_host, _muted_ships())
			_hand_relay_to_flight()
			lobby_host = null  # The flight keeps the lobby open until the launch is sent.
		CoopStationRows.LEAVE:
			stop_lobby()
	return ""


## Once a frame with the frame's `seconds`: runs the lobby on the network and
## hears the games on this network while the first screen is up. Sets
## `changed` when anything shown changed.
func poll(seconds: float) -> void:
	_seconds += seconds
	if rejoin != null and ceili(rejoin.seconds_left(_seconds)) != ceili(rejoin.seconds_left(_seconds - seconds)):
		changed = true  # The time left on the Rejoin row went down a second.
	if rejoin != null and rejoin.seconds_left(_seconds) <= 0.0:
		rejoin = null  # The host has let the ship go.
	if relay != null and CoopStationRelay.follow(self):
		_screen = CoopStationRows.JOINING
	if lobby_host != null and lobby_host.poll(_seconds):
		changed = true
	if guest != null and guest.poll():
		changed = true
		_follow_guest()
	if guest != null and guest.lobby.launched != null:
		_follow_guest()  # The launch can come with no other change.
	if lan == null or _screen != CoopStationRows.MENU:
		return
	if lan.port() == 0 and lan.error == "":
		lan.start()  # Bound on first use only; a refused port leaves `error` and an empty list.
	var before: int = lan.hosts().hash()
	lan.poll(_seconds)
	if lan.hosts().hash() != before:
		changed = true


## Shows why the last co-op level ended early (MP-8) on the first screen.
func show_ended(reason: String) -> void:
	ended = reason
	changed = true


## Offers Rejoin on the first screen from now (`CoopRejoin.after`); null takes it away.
func offer_rejoin(offer: CoopRejoin) -> void:
	rejoin = offer
	if offer != null:
		offer.since_seconds = _seconds
	changed = true


## The co-op level to fly, once; the station goes back to its first screen.
func take_flight() -> CoopFlight:
	var taken: CoopFlight = flight
	flight = null
	stop_lobby()
	return taken


## Leaves any lobby, back to the first screen.
func stop_lobby() -> void:
	if lobby_host != null:
		lobby_host.stop()
	if guest != null:
		guest.stop()
	lobby_host = null
	guest = null
	if relay != null:
		relay.stop()
	relay = null
	join_problem = ""
	lobby = null
	hosting = false
	room_code = ""
	joining = ""
	muted.clear()
	_screen = CoopStationRows.MENU


## The base is closing: leaves the lobby and stops listening.
func stop() -> void:
	if flight != null:
		flight.stop()
		flight = null
	stop_lobby()
	if lan != null:
		lan.stop()


func _host() -> String:
	var opened: CoopLobbyHost = CoopLobbyHost.new()
	var problem: String = opened.start(_name(), str(_ship.call()), 0, "*", beacon_address, beacon_port)
	if problem != "":
		opened.stop()
		return problem
	stop_lobby()
	lobby_host = opened
	lobby = opened.lobby
	hosting = true
	_screen = CoopStationRows.LOBBY
	if server_address != "":
		relay = CoopRelay.hosting(server_address, server_port, opened.port)
		CoopStationRelay.follow(self)
	return ""


## `game` is "address:port" from the network list, or a typed room code.
func _ask_to_join(game: String) -> String:
	var at: int = game.rfind(":")
	if at < 0 and server_address == "":
		return str(rows_maker.labels.get("code_needs_server", ""))
	stop_lobby()
	joining = game
	_screen = CoopStationRows.JOINING
	guest = CoopLobbyGuest.new()
	if at >= 0:
		join_problem = guest.start(game.left(at), int(game.substr(at + 1)), _name(), str(_ship.call()))
		return ""
	relay = CoopRelay.joining(server_address, server_port, game)
	join_problem = relay.problem()
	if join_problem == "":  # The lobby connects as soon as the seat is taken.
		join_problem = guest.start(LOCAL_ADDRESS, relay.local_port(), _name(), str(_ship.call()))
	return ""


## Moves to the lobby once the host lets this player in, and back to the
## JOINING screen with the reason when the game refuses them or ends.
func _follow_guest() -> void:
	if guest.lobby.launched != null and flight == null:
		var launch: CoopLaunch = guest.lobby.launched
		var address: String = joining.left(joining.rfind(":"))
		if relay != null:
			launch.game_port = relay.local_port()  # The game follows the lobby through the seat.
			address = LOCAL_ADDRESS
		flight = CoopFlight.joining(launch, address, _muted_ships())
		_hand_relay_to_flight()
		guest.stop()  # The game is joined on its own port; the lobby is done.
		guest = null
	elif guest.problem != "":
		join_problem = guest.problem
		lobby = null
		_screen = CoopStationRows.JOINING
	elif guest.is_in():
		lobby = guest.lobby
		hosting = false
		_screen = CoopStationRows.LOBBY


## The relay outlives the station's lobby: the game polls it from launch on.
func _hand_relay_to_flight() -> void:
	flight.relay = relay
	relay = null


## The ships of the players this player muted: a lobby's order is its ship order.
func _muted_ships() -> Array[int]:
	var ships: Array[int] = []
	if lobby == null:
		return ships
	for index: int in lobby.players.size():
		if muted.get(lobby.players[index].id, false):
			ships.append(index)
	return ships


func _name() -> String:
	return str(rows_maker.labels.get("pilot", ""))
