class_name CoopOutWiring
extends RefCounted

## Tells a co-op pilot who escaped first that the team is still in the mine
## (#3000, COOP-4, RUN-3): the level goes on until every ship is out or lost,
## and the ship parked at the iris no longer answers the stick. The count is
## read from the game every headset agrees on, so a guess that is put right
## never flashes the sign. It reads the session and writes nothing (MP-2).
##
## It sits beside `main.gd`, like `CoopAwayWiring`, because it reads `core/`
## state that the sign in `xr/` is handed only as a number.


## Once a frame: the sign under `rig` at `cockpit`, the eye point in the rig's
## space. `flight` is the co-op level flown, null when none was launched from
## the base. Built on the first frame of a co-op game, so none is made in solo.
static func update_on(rig: Node3D, session: LocalSession, flight: CoopFlight, at_base: bool,
		cockpit: Transform3D) -> void:
	var sign: EscapedSign = rig.get_node_or_null(EscapedSign.SIGN_NAME) as EscapedSign if rig != null else null
	if sign == null:
		if rig == null or session.hosted == null:
			return
		sign = EscapedSign.new()
		rig.add_child(sign)
	sign.show_left(0 if at_base or host_comes_first(flight) else ships_left(session), cockpit)


## How many ships are still in the mine for a pilot of `session` who is out of
## it; 0 in solo, for a pilot who flies or is lost, and once the level ended.
static func ships_left(session: LocalSession) -> int:
	if not pilot_out(session):
		return 0
	var left: int = 0
	for ship: ShipState in session.hosted.client.sim.ships:
		if not ship.escaped and not ship.is_destroyed():
			left += 1
	return left


## Whether the pilot of `session` has left the mine in the game every headset
## agrees on; false in solo. `EscapeCueWiring` asks it too (#3107).
static func pilot_out(session: LocalSession) -> bool:
	if session.hosted == null or session.hosted.client == null:
		return false
	var own: int = session.hosted.client.own_ship
	return own >= 0 and session.hosted.client.sim.ships[own].escaped


## Whether the host's silence is told in this place, or already ended the level.
## `CoopWatchWiring` gives way to it too (#3198).
static func host_comes_first(flight: CoopFlight) -> bool:
	return flight != null and (flight.end_reason != "" or flight.waiting_words() != "")
