class_name NetHashCheck
extends RefCounted

## A client's comparison of its own state hashes with the host's (MP-2): each
## side's hash for a tick waits here until the other's arrives, since the host's
## can come before this client has stepped to that tick or after.

## State hashes that matched the host's.
var matched: int = 0
## The tick of the first hash that matched; -1 until one has.
var first_match: int = -1
## One `{"tick", "host_hash", "client_hash"}` per mismatched hash, in order.
var desyncs: Array[Dictionary] = []

var _host: Dictionary[int, int] = {}
var _own: Dictionary[int, int] = {}


func host(tick: int, state_hash: int) -> void:
	_host[tick] = state_hash
	_compare(tick)


func own(tick: int, state_hash: int) -> void:
	_own[tick] = state_hash
	_compare(tick)


## Forgets hashes still waiting, as when the host's state replaces the client's sim.
func clear_waiting() -> void:
	_host.clear()
	_own.clear()


func _compare(tick: int) -> void:
	if not _host.has(tick) or not _own.has(tick):
		return
	var host_hash: int = _host[tick]
	var own_hash: int = _own[tick]
	_host.erase(tick)
	_own.erase(tick)
	if host_hash == own_hash:
		matched += 1
		if first_match < 0:
			first_match = tick
	else:
		desyncs.append({"tick": tick, "host_hash": host_hash, "client_hash": own_hash})
