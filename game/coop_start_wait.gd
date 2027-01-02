class_name CoopStartWait
extends RefCounted

## Why a co-op game still waiting for its players will not start (MP-8), split
## out of `CoopFlight` to keep it under 300 lines (#2996). It only reads the
## flight, which asks once per frame (`CoopFlight.ended_early`).
##
## On the level the team was launched on the host is told whom it waited for, by the number
## `CoopStartSign` showed, and as soon as it is known that they will not come
## (#3101). A pilot by room code keeps one relay seat from the lobby into the
## game, so a seat gone after the launch means they are gone. A pilot keeps the
## lobby connection until the game starts, so its going tells the same (#3148,
## `CoopLobbyWay`), and by it a joiner hears why there will be no game (#3331).

## How long a seat must stay gone before the pilot whose turn it is counts as
## gone: a pilot already in the game, or not launched yet, is reported by the
## game or the lobby a poll later, and by name.
const SEAT_GONE_MSEC: int = 300

## When the flight was first seen waiting; -1 before.
var _from_msec: int = -1
## Host: the relay seats the team holds, from `count_seats`.
var _seats: int = 0
## Host: since when fewer than `_seats` are held; -1 while none is missing.
var _short_from_msec: int = -1


## Host: call before the relay is polled for the game, so that a seat lost
## while the game opens is noticed. `relay` is null on this network.
func count_seats(relay: CoopRelay) -> void:
	_seats = relay.host.joiners() if relay != null and relay.host != null else 0


## Why `flight`'s game, waiting for its players at `now_msec`, will not start;
## "" while it still may.
func problem(flight: CoopFlight, now_msec: int) -> String:
	if _from_msec < 0:
		_from_msec = now_msec
	var waited_msec: int = now_msec - _from_msec
	if flight.is_host():
		return _host_problem(flight, now_msec, waited_msec)
	var wait_msec: int = CoopFlight.START_WAIT_MSEC if launched_here(flight) else CoopFlight.NEXT_WAIT_MSEC
	var why: String = CoopLobbyReturn.called_off(flight)
	if why == "":
		why = flight.coop.join_problem()
	if why == "" and flight.coop.client.disconnected:
		why = "the host closed the game before it started"
	if why == "" and waited_msec >= wait_msec + CoopFlight.JOINER_EXTRA_WAIT_MSEC:
		why = "the host's game never started"
	return why


func _host_problem(flight: CoopFlight, now_msec: int, waited_msec: int) -> String:
	var coop: HostedCoop = flight.coop
	if coop.lobby != null and coop.lobby.left_before_launch != "":
		return "%s left before the level started" % _pilot(_lobby_index(coop.lobby.lobby, coop.lobby.left_before_launch))
	if coop.host != null and coop.host.error != "":
		return "%s left before the level started" % _pilot(_dropped(coop.host))
	if not launched_here(flight):
		return ""  # A next level starts without them (`CoopHandoff`, #2957).
	# A room nobody came through may fail: the team on this network flies on.
	if _seats > 0 and coop.relay != null and coop.relay.problem() != "":
		return coop.relay.problem()
	var missing: Array[int] = CoopStartSign.missing(flight)
	var turn: int = missing[0] if not missing.is_empty() else -1
	if waited_msec >= CoopFlight.START_WAIT_MSEC or _gone_on_way(coop, turn) or _seat_gone(coop, turn, now_msec):
		return "%s did not reach the game" % _pilot(turn)
	return ""


## Whether the team came to `flight`'s level from the lobby, not from the level
## before: the run's first, or the one a kept run is flown on from (#3207).
static func launched_here(flight: CoopFlight) -> bool:
	return flight.level_index == (flight.coop_run.launched_at if flight.coop_run != null else 0)


## Whether the pilot of ship `turn` lost the lobby before the game let them in.
static func _gone_on_way(coop: HostedCoop, turn: int) -> bool:
	return turn >= 0 and coop.lobby != null and coop.lobby.lost_on_way(turn)


## Whether the pilot of ship `turn`, whose launch was sent, has lost their seat.
func _seat_gone(coop: HostedCoop, turn: int, now_msec: int) -> bool:
	if turn < 0 or coop.lobby == null or coop.relay == null or coop.relay.host == null \
			or coop.relay.host.joiners() >= _seats:
		_short_from_msec = -1
		return false
	if _short_from_msec < 0:
		_short_from_msec = now_msec
	if now_msec - _short_from_msec < SEAT_GONE_MSEC:
		return false
	# With a seat they would still be in the lobby, or in the game and not `turn`.
	if not coop.lobby.holds(turn):
		return true
	# The seat was no pilot's: someone who typed the code and was turned away.
	_seats = coop.relay.host.joiners()
	return false


## The ship whose player reached the game and left it again; -1 when none did.
static func _dropped(host: NetHost) -> int:
	for ship: int in host.door.clients.size():
		var peer: ENetPacketPeer = host.door.clients[ship]
		if peer != null and not peer.is_active():
			return ship
	return -1


## The ship of the player called `name`: a lobby's order is its ship order.
static func _lobby_index(lobby: CoopLobby, name: String) -> int:
	for index: int in lobby.players.size():
		if lobby.players[index].name == name:
			return index
	return -1


## The pilot of `ship` as the sign and the shaft panel number them, not by lobby
## name: a "Pilot 3" keeps that name after pilot 2 has left the lobby.
static func _pilot(ship: int) -> String:
	if ship < 0:
		return "a player"
	return str(CoopStartSign.new().rules["pilot_text"]).replace(CoopStartSign.NUMBER, str(ship + 1))
