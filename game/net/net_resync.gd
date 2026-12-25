class_name NetResync
extends RefCounted

## When a client that fell out of step takes the host's state again (#2931,
## MP-8, MP-2). A state hash that differs from the host's means the two would go
## on in two different mines, so the client asks the host for the agreed state,
## which comes as it does for a rejoin, and carries on from its tick. No
## difference is known; this makes one harmless and leaves a line in the log.
##
## Counts in agreed ticks and reads no clock (ARC-1).

## The least time between the host's answer and the next request, 5 s of the
## host's ticks. Counted from the answer's tick, so however far this client
## trails the host, two requests are never less than that apart.
const QUIET_TICKS: int = 300
const LOG_PREFIX: String = "Meltdown: co-op:"

## Requests sent, and answers come.
var asked: int = 0
var answers: int = 0
## True from a request until its answer. The channel is reliable, so an
## unanswered request is never repeated.
var awaiting: bool = false

## Differences already looked at.
var _seen: int = 0
var _next_ask_tick: int = 0


## Logs every new entry of `desyncs` (`NetHashCheck`). True when the client,
## at `tick`, must ask the host for its state now.
func should_ask(desyncs: Array[Dictionary], tick: int, level_seed: int) -> bool:
	var found: bool = desyncs.size() > _seen
	while _seen < desyncs.size():
		print(line(desyncs[_seen], level_seed))
		_seen += 1
	if not found or awaiting or tick < _next_ask_tick:
		return false
	awaiting = true
	asked += 1
	return true


## The host's state for `tick` came, readable or not.
func answered(tick: int) -> void:
	awaiting = false
	answers += 1
	_next_ask_tick = tick + QUIET_TICKS


## What the log says about one difference.
static func line(desync: Dictionary, level_seed: int) -> String:
	return "%s out of step with the host at tick %d: host hash %d, own hash %d, level seed %d" % [
			LOG_PREFIX, desync["tick"], desync["host_hash"], desync["client_hash"], level_seed]
