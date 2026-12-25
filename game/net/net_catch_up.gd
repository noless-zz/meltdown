class_name NetCatchUp
extends RefCounted

## How a client gets its game back soon after a cut in the connection (#3005,
## MP-8, MP-6).
##
## ENet sends a lost message again after waits that double, and holds back every
## later message on that channel until it has come. After a cut of five seconds
## the next try can be five more away, though the connection is long back. So a
## client whose agreed game has stood still for a while asks for the ticks it
## lacks, in a message nothing holds back, again and again until one gets
## through. The host answers on a channel the cut did not touch, says so first,
## and goes on there (`NetHistory`); the client then sends there too.
##
## What ENet still delivers on the old channel afterwards is a repeat and is
## skipped. Time is passed in, never read here (ARC-1).

## How many requests in a row name the same channel. After that the answer is
## taken for lost in a second cut, and the next request names another.
const ASKS_PER_ATTEMPT: int = 4
## What a tick flown takes off the wait: twice its time, so a short stop is
## forgotten after as much flying.
const PAID_PER_TICK_MSEC: int = 2 * 1000 / NetMeter.TICKS_PER_SECOND
## The game's channels after a cut, taken in turn; before one it is
## `NetHost.CHANNEL`, and `NetVoice.CHANNEL` lies between.
const FIRST_SPARE: int = 2
const SPARES: int = 3

var rules: ConnectionRules = ConnectionRules.new()
## Requests sent, and answers taken.
var asked: int = 0
var answers: int = 0

## The number of the request being made, and of the newest answer taken.
var _attempt: int = 0
var _answered: int = 0
## The agreed tick at the last call, or -1; how far the game is behind the time
## passed, and the time to the next request once it asks.
var _tick: int = -1
var _behind_msec: int = 0
var _wait_msec: int = 0
## Requests since the last answer.
var _asks: int = 0


## `elapsed_msec` passed with the agreed game at `tick`. The request to send now,
## or an empty array.
func pass_time(elapsed_msec: int, tick: int) -> PackedByteArray:
	# ENet may bring the first of the missing ticks and keep the next back for
	# seconds. So one tick does not end the wait, it only shortens it, and once
	# the client asks only the answer ends that.
	if _asks == 0:
		var moved: int = tick - _tick if _tick >= 0 else 0
		_behind_msec = maxi(_behind_msec + maxi(elapsed_msec, 0) - moved * PAID_PER_TICK_MSEC, 0)
		_wait_msec = rules.ask_after_msec - _behind_msec
	else:
		_wait_msec -= maxi(elapsed_msec, 0)
	_tick = tick
	if _wait_msec > 0:
		return PackedByteArray()
	_wait_msec = rules.ask_every_msec
	if _asks % ASKS_PER_ATTEMPT == 0:
		_attempt += 1
		# Not the channel in use: what is stuck is on it.
		if _answered > 0 and channel_of(_attempt) == channel_of(_answered):
			_attempt += 1
	_asks += 1
	asked += 1
	return NetSessionMessages.encode_catch_up(_attempt, tick)


## The host answered `attempt`. False for an answer older than one already taken,
## which only now came through.
func take_answer(attempt: int) -> bool:
	if attempt <= _answered or attempt > _attempt:
		return false
	_answered = attempt
	answers += 1
	_asks = 0
	_behind_msec = 0
	_tick = -1
	return true


## The channel both ends use from the answer to `attempt` on.
static func channel_of(attempt: int) -> int:
	return FIRST_SPARE + attempt % SPARES
