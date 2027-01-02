extends RefCounted

## What a joiner by room code reads when their lobby ends (#3142, MP-8, MP-4): that the
## host closed the game only when the host did, and that the server closed the connection
## when the server, the way to it or the host's app went without a word. Two Co-op
## stations and a room server over 127.0.0.1.

const CodeJoin := preload("res://tests/test_coop_code_join.gd")
const FRAME: float = 1.0 / 60.0
## The real room server reads its socket 20 times a second (`docs/server-hosting.md`), so
## what the host sends last and its leaving reach the server in one go.
const SERVER_EVERY: int = 3
## Frames the joiner may take to read why, and for which the words must then stay.
const SOON: int = 60
const TRIES: int = 6000
const SERVER_CLOSED: String = "the room-code server closed the connection"

var _joins: CodeJoin = CodeJoin.new()


## The rig of `test_coop_code_join`, frame by frame, with parts that can go.
class Lobby:
	var rig: CodeJoin.Rig
	var host_runs: bool = true
	var server_runs: bool = true
	var _now: float = 100.0
	var _frame: int = 0

	func frame() -> void:
		_frame += 1
		_now += FRAME
		if host_runs:
			rig.host.poll(FRAME)
		if server_runs and _frame % SERVER_EVERY == 0:
			rig.service.poll(_now)
		rig.joiner.poll(FRAME)
		OS.delay_msec(1)

	## "" when the joiner reads `words` within `frames`, and still does a second later.
	func reads(words: String, frames: int) -> String:
		for attempt: int in frames:
			if rig.joiner.join_problem != "":
				break
			frame()
		if rig.joiner.join_problem == "":
			return "the joiner still waits in the lobby"
		var first: String = rig.joiner.join_problem
		for attempt: int in SOON:
			frame()
		if first != words or rig.joiner.join_problem != words:
			return "the joiner reads \"%s\", then \"%s\"" % [first, rig.joiner.join_problem]
		if rig.joiner.screen() != CoopStationRows.JOINING or rig.joiner.lobby != null or rig.joiner.relay != null:
			return "the joiner is on screen %s, with a lobby %s or a seat %s" % [
				rig.joiner.screen(), rig.joiner.lobby, rig.joiner.relay]
		return ""


func test_a_host_who_leaves_the_lobby_is_who_closed_the_game() -> String:
	var lobby: Lobby = _open()
	var problem: String = _joins._into_lobby(lobby.rig)
	if problem == "":
		lobby.rig.host.press(CoopStationRows.LEAVE)
		problem = lobby.reads(CoopLobbyGuest.HOST_CLOSED, SOON)
	if problem == "" and lobby.rig.service.registry.open_rooms() + lobby.rig.service.relay.seated() != 0:
		problem = "the server still holds the room or the seat"
	lobby.rig.stop()
	return problem


## The server's process is gone: nothing answers the joiner any more.
func test_a_server_that_goes_is_still_named() -> String:
	var lobby: Lobby = _open()
	var problem: String = _joins._into_lobby(lobby.rig)
	if problem == "":
		_impatient(lobby.rig.joiner.relay.join.room._server)
		lobby.rig.service.stop()
		lobby.server_runs = false
		problem = lobby.reads(SERVER_CLOSED, TRIES)
	lobby.rig.stop()
	return problem


## The host's app is killed: the server notices, closes the room and drops the joiner.
func test_a_host_whose_app_is_killed_has_said_nothing() -> String:
	var lobby: Lobby = _open()
	lobby.rig.service.rules.timeout_attempts = 1
	lobby.rig.service.rules.timeout_min_msec = 300
	lobby.rig.service.rules.timeout_max_msec = 600
	var problem: String = _joins._into_lobby(lobby.rig)
	if problem == "":
		lobby.host_runs = false
		problem = lobby.reads(SERVER_CLOSED, TRIES)
	lobby.rig.stop()
	return problem


## Only the room ends, and the host's lobby stays open on their own network.
func test_a_room_that_fails_is_not_the_host_closing_the_game() -> String:
	var lobby: Lobby = _open()
	var problem: String = _joins._into_lobby(lobby.rig)
	if problem == "":
		lobby.rig.host.relay.host.error = "a part was lost, for the test"
		problem = lobby.reads(SERVER_CLOSED, SOON)
	if problem == "" and (lobby.rig.host.lobby_host == null or not lobby.rig.host.lobby_host.is_open()):
		problem = "the host's lobby closed with the room"
	lobby.rig.stop()
	return problem


func _open() -> Lobby:
	var lobby: Lobby = Lobby.new()
	lobby.rig = _joins._rig()
	return lobby


static func _impatient(peer: ENetPacketPeer) -> void:
	peer.set_timeout(1, 300, 600)
