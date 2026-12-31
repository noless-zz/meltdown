class_name CoopLobbyLaunchOrder
extends RefCounted

## Who of a co-op lobby gets the host's launch, and when (#2297), moved out of
## `CoopLobbyHost` (#3335).
##
## The game's host welcomes players to ships in the order they connect, and
## the launch gives ship `i` the fitting of the lobby's player `i`. So with a
## game running (`in_game`), the launch goes to one joiner at a time, in lobby
## order, each once every player before them is in the game.

## Lobby ids the launch has been sent to.
var _sent: Dictionary[int, bool] = {}


func clear() -> void:
	_sent.clear()


func was_sent(id: int) -> bool:
	return _sent.has(id)


## The ids of the joiners whose turn has come, each named once: everyone when
## `in_game` is -1, otherwise those whose players before them, `in_game` of
## them, are in the game.
func take_due(lobby: CoopLobby, in_game: int) -> Array[int]:
	var due: Array[int] = []
	for index: int in range(1, lobby.players.size()):
		var id: int = lobby.players[index].id
		if _sent.has(id):
			continue
		if in_game >= 0 and in_game < index:
			break  # The ones after wait their turn too.
		_sent[id] = true
		due.append(id)
	return due
