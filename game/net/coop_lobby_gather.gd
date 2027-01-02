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
##
## With HOME in place of on, the launch went out and led to no game (#3331): from the host,
## everyone is back in the lobby because of the reason; from a client, that pilot is
## home again and will not reach the game.

const OFF: int = 0
const ON: int = 1
const HOME: int = 2

## Whether the host has asked everyone to come.
var on: bool = false
## Why the last gathering led to no launch; empty while it goes on.
var refusal: String = ""
## Why the last launch led to no game, until the base shows it (`take_failure`).
var failure: String = ""
## Joiner: whether this pilot is where the launch leaves from, kept up to date by the hub.
var with_host: bool = true

## Host: who has answered this time.
var _here: Dictionary[int, bool] = {}
## Host: who came home from the launch without the game.
var _home: Dictionary[int, bool] = {}
## Joiner: whether this one was answered.
var _answered: bool = false


## Everyone is to come, or stays after all, because of `why`.
func turn(p_on: bool, why: String = "") -> void:
	on = p_on
	refusal = "" if on else why
	_here.clear()
	_home.clear()
	_answered = false


## The launch led to no game because of `why`.
func fail(why: String) -> void:
	turn(false, why)
	failure = why


func take_failure() -> String:
	var why: String = failure
	failure = ""
	return why


func message() -> PackedByteArray:
	return encode(ON if on else OFF, refusal)


static func encode(what: int, why: String) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.GATHER)
	bytes.append(what)
	CoopLobbyWire.put_text(bytes, why, 2)
	return bytes


## Host: player `id` has answered.
func hear(id: int) -> void:
	if on:
		_here[id] = true


## Host: player `id` came home from the launch without the game.
func went_home(id: int) -> void:
	_home[id] = true


func is_home(id: int) -> bool:
	return _home.has(id)


## Host: whether every joiner of `lobby` has answered.
func all_here(lobby: CoopLobby) -> bool:
	return lobby.players.all(func(player: CoopLobbyPlayer) -> bool: return player.id == lobby.my_id or _here.has(player.id))


## Joiner: whether to answer now; true once each time the host asks.
func take_answer() -> bool:
	if not on or not with_host or _answered:
		return false
	_answered = true
	return true
