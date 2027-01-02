class_name CoopLobbyWay
extends RefCounted

## The launched players of a co-op lobby between their launch and the game (#3148,
## MP-8), as the host's lobby sees them. A joiner keeps their lobby connection while
## they build the level and closes it with `MOVED_ON` once the game has let them in
## (`CoopLobbyGuest.move_on`); for one who came by room code, the relay does so when
## their seat moves on to the game (`RelayHostBridge`). So a connection that goes
## without that word means the player is gone and will never reach the game.

## ENet disconnect data: this player goes on in the game.
const MOVED_ON: int = 1

## How long a player on the way may answer nothing. They build the level in one go
## (under 8 seconds, PRF-7), which ENet's own 5 seconds would take for a crash.
var rules: ConnectionRules = ConnectionRules.new()

## Lobby ids of the players who went without `MOVED_ON`.
var _lost: Dictionary[int, bool] = {}


func clear() -> void:
	_lost.clear()


## The launch goes to the player at `peer` now.
func set_out(peer: ENetPacketPeer) -> void:
	if peer.is_active():
		rules.apply(peer)


## Player `id`, who has their launch, closed or lost the connection, with `data`.
func left(id: int, data: int) -> void:
	if data != MOVED_ON:
		_lost[id] = true


func is_lost(id: int) -> bool:
	return _lost.has(id)
