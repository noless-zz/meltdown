class_name CoopRelay
extends RefCounted

## A co-op game joined by room code (#2297, MP-4, #2295): the host's room on
## the room-code server and its relay, or a joiner's seat in it. The lobby and
## then the game pass through the one seat, so a joiner behind a home router
## reaches a host behind another with no port opened: the joiner's lobby and
## game connect to `local_port` on its own machine as if it were the host.
##
## The Co-op station opens it and hands it to the flight at launch, and the
## game polls it from then on (`HostedCoop.relay`). Holds no nodes and runs
## only when polled (ARC-1).

## The host's end; null on a joiner.
var host: RelayHostBridge = null
## The joiner's end; null on the host.
var join: RelayJoinBridge = null
## The host's game port once its game is open; a joiner moving on to the game
## waits for it.
var game_port: int = 0:
	set(value):
		game_port = value
		if host != null:
			host.game_port = value

## A joiner's room-code server and the code typed, so a dropped player can take
## a new seat in the same room (#2963); empty on the host.
var room_server: String = ""
var room_server_port: int = 0
var room_code: String = ""

var _problem: String = ""


## Registers a room on the server at `server_address`:`server_port` for the
## lobby listening on `lobby_port`; `code` follows once the server answers.
static func hosting(server_address: String, server_port: int, lobby_port: int) -> CoopRelay:
	var relay: CoopRelay = CoopRelay.new()
	var room: RoomClient = RoomClient.new()
	if room.register(server_address, server_port, lobby_port) != OK:
		relay._problem = room.error
	relay.host = RelayHostBridge.new(room, lobby_port)
	relay.host.phases = 2
	return relay


## Takes a seat in the room `code`; the lobby then connects to `local_port`.
static func joining(server_address: String, server_port: int, code: String) -> CoopRelay:
	var relay: CoopRelay = CoopRelay.new()
	relay.join = RelayJoinBridge.new()
	relay.join.keep_seat = true
	relay.room_server = server_address
	relay.room_server_port = server_port
	relay.room_code = code
	if relay.join.start(server_address, server_port, code) != OK:
		relay._problem = relay.join.error
	return relay


## The host's room code; "" until the server answers.
func code() -> String:
	return host.room.code if host != null else ""


## The port on this machine a joiner's lobby and game connect to.
func local_port() -> int:
	return join.port if join != null else 0


## Why the room or the seat failed or ended; "" while it works.
func problem() -> String:
	if _problem != "":
		return _problem
	var room: RoomClient = host.room if host != null else join.room
	if room.refusal != "":
		return room.refusal
	if room.error != "":
		return room.error
	if room.disconnected:
		return "the room-code server closed the connection"
	# A packet that crossed the server as parts and lost one (#3047): the game
	# would wait for it for good, so the room or the seat ends with the reason.
	var thrown: String = host.error if host != null else join.error
	if thrown != "":
		return "a packet was lost on the way through the room-code server (%s)" % thrown
	return ""


## Host: the launch led to no game (#3331). Call it before the game closes.
func call_off() -> void:
	game_port = 0
	if host != null:
		host.call_off()


func poll() -> void:
	if host != null:
		host.poll()
	elif join != null:
		join.poll()


## Gives up the room or the seat. The lobby closes with a room that still works, and the
## joiners in it are told so first: otherwise all they would notice is that the server
## dropped them (#3142). A room that failed leaves the lobby open on the host's network.
func stop() -> void:
	if host != null:
		if problem() == "" and host.tell_lobby(CoopLobbyMessages.encode_refused(CoopLobbyGuest.HOST_CLOSED)):
			host.room.close_room()
		host.stop()
		host.room.stop()
	if join != null:
		join.stop()
