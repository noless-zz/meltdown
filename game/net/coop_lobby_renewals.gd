class_name CoopLobbyRenewals
extends RefCounted

## Host: who of a co-op lobby may hand in a new ship and base card, and how often
## (#3336, COOP-8, MP-11). A deal changes a pilot's crew, and with it what their base
## shows and their ship carries, but a pilot who could renew at will could have the
## host send cards round without end. So the host counts: each reason a crew can have
## to change here is worth a fixed number of renewals, and one without is dropped.

## For each list agreed: once when goods are set aside and the team leaves before the
## deal is done, and once when it is.
const PER_LIST: int = 2
## For each other pilot met: a deal cut in an earlier lobby ends then.
const PER_PILOT: int = 1

var _left: Dictionary[int, int] = {}


func grant(id: int, times: int) -> void:
	_left[id] = _left.get(id, 0) + times


## Player `id` has just joined `lobby`.
func joined(lobby: CoopLobby, id: int) -> void:
	for player: CoopLobbyPlayer in lobby.players:
		if player.id != id:
			grant(player.id, PER_PILOT)
			grant(id, PER_PILOT)


## Whether player `id` may renew now; it counts as done.
func take(id: int) -> bool:
	if _left.get(id, 0) < 1:
		return false
	_left[id] -= 1
	return true
