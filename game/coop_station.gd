class_name CoopStation
extends RefCounted

## The base's Co-op station (#2297, MP-4, MP-5, CRW-2): what its screen
## shows and what its rows do, for the hub text (`HubOutside`), which calls it
## by method name. Its first screen hosts, opens the letter pad or joins a
## game heard on this network; the lobby shows each player with their ready
## mark and a mute toggle for their voice, the host's room code, ready, launch
## and leave.
##
## This part runs the lobby on this headset: hosting makes a lobby with this
## player in it, and a join is held as asked (`joining`). Opening the game to
## the network, letting joiners in and flying the co-op run from the base come
## with the network lobby, after it. The station listens for games on this
## network (`LanListener`) only while its first screen is up.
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
## Lobby ids this player muted; carried to the voice inbox when the run flies.
var muted: Dictionary[int, bool] = {}
## The game asked for on the JOINING screen: a room code or "address:port".
var joining: String = ""
## Set when the network changed what the station shows (`poll`); the caller
## redraws and clears it. A press is drawn by the press itself.
var changed: bool = false

var _screen: String = CoopStationRows.MENU
var _ship: Callable
var _seconds: float = 0.0


## `ship` returns this player's fitted ship as the lobby sends it
## (`ReplayShipLines.ship_text`); `listener` lists the games on this network,
## null for none (tests).
func _init(ship: Callable, listener: LanListener = null) -> void:
	_ship = ship
	lan = listener


func title() -> String:
	return str(rows_maker.labels.get("title", ""))


## Which screen it shows: one of `CoopStationRows`' screens.
func screen() -> String:
	return _screen


func rows() -> Array[Dictionary]:
	var heard: Array[Dictionary] = []
	if lan != null and _screen == CoopStationRows.MENU:
		heard = lan.hosts()
	return rows_maker.rows(_screen, heard, pad, lobby, hosting, room_code, muted, server_address == "", joining)


## Acts on a row's `action`; why it could not, or "".
func press(action: String) -> String:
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
		CoopStationRows.TYPE_CODE:
			pad.clear()
			_screen = CoopStationRows.TYPING
		CoopStationRows.JOIN_CODE:
			return _ask_to_join(pad.code()) if pad.code() != "" else ""
		CoopStationRows.BACK:
			_screen = CoopStationRows.MENU
		CoopStationRows.READY:
			var me: CoopLobbyPlayer = lobby.find(lobby.my_id) if lobby != null else null
			if me != null:
				lobby.set_ready(me.id, not me.ready)
		CoopStationRows.LAUNCH:
			var problem: String = lobby.launch_problem() if lobby != null else ""
			return problem if problem != "" else str(rows_maker.labels.get("launch_soon", ""))
		CoopStationRows.LEAVE:
			stop_lobby()
	return ""


## Once a frame with the frame's `seconds`: hears the games on this network
## while the first screen is up. Sets `changed` when the list changed.
func poll(seconds: float) -> void:
	_seconds += seconds
	if lan == null or _screen != CoopStationRows.MENU:
		return
	if lan.port() == 0 and lan.error == "":
		lan.start()  # Bound on first use only; a refused port leaves `error` and an empty list.
	var before: int = lan.hosts().hash()
	lan.poll(_seconds)
	if lan.hosts().hash() != before:
		changed = true


## Leaves any lobby, back to the first screen.
func stop_lobby() -> void:
	lobby = null
	hosting = false
	room_code = ""
	joining = ""
	muted.clear()
	_screen = CoopStationRows.MENU


## The base is closing: leaves the lobby and stops listening.
func stop() -> void:
	stop_lobby()
	if lan != null:
		lan.stop()


func _host() -> String:
	var hosted: CoopLobby = CoopLobby.new()
	hosted.my_id = hosted.join(str(rows_maker.labels.get("you", "")), str(_ship.call()))
	if hosted.my_id == 0:
		return hosted.refusal
	lobby = hosted
	hosting = true
	_screen = CoopStationRows.LOBBY
	return ""


func _ask_to_join(game: String) -> String:
	joining = game
	_screen = CoopStationRows.JOINING
	return ""
