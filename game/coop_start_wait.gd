class_name CoopStartWait
extends RefCounted

## Why a co-op game still waiting for its players will not start (MP-8), split
## out of `CoopFlight` to keep it under 300 lines (#2996). It only reads the
## flight, which asks once per frame (`CoopFlight.ended_early`).


## Why `flight`'s game, waiting for its players for `waited_msec`, will not
## start; "" while it still may.
static func problem(flight: CoopFlight, waited_msec: int) -> String:
	var first: bool = flight.level_index == 0
	var wait_msec: int = CoopFlight.START_WAIT_MSEC if first else CoopFlight.NEXT_WAIT_MSEC
	var coop: HostedCoop = flight.coop
	if flight.is_host():
		var gone: String = coop.lobby.left_before_launch if coop.lobby != null else ""
		if gone != "":
			return "%s left before the level started" % gone
		if coop.host != null and coop.host.error != "":
			return "a player left before the level started"
		if first and waited_msec >= wait_msec:
			return "%s did not reach the game" % _first_missing(coop)
		return ""
	var why: String = coop.join_problem()
	if why == "" and coop.client.disconnected:
		why = "the host closed the game before it started"
	if why == "" and waited_msec >= wait_msec + CoopFlight.JOINER_EXTRA_WAIT_MSEC:
		why = "the host's game never started"
	return why


## The name of the first launched player not yet in the host's game.
static func _first_missing(coop: HostedCoop) -> String:
	var lobby: CoopLobbyHost = coop.lobby
	var index: int = coop.host.client_count() if coop.host != null else 0
	if lobby != null and index < lobby.lobby.players.size():
		return lobby.lobby.players[index].name
	return "a player"
