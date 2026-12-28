class_name CoopHostWatch
extends RefCounted

## A co-op client's watch on its host (#2304, MP-8). There is no host
## migration: when the host goes, the run ends for every client, and each
## keeps what had been banked so far.
##
## The host is lost when its connection drops or when nothing at all has
## arrived from it for `silence.lost_msec`. A playing host sends every tick, so
## a silence that long means a crashed or frozen host whose connection has not
## timed out yet (ENet takes seconds to notice). A shorter one may be a Wi-Fi
## gap, which costs nothing but a wait (#2930): `sign_due` says when to tell
## the pilot what they are waiting for.
##
## The host sends the run's results, cumulative, after each escape; the watch
## keeps the newest. `end` hands a player's escapes out exactly once, so a host
## that comes back after the client has ended cannot get anything saved twice.
## Time is passed in, never read here (ARC-1).

## The silence allowed once the level has ended for this client (#2699): the
## host may sit on the shaft choice and then build the next level, and both
## can go quiet for seconds on a headset. A dropped connection still ends the
## run at once; this only stops a long load reading as a frozen host.
const MOVE_ON_SILENCE_MSEC: int = 120000

## How long the host may be quiet in flight, and what the pilot is told (#2930).
var silence: HostSilence = HostSilence.new()
## True once the host is lost; it never goes back to false.
var lost: bool = false
## Why the host was lost, for the pause screen; empty until then.
var reason: String = ""
## True once `end` has handed the escapes out.
var ended: bool = false
## The newest results the host sent; null until the first escape.
var results: CoopResults = null

var _watching: bool = false
var _last_heard_msec: int = 0
var _messages_seen: int = 0
## How long the host had been quiet at the latest `observe`, and whether the
## level had ended by then.
var _quiet_msec: int = 0
var _level_ended: bool = false


## Starts the watch at `now_msec`, when the run begins.
func start(client: NetClient, now_msec: int) -> void:
	_watching = true
	_last_heard_msec = now_msec
	_messages_seen = client.meter.messages_received


## Call after each `client.poll()`. Returns true on the poll the host is lost.
## The host may be quiet for `silence.lost_msec` in flight, and for
## MOVE_ON_SILENCE_MSEC once the level has ended (`level_ended`).
func observe(client: NetClient, now_msec: int, level_ended: bool = false) -> bool:
	if not _watching or lost or ended:
		return false
	if client.meter.messages_received != _messages_seen:
		_messages_seen = client.meter.messages_received
		_last_heard_msec = now_msec
	_quiet_msec = now_msec - _last_heard_msec
	_level_ended = level_ended
	if client.disconnected:
		_lose("the host left the game" if client.refusal.is_empty() else client.refusal)
	elif _quiet_msec >= (MOVE_ON_SILENCE_MSEC if level_ended else silence.lost_msec):
		_lose("the host stopped answering")
	return lost


## Whether the pilot should read that the host is being waited for: quiet for a
## while in flight, and not lost. Once the level has ended a quiet host is
## choosing or loading, and the screens there say so.
func sign_due() -> bool:
	return _watching and not lost and not ended and not _level_ended and _quiet_msec >= silence.sign_msec


## Whether the host has been quiet for as long as loses it in flight, though the
## level has ended and it is still given time (#3152).
func silent() -> bool:
	return _watching and _quiet_msec >= silence.lost_msec


## Takes a RESULTS message from the host. Returns "" or why it was not taken:
## after the end, from another run, or with fewer escapes than already held.
func take_results(bytes: PackedByteArray) -> String:
	if ended:
		return "the run already ended on this client"
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.has("error"):
		return "bad results: %s" % message["error"]
	if message.get("type", -1) != CoopLobbyMessages.RESULTS:
		return "not a results message"
	var received: CoopResults = message["results"]
	if results != null:
		if received.run_seed != results.run_seed:
			return "results of another run"
		if received.escapes.size() < results.escapes.size():
			return "older results than already held"
	results = received
	return ""


## Ends the run on this client and returns the escapes player `id` was present
## for, with the run seed under "run_seed". Only the first call returns any.
func end(id: int) -> Dictionary:
	if ended:
		return {}
	ended = true
	if results == null:
		return {"run_seed": 0, "escapes": [] as Array[Dictionary]}
	return {"run_seed": results.run_seed, "escapes": results.for_player(id)}


func _lose(why: String) -> void:
	lost = true
	reason = why
