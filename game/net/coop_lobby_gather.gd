class_name CoopLobbyGather
extends RefCounted

## The team comes together in the host's base before a launch (#3295, COOP-7, MP-1).
## The host asks everyone at once (`turn`), so nobody's way there adds to another's;
## each joiner answers once they are there, or can never come, and the host launches
## when all have answered or it has waited long enough (`HubGather`).
##
## The answer is the joiner's own word, as only they know when their view is clear
## again. A guest with no base around it, a bot or a test, is there from the start.
##
## One message, GATHER, does it, reliably, after the type and version that
## `CoopLobbyMessages` puts before every message:
##
##   GATHER (both)  on u8, length u16, why there is no launch after all UTF-8
##                  (empty while on, and from a client, whose answer it is)

## Whether the host has asked everyone to come.
var on: bool = false
## Why the last gathering led to no launch; empty while it goes on.
var refusal: String = ""
## Joiner: whether this pilot is where the launch leaves from, kept up to date by the hub.
var with_host: bool = true

## Host: who has answered this time.
var _here: Dictionary[int, bool] = {}
## Joiner: whether this one was answered.
var _answered: bool = false


## Everyone is to come, or stays after all, because of `why`.
func turn(p_on: bool, why: String = "") -> void:
	on = p_on
	refusal = "" if on else why
	_here.clear()
	_answered = false


func message() -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.GATHER)
	bytes.append(1 if on else 0)
	CoopLobbyWire.put_text(bytes, refusal, 2)
	return bytes


## Host: player `id` has answered.
func hear(id: int) -> void:
	if on:
		_here[id] = true


## Host: whether every joiner of `lobby` has answered.
func all_here(lobby: CoopLobby) -> bool:
	return lobby.players.all(func(player: CoopLobbyPlayer) -> bool: return player.id == lobby.my_id or _here.has(player.id))


## Joiner: whether to answer now; true once each time the host asks.
func take_answer() -> bool:
	if not on or not with_host or _answered:
		return false
	_answered = true
	return true
