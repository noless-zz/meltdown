class_name CoopHandoff
extends RefCounted

## Moves a co-op team from one level's game to the next (#2391, RUN-1, MP-1).
## The host opens the next level's game first; the game of the level before
## keeps running beside it with the host's own ship idle, so a player still on
## the escape screen or the shaft panel keeps hearing the host. The
## next-level message (`NetSessionMessages.encode_next`) goes to one player at
## a time, in ship order, once every player before them is in the new game:
## ships are handed out in the order players arrive, so each player keeps the
## ship they flew. Once everyone is in, the old game closes.
##
## Holds no nodes and runs only when polled (ARC-1); the new `HostedCoop`
## polls it with its own network.

## The game of the level before; null once it is closed.
var previous: HostedCoop = null
## Ships told to move on so far, counting the host's own as told.
var told: int = 1
## Ships that had left the old game when their turn came; they never arrive.
var missed: Array[int] = []

var _message: PackedByteArray
var _players: int = 0


## Hands `previous`'s players on with `message`; `players` counts every ship,
## the host's own included. The host's ship in `previous` flies idle from now on.
func _init(p_previous: HostedCoop, message: PackedByteArray, players: int) -> void:
	previous = p_previous
	_message = message
	_players = players
	if previous != null and previous.client != null:
		previous.client.set_input_source(ShipInputSource.new())


## Moves the old game on one tick and tells the next player when the
## `in_game` players before them are in the new game. Returns true once
## everyone is in and the old game is closed.
func poll(in_game: int) -> bool:
	if previous == null:
		return true
	previous.tick()
	if told < _players and in_game >= told:
		if not previous.host.send_to_ship(told, _message):
			missed.append(told)
		told += 1
	if in_game >= _players:
		stop()
		return true
	return false


func stop() -> void:
	if previous != null:
		previous.stop()
		previous = null
