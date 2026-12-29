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

## The level's source (`SeedSource`: its seed with the run depth, the ships and
## the shaft's robot scale), which the log names so that the level a difference
## was seen on can be built again (#3028); "" when the game was not told it.
var level_source: String = ""
## The last line logged about a difference; "" until one is seen.
var last_line: String = ""

## Requests sent, and answers come.
var asked: int = 0
var answers: int = 0
## True from a request until its answer. The channel is reliable, so an
## unanswered request is never repeated.
var awaiting: bool = false

## Differences already looked at.
var _seen: int = 0
var _next_ask_tick: int = 0


## Logs every new entry of `desyncs` (`NetHashCheck`), with the level's source
## and `drop_seed`, the simulation's drop stream. True when the client, at
## `tick`, must ask the host for its state now.
func should_ask(desyncs: Array[Dictionary], tick: int, drop_seed: int) -> bool:
	var found: bool = desyncs.size() > _seen
	while _seen < desyncs.size():
		last_line = line(desyncs[_seen], level_source, drop_seed)
		print(last_line)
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


## What the log says about one difference: the level's `source`, from which
## `ServerMain.header_from` builds the level as it was flown, and the drop stream
## under its own name. `--seed` takes only the source's seed number, which leaves
## out the depth, the ships and the robot scale. Since #2933 the simulation's run
## seed is the drop stream, not the level's seed.
static func line(desync: Dictionary, source: String, drop_seed: int) -> String:
	return "%s out of step with the host at tick %d: host hash %d, own hash %d, level %s, drop stream %d" % [
			LOG_PREFIX, desync["tick"], desync["host_hash"], desync["client_hash"],
			source if source != "" else "unknown", drop_seed]


## The level source `line` names, or "" when it names none.
static func source_in(logged: String) -> String:
	var at: int = logged.find(", level ")
	var end: int = logged.find(", drop stream ")
	if at < 0 or end < at:
		return ""
	var source: String = logged.substr(at + ", level ".length(), end - at - ", level ".length())
	return "" if source == "unknown" else source
